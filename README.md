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

> **New to Kernel or OS Development? Start Here!**
> Read [`doc/00_BEGINNER_GUIDE_AND_CODE_TOUR.md`](doc/00_BEGINNER_GUIDE_AND_CODE_TOUR.md) for a plain-English walkthrough of what happens at boot, a jargon-free glossary, a 5-stage reading order, and a **file-by-file map of every module and function** in the repository.

---

## Implemented Features (v1.5 — Phases 1 to 15)

- **Multiboot 1 & 64-bit Long Mode:** enters in 32-bit Protected Mode, sets up initial 128 MB identity paging (`PML4 -> PDPT -> PD`), enables PAE, `EFER.LME`, `CR0.PG`, and far-jumps into 64-bit mode (`src/boot/boot.s`).
- **Dual-Backend Freestanding Build:** unified `scripts/build.ps1` pipeline emitting `generated/*.pas` (FPC) or `generated_c/*.{h,c}` (Clang/GCC C99) with full parity verified in QEMU `-smp 2`.
- **CPU Tables & Interrupts:** 64-bit GDT (`0x08`/`0x10` Kernel, `0x1B`/`0x23` User), 64-bit TSS (`0x28`, 104 B with dynamic `rsp0`), IDT with 49 configured vectors (`0..31` exceptions + `#PF` reading `CR2`, `32..47` IRQs, `0x30` yield, `0x80` syscall `DPL=3`), and remapped PIC 8259A (`0x20`/`0x28`).
- **Essential Drivers & Graphical Console:** `640x480x32` Bochs VBE linear graphical framebuffer with an `8x16` bitmap font (`fb.dels`, `font8x16.s`) plus `80x25` VGA text fallback (`0xB8000` with hardware cursor, `console.dels`), UART COM1 serial (`0x3F8`, 38400 baud 8N1, TX/RX), PIT 8254 timer (`IRQ 0` at 100 Hz), and PS/2 Set 1 keyboard (`IRQ 1` with 128 B ring buffer protected by `SpinLock`).
- **ACPI, Local APIC & SMP Multi-Core:** parses `RSDP`/`RSDT`/`MADT` (`acpi.dels`), enables Local APIC and probes IOAPIC, boots secondary Application Processors via `INIT-SIPI-SIPI` (`ap_trampoline.s`, `apic.dels`) under `qemu -smp 2`, and verifies atomic `SpinLock` synchronization across cores.
- **Memory Management:** Multiboot 1 parser (`multiboot.dels`), **PMM** 4 KB bitmap frame allocator protecting kernel/Multiboot/InitRD (`pmm.dels`), dynamic **Kernel Heap** (`GetMem`/`FreeMem` with 16 B alignment, splitting, and bidirectional coalescing, `heap.dels`), and **4 KB VMM** (`PML4 -> PDPT -> PD -> PT`, page `0x0` NULL guard, shared `[3 GB .. 4 GB)` MMIO PD `PDPT0[3]`, per-process `CR3` isolation, and `VmmIsUserRange`, `vmm.dels`).
- **Concurrency, Sleep/Blocking & IPC Pipes:** IRQ-safe freestanding `SpinLock` (`spinlock.dels`), TCBs (`MAX_TASKS = 16`, 16 KB stacks), cooperative (`int 0x30`) + preemptive (`IRQ 0`) round-robin scheduling with `TASK_SLEEPING`/`TASK_BLOCKED` states and automatic reaping (`sched.dels`), plus shared 256 B **IPC pipes** (`src/ipc/pipe.dels`).
- **Storage & Filesystems (VFS, TarFS & Persistent SafiraFS):** Bus 0 PCI scanner (`pci.dels`), Primary Master ATA PIO driver (`ata.dels`), read-only POSIX USTAR InitRD reader (`tarfs.dels`), unified C-ABI VFS (`vfs.dels`), and persistent writable **SafiraFS** (`diskfs.dels`, magic `SAFF`, 16 files × 4 KB on `build/disk.img`).
- **Bare-Metal Networking (`E1000e` + ARP/IPv4/ICMP):** Intel E1000e/E1000 driver (`e1000.dels`, BAR0 MMIO, 32 RX / 8 TX descriptor rings) and minimal **Ethernet II / ARP / IPv4 / ICMP** stack (`net.dels`, RFC 1071 checksum, ARP cache), verified with live ping replies from QEMU SLIRP (`10.0.2.2`).
- **Ring 3 (User Mode), Syscalls & DelSafe Userland:** real CPL=3 execution via `iretq` with per-process `CR3` isolation, `int 0x80` syscalls (`1..11`), ELF64 loader (`elf64.dels`), assembly demo (`user/hello.s`), and freestanding **DelSafe userland** (`user/crt0.s`, `libuser.dels`, `fib.elf`, `shell_user.elf`, `pipe_prod.elf`, `pipe_cons.elf`).
- **Interactive Shell (`safira>`):** dedicated kernel task with Backspace editing, *zero-copy* parsing via `Span<UInt8>`/`SubSpan`, and **19 commands** (`help`, `mem`, `tasks`, `uptime`, `ls`, `cat`, `user`, `exec`, `execbg`, `write`, `rm`, `lspci`, `netinfo`, `ping`, `cpuinfo`, `fbinfo`, `clear`, `test`, `reboot`).

