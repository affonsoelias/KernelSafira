# Complete Architecture — Kernel Safira v5.0 (Phases 1 to 43)

This document is the full technical reference for **Kernel Safira v5.0** (49 kernel modules, 39 syscalls, 43 shell commands, dual-backend Free Pascal / Clang C99), covering boot, memory layout, CPU tables, memory management, multi-core SMP scheduling, FPU/SSE context switching, per-process FDs, IPC pipes, `SafiraFS v2`, User Mode (Ring 3), `edit.elf` & `delscc.elf` v3 (`sasm`/`slink`), networking (`E1000e` + Firewall + UDP/DNS/TCP/HTTP), IOAPIC/ACPI S5, AC97 DMA audio, PS/2 mouse & double-buffered window compositor, `VirtIO-Blk` DMA / AHCI probing, `spkg.elf`, and `safirad.elf`/`svcctl.elf`.

---

## 1. Full Boot & Self-Test Sequence

When booted via `qemu -smp 2 -kernel build/kernel.elf -initrd build/initrd.tar -drive file=build/disk.img,format=raw,if=ide,index=0,media=disk -drive file=build/virtio.img,format=raw,if=none,id=vd0 -device virtio-blk-pci,drive=vd0,disable-modern=on -nic user,model=e1000e`:

1. **`_start` (`src/boot/boot.s`, 32-bit):** saves Multiboot `EAX`/`EBX`, identity-maps the first **128 MB** (2 MB Huge Pages), enables `PAE`, `EFER.LME`, `CR0.PG`, loads 64-bit GDT, and far-jumps to `long_mode_entry`.
2. **`long_mode_entry` (`src/boot/boot.s`, 64-bit):** reloads data segments, sets 16 KB stack, passes `(mbMagic, mbInfoAddr)` in `(edi, rsi)`, and calls `kmain` ([`src/kernel.dels`](../src/kernel.dels)).
3. **Initialization & self-test order inside `kmain`:**
   1. `SerialInit` (`COM1 0x3F8`, 38400 baud, 8N1) & `ConsoleInit` (VGA `0xB8000` fallback).
   2. `GdtInit` (13-entry 64-bit GDT + **4 per-CPU TSS descriptors** `0x28`/`0x38`/`0x48`/`0x58`).
   3. `PmmInit` + `HeapInit` + `RunMemorySelfTests`.
   4. `VmmInit` + `RunVmmSelfTests` (4 KB paging, NULL guard at `0x0`, shared MMIO PD `PDPT0[3]`).
   5. `VfsInit` + `TarFsMountFromMultiboot` + `RunVfsSelfTests`.
   6. `PciInit` + `VirtioInit` + `AtaInit` + `DiskFsMount` + `RunPhase13SelfTests` (Bus 0 PCI, VirtIO/AHCI, ATA PIO, `SafiraFS v2` `persist.txt`).
   7. `PicRemap` + `PitInit(100)` + `KeyboardInit` + `SchedInit` (also initializes `FXSAVE`/`FXRSTOR` FPU/SSE) + `PipeInit` + `SyscallInit` + `IdtInit` + `EnableInterrupts`.
   8. `RunSchedulerSelfTests` (SpinLock atomics, cooperative `int 0x30`, preemptive `IRQ 0`).
   9. Embedded Ring 3 demo (`SyscallSpawnUserDemo`, `int 0x80`).
   10. `RunElf64SelfTests` (2 runs of `hello.elf` exiting `77`).
   11. `ShellRunSelfTests` (keyboard ring buffer + zero-copy `Span<UInt8>` matching for all 43 commands).
   12. `RunPhase11SelfTests` (per-process `CR3`, `fib.elf`, `shell_user.elf`).
   13. `RunPhase12SelfTests` (`TASK_SLEEPING`/`TASK_BLOCKED`, shared IPC pipe, `pipe_prod.elf` + `pipe_cons.elf`).
   14. `E1000Init` + `NetInit` + `RunPhase14SelfTests` (live SLIRP ARP + 2× ICMP ping to `10.0.2.2`).
   15. `AcpiInit` + `ApicInit` + `FbInit` + `MouseInit` + `RunPhase15SelfTests` (ACPI `MADT`/`ISO`/`FADT`, AP boot via `INIT-SIPI-SIPI`, `SpinLock` sync, BGA `640x480x32` + `font8x16`).
   16. `RunPhase16ASelfTests` (scripted `edit.elf` editing/saving/removing `edtest.txt`).
   17. `RunPhase16BSelfTests` (`delscc.elf` compiling `jit.dels` → `504 B` `jit.elf` → `[JIT] sum=55 OK!`).
   18. `RunPhase17SelfTests` (subnet routing, DNS label/CNAME/compression parser, TCP pseudo-checksum).
   19. `RunPhase18SelfTests` (`IA32_GS_BASE`, IOAPIC handoff + PIT IRQ 0, per-CPU LAPIC timers, TLB shootdown IPI, 2 SMP workers on AP #1).
   20. `RunPhase19SelfTests` (double-buffer isolation + `FbPresent`, PS/2 mouse decoder, WM focus/drag/render, `gfx_demo.elf`).
   21. `RunPhase20SelfTests` (`SafiraFS v2` subdir `p20`, 6 KB multi-block R/W + cache hit, rename, `cat | wc > file`, `posix_demo.elf`).
   22. `RunPhase21SelfTests` (`VirtIO-Blk` DMA LBA 0 R/W, concurrent `fpu_demo.elf` `"A"`/`"B"` `FXSAVE`/`FXRSTOR`, `top.elf --test`).
   23. `RunPhase22SelfTests` (200-line console scrollback, auto-snap, 16-entry shell history).
   24. `RunPhase23SelfTests` (WM v2: min/max/close, compact taskbar restore tabs, Start Menu power actions, desktop icons).
   25. `RunPhase24SelfTests` (GUI Terminal: `ShellExecuteLine`, `|`, `>`, Ring 3 stdout capture, scrollbar & history).
   26. `RunPhase25SelfTests` (GUI File Manager & Recycle Bin `/trash`: `+Dir`, `+File`, soft-delete, restore, empty trash).
   27. `RunPhase26SelfTests` (DelSafe Graphical IDE: syntax highlight, cursor click, `New`/`Save`, `Build&Run` via `delscc.elf`).
   28. `RunPhase27SelfTests` (Control Panel: live themes, grid toggle, dynamic `640x480x32`/`800x600x32` BGA, 5 tabs, Power actions).
   29. Runs Phases 28–43 self-tests (`rtc`, `config.ini`/clipboard, GUI utilities, `delscc` v2/v3, `sasm`/`slink`, PC Speaker/`snake`, Browser, Image Viewer/Player, Intel AC97 `.wav`, Kernel Firewall, Ring 3 SDK + `safira_web`, Security Lab `safira_av`/`sim_sample`, migrated Ring 3 desktop apps + `WmLaunchElf`, `spkg.elf`, and `safirad.elf`/`svcctl.elf` with `WNOHANG`).
   30. Draws the `v5.0` banner on the graphical framebuffer and calls `TaskSpawn(ShellTaskMain, 0)`.

Any failed contract (`require`) or `Assert` invokes `DelSafePanic(msg, fileName, line)`, printing diagnostics to COM1 and screen (white on red) and entering `HaltForever()`.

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
| Dynamic region | `300` pages (`1.2 MB`) | Double-buffer RAM back buffer (`FbBackAddr`) | `fb.dels` |
| Dynamic region | Split VQ + `4 KB` DMA | Legacy `VirtIO-Blk` split virtqueue and request/data/status DMA page | `virtio.dels` |
| Dynamic region | `16`+ pages (`64 KB`+) | Kernel heap (`HEAP_MAGIC = 0x53414648`, 16 B alignment) | `heap.dels` |
| `0x40000000`–`0x40020000` | Up to `32` tracked pages | Private per-process ELF64 `PT_LOAD` segment area (`CR3` isolated) | `elf64.dels`, `user/user.ld` |
| `0x40020000`–`0x40038000` | Up to `96 KB` | Private per-process dynamic heap (`SYS_SBRK`, reclaimed on exit) | `sched.dels` |
| `0x40040000` | `4 KB` | Private per-process Ring 3 stack (`USER_STACK_VADDR`, `VMM_USER`) | `sched.dels` |
| `0xC0000000`–`0xFFFFFFFF` | `PDPT0[3]` | **Shared supervisor-only MMIO PD** (E1000e `BAR0`, `IOAPIC`, `LAPIC`, BGA LFB, AHCI `BAR5`) | `vmm.dels` |

---

## 3. CPU Structures (GDT, Per-CPU TSS, IDT, `IA32_GS_BASE`, FPU/SSE)

### 64-bit GDT (`src/arch/gdt.dels`, 13 entries, `limit = 103`)

| Index | Selector | Type | Privilege |
| :--- | :--- | :--- | :--- |
| `0` | `0x00` | Null descriptor | — |
| `1` | `0x08` | 64-bit Code (Kernel) | Ring 0 (`CPL=0`) |
| `2` | `0x10` | 64-bit Data (Kernel) | Ring 0 (`CPL=0`) |
| `3` | `0x18` -> `0x1B` | 64-bit Code (User) | Ring 3 (`CPL=3`) |
| `4` | `0x20` -> `0x23` | 64-bit Data (User) | Ring 3 (`CPL=3`) |
| `5–12` | `0x28`, `0x38`, `0x48`, `0x58` | **4 per-CPU 64-bit TSS** descriptors (`16 B` each, `Tss64 = 104 B`) | Ring 0 |

### IDT & Interrupt Vectors (`src/arch/idt.dels`, `src/arch/isr.s`)

| Vector(s) | Source | Flags / DPL | Behavior |
| :--- | :--- | :--- | :--- |
| `0..31` | CPU exceptions | Ring 0 | Logged to COM1/screen; vector `14` (`#PF`) reads `CR2` |
| `32` (`IRQ 0`) | PIT 8254 (via IOAPIC ISO) | Ring 0 | `PitOnTick`, `ApicSendEoi`, BSP preemption (`SchedOnTimerTick`) |
| `33` (`IRQ 1`) | PS/2 keyboard (IOAPIC) | Ring 0 | `KeyboardOnIrq` (AUX guard `0x20`), `ApicSendEoi` |
| `44` (`IRQ 12`) | PS/2 mouse (IOAPIC GSI 12) | Ring 0 | `MouseOnIrq` (3-byte packet decoder), `ApicSendEoi` |
| `48` (`0x30`) | Software (`sched_yield_int`) | Ring 0 | `SchedOnYield` (BSP or AP) |
| `64` (`0x40`) | Local APIC timer (per-CPU) | Ring 0 | `ApicOnTimerTick`, `ApicSendEoi`, `SchedOnApicTimerTick` |
| `65` (`0x41`) | Cross-core IPI | Ring 0 | `ApicOnIpi` (TLB shootdown `invlpg`), `ApicSendEoi`, `SchedOnIpi` |
| `128` (`0x80`) | Software (`int 0x80`) | **`0xEE` (`DPL=3`)** | `SyscallDispatch` (syscalls `1..39`, `WNOHANG` on `20`) |
| `255` (`0xFF`) | APIC spurious vector | Ring 0 | Ignored (no EOI sent) |

### Per-CPU `IA32_GS_BASE` & FPU/SSE Context
- `PerCpuBlock` (`cpuIdx`, `apicId`, `lapicTicks`, `ipiCount`, `schedRuns`) stored in `PerCpuBlocks[4]` and bound via `MSR 0xC0000101` (`IA32_GS_BASE`) **after** `GdtLoadForCpu` on every core.
- `TaskFpuStorage` (`8,208 B` = `16 × 512 B + 16 B` slack) and `FpuTemplateStorage` (`528 B`) aligned dynamically to 16 bytes for `FXSAVE`/`FXRSTOR` with zero `.bss` alignment warnings.

---

## 4. Subsystems Summary

- **Memory (`pmm`, `heap`, `vmm`):** 4 KB bitmap PMM (`128 MB`), coalescing kernel heap, 4 KB `VMM` with `union`/`bitfield` PTEs, shared MMIO PD (`PDPT0[3]`), and isolated per-process `CR3` spaces.
- **SMP Scheduler & FDs (`spinlock`, `sched`, `pipe`, `syscall`):** `CpuCurrentTask[4]`, `CpuIdleRsp[4]`, `TASK_EXITING = 6` safe AP exit handshake via `ApIdleSeq`, `TASK_SLEEPING`/`TASK_BLOCKED`, `FD_TYPE_CONSOLE`/`FILE`/`PIPE` (`16` FDs/process), `sbrk`, single-task reap (`SchedReapTask`), `FXSAVE`/`FXRSTOR`, 8 shared IPC pipes, and 23 syscalls.
- **Storage & Virtualization (`pci`, `ata`, `virtio`, `vfs`, `tarfs`, `diskfs`, `elf64`):** Bus 0 PCI (`$07` I/O+Mem+BusMaster), ATA PIO, legacy **`VirtIO-Blk` DMA** (`build/virtio.img`) + `VirtIO-Net`/`AHCI` probe, 64-node hierarchical VFS, read-only TarFS, persistent **`SafiraFS v2`** (`SAFF` v2, 32 entries, subdirs, rename, `248 × 4 KB` blocks = `32 KB/file`, 8-slot `512 B` cache), and ELF64 loader (`96 KB` max).
- **Network Stack (`e1000`, `net`, `dns`, `tcp`):** Intel E1000e/E1000 (32 RX / 8 TX rings), Ethernet II, ARP cache, IPv4 subnet routing (`10.0.2.2`), ICMP Echo, UDP, DNS (`10.0.2.3:53` with CNAME + `0xC0` compression), and TCP/HTTP/1.0 (`TcpHttpGet`).
- **Graphics & GUI (`fb`, `font8x16.s`, `mouse`, `wm`, `console`):** `640x480x32` BGA LFB + 300-page RAM back buffer (`fb_memcpy64`), PS/2 mouse (`IRQ 12`), and draggable window compositor (`wm.dels`, Z-order focus, taskbar with live telemetry, `SYS_FB_INFO`/`SYS_FB_BLIT`).
- **Userland (11 ELF64 binaries):** `hello.elf`, `fib.elf`, `shell_user.elf`, `pipe_prod.elf`, `pipe_cons.elf`, `edit.elf`, `delscc.elf`, `gfx_demo.elf`, `posix_demo.elf`, `fpu_demo.elf`, `top.elf`.

---

## 5. Dual-Backend Build Pipeline (`scripts/build.ps1`)

```text
boot.s, isr.s, ap_trampoline.s, font8x16.s
        └─► x86_64-elf-as (GAS Intel) ─────► build/*.o

src/**/*.dels   (33 modules, incl. mouse, virtio, dns, tcp, wm)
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
user/*.dels   ─► delsafec (active backend) + crt0.s ──► 10 DelSafe userland ELFs
initrd/* + 11 user ELFs ─► PS1 USTAR packer ──────────► build/initrd.tar
1 MB raw disk / 64 KB VirtIO disk (if missing) ───────► build/disk.img, build/virtio.img
```

### Notable C99 Backend Flags
`clang --target=x86_64-none-elf -std=c99 -ffreestanding -masm=intel -mcmodel=small -mno-red-zone -mno-sse -mno-sse2 -mno-mmx -fno-stack-protector -fno-pic -fno-pie -O1`
- `-mno-red-zone` prevents interrupts from corrupting stack data below `rsp` in kernel code.
- `-mno-sse -mno-sse2 -mno-mmx` keeps kernel code strictly integer-only, while Ring 3 userland can explicitly execute SSE/Float64 instructions safely protected by `FXSAVE`/`FXRSTOR`.
