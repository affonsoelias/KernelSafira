# Kernel Safira (x86_64)

![Architecture](https://img.shields.io/badge/arch-x86__64%20bare--metal-blue)
![Language](https://img.shields.io/badge/language-DelSafe%20v0.7.0%20%2B%20GAS%20Intel-purple)
![Backends](https://img.shields.io/badge/backends-Free%20Pascal%203.2.2%20%7C%20Clang%20C99-success)
![Emulation](https://img.shields.io/badge/tested%20on-QEMU%2011.2.0-orange)
![License](https://img.shields.io/badge/license-MIT-green)

**Kernel Safira** is an educational, experimental **modular monolithic** x86_64 operating system kernel (Ring 0) with isolated **User Mode (Ring 3)** program execution. It is written in **DelSafe** and **x86_64 Assembly (GAS Intel syntax)**, inspired by the clarity of [Toro Kernel](https://github.com/torokernel/torokernel).

The exact same `.dels` codebase compiles **unchanged** on two *freestanding* backends (zero `libc`, zero host RTL):
- **Object Pascal / Free Pascal 3.2.2 (`ppcx64`)** with a minimal [`src/rtl/system.pas`](src/rtl/system.pas) unit;
- **Bare-Metal C99 (`clang --target=x86_64-none-elf` or `x86_64-elf-gcc`)**.

Beyond serving as a hands-on Operating Systems learning project, Kernel Safira acts as a **real-world testbed** for **DelSafe** systems programming features (`packed record`, `union` with bitfields, `VolatileRead`/`VolatileWrite`, atomics, `Span<T>`, `extern c`, `extern asm`, `@noreturn`, `@align`, `@cfg(freestanding)`, and runtime contracts lowered to `DelSafePanic`).

---

## Implemented Features (v1.0 — Phases 1 to 10)

- **Multiboot 1 & 64-bit Long Mode:** enters in 32-bit Protected Mode, sets up initial 128 MB identity paging (`PML4 -> PDPT -> PD`), enables PAE, `EFER.LME`, `CR0.PG`, and far-jumps into 64-bit mode (`src/boot/boot.s`).
- **Dual-Backend Freestanding Build:** unified `scripts/build.ps1` pipeline emitting `generated/*.pas` (FPC) or `generated_c/*.{h,c}` (Clang/GCC C99) with parity verified in QEMU.
- **CPU Tables & Interrupts:** 64-bit GDT (`0x08`/`0x10` Kernel, `0x1B`/`0x23` User), 64-bit TSS (`0x28`, 104 B with dynamic `rsp0`), IDT with 49 configured vectors (`0..31` exceptions + `#PF` reading `CR2`, `32..47` IRQs, `0x30` yield, `0x80` syscall `DPL=3`), and remapped PIC 8259A (`0x20`/`0x28`).
- **Essential Drivers:** `80x25` VGA text console (`0xB8000` with hardware cursor via `0x3D4`/`0x3D5`, `\r`/`\b`/`\t`, and scrolling), UART COM1 serial (`0x3F8`, 38400 baud 8N1, TX/RX), PIT 8254 timer (`IRQ 0` at 100 Hz), and PS/2 Set 1 keyboard (`IRQ 1` with 128 B ring buffer protected by `SpinLock`).
- **Memory Management:** Multiboot 1 parser (`multiboot.dels`), **PMM** 4 KB bitmap frame allocator protecting kernel/Multiboot/InitRD (`pmm.dels`), dynamic **Kernel Heap** (`GetMem`/`FreeMem` with 16 B alignment, splitting, and bidirectional coalescing, `heap.dels`), and **4 KB VMM** (`PML4 -> PDPT -> PD -> PT`, page `0x0` NULL guard, `PteBits`/`PteEntry`, and `VmmIsUserRange`, `vmm.dels`).
- **Concurrency & Multitasking:** IRQ-safe freestanding `SpinLock` with atomics and memory fences (`spinlock.dels`), TCBs (`MAX_TASKS = 16`, 16 KB stacks), and cooperative (`int 0x30`) + preemptive (`IRQ 0`, `SCHED_QUANTUM = 2`) round-robin scheduling with automatic resource reaping (`SchedReapFinished`, `sched.dels`).
- **VFS + InitRD (TarFS USTAR):** Multiboot module loading (`qemu -initrd`), 512 B POSIX USTAR parser (`tarfs.dels`), and VFS layer with C-ABI operations table (`vfs.dels`).
- **Ring 3 (User Mode) & Syscalls:** real CPL=3 transition via `iretq` with `PDPT[0]` isolation, `int 0x80` gate (`DPL=3`), and syscall dispatcher (`SYS_WRITE`, `SYS_YIELD`, `SYS_EXIT`, `SYS_GETPID`) validating user pointers via `VmmIsUserRange` (`syscall.dels`).
- **ELF64 Loader + Userland:** loads `ET_EXEC`/`EM_X86_64` binaries directly from TarFS/VFS (`PT_LOAD`, `.bss` zeroing, full rollback on error, `elf64.dels`) and executes [`user/hello.s`](user/hello.s) in Ring 3 via `exec hello.elf`.
- **Interactive Shell (`safira>`):** dedicated kernel task with Backspace editing, *zero-copy* parsing via `Span<UInt8>`/`SubSpan`, and 11 commands (`help`, `mem`, `tasks`, `uptime`, `ls`, `cat`, `user`, `exec`, `clear`, `test`, `reboot`).

---

## High-Level Architecture

```text
+----------------------------------------------------------------------+
|                Userland (Ring 3 / CPL = 3)                           |
|   user/hello.elf  (base 0x40000000, stack 0x40040000, zeroed .bss)   |
|   Embedded Ring 3 demo (isr.s)                                       |
+----------------------------------------------------------------------+
                                |  int 0x80 (DPL = 3)
                                v
+----------------------------------------------------------------------+
|              Kernel Safira — Modular Monolithic (Ring 0)             |
|                                                                      |
|  shell/    shell.dels   (safira> prompt, 11 commands, Span<UInt8>)   |
|  fs/       vfs.dels  ·  tarfs.dels  ·  elf64.dels                    |
|  sched/    spinlock.dels  ·  sched.dels  ·  syscall.dels             |
|  mm/       multiboot.dels · pmm.dels · heap.dels · vmm.dels          |
|  drivers/  console.dels · serial.dels · pit.dels · keyboard.dels     |
|  arch/     ports.dels · gdt.dels · pic.dels · idt.dels · isr.s       |
|  boot/     boot.s (Multiboot 1 -> Long Mode) · linker.ld (1 MB)      |
|  rtl/      system.pas (Free Pascal backend only)                     |
+----------------------------------------------------------------------+
                                |  MMIO / PMIO / IRQs / CR3
                                v
                    [ x86_64 Hardware / QEMU ]
```

---

## Project Layout

```text
Kernel_Safira/
├── delsafe.json                        # DelSafe manifest (profile: freestanding, version: 1.0.0)
├── src/
│   ├── boot/
│   │   ├── boot.s                      # Multiboot 1 header + 32 -> 64-bit transition (GAS Intel)
│   │   └── linker.ld                   # Linker script (base 0x100000, exports _kernel_end)
│   ├── rtl/
│   │   └── system.pas                  # Minimal bare-metal System unit (FPC -Us)
│   ├── arch/
│   │   ├── isr.s                       # GDT/IDT/TSS, 48 ISR stubs, int 0x30/0x80, CR3/CR2, Ring 3 demo
│   │   ├── ports.dels                  # Port I/O (inb/outb/io_wait), cli/sti/hlt (@noreturn)
│   │   ├── gdt.dels                    # 64-bit GDT (Kernel + User 0x1B/0x23) & 64-bit TSS (0x28)
│   │   ├── pic.dels                    # PIC 8259A remapping, masking, and EOI
│   │   └── idt.dels                    # IDT (256 entries), #PF (CR2), and IsrDispatch
│   ├── drivers/
│   │   ├── console.dels                # VGA text 0xB8000 (VolatileRead/Write, HW cursor, scroll)
│   │   ├── serial.dels                 # UART COM1 0x3F8 (TX/RX, hex/dec)
│   │   ├── pit.dels                    # PIT 8254 timer (IRQ 0 at 100 Hz)
│   │   └── keyboard.dels               # PS/2 Set 1 keyboard (128 B ring buffer + SpinLock)
│   ├── mm/
│   │   ├── multiboot.dels              # Multiboot 1 parser (mmap + InitRD modules)
│   │   ├── pmm.dels                    # Physical Memory Manager (4 KB bitmap, 128 MB)
│   │   ├── heap.dels                   # Dynamic heap (GetMem/FreeMem, 16 B alignment)
│   │   └── vmm.dels                    # 4 KB VMM (PML4..PT, union/bitfield PTE, VmmIsUserRange)
│   ├── fs/
│   │   ├── vfs.dels                    # VFS (C-ABI VfsOps in packed record, VfsFindBySpan/VfsRead)
│   │   ├── tarfs.dels                  # POSIX USTAR InitRD reader (512 B headers)
│   │   └── elf64.dels                  # ELF64 loader (PT_LOAD + Ring 3 + .bss zero + rollback)
│   ├── sched/
│   │   ├── spinlock.dels               # IRQ-safe SpinLock (atomics + fences + CpuRelax)
│   │   ├── sched.dels                  # TCBs, cooperative/preemptive scheduler, Ring 3 & reap
│   │   └── syscall.dels                # int 0x80 dispatcher (write/yield/exit/getpid)
│   ├── shell/
│   │   └── shell.dels                  # Interactive safira> shell (11 commands, Span<UInt8>)
│   └── kernel.dels                     # kmain, deterministic self-tests, and DelSafePanic
├── user/
│   ├── hello.s                         # Ring 3 ELF64 user program (.text/.rodata/.bss)
│   └── user.ld                         # User linker script (base 0x40000000)
├── initrd/                             # Assets packed into build/initrd.tar (+ hello.elf)
│   ├── motd.txt
│   ├── readme.txt
│   └── version.txt
├── generated/                          # DelSafe-generated Pascal units (versioned)
├── generated_c/                        # DelSafe-generated C99 sources/headers (versioned)
├── tests/
│   └── expected_serial.log             # Serial output baseline for automated QEMU regression
├── scripts/
│   ├── build.ps1                       # Full pipeline (-Backend pascal | c) + initrd.tar
│   └── run.ps1                         # Interactive QEMU run or headless regression (-Test)
├── doc/                                # Theory, architecture, experiments, and references
├── CHANGELOG.md
├── CONTRIBUTING.md
├── LICENSE
├── ROADMAP.md
└── README.md
```

### Module Matrix & Validated DelSafe Features

| Layer | Files | DelSafe Features Exercised |
| :--- | :--- | :--- |
| **Boot / RTL** | `src/boot/boot.s`, `src/boot/linker.ld`, `src/rtl/system.pas` | GAS Intel (`.intel_syntax noprefix`), SysV AMD64 ABI (`kmain(mbMagic, mbInfoAddr)`) |
| **Architecture** | `ports.dels`, `gdt.dels`, `pic.dels`, `idt.dels`, `isr.s` | `packed record`, `extern asm`, `export extern c`, `@align(16)`, `@noreturn` |
| **Drivers** | `console.dels`, `serial.dels`, `pit.dels`, `keyboard.dels` | `VolatileRead`/`VolatileWrite`, `unsafe`, `SpinLock`, `require` contracts |
| **Memory** | `multiboot.dels`, `pmm.dels`, `heap.dels`, `vmm.dels` | `OffsetOf`, `SizeOf`, `@align(4096)`, `BitTest`/`BitSet`/`BitClear`, `union` + bitfields (`PteBits`/`PteEntry`) |
| **FS / Loader** | `vfs.dels`, `tarfs.dels`, `elf64.dels`, `user/hello.s`, `user/user.ld` | `extern c function` pointers in `packed record`, `Span<T>`, `Default(array[N] of T)`, `OffsetOf` |
| **Scheduling** | `spinlock.dels`, `sched.dels`, `syscall.dels` | `AtomicCompareExchange`/`Store`/`Load`/`FetchAdd`, `MemoryFence`, `CpuRelax`, `extern c procedure` |
| **Shell / Entry** | `shell.dels`, `kernel.dels` | `Span<UInt8>`/`SubSpan`, `@cfg(freestanding)`, `Assert` -> `DelSafePanic`, `export extern c` |

---

## Prerequisites & Toolchain

Verified environment on Windows (PowerShell + MSYS2 UCRT64):

| Tool | Purpose | Verified Version |
| :--- | :--- | :--- |
| **DelSafe (`delsafec`)** | Check, lint, and transpile `.dels` -> Pascal/C99 | `0.7.0+7cb2a26` (`windows-x86_64`) |
| **Free Pascal (`ppcx64`)** | Bare-metal compilation for the Pascal backend | `3.2.2` |
| **Clang (`clang`)** *(or `x86_64-elf-gcc`)* | Bare-metal compilation for the C99 backend (`--target=x86_64-none-elf`) | `23.1.8` (MSYS2 UCRT64) |
| **GNU Cross Binutils** | `x86_64-elf-as`, `x86_64-elf-ld`, `x86_64-elf-objcopy` | MSYS2 UCRT64 |
| **QEMU** | `qemu-system-x86_64` emulation with Multiboot 1 and `-initrd` | `11.2.0` (MSYS2 UCRT64) |

> **Note:** Tool paths are defined at the top of [`scripts/build.ps1`](scripts/build.ps1) and [`scripts/run.ps1`](scripts/run.ps1) (`delsafec` is resolved from `PATH` with a local fallback). Update those variables if your tools are installed elsewhere.

### Windows Setup (Step-by-Step)

1. **Install MSYS2 (`C:\msys64`):**
   - Download and install MSYS2 from https://www.msys2.org/.
   - Open the **MSYS2 UCRT64** terminal and update packages:
     ```bash
     pacman -Syu
     ```
     *(If MSYS2 closes after updating core packages, reopen **MSYS2 UCRT64** and run `pacman -Syu` again.)*
   - Install the cross-binutils, Clang, and QEMU packages:
     ```bash
     pacman -S --needed \
       mingw-w64-ucrt-x86_64-x86_64-elf-binutils \
       mingw-w64-ucrt-x86_64-clang \
       mingw-w64-ucrt-x86_64-qemu
     ```
   - *(Optional)* Add `C:\msys64\ucrt64\bin` to your Windows `PATH` so tools are accessible directly from PowerShell.

2. **Install DelSafe (`delsafec`):**
   - Clone or install DelSafe from https://github.com/affonsoelias/DelSafe.
   - Add its `bin/` directory to your Windows `PATH`.

3. **Install Free Pascal 3.2.2 (`ppcx64.exe`, optional for C99-only builds):**
   - Install Lazarus (https://www.lazarus-ide.org/) or standalone Free Pascal `3.2.2`.
   - Default expected path: `C:\lazarus\fpc\3.2.2\bin\x86_64-win64\ppcx64.exe`.
   - Required only for the default Pascal backend (`-Backend pascal`); not needed if you only build with `-Backend c`.

4. **Verify the environment (PowerShell):**
   ```powershell
   delsafec doctor --check-dlls=C:\msys64\ucrt64\bin\qemu-system-x86_64.exe
   ```
   - *Troubleshooting:* If QEMU fails to launch with exit code `-1073741515` (`STATUS_DLL_NOT_FOUND`) after an MSYS2 update, run `pacman -Syu` in **MSYS2 UCRT64**. If a specific DLL remains out of sync (e.g., `libcurl-4.dll` expecting an older OpenSSL ABI), reinstall the owning package reported by `pacman -Qo` (for example: `pacman -S mingw-w64-ucrt-x86_64-curl`).

---

## Building, Running & Testing

### 1. Check and Lint (DelSafe)
```powershell
delsafec check
delsafec lint src\kernel.dels
```

### 2. Build the Kernel (Dual-Backend)
```powershell
# Default backend — Free Pascal (bare-metal x86_64):
.\scripts\build.ps1
# or explicitly:
.\scripts\build.ps1 -Backend pascal

# Optional backend — Bare-Metal C99 (Clang / GCC ELF):
.\scripts\build.ps1 -Backend c
```

Verified v1.0 artifacts:
- **Pascal backend:** `build\kernel.elf` (**151,348 bytes** / ~151 KB) + `build\initrd.tar` (**13,824 bytes**). *(Emits only the expected FPC 3.2.2 16-byte `.bss` alignment warning on `PmmBitmapStorage`, already handled dynamically in `pmm.dels`.)*
- **C99 backend:** `build\kernel.elf` (**58,508 bytes** / ~58 KB) + `build\initrd.tar` (**13,824 bytes**), zero errors and zero warnings.

### 3. Run in QEMU and Verify Regression
```powershell
# Interactive run (VGA window + serial console in terminal):
.\scripts\run.ps1

# Automated headless test (compares UART COM1 output with tests/expected_serial.log):
.\scripts\run.ps1 -Test
```

Expected output when passing:
```text
[PASS] Serial output matches expected baseline.
```

---

## Interactive Shell (`safira>`) & Syscalls (`int 0x80`)

### Shell Commands

| Command | Description |
| :--- | :--- |
| `help` | List supported commands |
| `mem` | Show PMM (4 KB), Heap, and VMM (`cr3` and mapped pages) statistics |
| `tasks` | Show current task, cooperative/preemptive switch counters, and active TCBs |
| `uptime` | Show elapsed time and PIT ticks (100 Hz) |
| `ls` | List files mounted in VFS/InitRD (`motd.txt`, `readme.txt`, `version.txt`, `hello.elf`) |
| `cat <file>` | Display the contents of a file from VFS |
| `user` | Run the embedded Ring 3 demo task via `int 0x80` |
| `exec <elf>` | Load and execute an ELF64 binary from VFS in Ring 3 (e.g., `exec hello.elf`) |
| `clear` | Clear the VGA console |
| `test` | Run a live allocation/R-W/free self-check on PMM and Heap |
| `reboot` | Reboot the virtual machine via the 8042 controller |

### Available Syscalls (`int 0x80`, simplified System V ABI)

| `rax` | Name | Arguments | Return (`rax`) |
| :--- | :--- | :--- | :--- |
| `1` | `SYS_WRITE` | `rdi = bufAddr`, `rsi = len` (`1..256`, validated via `VmmIsUserRange`) | Bytes written or `$FFFFFFFFFFFFFFFF` |
| `2` | `SYS_YIELD` | — | `0` upon resume |
| `3` | `SYS_EXIT` | `rdi = exitCode` | Does not return (marks task `TASK_FINISHED`) |
| `4` | `SYS_GETPID` | — | Current task ID |

See [`doc/05_SYSCALLS_AND_SHELL_REFERENCE.md`](doc/05_SYSCALLS_AND_SHELL_REFERENCE.md) for the full ABI specification and a walkthrough of `user/hello.s`.

---

## Documentation

| Document | Description |
| :--- | :--- |
| [`doc/01_OS_THEORY.md`](doc/01_OS_THEORY.md) | Operating Systems theory from silicon to kernel (CPU modes, Rings, MMIO/PMIO, paging, IRQs, memory, scheduling, VFS, and ELF64) |
| [`doc/02_SAFIRA_ARCHITECTURE_PHASE1.md`](doc/02_SAFIRA_ARCHITECTURE_PHASE1.md) | Foundation details (Phase 1): Multiboot 1 boot, `system.pas`, ELF32 wrapper, and initial drivers |
| [`doc/03_EXPERIMENTS_AND_STUDY_GUIDE.md`](doc/03_EXPERIMENTS_AND_STUDY_GUIDE.md) | 5 hands-on experiments (VGA, custom shell command, InitRD file, Ring 3 ELF64, and dual-backend `objdump`) |
| [`doc/04_COMPLETE_ARCHITECTURE_V1.md`](doc/04_COMPLETE_ARCHITECTURE_V1.md) | Full v1.0 technical reference (memory map, GDT/TSS/IDT, PMM/Heap/VMM, Scheduler, VFS/TarFS, ELF64, and build pipeline) |
| [`doc/05_SYSCALLS_AND_SHELL_REFERENCE.md`](doc/05_SYSCALLS_AND_SHELL_REFERENCE.md) | `int 0x80` syscall ABI, `user/hello.s` walkthrough, and reference for all 11 shell commands |
| [`ROADMAP.md`](ROADMAP.md) | Full development roadmap (Phases 1–10 completed, Phases 11–15 planned) and DelSafe compiler integration |
| [`CHANGELOG.md`](CHANGELOG.md) | Release and change history |
| [`CONTRIBUTING.md`](CONTRIBUTING.md) | Contribution guidelines, conventions, and dual-backend verification checklist |

---

## Next Steps (v1.x Roadmap)

- **Phase 11:** Per-process isolated address spaces (separate `CR3`) + userland written in DelSafe (`libuser.dels`, `SYS_UPTIME`, `SYS_READ`).
- **Phase 12:** Scheduler sleep/blocking states (`TASK_SLEEPING`/`TASK_BLOCKED`) + IPC pipes between Ring 3 processes.
- **Phase 13:** PCI bus enumeration + block storage driver (`VirtIO-Blk` / ATA PIO) + persistent writable VFS filesystem.
- **Phase 14:** Bare-metal networking (`E1000` / `VirtIO-Net`) + Ethernet / ARP / IPv4 / ICMP (`ping` against QEMU SLIRP).
- **Phase 15:** ACPI + APIC / SMP multi-core (`qemu -smp 2`) + linear graphical framebuffer.

---

## License

Licensed under the **MIT License** — see [`LICENSE`](LICENSE).