---

## High-Level Architecture

```text
+----------------------------------------------------------------------+
|                Userland (Ring 3 / CPL = 3, per-process CR3)          |
|   hello.elf · fib.elf · shell_user.elf · pipe_prod.elf · pipe_cons   |
|   (base 0x40000000, stack 0x40040000, libuser.dels + crt0.s)         |
+----------------------------------------------------------------------+
                                |  int 0x80 (DPL = 3, syscalls 1..11)
                                v
+----------------------------------------------------------------------+
|              Kernel Safira — Modular Monolithic (Ring 0)             |
|                                                                      |
|  shell/    shell.dels   (safira> prompt, 19 commands, Span<UInt8>)   |
|  net/      net.dels     (Ethernet II, ARP, IPv4, ICMP, ping)         |
|  ipc/      pipe.dels    (8 shared 256 B ring buffers + SpinLock)     |
|  fs/       vfs.dels · tarfs.dels · diskfs.dels · elf64.dels          |
|  sched/    spinlock.dels · sched.dels · syscall.dels                 |
|  mm/       multiboot.dels · pmm.dels · heap.dels · vmm.dels          |
|  drivers/  fb.dels · font8x16.s · console.dels · serial.dels         |
|            pit.dels · keyboard.dels · pci.dels · ata.dels · e1000    |
|  arch/     ports · gdt · pic · idt · isr.s · acpi · apic · ap_tramp  |
|  boot/     boot.s (Multiboot 1 -> Long Mode) · linker.ld (1 MB)      |
|  rtl/      system.pas (Free Pascal backend only)                     |
+----------------------------------------------------------------------+
                                |  MMIO / PMIO / IRQs / CR3 / SMP
                                v
           [ x86_64 Hardware / QEMU (-smp 2, e1000e, IDE, BGA) ]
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
│   │   ├── isr.s                       # GDT/IDT/TSS, 48 ISR stubs, int 0x30/0x80, CR3/CR2, port helpers
│   │   ├── ap_trampoline.s             # 16 -> 32 -> 64-bit AP core startup trampoline (0x8000)
│   │   ├── ports.dels                  # Port I/O (8/16/32-bit), cli/sti/hlt (@noreturn)
│   │   ├── gdt.dels                    # 64-bit GDT (Kernel + User 0x1B/0x23) & 64-bit TSS (0x28)
│   │   ├── pic.dels                    # PIC 8259A remapping, masking, and EOI
│   │   ├── idt.dels                    # IDT (256 entries), #PF (CR2), and IsrDispatch
│   │   ├── acpi.dels                   # ACPI parser (RSDP -> RSDT -> MADT)
│   │   └── apic.dels                   # Local APIC, IOAPIC probe, INIT-SIPI-SIPI SMP boot
│   ├── drivers/
│   │   ├── font8x16.s                  # 95-glyph ASCII (0x20..0x7E) 8x16 bitmap font (1520 B)
│   │   ├── fb.dels                     # Bochs VBE linear framebuffer (640x480x32) + header bar
│   │   ├── console.dels                # Unified console (BGA framebuffer + VGA 0xB8000 fallback)
│   │   ├── serial.dels                 # UART COM1 0x3F8 (TX/RX, hex/dec)
│   │   ├── pit.dels                    # PIT 8254 timer (IRQ 0 at 100 Hz)
│   │   ├── keyboard.dels               # PS/2 Set 1 keyboard (128 B ring buffer + SpinLock)
│   │   ├── pci.dels                    # PCI Bus 0 enumerator + Bus Master enable
│   │   ├── ata.dels                    # Primary Master ATA PIO disk driver (28-bit LBA)
│   │   └── e1000.dels                  # Intel E1000e/E1000 NIC driver (32 RX / 8 TX rings)
│   ├── mm/
│   │   ├── multiboot.dels              # Multiboot 1 parser (mmap + InitRD modules)
│   │   ├── pmm.dels                    # Physical Memory Manager (4 KB bitmap, 128 MB)
│   │   ├── heap.dels                   # Dynamic heap (GetMem/FreeMem, 16 B alignment)
│   │   └── vmm.dels                    # 4 KB VMM, shared MMIO PD, per-process CR3 spaces
│   ├── fs/
│   │   ├── vfs.dels                    # VFS (read/write C-ABI VfsOps in packed record)
│   │   ├── tarfs.dels                  # POSIX USTAR InitRD reader (512 B headers, read-only)
│   │   ├── diskfs.dels                 # Persistent SafiraFS (SAFF magic, 16 x 4 KB files)
│   │   └── elf64.dels                  # ELF64 loader (per-process CR3, PT_LOAD, .bss zero)
│   ├── ipc/
│   │   └── pipe.dels                   # Shared IPC pipes (8 x 256 B ring buffers + SpinLock)
│   ├── net/
│   │   └── net.dels                    # Ethernet II, ARP cache, IPv4, ICMP Echo (ping)
│   ├── sched/
│   │   ├── spinlock.dels               # IRQ-safe & SMP SpinLock (atomics + fences + CpuRelax)
│   │   ├── sched.dels                  # TCBs, sleep/block/wake, CR3 switch, and reap
│   │   └── syscall.dels                # int 0x80 dispatcher (syscalls 1..11, pipe retry)
│   ├── shell/
│   │   └── shell.dels                  # Interactive safira> shell (19 commands, Span<UInt8>)
│   └── kernel.dels                     # kmain, Phase 4–15 self-tests, and DelSafePanic
├── user/
│   ├── hello.s                         # Ring 3 assembly ELF64 demo (.text/.rodata/.bss)
│   ├── crt0.s                          # Startup stub for DelSafe Ring 3 binaries
│   ├── user.ld                         # User linker script (base 0x40000000)
│   ├── libuser.dels                    # Ring 3 syscall wrappers + DelSafePanic
│   ├── fib.dels                        # DelSafe userland Fibonacci demo (fib(10) = 55)
│   ├── shell_user.dels                 # Mini interactive Ring 3 shell
│   ├── pipe_prod.dels                  # IPC pipe producer demo
│   └── pipe_cons.dels                  # IPC pipe consumer demo
├── initrd/                             # Assets packed into build/initrd.tar (+ user ELFs)
│   ├── motd.txt
│   ├── readme.txt
│   └── version.txt
├── generated/                          # DelSafe-generated Pascal units (versioned)
├── generated_c/                        # DelSafe-generated C99 sources/headers (versioned)
├── tests/
│   └── expected_serial.log             # Serial output baseline for automated QEMU regression
├── scripts/
│   ├── build.ps1                       # Full pipeline (-Backend pascal | c) + initrd.tar + disk.img
│   └── run.ps1                         # Interactive QEMU (-smp 2) or 2-boot regression (-Test)
├── doc/                                # Beginner tour, theory, architecture, labs, references
├── CHANGELOG.md
├── CONTRIBUTING.md
├── LICENSE
├── ROADMAP.md
└── README.md
```

