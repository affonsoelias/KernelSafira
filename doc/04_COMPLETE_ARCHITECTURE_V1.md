# Complete Architecture — Kernel Safira v1.5 (Phases 1 to 15)

This document is the full technical reference for **Kernel Safira v1.5**, covering boot, memory layout, CPU tables, memory management, scheduling, IPC pipes, VFS/TarFS/SafiraFS, User Mode (Ring 3), ELF64 & DelSafe userland, networking (`E1000e` + ARP/IPv4/ICMP), ACPI/APIC/SMP multi-core, the linear graphical framebuffer, and the dual-backend build pipeline.

---

## 1. Full Boot & Self-Test Sequence

When booted via `qemu -smp 2 -kernel build/kernel.elf -initrd build/initrd.tar -drive file=build/disk.img,format=raw,if=ide,index=0,media=disk -nic user,model=e1000e`:

1. **`_start` (`src/boot/boot.s`, 32-bit):**
   - Disables interrupts (`cli`), sets `esp = stack_top`, and saves `EAX` (`mb_magic`) and `EBX` (`mb_info_addr`).
   - Identity-maps the first **128 MB** (`PML4[0] -> PDPT[0] -> PD[0..63]` using 2 MB Huge Pages, flags `0x83`).
   - Enables `CR4.PAE`, loads `CR3 = pml4_table`, enables `EFER.LME` (`0xC0000080`), enables `CR0.PG`, loads `gdt64_pointer`, and far-jumps to `long_mode_entry`.
2. **`long_mode_entry` (`src/boot/boot.s`, 64-bit):**
   - Reloads `DS/ES/FS/GS/SS` with `GDT_DATA` (`0x10`), sets `rsp = stack_top` (16 KB), and passes `(mbMagic, mbInfoAddr)` in `(edi, rsi)`.
   - Calls `kmain` ([`src/kernel.dels`](../src/kernel.dels)).
3. **Initialization & self-test order inside `kmain`:**
   1. `SerialInit` (`COM1 0x3F8`, 38400 baud, 8N1) and `ConsoleInit` (VGA `0xB8000` fallback until `FbInit`).
   2. `GdtInit` (7-entry 64-bit GDT + 64-bit TSS `0x28` + `ltr`).
   3. `PmmInit` + `HeapInit` + `RunMemorySelfTests` (Multiboot 1, 4 KB bitmap, `GetMem`/`FreeMem`, coalescing).
   4. `VmmInit` + `RunVmmSelfTests` (4 KB paging, NULL guard at `0x0`, shared MMIO PD `PDPT0[3]`, test map at `0x20000000`).
   5. `VfsInit` + `TarFsMountFromMultiboot` + `RunVfsSelfTests` (mounts `initrd.tar`).
   6. `PciInit` + `AtaInit` + `DiskFsMount` + `RunPhase13SelfTests` (PCI Bus 0, ATA PIO, persistent `SafiraFS` `persist.txt` check).
   7. `PicRemap` + `PitInit(100)` + `KeyboardInit` + `SchedInit` + `PipeInit` + `SyscallInit` + `IdtInit` + `EnableInterrupts`.
   8. `RunSchedulerSelfTests` (SpinLock atomics, cooperative `int 0x30`, preemptive `IRQ 0`).
   9. **Ring 3 demo** (`SyscallSpawnUserDemo`, `int 0x80` syscalls, frame reclamation).
   10. **ELF64 loader** (`RunElf64SelfTests`, 2 runs of `hello.elf` exiting `77`).
   11. `ShellRunSelfTests` (IRQ-safe keyboard ring buffer + zero-copy `Span<UInt8>` command matching).
   12. `RunPhase11SelfTests` (per-process `CR3` isolation, concurrent dual Ring 3 tasks, `fib.elf`, `shell_user.elf`, `SYS_UPTIME`/`SYS_READ`).
   13. `RunPhase12SelfTests` (`TASK_SLEEPING`/`TASK_BLOCKED`, shared IPC pipe, `pipe_prod.elf` + `pipe_cons.elf`).
   14. `E1000Init` + `NetInit` + `RunPhase14SelfTests` (live SLIRP ARP + 2× ICMP ping to `10.0.2.2`).
   15. `AcpiInit` + `ApicInit` + `FbInit` + `RunPhase15SelfTests` (`RSDP`/`RSDT`/`MADT`, `INIT-SIPI-SIPI` secondary AP boot, multi-core `SpinLock` counter, BGA `640x480x32` pixel R/W & `font8x16` size).
   16. Draws the v1.5 banner on the graphical framebuffer and calls `TaskSpawn(ShellTaskMain, 0)`.

Any failed contract (`require`) or `Assert` invokes `DelSafePanic(msg, fileName, line)`, printing diagnostics to COM1 and the screen (white on red) and entering `HaltForever()` (`@noreturn`).

---

## 2. Physical & Virtual Memory Map

