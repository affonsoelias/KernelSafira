# Complete Architecture — Kernel Safira v1.0 (Phases 1 to 10)

This document is the full technical reference for **Kernel Safira v1.0**, covering boot, memory layout, CPU tables, memory management, scheduling, VFS/TarFS, User Mode (Ring 3), the ELF64 loader, and the dual-backend build pipeline.

---

## 1. Full Boot & Self-Test Sequence

When booted via `qemu -kernel build/kernel.elf -initrd build/initrd.tar`:

1. **`_start` (`src/boot/boot.s`, 32-bit):**
   - Disables interrupts (`cli`), sets `esp = stack_top`, and saves `EAX` (`mb_magic`) and `EBX` (`mb_info_addr`).
   - Identity-maps the first **128 MB** (`PML4[0] -> PDPT[0] -> PD[0..63]` using 2 MB Huge Pages, flags `0x83`).
   - Enables `CR4.PAE`, loads `CR3 = pml4_table`, enables `EFER.LME` (`0xC0000080`), enables `CR0.PG`, loads `gdt64_pointer`, and far-jumps to `long_mode_entry`.
2. **`long_mode_entry` (`src/boot/boot.s`, 64-bit):**
   - Reloads `DS/ES/FS/GS/SS` with `GDT_DATA` (`0x10`), sets `rsp = stack_top` (16 KB), and passes `(mbMagic, mbInfoAddr)` in `(edi, rsi)`.
   - Calls `kmain` ([`src/kernel.dels`](../src/kernel.dels)).
3. **Initialization order inside `kmain`:**
   1. `SerialInit` (`COM1 0x3F8`, 38400 baud, 8N1) and `ConsoleInit` (VGA `0xB8000`, `80x25`, HW cursor + scroll).
   2. `GdtInit` (7-entry 64-bit GDT + 64-bit TSS `0x28` + `ltr`).
   3. `PmmInit` (validates Multiboot 1, creates 4 KB bitmap, protects `_kernel_end`, Multiboot info, and InitRD).
   4. `HeapInit` + `RunMemorySelfTests` (validates PMM + `GetMem`/`FreeMem` + coalescing + `VolatileRead`/`Write`).
   5. `VmmInit` + `RunVmmSelfTests` (replaces Huge Pages with 4 KB pages, leaves `0x0` unmapped as NULL guard, tests dynamic mapping at `0x20000000`).
   6. `VfsInit` + `TarFsMountFromMultiboot` + `RunVfsSelfTests` (mounts `initrd.tar` and verifies `readme.txt`, `motd.txt`, `version.txt`, and `VfsRead`).
   7. `IdtInit` + `PicRemap` + `PitInit` (100 Hz) + `KeyboardInit` (128 B ring buffer + `SpinLock`).
   8. `SchedInit` + `SyscallInit` + deterministic tests for `SpinLock`/atomics, cooperative (`int 0x30`), and preemptive (`IRQ 0`) multitasking.
   9. **Ring 3** test via `SyscallSpawnUserDemo` (`int 0x80`: `SYS_WRITE`, `SYS_YIELD`, `SYS_EXIT`).
   10. **ELF64 loader** tests (`Elf64VerifyLayout`, safe non-ELF rejection with zero heap leak, and 2 full runs of `hello.elf` exiting with `77`).
   11. `ShellRunSelfTests` + `TaskSpawn(ShellTaskMain)` — the interactive shell (`safira>`) takes over in its own scheduled task.

Any failed contract (`require`) or `Assert` invokes `DelSafePanic(msg, fileName, line)`, which prints diagnostics to COM1 and VGA (white on red) and enters `HaltForever()` (`@noreturn`).

---

## 2. Physical & Virtual Memory Map