### Module Matrix & Validated DelSafe Features

| Layer | Files | DelSafe Features Exercised |
| :--- | :--- | :--- |
| **Boot / RTL** | `boot.s`, `linker.ld`, `system.pas` | GAS Intel (`.intel_syntax noprefix`), SysV AMD64 ABI (`kmain(mbMagic, mbInfoAddr)`) |
| **Architecture / SMP** | `ports`, `gdt`, `pic`, `idt`, `isr.s`, `acpi`, `apic`, `ap_trampoline.s` | `packed record`, `extern asm`, `export extern c`, `@align(16)`, `@noreturn`, SMP atomics |
| **Drivers / Graphics** | `fb`, `font8x16.s`, `console`, `serial`, `pit`, `keyboard`, `pci`, `ata`, `e1000` | `VolatileRead`/`VolatileWrite`, `unsafe`, `SpinLock`, `require` contracts, DMA rings |
| **Memory** | `multiboot`, `pmm`, `heap`, `vmm` | `OffsetOf`, `SizeOf`, `@align(4096)`, `BitTest`/`BitSet`/`BitClear`, `union` + bitfields, `CR3` |
| **FS / Loader** | `vfs`, `tarfs`, `diskfs`, `elf64` | `extern c function` pointers in `packed record`, `Span<T>`, `Default(array[N] of T)` |
| **IPC / Network** | `pipe`, `net` | Big-endian `packed record` headers, RFC 1071 checksum, `SpinLock` ring buffers |
| **Scheduling / Syscalls** | `spinlock`, `sched`, `syscall` | `AtomicCompareExchange`/`Store`/`Load`/`FetchAdd`, `MemoryFence`, `CpuRelax` |
| **Shell / Entry / User** | `shell`, `kernel`, `user/*` | `Span<UInt8>`/`SubSpan`, `@cfg(freestanding)`, `Assert` -> `DelSafePanic`, Ring 3 `.dels` |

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

