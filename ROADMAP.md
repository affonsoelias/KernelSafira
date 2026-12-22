# Development Roadmap — Kernel Safira

**Kernel Safira** is an educational/experimental operating system written in **DelSafe** (targeting bare-metal **Free Pascal** and **Clang C99** via `--freestanding`) and **x86_64 Assembly (GAS Intel syntax)**, inspired by the simplicity and clarity of [Toro Kernel](https://github.com/torokernel/torokernel) and focused on running under **QEMU** with zero host OS dependencies.

---

## 1. Architecture Overview

```text
               +--------------------------------------+
               |      Userland / Safira Shell         |
               +--------------------------------------+
               |   Minimal Bare-Metal RTL (FPC/C99)   |
               |   (system.pas, zero-libc runtime)    |
               +--------------------------------------+
               |            Kernel Core               |
               |  (GDT, TSS, IDT, PIC, Scheduler)     |
               +--------------------------------------+
               |         Essential Drivers            |
               | (VGA 0xB8000, COM1, PIT, PS/2 Kbd)   |
               +--------------------------------------+
               |        Multiboot 1 Bootloader        |
               |     (boot.s / linker.ld -> 1 MB)     |
               +--------------------------------------+
                                  |
                                  v
                     [ QEMU-System-x86_64 ]
```

### Core Technical Choices

| Component | Technical Choice | Rationale |
| :--- | :--- | :--- |
| **Primary Language** | DelSafe `0.7.0` (`--freestanding`) -> Free Pascal `3.2.2` (`x86_64`) / Clang C99 | Type safety and borrow checking with bare-metal emission on both backends. |
| **Boot / ISR Assembly** | GNU `as` (`x86_64-elf-as`, Intel syntax) | `.intel_syntax noprefix` aligns with DelSafe's `asm ... end asm;` blocks. |
| **Executable Format** | ELF (Multiboot 1 compliant ELF32 wrapper) | Boots directly via `qemu -kernel build/kernel.elf`. |
| **Linker** | GNU `ld` (`C:\msys64\ucrt64\bin\x86_64-elf-ld.exe`) | Places sections deterministically starting at `0x100000` (1 MB). |
| **Emulator** | QEMU UCRT64 (`C:\msys64\ucrt64\bin\qemu-system-x86_64.exe`) | Fast debugging and headless regression testing via `-serial` and `run.ps1 -Test`. |

---

## 2. Directory Structure

```text
Kernel_Safira/
├── delsafe.json                 # Freestanding profile, default backend, and search paths
├── src/
│   ├── boot/
│   │   ├── boot.s               # Entry point (GAS Intel) & Multiboot 1 header
│   │   └── linker.ld            # Linker script (.text, .rodata, .data, .bss, _kernel_end)
│   ├── rtl/
│   │   └── system.pas           # Minimal System unit required by Free Pascal
│   ├── arch/
│   │   ├── isr.s                # GDT/IDT/TSS, int 0x30/0x80, Ring 3 demo, CR3/CR2, ISR stubs
│   │   ├── ports.dels           # x86 port I/O (inb/outb/io_wait/sti/cli/hlt)
│   │   ├── gdt.dels             # 64-bit GDT (Kernel + User 0x1B/0x23) & TSS (0x28, rsp0)
│   │   ├── pic.dels             # PIC 8259A Master/Slave remapping, masking, and EOI
│   │   └── idt.dels             # IDT (0..48 + DPL=3 gate at int 0x80), #PF (CR2), IsrDispatch
│   ├── drivers/
│   │   ├── console.dels         # VGA text driver (0xB8000, HW cursor, scroll, decimal)
│   │   ├── serial.dels          # UART COM1 driver (0x3F8 TX/RX, hex/dec)
│   │   ├── pit.dels             # PIT 8254 timer driver (IRQ 0 at 100 Hz)
│   │   └── keyboard.dels        # IRQ-safe PS/2 keyboard (128 B ring buffer + SpinLock)
│   ├── mm/
│   │   ├── multiboot.dels       # Multiboot 1 parser (MultibootInfo, MmapEntry, Module)
│   │   ├── pmm.dels             # Physical Memory Manager (4 KB bitmap, InitRD protection)
│   │   ├── heap.dels            # Kernel Heap (GetMem/FreeMem with split and coalescing)
│   │   └── vmm.dels             # 4 KB VMM (PML4..PT, union/bitfield PTE, VmmIsUserRange)
│   ├── fs/
│   │   ├── vfs.dels             # VFS layer (C-ABI VfsOps in packed record, VfsFindBySpan/VfsRead)
│   │   ├── tarfs.dels           # POSIX USTAR (512 B) InitRD reader via Multiboot module
│   │   └── elf64.dels           # ELF64 loader (PT_LOAD + Ring 3 + .bss zero + rollback)
│   ├── sched/
│   │   ├── spinlock.dels        # Freestanding SpinLock (AtomicCompareExchange/Store/Load + fences)
│   │   ├── sched.dels           # TCB, TaskSpawn, TaskSpawnUserMapped, TSS rsp0, and reap
│   │   └── syscall.dels         # int 0x80 syscall dispatcher (write, yield, exit, getpid)
│   ├── shell/
│   │   └── shell.dels           # Interactive shell (help/mem/tasks/uptime/ls/cat/user/exec/test/clear/reboot)
│   └── kernel.dels              # Kernel entry point (kmain), self-tests, and DelSafePanic
├── user/
│   ├── hello.s                  # Real ELF64 Ring 3 user program (.text/.rodata/.bss)
│   └── user.ld                  # User linker script (base 0x40000000, 4 KB page alignment)
├── initrd/                      # InitRD assets (+ build/hello.elf) packed into build/initrd.tar
├── generated/                   # DelSafe-generated Pascal units (.pas)
├── generated_c/                 # DelSafe-generated C99 sources/headers (.h/.c)
├── build/                       # Compiled binaries (.o, .ppu, kernel64.elf, kernel.elf)
├── tests/
│   └── expected_serial.log      # Serial output baseline for QEMU regression
├── scripts/
│   ├── build.ps1                # GAS Intel + delsafec + ppcx64/clang + ld + objcopy
│   └── run.ps1                  # QEMU runner (includes headless -Test flag)
├── ROADMAP.md
└── README.md
```

---

## 3. Implementation Phases

### Phase 1: Bare-Metal "Hello World" & DelSafe Migration (Foundation) [COMPLETED]
- [x] Created project structure and automated PowerShell build pipeline (`scripts/build.ps1`).
- [x] Wrote `boot.s` with Multiboot 1 header and 64-bit Long Mode transition (GAS `.intel_syntax noprefix`).
- [x] Created minimal `system.pas` providing primitive types and compiler hooks required by FPC.
- [x] Added `--freestanding`, `--unit`, `PtrFromAddr<T>`/`AddrOf`, `expr as TargetType`, `packed record`, `extern asm`, `@cfg(freestanding)`, and `DelSafePanic` support in DelSafe.
- [x] Migrated initial drivers (`ports.dels`, `serial.dels`, `console.dels`) and `kernel.dels` to DelSafe.
- [x] Verified `kernel.elf` serial output in QEMU via `scripts/run.ps1 -Test`.

### Phase 1.5: Bare-Metal C99 Backend Parity [COMPLETED]
- [x] **Freestanding C99 preamble (zero `libc`)** in `uDelSafeEmitterC.pas` (`<stdint.h>`, `<stdbool.h>`, `<stddef.h>` only, no `int main`).
- [x] **Contracts (`require`/`ensure`) & `Assert` -> `DelSafePanic`** lowering.
- [x] **Modular `.h` + `.c` emission (`--unit --freestanding`)** with `static` isolation and `InterfaceOnly` imports.
- [x] **Conservative Intel inline `asm ... end asm;` translation** with allowlist and explicit `E0951` error for unsupported instructions.
- [x] **Dual-backend pipeline** `scripts/build.ps1 -Backend pascal | c` verified in QEMU.

### Phase 2: I/O & Debug Drivers [COMPLETED]
- [x] `console.dels` (VGA `0xB8000` with hardware cursor via `0x3D4`/`0x3D5`, `\r`/`\b`/`\t`, auto-scroll, decimal printing).
- [x] `serial.dels` (UART COM1 `0x3F8`: TX/RX, hex/dec).
- [x] `IoWait` / `EnableInterrupts` in `ports.dels`, verified on both backends.

### Phase 3: CPU Tables & Interrupts [COMPLETED]
- [x] 64-bit GDT in `src/arch/gdt.dels` (`0x08`/`0x10`) + `gdt_load` in `src/arch/isr.s`.
- [x] IDT (256 entries) in `src/arch/idt.dels` + 48 stubs in `src/arch/isr.s` and `IsrDispatch` (`^InterruptFrame`).
- [x] PIC 8259A remapping (`0x20`/`0x28`) in `src/arch/pic.dels`.
- [x] PIT 8254 timer (100 Hz, IRQ 0) and PS/2 Set 1 keyboard (IRQ 1), verified in QEMU on both backends.

### Phase 4: Physical Memory Manager & Kernel Heap [COMPLETED]
- [x] Multiboot 1 parser (`src/mm/multiboot.dels`) and 128 MB identity map in `boot.s`.
- [x] 4 KB bitmap PMM (`src/mm/pmm.dels`) protecting `_kernel_end` and Multiboot regions, with dynamic 4 KB bitmap alignment in `PmmBitmapStorage` for FPC 3.2.2 compatibility.
- [x] Dynamic kernel heap (`GetMem`/`FreeMem` in `src/mm/heap.dels`) with 16 B alignment, splitting, and bidirectional coalescing.

### Phase 5: Concurrency & Multitasking [COMPLETED]
- [x] IRQ-safe freestanding `SpinLock` (`src/sched/spinlock.dels`) using atomics, memory fences, `CpuRelax`, and `irq_save_disable`/`irq_restore`.
- [x] Unified context switching via `InterruptFrame` (`IsrDispatch` returning `nextRsp` in `rax` -> `mov rsp, rax` + `iretq`), `TaskSpawn` (16 KB PMM stacks), `TaskExit`, and `TaskYield` (`int 0x30`).
- [x] Preemptive round-robin scheduling on PIT `IRQ 0` (`SCHED_QUANTUM = 2`) + `SchedReapFinished`.

### Phase 6: Interactive Kernel Shell (Ring 0) & IRQ-Safe Keyboard Queue [COMPLETED]
- [x] Replaced direct IRQ 1 echo with a 128 B circular ring buffer protected by `SpinLock` (`src/drivers/keyboard.dels`) plus serial RX in `src/drivers/serial.dels`.
- [x] Dedicated shell task (`ShellTaskMain` in `src/shell/shell.dels`) with Backspace editing and `safira> ` prompt.
- [x] Zero-copy `Span<UInt8>`/`SubSpan` command parser (`help`, `mem`, `tasks`, `uptime`, `clear`, `test`, `reboot`).

### Phase 7: 4 KB Virtual Memory Manager (VMM & Page Fault Handler) [COMPLETED]
- [x] Replaced 2 MB boot Huge Pages with dynamic 4 KB paging (`src/mm/vmm.dels`: `PML4 -> PDPT -> PD -> PT`, 32,767 pages in `[0x1000 .. 128 MB)`, page `0x0` NULL guard).
- [x] Modeled PTEs using `PteBits` (bitfield `packed record`) inside `PteEntry` (`union`), validated layout (`$8000000020000007`) and dynamic mapping at `0x20000000`.
- [x] Implemented `#PF` (vector 14) handler in `src/arch/idt.dels` reading `CR2` (`VmmReadFaultAddr`).

### Phase 8: VFS + InitRD (TarFS via Multiboot Modules) [COMPLETED]
- [x] Extended `multiboot.dels` and `pmm.dels` to parse and protect `-initrd` module memory regions.
- [x] Implemented read-only POSIX USTAR (512 B) TarFS reader in `src/fs/tarfs.dels`.
- [x] Created VFS layer (`src/fs/vfs.dels`, `VfsOps` with `extern c function(...) return USize` pointer in `packed record`) and `ls` / `cat <file>` shell commands.

### Phase 9: TSS, Ring 3 Isolation (User Mode) & Syscalls [COMPLETED]
- [x] Added 64-bit user segments (`0x1B`/`0x23`) and 104 B **TSS** descriptor (`0x28`) in `src/arch/gdt.dels` with dynamic `TSS.rsp0` updates during context switches.
- [x] Real Ring 3 entry via `TaskSpawnUser` (`iretq` to `cs=$001B`, `ss=$0023`) with user pages at `0x40000000`/`0x40040000` and `VmmIsUserRange` validation.
- [x] Added `int 0x80` gate (`DPL=3`, `$EE`), syscall dispatcher (`src/sched/syscall.dels`: `SYS_WRITE`, `SYS_YIELD`, `SYS_EXIT`, `SYS_GETPID`), embedded Ring 3 demo, and `user` shell command.

### Phase 10: ELF64 Loader in Ring 3 + `exec <file>` from TarFS [COMPLETED]
- [x] Real x86_64 user program (`user/hello.s` + `user/user.ld`, base `0x40000000`), verifying `.bss` zeroing and executing `SYS_GETPID`, `SYS_WRITE`, `SYS_YIELD`, and `SYS_EXIT(77)`.
- [x] Multi-page user tracking in `src/sched/sched.dels` (`TaskSpawnUserMapped`, `userVirtPages`/`userPhysPages`, stack at `0x40040000`, cleanup in `SchedReapFinished`) and loader in `src/fs/elf64.dels`.
- [x] Added `exec <elf>` command in `src/shell/shell.dels` and deterministic self-tests in `src/kernel.dels` (zero PMM/Heap leaks across 2 runs).

### Phase 11: Per-Process Address Spaces (`CR3`) + DelSafe Userland
- [ ] Clone kernel space in `src/mm/vmm.dels` (`VmmCreateAddressSpace`, `VmmDestroyAddressSpace`, per-process `PML4`) and switch `CR3` in `sched.dels` so multiple ELF64 processes can share `0x40000000` in isolation.
- [ ] Create a freestanding DelSafe user library (`user/libuser.dels` + `user/crt0.s`) wrapping syscalls and compile new ELF64 binaries (`fib.elf`, `shell_user.elf`) into `initrd.tar`.
- [ ] Extend `src/sched/syscall.dels` with `SYS_UPTIME` and `SYS_READ` (keyboard/serial input into a `VmmIsUserRange`-validated buffer).

### Phase 12: Sleep/Blocking States & IPC Pipes
- [ ] Add `TASK_SLEEPING` (`wakeTick: UInt64`) and `TASK_BLOCKED` states to `TaskControlBlock` (`sched.dels`), waking sleeping tasks inside `SchedOnTimerTick`.
- [ ] Implement `SYS_SLEEP` and **IPC pipes** (`src/ipc/pipe.dels`: ring buffer + `SpinLock`, `SYS_PIPE`, `SYS_READ_FD`, `SYS_WRITE_FD`) for producer/consumer communication between Ring 3 processes.
- [ ] Add `execbg <elf>` to the shell and deterministic two-process pipe tests on both backends.

### Phase 13: PCI Bus + Disk Storage (`VirtIO-Blk` / ATA PIO) + Persistent FS
- [ ] Add PCI bus enumerator (`src/drivers/pci.dels`, ports `0xCF8`/`0xCFC`).
- [ ] Implement block storage driver (`ATA PIO` or `VirtIO-Blk` with DMA rings and `VolatileRead`/`VolatileWrite`) reading/writing 512 B sectors on a QEMU disk image (`-drive`).
- [ ] Extend VFS (`src/fs/vfs.dels`) with writable operations (`writeFn`, `create`, `rm`) and shell commands `write <file> <text>` / `rm <file>` persisting across reboots.

### Phase 14: Bare-Metal Networking (`E1000` / `VirtIO-Net`) + Ethernet / ARP / IPv4 / ICMP
- [ ] Implement NIC driver (`Intel E1000` BAR0 MMIO or `VirtIO-Net` with QEMU `-nic`) and TX/RX descriptor rings.
- [ ] Implement zero-copy network stack (`Span<UInt8>` + big-endian `packed record`) covering **Ethernet II**, **ARP**, and **IPv4 + ICMP Echo** (`src/net/`).
- [ ] Add `netinfo` and `ping <ip>` commands tested against QEMU `SLIRP` (`10.0.2.2`).

### Phase 15: ACPI + APIC / SMP Multi-Core + Linear Framebuffer
- [ ] Parse basic **ACPI** tables (`RSDP` -> `RSDT` -> `MADT`) to discover CPU cores and **Local APIC / IOAPIC** addresses.
- [ ] Initialize **Local APIC** and boot secondary cores (`AP` via `INIT-SIPI-SIPI` under `qemu -smp 2`) synchronized with DelSafe atomic `SpinLock`s.
- [ ] Configure a linear graphical framebuffer (Multiboot VBE or `bochs-vbe`) with 8x16 bitmap font rendering and graphical prompt.

### DelSafe Tooling Improvements (Linter Rule `L007`) [COMPLETED]
- [x] `L007` (`ptr-from-addr-style`) checking integer-to-raw-pointer conversions (`PtrFromAddr<T>(addr)` vs `addr as ^T`) with 3-level hierarchy (`--ptr-style`, `@allow(ptr-from-addr-style)`, `lint.overrides`, global `lint.ptr_from_addr_style`) and `--fix` support.

### DelSafe Language Features Tracked via Kernel Safira
- [x] **MMIO `volatile`** (`VolatileRead<T>` / `VolatileWrite<T>`, Phase 62.1) — adopted in `src/drivers/console.dels` and `src/mm/vmm.dels`.
- [x] **System attributes** (`@noreturn`, `@naked`) and C-ABI function pointers in `packed record`.
- [x] **Explicit alignment and sections** (`@align(N)`, `@section("...")`, Phase 62.2); FPC 3.2.2 16-byte `.bss` alignment limit noted in `pmm.dels` (new `--emit-sections-asm` option available in DelSafe `0.7.0`).
- [x] **Zero-allocation views (`Span<T>` / `Slice<T>`), `AlignOf(T)`, `OffsetOf(T, field)`, `union`, and bit helpers** (`BitTest`/`BitSet`/`BitClear`/`BitExtract`/`BitInsert`).
- [x] **Freestanding atomics and memory barriers** (`AtomicLoad`/`Store`/`FetchAdd`/`CompareExchange`, `MemoryFence`, `CompilerFence`, `CpuRelax`).
- [x] **Compiler fixes verified via Kernel Safira:** `Default(array[N] of T)` in `shell.dels`, C99 `DelSafeCFn_*` typedef guard, FPC `@align(4096)` warning, Pascal `DelSafeSpanAt`/`DelSafeSubSpan` semicolons, C99 `DELSAFE_BITPACKED` in `.h`, Pascal cross-unit `Span<T>`/`CFn` aliasing, `extern c` without `export`, `paths.delsafe` in single-file `check`/`fix`, and `L002` lint false positives.
- [ ] **Local variable `fn` vs lambda syntax collision (`E0001`):** `var fn: extern c procedure(...)` compiles on declaration, while `fn(arg)` triggers `Expected "=>" or "begin" in lambda body` *(pending re-test; `sched.dels` uses `entryFn`)*.

### DelSafe v0.6.0 (Phase 89) Migration & GitHub Prep [COMPLETED]
- [x] Migrated all 6 `.dels` modules with external ABI from `cdecl` / `export cdecl` to `extern c` / `export extern c` (commit `d798d49`), verified on both backends in QEMU `11.2.0`.
- [x] Translated entire repository (docs, comments, runtime logs, scripts, `initrd/` text files, and test baseline) to English for GitHub publication.

---

## 4. Detected Local Toolchain

- **DelSafe Compiler:** `C:\Users\Pichau\Documents\DelSafe\bin\delsafec.exe` (`0.7.0+7cb2a26`)
- **Free Pascal Compiler (x86_64):** `C:\lazarus\fpc\3.2.2\bin\x86_64-win64\ppcx64.exe` (and `fpc.exe`)
- **Clang (Cross C99 ELF):** `C:\msys64\ucrt64\bin\clang.exe` (v23.1.8, `--target=x86_64-none-elf`, optional `x86_64-elf-gcc` fallback)
- **QEMU (x86_64):** `C:\msys64\ucrt64\bin\qemu-system-x86_64.exe` (v11.2.0)
- **GNU Cross Binutils (`x86_64-elf`):** `x86_64-elf-as.exe`, `x86_64-elf-ld.exe`, and `x86_64-elf-objcopy.exe` (MSYS2 / OSDev)