| Address | Size / Range | Purpose | Module |
| :--- | :--- | :--- | :--- |
| `0x00000000` | `4 KB` | **Unmapped** (*NULL guard*) — briefly mapped only to read BDA `0x040E` in `AcpiInit` | `vmm.dels`, `acpi.dels` |
| `0x00008000` | `< 4 KB` | AP real-to-long-mode trampoline (`SIPI` vector `0x08`) | `ap_trampoline.s`, `apic.dels` |
| `0x00008F00` | `32 B` | SMP AP startup mailbox (`pml4Phys`, `apStackTop`, `apEntryAddr`, `apId`) | `ap_trampoline.s`, `apic.dels` |
| `0x000B8000` | `4 KB` | Legacy VGA text buffer `80x25` (fallback when BGA inactive) | `console.dels` |
| `0x00100000`–`_kernel_end` | Variable | Kernel Safira image (`.multiboot`, `.text`, `.rodata`, `.data`, `.bss`) | `linker.ld` |
| `_kernel_end`–`0x08000000` | Up to `128 MB` | Free 4 KB physical frames (`32,768` max, 4 KB bitmap) | `pmm.dels` |
| Dynamic region | `16` initial pages (`64 KB`+) | Kernel heap (`HEAP_MAGIC = 0x53414648`, 16 B alignment) | `heap.dels` |
| `0x40000000`–`0x40040000` | Up to `16` pages | Private per-process ELF64 `PT_LOAD` segment area (`CR3` isolated) | `elf64.dels`, `user/user.ld` |
| `0x40040000` | `4 KB` | Private per-process Ring 3 stack (`USER_STACK_VADDR`, `VMM_USER`) | `sched.dels` |
| `0xC0000000`–`0xFFFFFFFF` | `PDPT0[3]` | **Shared supervisor-only MMIO PD** (E1000e `BAR0`, `IOAPIC`, `LAPIC`, BGA LFB) | `vmm.dels` |

---

## 3. CPU Structures (GDT, TSS, IDT, and Context Frame)

### 64-bit GDT (`src/arch/gdt.dels`, 7 entries)

| Index | Selector | Type | Privilege |
| :--- | :--- | :--- | :--- |
| `0` | `0x00` | Null descriptor | — |
| `1` | `0x08` | 64-bit Code (Kernel) | Ring 0 (`CPL=0`) |
| `2` | `0x10` | 64-bit Data (Kernel) | Ring 0 (`CPL=0`) |
| `3` | `0x18` -> `0x1B` | 64-bit Code (User) | Ring 3 (`CPL=3`) |
| `4` | `0x20` -> `0x23` | 64-bit Data (User) | Ring 3 (`CPL=3`) |
| `5–6` | `0x28` | **64-bit TSS** descriptor (16 B, `Tss64` = `104 B`) | Ring 0 |

On every context switch, `sched.dels` updates `TSS.rsp0` via `GdtSetKernelStack` and switches `CR3` via `VmmSwitchAddressSpace`.

### IDT & Interrupt Vectors (`src/arch/idt.dels`, `src/arch/isr.s`)

| Vector(s) | Source | Flags / DPL | Behavior |
| :--- | :--- | :--- | :--- |
| `0..31` | CPU exceptions | Ring 0 | Logged to COM1/screen; vector `14` (`#PF`) reads `CR2` via `VmmReadFaultAddr()` |
| `32..47` (`0x20`–`0x2F`) | Remapped PIC 8259A IRQs | Ring 0 | `IRQ 0` (`32`): 100 Hz PIT + wakeup + preemption; `IRQ 1` (`33`): PS/2 keyboard |
| `48` (`0x30`) | Software (`sched_yield_int`) | Ring 0 | `SchedOnYield` (cooperative switch) |
| `128` (`0x80`) | Software (`int 0x80`) | **`0xEE` (`DPL=3`)** | `SyscallDispatch` (syscalls `1..11`) |

### `InterruptFrame` / `TaskContextFrame` Layout (176 bytes)
Pushed by `isr.s` in order: `r15..r8`, `rbp`, `rdi`, `rsi`, `rdx`, `rcx`, `rbx`, `rax`, `vector`, `errCode`, followed by the CPU hardware frame (`rip`, `cs`, `rflags`, `rsp`, `ss`).

---

## 4. Memory, Scheduling, and IPC Subsystems