Verified v1.5 artifacts:
- **Pascal backend:** `build\kernel.elf` (**248,228 bytes**) + `build\initrd.tar` (**144,384 bytes**). *(Emits only the expected FPC 3.2.2 16-byte `.bss` alignment warning on `PmmBitmapStorage`, already handled dynamically in `pmm.dels`.)*
- **C99 backend:** `build\kernel.elf` (**105,852 bytes**) + `build\initrd.tar` (**56,832 bytes**), zero errors and zero warnings.

### 3. Run in QEMU and Verify Regression
```powershell
# Interactive run (640x480x32 framebuffer window + serial console, -smp 2):
.\scripts\run.ps1

# Automated headless test (2-boot DiskFS persistence + full Phase 1–15 regression):
.\scripts\run.ps1 -Test
```

Expected output when passing:
```text
[PASS] Serial output matches expected baseline (Boot #1 + DiskFS persistence + Boot #2).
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
| `execbg <e>` | Spawn an ELF64 binary from VFS in the background (Ring 3) |
| `write <f> <txt>` | Create or overwrite a file on persistent DiskFS (`build/disk.img`) |
| `rm <file>` | Remove a file from persistent DiskFS (TarFS files stay read-only) |
| `lspci` | List enumerated PCI devices on Bus 0 |
| `netinfo` | Display E1000 NIC MAC, IP (`10.0.2.15`), Gateway (`10.0.2.2`), and TX/RX counts |
| `ping <ip>` | Send 3 ICMP Echo requests (default: `10.0.2.2`) |
| `cpuinfo` | Display ACPI RSDP/RSDT/MADT, Local APIC/IOAPIC, online SMP cores, and SpinLock counter |
| `fbinfo` | Display Bochs VBE linear framebuffer address, `640x480x32` mode, pitch, and `8x16` font size |
| `clear` | Clear the console (linear framebuffer or VGA `80x25` fallback) |
| `test` | Run a live allocation/R-W/free self-check on PMM and Heap |
| `reboot` | Reboot the virtual machine via the 8042 controller |

### Available Syscalls (`int 0x80`, simplified System V ABI)

| `rax` | Name | Arguments | Return (`rax`) |
| :--- | :--- | :--- | :--- |
| `1` | `SYS_WRITE` | `rdi = bufAddr`, `rsi = len` (`1..256`, validated via `VmmIsUserRange`) | Bytes written or `$FFFFFFFFFFFFFFFF` |
| `2` | `SYS_YIELD` | — | `0` upon resume |
| `3` | `SYS_EXIT` | `rdi = exitCode` | Does not return (marks task `TASK_FINISHED`) |
| `4` | `SYS_GETPID` | — | Current task ID |
| `5` | `SYS_UPTIME` | — | Elapsed PIT ticks (100 Hz) |
| `6` | `SYS_READ` | `rdi = bufAddr`, `rsi = maxLen` (`1..256`, validated via `VmmIsUserRange`) | Bytes read (`0..maxLen`) or `$FFFFFFFFFFFFFFFF` |
| `7` | `SYS_SLEEP` | `rdi = ms` | `0` after waking |
| `8` | `SYS_PIPE` | `rdi = requestedFd` (`0` auto or `3..10` shared) | Pipe `fd` or `$FFFFFFFFFFFFFFFF` |
| `9` | `SYS_READ_FD` | `rdi = fd`, `rsi = bufAddr`, `rdx = maxLen` (`1..256`) | Bytes read (`0` on EOF) or `$FFFFFFFFFFFFFFFF` |
| `10` | `SYS_WRITE_FD` | `rdi = fd`, `rsi = bufAddr`, `rdx = len` (`1..256`) | Bytes written or `$FFFFFFFFFFFFFFFF` |
| `11` | `SYS_CLOSE_FD` | `rdi = fd` | `0` or `$FFFFFFFFFFFFFFFF` |

See [`doc/05_SYSCALLS_AND_SHELL_REFERENCE.md`](doc/05_SYSCALLS_AND_SHELL_REFERENCE.md) for the full ABI specification and a walkthrough of `user/hello.s`.

---

## Documentation

| Document | Description |
| :--- | :--- |
| [`doc/00_BEGINNER_GUIDE_AND_CODE_TOUR.md`](doc/00_BEGINNER_GUIDE_AND_CODE_TOUR.md) | **Start here if you're new to OS dev:** plain-English boot story, glossary, reading order, complete file-by-file map, and 3 execution walkthroughs |
| [`doc/01_OS_THEORY.md`](doc/01_OS_THEORY.md) | Operating Systems theory from silicon to kernel (CPU modes, Rings, paging, IRQs, IPC, PCI/ATA, networking, ACPI/SMP, and framebuffer) |
| [`doc/02_SAFIRA_ARCHITECTURE_PHASE1.md`](doc/02_SAFIRA_ARCHITECTURE_PHASE1.md) | Foundation details (Phase 1): Multiboot 1 boot, `system.pas`, ELF32 wrapper, and initial drivers |
| [`doc/03_EXPERIMENTS_AND_STUDY_GUIDE.md`](doc/03_EXPERIMENTS_AND_STUDY_GUIDE.md) | 7 hands-on experiments (framebuffer/palette, custom shell command, InitRD, Ring 3 ELF64, `objdump`, DelSafe userland, SMP/DiskFS/ping) |
| [`doc/04_COMPLETE_ARCHITECTURE_V1.md`](doc/04_COMPLETE_ARCHITECTURE_V1.md) | Full v1.5 technical reference (memory map, GDT/TSS/IDT, PMM/Heap/VMM, Scheduler, Pipes, SafiraFS, E1000/Net, ACPI/APIC/SMP, BGA FB) |
| [`doc/05_SYSCALLS_AND_SHELL_REFERENCE.md`](doc/05_SYSCALLS_AND_SHELL_REFERENCE.md) | `int 0x80` syscall ABI (`1..11`), userland walkthrough, and reference for all **19 shell commands** |
| [`ROADMAP.md`](ROADMAP.md) | Full development roadmap (Phases 1–15 completed, Phases 16–20 planned for v2.0) and DelSafe compiler integration |
| [`CHANGELOG.md`](CHANGELOG.md) | Release and change history |
| [`CONTRIBUTING.md`](CONTRIBUTING.md) | Contribution guidelines, conventions, and dual-backend verification checklist |

---

## Roadmap Summary (All 15 Phases Completed)

- **Phases 1–10 (completed):** 64-bit boot, dual-backend Pascal/C99 parity, GDT/IDT/PIC/PIT/PS2, PMM/Heap/VMM, SpinLock/Scheduler, interactive shell, VFS/TarFS, TSS/Ring 3/syscalls, and ELF64 loader (`hello.elf`).
- **Phase 11 (completed):** Per-process isolated address spaces (`CR3`), DelSafe userland (`user/crt0.s`, `user/libuser.dels`, `fib.elf`, `shell_user.elf`), and `SYS_UPTIME` / `SYS_READ`.
- **Phase 12 (completed):** Scheduler sleep/blocking states (`TASK_SLEEPING`/`TASK_BLOCKED`), IPC pipes (`src/ipc/pipe.dels`), `SYS_SLEEP`..`SYS_CLOSE_FD`, `execbg`, and `pipe_prod.elf` / `pipe_cons.elf`.
- **Phase 13 (completed):** PCI Bus 0 enumerator (`pci.dels`), ATA PIO block driver (`ata.dels`), writable VFS + persistent **SafiraFS** (`diskfs.dels`), `write`/`rm`/`lspci`, and two-boot persistence test in QEMU.
- **Phase 14 (completed):** Intel E1000e/E1000 NIC driver (`e1000.dels`), Ethernet II / ARP / IPv4 / ICMP stack (`net.dels`), `netinfo` / `ping <ip>`, verified live against QEMU SLIRP (`10.0.2.2`).
- **Phase 15 (completed):** ACPI (`RSDP`/`RSDT`/`MADT`), Local APIC/IOAPIC + SMP multi-core boot (`INIT-SIPI-SIPI` under `qemu -smp 2`), and Bochs VBE `640x480x32` linear framebuffer with `8x16` bitmap font (`cpuinfo`, `fbinfo`).

### Planned for v2.0 (Phases 16–20)

See [`ROADMAP.md`](ROADMAP.md) for full checklists:
- **Phase 16:** Real Internet access — gateway routing (`10.0.2.2`), UDP, DNS (`10.0.2.3`, `nslookup`), and minimal TCP (`httpget`).
- **Phase 17:** True multi-core SMP scheduling (per-CPU LAPIC timer, per-CPU `TSS`, `IA32_GS_BASE`, IOAPIC IRQ routing, IPIs, and ACPI S5 `shutdown`).
- **Phase 18:** PS/2 mouse (`IRQ 12`), double-buffered framebuffer, lightweight window compositor, and graphical syscalls.
- **Phase 19:** Hierarchical filesystem (`FAT32` / `ext2`), per-process FD tables, shell pipes/redirection, and process lifecycle syscalls.
- **Phase 20:** VirtIO (`virtio-blk` / `virtio-net`), optional AHCI/SATA, FPU/SSE (`FXSAVE`/`FXRSTOR`) context saving, and Ring 3 DelSafe app suite.

---

## License

Licensed under the **MIT License** — see [`LICENSE`](LICENSE).