| Address | Size / Range | Purpose | Module |
| :--- | :--- | :--- | :--- |
| `0x00000000` | `4 KB` | **Unmapped** (*NULL pointer guard*) — triggers `#PF` | `src/mm/vmm.dels` |
| `0x00001000`–`0x000B7FFF` | 4 KB identity | Low memory (reserved in PMM up to `_kernel_end`) | `src/mm/vmm.dels`, `pmm.dels` |
| `0x000B8000` | `4 KB` | VGA text buffer `80x25` (MMIO `VolatileWrite<UInt16>`) | `src/drivers/console.dels` |
| `0x00100000`–`_kernel_end` | Variable | Kernel Safira image (`.multiboot`, `.text`, `.rodata`, `.data`, `.bss`) | `src/boot/linker.ld` |
| `_kernel_end`–`0x08000000` | Up to `128 MB` | Free 4 KB physical frames (`32,768` max, 4 KB bitmap) | `src/mm/pmm.dels` |
| Dynamic region | `16` initial pages (`64 KB`+) | Kernel heap (`HEAP_MAGIC = 0x53414648`, 16 B alignment) | `src/mm/heap.dels` |
| `0x20000000` (512 MB) | `4 KB` (temporary) | Dynamic VMM map/unmap self-test above 128 MB | `src/kernel.dels` (`RunVmmSelfTests`) |
| `0x40000000`–`0x40040000` | Up to `16` pages | ELF64 `PT_LOAD` user segment area (Ring 3) | `src/fs/elf64.dels`, `user/user.ld` |
| `0x40040000` | `4 KB` | User stack page (`USER_STACK_VADDR`, `VMM_USER`) | `src/sched/sched.dels` |

---

## 3. CPU Structures (GDT, TSS, IDT, and Context Frame)

### 64-bit GDT (`src/arch/gdt.dels`, 7 entries)

| Index | Selector | Type | Privilege |
| :--- | :--- | :--- | :--- |
| `0` | `0x00` | Null descriptor | — |
| `1` | `0x08` | 64-bit Code (Kernel) | Ring 0 (`CPL=0`) |
| `2` | `0x10` | 64-bit Data (Kernel) | Ring 0 (`CPL=0`) |
| `3` | `0x18` -> `0x1B` (RPL 3) | 64-bit Code (User) | Ring 3 (`CPL=3`) |
| `4` | `0x20` -> `0x23` (RPL 3) | 64-bit Data (User) | Ring 3 (`CPL=3`) |
| `5–6` | `0x28` | **64-bit TSS** descriptor (16 bytes, `Tss64` = `104 B`) | Ring 0 |

On every context switch, `sched.dels` updates `TSS.rsp0` via `GdtSetKernelStack` so interrupts and syscalls from Ring 3 always enter the current task's kernel stack.

### IDT & Interrupt Vectors (`src/arch/idt.dels`, `src/arch/isr.s`)

| Vector(s) | Source | Flags / DPL | Behavior |
| :--- | :--- | :--- | :--- |
| `0..31` | CPU exceptions | Ring 0 | Logged to COM1/VGA; vector `14` (`#PF`) reads `CR2` via `VmmReadFaultAddr()` |
| `32..47` (`0x20`–`0x2F`) | Remapped PIC 8259A IRQs | Ring 0 | `IRQ 0` (`32`): 100 Hz PIT + preemption; `IRQ 1` (`33`): PS/2 keyboard |
| `48` (`0x30`) | Software (`sched_yield_int`) | Ring 0 | `SchedOnYield` (cooperative switch) |
| `128` (`0x80`) | Software (`int 0x80`) | **`0xEE` (`DPL=3`)** | `SyscallDispatch` (Ring 3 syscall entry) |

### `InterruptFrame` / `TaskContextFrame` Layout (176 bytes)
Pushed by `isr.s` in order: `r15..r8`, `rbp`, `rdi`, `rsi`, `rdx`, `rcx`, `rbx`, `rax`, `vector`, `errCode`, followed by the CPU hardware frame (`rip`, `cs`, `rflags`, `rsp`, `ss`). Because `IsrDispatch` returns `nextRsp` in `rax` and the stub executes `mov rsp, rax; ...; iretq`, the same layout handles exceptions, IRQs, yields, and Ring 0/Ring 3 context switches.

---

## 4. Memory Subsystem

- **`src/mm/multiboot.dels`:** parses `MultibootInfo`, `MmapEntry`, and `MultibootModule` using `packed record`, `PtrFromAddr<T>`, and `OffsetOf`.
- **`src/mm/pmm.dels`:** 512-word `UInt64` bitmap covering `32,768` 4 KB frames (`128 MB`), using `BitTest`/`BitSet`/`BitClear`.
  - *FPC 3.2.2 note:* Free Pascal caps global `.bss` alignment (`{$CODEALIGN VARMIN}`) at 16 bytes; `PmmBitmapStorage` allocates `1,024` `UInt64` words and `PmmInit` computes a 4096-byte aligned `PmmBitmapBase` dynamically.
- **`src/mm/heap.dels`:** intrusive doubly-linked list (`HeapBlock` with `HEAP_MAGIC = 0x53414648`), 16 B payload alignment, expansion via `PmmAllocContiguous` (minimum `16` pages = 64 KB), block splitting, and bidirectional coalescing on `FreeMem`.
- **`src/mm/vmm.dels`:** 4 KB paging with `PteBits` (bitfield `packed record`) inside `PteEntry` (`union`), guarded by `VmmLock` (`SpinLock`), issuing `invlpg` on updates, and exposing `VmmIsUserRange(virtAddr, length)` for syscall pointer validation.