- **`src/mm/pmm.dels`:** 512-word `UInt64` bitmap (`32,768` frames = `128 MB`). Allocates `1,024` words in `PmmBitmapStorage` and aligns `PmmBitmapBase` dynamically to 4096 B to work around FPC 3.2.2's 16 B `.bss` limit.
- **`src/mm/heap.dels`:** doubly-linked list (`HeapBlock`), 16 B alignment, `PmmAllocContiguous` growth (16+ pages), block splitting, and bidirectional coalescing.
- **`src/mm/vmm.dels`:** 4 KB paging with `PteBits` inside `PteEntry` (`union`), guarded by `VmmLock`. `VmmCreateAddressSpace` clones `PDPT0[0]` (RAM) and `PDPT0[3]` (MMIO, supervisor-only). `VmmDestroyAddressSpace` skips `pdptIdx = 0` and `pdptIdx = 3` when freeing user tables.
- **`src/sched/spinlock.dels`:** IRQ-safe & SMP-safe lock using `AtomicCompareExchange<UInt32>`, `AtomicStore`, `AtomicLoad`, `MemoryFence`, `CompilerFence`, and `CpuRelax`.
- **`src/sched/sched.dels`:** `MAX_TASKS = 16`, 16 KB stacks, states `UNUSED`/`READY`/`RUNNING`/`FINISHED`/`SLEEPING`/`BLOCKED`, per-process `CR3` tracking, and full resource reclamation in `SchedReapFinished`.
- **`src/ipc/pipe.dels`:** 8 shared pipes (`fd 3..10`), 256 B ring buffer + `SpinLock`. On `PIPE_STATUS_BLOCK`, `syscall.dels` rewinds `frame^.rip := frame^.rip - 2` and blocks the task on the pipe channel until woken.

---

## 5. Storage, Networking, SMP, and Graphics Subsystems

- **PCI & ATA PIO (`pci.dels`, `ata.dels`):** scans Bus 0 (including multifunction devices) via `0xCF8`/`0xCFC`; supports `PciEnableBusMaster` for DMA devices; reads/writes 512 B sectors on Primary Master IDE (`0x1F0..0x1F7`, 28-bit LBA + `CACHE FLUSH`).
- **VFS, TarFS & SafiraFS (`vfs.dels`, `tarfs.dels`, `diskfs.dels`):** up to `VFS_MAX_NODES = 32` entries with C-ABI `readFn`/`writeFn` hooks. TarFS is read-only from `-initrd`; **SafiraFS** persists on `build/disk.img` (`SAFF` magic `0x53414646` at `LBA 0`, 16 × 64 B entries at `LBA 1..2`, 8 sectors/4 KB per file starting `LBA 16`).
- **E1000e & Network Stack (`e1000.dels`, `net.dels`):** prefers `0x8086:0x10D3` (`e1000e`) with fallback to `0x8086:0x100E` (`e1000`), maps 128 KB `BAR0` MMIO, maintains 32 RX / 8 TX descriptor rings (polled), and implements **Ethernet II** (14 B), **ARP** (28 B, 4-entry cache), **IPv4** (20 B), and **ICMP** (8 B, RFC 1071 checksum).
- **ACPI, APIC & SMP (`acpi.dels`, `ap_trampoline.s`, `apic.dels`):** parses `RSDP -> RSDT -> MADT` (with safe temp map/unmap of page `0x0` for EBDA), keeps 8259 PIC in Virtual Wire mode, boots APs via `INIT-SIPI-SIPI` from `0x8000` (mailbox `0x8F00`), and runs a synchronized `1000`-iteration-per-CPU `SpinLock` counter test.
- **Linear Framebuffer (`fb.dels`, `font8x16.s`, `console.dels`):** configures Bochs VBE (`0x1234:0x1111`) at `640x480x32` (pitch `2560 B`, 300 4 KB pages), renders 95 ASCII glyphs (`0x20..0x7E`, `1520 B`), draws a 24 px sapphire header bar with `#38BDF8` accent line, and scrolls via 64-bit transfers.

---

## 6. Dual-Backend Build Pipeline (`scripts/build.ps1`)

```text
boot.s, isr.s, ap_trampoline.s, font8x16.s
        └─► x86_64-elf-as (GAS Intel) ─────► build/*.o

src/**/*.dels
        ├─► (-Backend pascal)
        │     delsafec emit pascal --unit --freestanding ─► generated/*.pas
        │     ppcx64 -n -Tlinux -Us (system.pas) + units ─► build/*.o
        └─► (-Backend c)
              delsafec emit c --unit --freestanding ─────► generated_c/*.{h,c}
              clang --target=x86_64-none-elf -std=c99
              -ffreestanding -masm=intel -mno-red-zone ──► build/*.o

All build/*.o ─► x86_64-elf-ld -T src/boot/linker.ld ─► build/kernel64.elf
              ─► x86_64-elf-objcopy -O elf32-i386 ────► build/kernel.elf (Multiboot 1)

user/hello.s  ─► as + ld -T user/user.ld ─────────────► build/hello.elf
user/*.dels   ─► delsafec (active backend) + crt0.s ──► fib/shell_user/pipe_prod/pipe_cons.elf
initrd/* + user ELFs ─► PS1 USTAR packer ─────────────► build/initrd.tar
1 MB raw zero image (if missing) ─────────────────────► build/disk.img
```

### Notable C99 Backend Flags
`clang --target=x86_64-none-elf -std=c99 -ffreestanding -masm=intel -mcmodel=small -mno-red-zone -mno-sse -mno-sse2 -mno-mmx -fno-stack-protector -fno-pic -fno-pie -O1`
- `-mno-red-zone` prevents interrupts from corrupting stack data below `rsp` in kernel code.
- `-mno-sse -mno-sse2 -mno-mmx` avoids generating FPU/SSE instructions since SIMD registers are not yet saved on context switches.