---

## 5. Concurrency & Scheduling

- **`src/sched/spinlock.dels`:** `SpinLock` built with `AtomicCompareExchange<UInt32>`, `AtomicStore`, `AtomicLoad`, `MemoryFence`, `CpuRelax`, and `irq_save_disable`/`irq_restore` (`src/arch/isr.s`).
- **`src/sched/sched.dels`:**
  - `MAX_TASKS = 16`, `TASK_STACK_PAGES = 4` (`16 KB`), `SCHED_QUANTUM = 2` PIT ticks.
  - States: `TASK_UNUSED` (`0`), `TASK_READY` (`1`), `TASK_RUNNING` (`2`), `TASK_FINISHED` (`3`).
  - Spawners: `TaskSpawn` (kernel), `TaskSpawnUser` (embedded demo), and `TaskSpawnUserMapped` (multi-page ELF64 tracking up to `USER_MAX_MAPPED_PAGES = 16`).
  - `SchedReapFinished`: frees kernel stacks, unmaps user pages, and returns physical frames (`userVirtPages`/`userPhysPages`) to the PMM when a task exits.

---

## 6. VFS, TarFS, and ELF64 Loader

- **`src/fs/vfs.dels`:** holds up to `VFS_MAX_NODES = 32` entries with names up to `64` bytes. Each node stores `VfsOps.readFn` (a C-ABI function pointer inside a `packed record`).
- **`src/fs/tarfs.dels`:** verifies `TarHeader` (`512` bytes, `OffsetOf(magic) = 257`), walks POSIX USTAR blocks inside the Multiboot module, and registers each file with `TarFsReadCallback`.
- **`src/fs/elf64.dels`:**
  1. Reads the file from VFS into a temporary heap buffer (limit `ELF_MAX_FILE_SIZE = 65536` bytes).
  2. Validates `\x7FELF` magic, 64-bit class, little-endian encoding, `eType = ET_EXEC (2)`, and `eMachine = EM_X86_64 (62)`.
  3. Checks that every `PT_LOAD (1)` segment and `eEntry` lie within `[0x40000000, 0x40040000)`.
  4. Allocates PMM frames, maps them with `VMM_PRESENT | VMM_WRITABLE | VMM_USER`, copies `pFilesz` bytes, and zeroes the remainder up to `pMemsz` (`.bss`).
  5. On any failure, `Elf64Cleanup` unmaps pages, frees PMM frames, and calls `FreeMem` (zero leak).
  6. Calls `TaskSpawnUserMapped` to launch execution in Ring 3.

---

## 7. Dual-Backend Build Pipeline (`scripts/build.ps1`)

```text
src/boot/boot.s ──┐
src/arch/isr.s  ──┼─► x86_64-elf-as (GAS Intel) ──► build/boot.o, build/isr.o
                  │
src/**/*.dels   ──┼─► (-Backend pascal)
                  │       delsafec emit pascal --unit --freestanding ─► generated/*.pas
                  │       ppcx64 -n -Tlinux -Us (system.pas) + units ─► build/*.o
                  │
                  └─► (-Backend c)
                          delsafec emit c --unit --freestanding ─────► generated_c/*.{h,c}
                          clang --target=x86_64-none-elf -std=c99
                          -ffreestanding -masm=intel -mno-red-zone ──► build/*.o

All build/*.o ──► x86_64-elf-ld -T src/boot/linker.ld ──► build/kernel64.elf
              ──► x86_64-elf-objcopy -O elf32-i386 ─────► build/kernel.elf (Multiboot 1)

user/hello.s  ──► x86_64-elf-as + ld -T user/user.ld ───► build/hello.elf
initrd/* + build/hello.elf ──► PS1 USTAR packer ────────► build/initrd.tar
```

### Notable C99 Backend Flags
`clang --target=x86_64-none-elf -std=c99 -ffreestanding -masm=intel -mcmodel=small -mno-red-zone -mno-sse -mno-sse2 -mno-mmx -fno-stack-protector -fno-pic -fno-pie -O1`
- `-mno-red-zone` prevents interrupts from corrupting stack data below `rsp` in kernel code.
- `-mno-sse -mno-sse2 -mno-mmx` avoids generating FPU/SSE instructions since SIMD registers are not yet saved on context switches.
