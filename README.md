# Kernel Safira (x86_64)

![Architecture](https://img.shields.io/badge/arch-x86__64%20bare--metal-blue)
![Language](https://img.shields.io/badge/language-DelSafe%20v0.7.0%20%2B%20GAS%20Intel-purple)
![Backends](https://img.shields.io/badge/backends-Free%20Pascal%203.2.2%20%7C%20Clang%20C99-success)
![Emulation](https://img.shields.io/badge/tested%20on-QEMU%2011.2.0-orange)
![Version](https://img.shields.io/badge/version-v5.4.0%20(47%2F50%20Phases)-brightgreen)
![License](https://img.shields.io/badge/license-MIT-green)

**Kernel Safira** is an educational, experimental **modular monolithic** x86_64 operating system kernel (Ring 0) with isolated **User Mode (Ring 3)** program execution, a **double-buffered GUI compositor**, **true multi-core SMP scheduling**, **real TCP/IP Internet access**, a **hierarchical filesystem (`SafiraFS v2`)**, **VirtIO-Blk DMA**, **FPU/SSE context switching**, and a **self-hosted Mini-DelSafe native compiler (`delscc.elf`)**. It is written in **DelSafe** and **x86_64 Assembly (GAS Intel syntax)**, inspired by the clarity of [Toro Kernel](https://github.com/torokernel/torokernel).

The exact same `.dels` codebase compiles **unchanged** on two *freestanding* backends (zero `libc`, zero host RTL):
- **Object Pascal / Free Pascal 3.2.2 (`ppcx64`)** with a minimal [`src/rtl/system.pas`](src/rtl/system.pas) unit;
- **Bare-Metal C99 (`clang --target=x86_64-none-elf` or `x86_64-elf-gcc`)**.

Beyond serving as a hands-on Operating Systems learning project, Kernel Safira acts as a **real-world testbed** for **DelSafe** systems programming features (`packed record`, `union` with bitfields, `VolatileRead`/`VolatileWrite`, atomics, `Span<T>`, `extern c`, `extern asm`, `@noreturn`, `@align`, `@cfg(freestanding)`, and runtime contracts lowered to `DelSafePanic`).

> **New to Kernel or OS Development? Start Here!**
> Read [`doc/00_BEGINNER_GUIDE_AND_CODE_TOUR.md`](doc/00_BEGINNER_GUIDE_AND_CODE_TOUR.md) for a plain-English walkthrough of what happens at boot, a jargon-free glossary, a 5-stage reading order, and a **file-by-file map of every module and function** in the repository.

---

## Implemented Features (v5.0.0 — Phases 1 to 43)

- **Multiboot 1 & 64-bit Long Mode:** enters in 32-bit Protected Mode, sets up initial 128 MB identity paging (`PML4 -> PDPT -> PD`), enables PAE, `EFER.LME`, `CR0.PG`, and far-jumps into 64-bit mode (`src/boot/boot.s`).
- **Dual-Backend Freestanding Build:** unified `scripts/build.ps1` (Windows) and `scripts/build.sh` (Linux/macOS) emitting `generated/*.pas` (FPC) or `generated_c/*.{h,c}` (Clang/GCC C99) with full parity verified in QEMU `-smp 2`.
- **CPU Tables, IOAPIC & Interrupts:** 13-entry 64-bit GDT (`0x08`/`0x10` Kernel, `0x1B`/`0x23` User), **4 per-CPU 64-bit TSS descriptors** (`0x28`/`0x38`/`0x48`/`0x58`, dynamic `rsp0`), IDT with vectors `0..48`, `44` (PS/2 mouse), `64` (LAPIC timer), `65` (IPI / TLB shootdown), `128` (`int 0x80`, `DPL=3`), and `255` (spurious), legacy PIC 8259A masked on IOAPIC handoff (MADT Type 2 ISO routing), and `#PF` reading `CR2`.
- **Drivers, PS/2 Mouse, Multimedia & Double-Buffered GUI:** `640x480x32` / `800x600x32` Bochs VBE linear framebuffer with RAM back-buffer double buffering (`fb_memcpy64`), `8x16` bitmap font (`fb.dels`, `font8x16.s`), `80x25` VGA text fallback (`console.dels`), PS/2 keyboard (`IRQ 1`, extended keys), **PS/2 mouse (`IRQ 12`)**, **CMOS RTC (`rtc.dels`)**, IRQ-driven **PC Speaker (`speaker.dels`)**, **Intel AC97 PCI Bus-Master DMA audio (`ac97.dels`, `.wav` PCM)**, **Safira Window Compositor (`src/gui/wm.dels`)** with Terminal, IDE, Files/Trash, Control Panel, Calendar, Calc, TaskMgr, Notes, HTTP Browser (`boot_gui=1`), BMP/PPM Image Viewer, Chiptune `.mel`/`.wav` Player, clipboard, and right-click menus.
- **ACPI, True Multi-Core SMP & ACPI S5 Power-Off:** parses `RSDP`/`RSDT`/`MADT` (including ISO overrides) and `FADT` (`PM1a_CNT_BLK`, `AcpiShutdown`), boots secondary APs via `INIT-SIPI-SIPI` (`ap_trampoline.s`, `apic.dels`), configures per-CPU `IA32_GS_BASE` control blocks and calibrated periodic **Local APIC timers**, supports cross-core **IPIs & TLB shootdowns**, and actively schedules SMP worker tasks (`TaskSpawnSmp`) with safe `TASK_EXITING` handshake.
- **Memory Management & FPU/SSE Context:** Multiboot 1 parser (`multiboot.dels`), **PMM** 4 KB bitmap frame allocator (`pmm.dels`), dynamic **Kernel Heap** (`GetMem`/`FreeMem` with coalescing, `heap.dels`, `192 KB` initial), **4 KB VMM** (`PML4 -> PDPT -> PD -> PT`, NULL guard at `0x0`, shared `[3 GB .. 4 GB)` MMIO PD `PDPT0[3]`, per-process `CR3`, `VmmIsUserRange`, `vmm.dels`), and **FPU/SSE (`FXSAVE`/`FXRSTOR`)** context saving in dynamically 16-byte aligned 512 B buffers (`sched.dels`).
- **Concurrency, Per-Process FDs & IPC Pipes:** IRQ/SMP-safe `SpinLock` (`spinlock.dels`), TCBs (`MAX_TASKS = 16`, 16 KB stacks, `TASK_SLEEPING`/`TASK_BLOCKED`/`TASK_EXITING`), **per-process POSIX-style FD tables** (`0/1/2` console, files, pipes), dynamic user heap (`SYS_SBRK`), single-task reap (`SchedReapTask`), non-blocking `WNOHANG` on `SYS_WAITPID (20)`, and shared 256 B **IPC pipes** (`src/ipc/pipe.dels`).
- **Storage, VirtIO-Blk DMA & Hierarchical Filesystem (`SafiraFS v2`):** PCI Bus 0 enumerator (`pci.dels`, I/O+Mem+BusMaster), Primary Master ATA PIO (`ata.dels`), **VirtIO-Blk legacy split-virtqueue DMA driver** plus **VirtIO-Net** and **AHCI/SATA** probing (`virtio.dels`), read-only POSIX USTAR InitRD (`tarfs.dels`, `TARFS_MAX_FILES = 64`), hierarchical VFS (`vfs.dels`, `VFS_MAX_NODES = 96`), and persistent **SafiraFS v2** (`diskfs.dels`, magic `SAFF`, 32 entries, subdirs, `/trash`, `sys/config.ini`, rename, 248 × 4 KB blocks up to **32 KB/file**, and 8-slot sector cache).
- **Real Internet Stack & Kernel Packet Firewall:** Intel E1000e/E1000 NIC driver (`e1000.dels`), **49th kernel module `src/net/firewall.dels`** (`16` rules, default policy, drop ring log), **Ethernet II / ARP / IPv4 / ICMP / UDP** (`net.dels`, subnet routing via `10.0.2.2`), **DNS client** (`dns.dels`, `10.0.2.3:53` with CNAME + `0xC0` compression), and minimal **TCP/HTTP/1.0** client (`tcp.dels`).
- **Ring 3 Userland, Self-Hosted Toolchain & Security Lab:** isolated CPL=3 execution via `iretq` with `int 0x80` syscalls (`1..39`), `elf64.dels` (`256 KB` max), `14` built-in `user/*` ELF64 binaries (`hello`, `fib`, `shell_user`, `pipe_prod`, `pipe_cons`, `edit`, strict DelSafe `v0.7.0` **`delscc.elf` v3** with `24 KB` capacity + inline ASM + `.sobj`, 2-pass Intel assembler **`sasm.elf`**, `.sobj` linker **`slink.elf`**, **`snake.elf`**, `gfx_demo`, `posix_demo`, `fpu_demo`, `top`), plus native `delscc.elf`-compiled `initrd/*.dels` apps (`safira_web`, `safira_fw`, `safira_av` + vaccine/quarantine, contained `sim_sample`, `calc_app`, `notes_app`, `media_app`, `taskmgr_app`, `vfs_demo`).
- **Package Manager (`spkg.elf`) & Service Manager (`safirad.elf` / `svcctl.elf`):** `pacman`-style **`spkg.elf`** (`-Sy/-Ss/-S/-Q/-Qi/-V/-R`, `depends=` resolution, streaming FNV-1a verification, **`initrd/repo.db`** with `9` packages) and `systemd`-style **`safirad.elf` & `svcctl.elf`** (declarative `sys/services/*.svc` units, dependency-ordered `--boot`, non-blocking `WNOHANG` `--tick` with auto-restart, `--stop-all`, `sys/service.log`, `heartbeat.dels`).
- **Interactive Shell (`safira>`):** dedicated kernel task with Backspace editing, 200-line scrollback, 16-entry history, *zero-copy* `Span<UInt8>` parsing, path normalization (`/`, `.`, `..`), **pipelines (`|`)**, **redirection (`>`)**, and **51 commands** (`18` `spkg` packages).

---

## High-Level Architecture

```text
+----------------------------------------------------------------------+
|                Userland (Ring 3 / CPL = 3, per-process CR3)          |
|  14 built-in ELFs: hello · fib · shell_user · pipe_* · edit · delscc |
|  sasm · slink · snake · gfx_demo · posix_demo · fpu_demo · top       |
|  Native delscc apps: spkg · safirad · svcctl · heartbeat · safira_*  |
|  calc_app · notes_app · media_app · taskmgr_app · sim_sample         |
+----------------------------------------------------------------------+
                                |  int 0x80 (DPL = 3, syscalls 1..39)
                                v
+----------------------------------------------------------------------+
|              Kernel Safira — Modular Monolithic (Ring 0)             |
|                                                                      |
|  shell/    shell.dels   (safira> prompt, 43 cmds, | and >, cwd)      |
|  gui/      wm · clipboard · files · ide · settings · calendar · calc |
|            taskmgr · notes · browser · imgview · player              |
|  net/      firewall · net · dns · tcp  (Rules/Eth/ARP/IP/UDP/DNS/TCP)|
|  ipc/      pipe.dels    (8 shared 256 B ring buffers + SpinLock)     |
|  fs/       vfs (96) · tarfs (64) · diskfs (v2) · elf64 (256 KB)      |
|  sched/    spinlock · sched (SMP + FPU/FD) · syscall (1..39, WNOHANG)|
|  mm/       multiboot · pmm · heap (192 KB) · vmm                     |
|  drivers/  fb · font8x16.s · console · serial · pit · speaker · rtc  |
|            keyboard · mouse · pci · ata · virtio · ac97 · e1000      |
|  arch/     ports · gdt (4 TSS) · pic · idt · isr.s · acpi · apic     |
|            ap_trampoline.s                                           |
|  boot/     boot.s (Multiboot 1 -> Long Mode) · linker.ld (1 MB)      |
|  rtl/      system.pas (Free Pascal backend only)                     |
+----------------------------------------------------------------------+
                                |  MMIO / PMIO / DMA / IRQs / SMP
                                v
  [ x86_64 Hardware / QEMU (-smp 2, e1000e, IDE, VirtIO, AC97, BGA) ]
```

---

## Project Layout

```text
Kernel_Safira/
├── delsafe.json                        # DelSafe manifest (profile: freestanding, version: 5.0.0)
├── src/
│   ├── boot/
│   │   ├── boot.s                      # Multiboot 1 header + 32 -> 64-bit transition (GAS Intel)
│   │   └── linker.ld                   # Linker script (base 0x100000, exports _kernel_end)
│   ├── rtl/
│   │   └── system.pas                  # Minimal bare-metal System unit (FPC -Us)
│   ├── arch/
│   │   ├── isr.s                       # GDT/IDT/TSS, ISRs (0..48,64,65,128,255), MSR/GS, FPU, memcpy64
│   │   ├── ap_trampoline.s             # 16 -> 32 -> 64-bit AP core startup trampoline (0x8000)
│   │   ├── ports.dels                  # Port I/O (8/16/32-bit), cli/sti/hlt (@noreturn)
│   │   ├── gdt.dels                    # 13-entry 64-bit GDT + 4 per-CPU TSS descriptors
│   │   ├── pic.dels                    # PIC 8259A remapping, masking (`PicMaskAll`), and EOI
│   │   ├── idt.dels                    # IDT (256 entries), #PF (CR2), IOAPIC/LAPIC/IPI dispatch
│   │   ├── acpi.dels                   # ACPI parser (RSDP/RSDT/MADT/ISO/FADT) + S5 shutdown
│   │   └── apic.dels                   # Local APIC, IOAPIC routing, GS_BASE, timers, IPI/TLB shootdown
│   ├── drivers/
│   │   ├── font8x16.s                  # 95-glyph ASCII (0x20..0x7E) 8x16 bitmap font (1520 B)
│   │   ├── fb.dels                     # BGA 640x480x32 LFB, double buffering, primitives, cursor sprite
│   │   ├── console.dels                # Unified console (BGA framebuffer + VGA 0xB8000 fallback)
│   │   ├── serial.dels                 # UART COM1 0x3F8 (TX/RX, hex/dec)
│   │   ├── pit.dels                    # PIT 8254 timer (IRQ 0 at 100 Hz)
│   │   ├── speaker.dels                # PC Speaker driver (PIT Ch2 + port 0x61, IRQ auto-stop)
│   │   ├── rtc.dels                    # CMOS RTC hardware clock (TZ offset, leap-year calendar)
│   │   ├── keyboard.dels               # PS/2 Set 1 keyboard (extended keys, Ctrl+A..Z, AUX guard)
│   │   ├── mouse.dels                  # PS/2 mouse driver (IRQ 12, 3-byte packet decoder)
│   │   ├── pci.dels                    # PCI Bus 0 enumerator + I/O/Mem/BusMaster enable
│   │   ├── ata.dels                    # Primary Master ATA PIO disk driver (28-bit LBA)
│   │   ├── virtio.dels                 # Legacy VirtIO-Blk split-virtqueue DMA + VirtIO-Net/AHCI probe
│   │   ├── ac97.dels                   # Intel AC97 PCI Bus-Master DMA audio (.wav PCM)
│   │   └── e1000.dels                  # Intel E1000e/E1000 NIC driver (32 RX / 8 TX rings)
│   ├── mm/
│   │   ├── multiboot.dels              # Multiboot 1 parser (mmap + InitRD modules)
│   │   ├── pmm.dels                    # Physical Memory Manager (4 KB bitmap, 128 MB)
│   │   ├── heap.dels                   # Dynamic heap (GetMem/FreeMem, 192 KB initial, 16 B align)
│   │   └── vmm.dels                    # 4 KB VMM, shared MMIO PD, per-process CR3 spaces
│   ├── fs/
│   │   ├── vfs.dels                    # Hierarchical VFS (96 nodes, files/dirs, rename, C-ABI VfsOps)
│   │   ├── tarfs.dels                  # POSIX USTAR InitRD reader (64 entries, read-only)
│   │   ├── diskfs.dels                 # SafiraFS v2 (SAFF, 32 entries, subdirs, 32 KB/file, 8-slot cache)
│   │   └── elf64.dels                  # ELF64 loader (per-process CR3, PT_LOAD, args, 256 KB max)
│   ├── ipc/
│   │   └── pipe.dels                   # Shared IPC pipes (8 x 256 B ring buffers + SpinLock)
│   ├── gui/
│   │   ├── clipboard.dels              # Shared desktop clipboard (Ctrl+C/X/V)
│   │   ├── files.dels                  # File Manager + /trash soft-delete & restore
│   │   ├── ide.dels                    # DelSafe Graphical IDE (highlight, Build & Run)
│   │   ├── settings.dels               # Control Panel, live themes, sys/config.ini, 800x600 BGA
│   │   ├── calendar.dels               # Interactive Calendar & taskbar clock
│   │   ├── calc.dels                   # 64-bit Calculator (DEC/HEX)
│   │   ├── taskmgr.dels                # Task Manager (CPU/RAM bars, End Task/Reap)
│   │   ├── notes.dels                  # Persistent Notes editor
│   │   ├── browser.dels                # Graphical HTTP/Text Browser (boot_gui=1)
│   │   ├── imgview.dels                # BMP/PPM Image Viewer (1x/2x/4x zoom)
│   │   ├── player.dels                 # Chiptune (.mel) & AC97 (.wav) Music Player
│   │   └── wm.dels                     # Double-buffered Compositor + WM ELF launcher
│   ├── net/
│   │   ├── firewall.dels               # Packet Firewall (16 rules, default policy, drop log)
│   │   ├── net.dels                    # Ethernet II, ARP cache, IPv4 routing, ICMP, UDP
│   │   ├── dns.dels                    # DNS resolver (10.0.2.3:53, CNAME + 0xC0 compression)
│   │   └── tcp.dels                    # Minimal TCP state machine + HTTP/1.0 GET client
│   ├── sched/
│   │   ├── spinlock.dels               # IRQ-safe & SMP SpinLock (atomics + fences + CpuRelax)
│   │   ├── sched.dels                  # SMP TCBs, FPU/SSE FXSAVE/FXRSTOR, per-process FDs, sbrk, reap
│   │   └── syscall.dels                # int 0x80 dispatcher (syscalls 1..39, WNOHANG)
│   ├── shell/
│   │   └── shell.dels                  # Interactive safira> shell (43 commands, cwd, | and >)
│   └── kernel.dels                     # kmain, Phase 4–43 self-tests, and DelSafePanic
├── user/
│   ├── hello.s                         # Ring 3 assembly ELF64 demo (.text/.rodata/.bss)
│   ├── crt0.s                          # Startup stub + int 0x80 (1..39) + SSE/Float64 helpers
│   ├── user.ld                         # User linker script (base 0x40000000)
│   ├── libuser.dels                    # Ring 3 syscall wrappers (1..39, WNOHANG) + DelSafePanic
│   ├── fib.dels                        # DelSafe userland Fibonacci demo (fib(10) = 55)
│   ├── shell_user.dels                 # Mini interactive Ring 3 shell
│   ├── pipe_prod.dels                  # IPC pipe producer demo
│   ├── pipe_cons.dels                  # IPC pipe consumer demo
│   ├── edit.dels                       # Full-screen Ring 3 visual editor (Ctrl+S / Ctrl+Q)
│   ├── delscc.dels                     # Native DelSafe v0.7.0 -> ELF64/.sobj compiler (24 KB)
│   ├── sasm.dels                       # 2-pass Intel x86_64 assembler (ELF64 / .sobj)
│   ├── slink.dels                      # .sobj linker (DelSafe <-> ASM bidirectional calls)
│   ├── snake.dels                      # Interactive graphical Snake (PC Speaker SFX)
│   ├── gfx_demo.dels                   # Ring 3 graphics demo (SYS_FB_INFO / SYS_FB_BLIT)
│   ├── posix_demo.dels                 # Ring 3 POSIX demo (sbrk, open/read/write/stat, spawn/waitpid)
│   ├── fpu_demo.dels                   # Ring 3 SSE/Float64 + FXSAVE/FXRSTOR isolation test
│   └── top.dels                        # Ring 3 live system monitor (SYS_SYSINFO)
├── initrd/                             # Assets, native Ring 3 apps, .svc units, repo.db
│   ├── demo.dels · asm_demo.dels · vfs_demo.dels · mix.dels · math.s · hello_asm.s
│   ├── safira_web.dels · safira_fw.dels · safira_av.dels · sim_sample.dels
│   ├── calc_app.dels · notes_app.dels · media_app.dels · taskmgr_app.dels
│   ├── spkg.dels · repo.db             # pacman-style package manager & 9-package catalog
│   ├── safirad.dels · svcctl.dels · heartbeat.dels · heartbeat.svc · crash_svc.svc
│   ├── logo.bmp · pattern.ppm · safira.mel · scale.mel · chime.wav
│   ├── motd.txt
│   ├── readme.txt
│   └── version.txt
├── generated/                          # DelSafe-generated Pascal units (versioned)
├── generated_c/                        # DelSafe-generated C99 sources/headers (versioned)
├── tests/
│   └── expected_serial.log             # Serial output baseline for automated QEMU regression
├── scripts/
│   ├── build.ps1 · build.sh            # Full dual-backend pipeline (Windows / Linux / macOS)
│   └── run.ps1 · run.sh                # Interactive QEMU (-smp 2, VirtIO, AC97) or 2-boot test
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
| **Architecture / SMP** | `ports`, `gdt`, `pic`, `idt`, `isr.s`, `acpi`, `apic`, `ap_trampoline.s` | `packed record`, `extern asm`, `export extern c`, `@align(16)`, `@noreturn`, MSR/`GS_BASE`, IPIs |
| **Drivers / GUI** | `fb`, `font8x16.s`, `wm`, `console`, `serial`, `pit`, `keyboard`, `mouse`, `pci`, `ata`, `virtio`, `e1000` | `VolatileRead`/`VolatileWrite`, `unsafe`, `SpinLock`, `require` contracts, DMA rings |
| **Memory** | `multiboot`, `pmm`, `heap`, `vmm` | `OffsetOf`, `SizeOf`, `@align(4096)`, `BitTest`/`BitSet`/`BitClear`, `union` + bitfields, `CR3` |
| **FS / Loader** | `vfs`, `tarfs`, `diskfs`, `elf64` | `extern c function` pointers in `packed record`, `Span<T>`, `Default(array[N] of T)` |
| **IPC / Network** | `pipe`, `net`, `dns`, `tcp` | Big-endian `packed record` headers, RFC 1071/768/793 checksums, `SpinLock` ring buffers |
| **Scheduling / Syscalls** | `spinlock`, `sched`, `syscall` | `Atomic*`, `MemoryFence`, `CpuRelax`, `FXSAVE`/`FXRSTOR`, per-process FDs, `sbrk` |
| **Shell / Entry / User** | `shell`, `kernel`, `user/*` | `Span<UInt8>`/`SubSpan`, `@cfg(freestanding)`, `Assert` -> `DelSafePanic`, Ring 3 `.dels` |

---

## Prerequisites & Toolchain

Verified environment on Windows (PowerShell + MSYS2 UCRT64):

| Tool | Purpose | Verified Version |
| :--- | :--- | :--- |
| **DelSafe (`delsafec`)** | Check, lint, and transpile `.dels` -> Pascal/C99 | `0.7.0` (`windows-x86_64`) |
| **Free Pascal (`ppcx64`)** | Bare-metal compilation for the Pascal backend | `3.2.2` |
| **Clang (`clang`)** *(or `x86_64-elf-gcc`)* | Bare-metal compilation for the C99 backend (`--target=x86_64-none-elf`) | `23.1.8` (MSYS2 UCRT64) |
| **GNU Cross Binutils** | `x86_64-elf-as`, `x86_64-elf-ld`, `x86_64-elf-objcopy` | MSYS2 UCRT64 |
| **QEMU** | `qemu-system-x86_64` emulation (`-smp 2`, IDE, VirtIO, E1000e, BGA) | `11.2.0` (MSYS2 UCRT64) |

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

Verified v5.0.0 artifacts:
- **Pascal backend:** `build\kernel.elf` (**689,968 bytes**) + `build\initrd.tar` (**926,720 bytes**). *(Emits only the expected FPC 3.2.2 16-byte `.bss` alignment warning on `PmmBitmapStorage`, already handled dynamically in `pmm.dels`.)*
- **C99 backend:** `build\kernel.elf` (**407,000 bytes**) + `build\initrd.tar` (**494,592 bytes**), zero errors and zero warnings.

### 3. Run in QEMU and Verify Regression
```powershell
# Interactive run (640x480x32 framebuffer + mouse + serial, -smp 2, VirtIO-Blk):
.\scripts\run.ps1

# Automated headless test (2-boot SafiraFS v2 persistence + full Phase 1–27 regression):
.\scripts\run.ps1 -Test
```

Expected output when passing:
```text
[PASS] Serial output matches expected baseline (Boot #1 + DiskFS persistence + Boot #2).
```

### Linux & macOS (Bash)

Portable Bash equivalents (`scripts/build.sh` and `scripts/run.sh`) support both **Linux** (including native `x86_64` binutils fallback) and **macOS** (Intel & Apple Silicon via `x86_64-elf-binutils` + `clang`).

```bash
# Debian / Ubuntu
sudo apt install binutils gcc clang qemu-system-x86 python3
# (optional for Pascal backend: sudo apt install fpc)

# macOS (Homebrew)
brew install x86_64-elf-binutils llvm qemu
# (ensure `delsafec` is built and available in PATH, or set DELSAFEC_BIN)

chmod +x scripts/build.sh scripts/run.sh

# Build with C99 backend (recommended on macOS/Linux) or Pascal backend
./scripts/build.sh --backend=c
# ./scripts/build.sh --backend=pascal

# Run automated 2-boot regression test
./scripts/run.sh --test

# Launch interactively in QEMU
./scripts/run.sh
```

---

## Interactive Shell (`safira>`) & Syscalls (`int 0x80`)

### Shell Commands (43 total — supports `|` and `>`)

| Command | Description |
| :--- | :--- |
| `help` | List supported commands |
| `mem` | Show PMM (4 KB), Heap, and VMM (`cr3` and mapped pages) statistics |
| `tasks` | Show current task, switch counters, and active TCBs (`state`, `ticks`, `cpu`) |
| `uptime` | Show elapsed time and PIT ticks (100 Hz) |
| `ls` | List direct children of the current directory (`[DIR]` prefix for directories) |
| `cat <file>` | Display a VFS file (or stdin when piped; supports `\|` and `>`) |
| `pwd` | Print the current working directory |
| `cd <dir>` | Change the current working directory (`/`, `.`, `..`, relative paths) |
| `mkdir <dir>` | Create a subdirectory on persistent `SafiraFS v2` |
| `mv <old> <new>` | Rename or move a file/directory on `SafiraFS v2` |
| `wc [file]` | Count lines, words, and bytes (from file or piped stdin) |
| `user` | Run the embedded Ring 3 demo task via `int 0x80` |
| `exec <elf> [args]` | Load and execute an ELF64 binary from VFS in Ring 3 |
| `execbg <elf> [args]` | Spawn an ELF64 binary from VFS in the background (Ring 3) |
| `edit <file>` | Open a file in the full-screen Ring 3 editor (`Ctrl+S` save, `Ctrl+Q` quit) |
| `compile <s> [out]` | Compile DelSafe `v0.7.0` source to native ELF64 or `.sobj` (`delscc.elf`) |
| `sasm <s> [out]` | Assemble Intel x86_64 `.s` source to ELF64 or `.sobj` (`sasm.elf`) |
| `slink <o...> <e>` | Link `.sobj` object files into a Ring 3 ELF64 (`slink.elf`) |
| `beep [hz] [ms]` | Play a PC Speaker tone (`0` silences, default `440 120`) |
| `play <file.wav>` | Play a PCM `.wav` file via Intel AC97 DMA (or `play stop`) |
| `fw [cmd]` | Kernel packet firewall (`status`/`on`/`off`/`clear`/`deny-icmp`/`deny-http`) |
| `spkg <flags> [p]` | `pacman`-style package manager (`-Sy`/`-Ss`/`-S`/`-Q`/`-Qi`/`-V`/`-R`) |
| `svcctl <cmd> [n]` | Service manager (`list`/`status`/`start`/`stop`/`restart`/`logs`/`boot`/`tick`/`stop-all`) |
| `write <f> <txt>` | Create or overwrite a file on persistent `SafiraFS v2` (`build/disk.img`) |
| `rm <file>` | Remove a file or empty directory from `SafiraFS v2` (TarFS stays read-only) |
| `lspci` | List enumerated PCI devices on Bus 0 |
| `virtio` | Display VirtIO-Blk DMA, VirtIO-Net & AHCI probe, and FPU/SSE switch count |
| `netinfo` | Display E1000 MAC, IP (`10.0.2.15`), GW (`10.0.2.2`), DNS (`10.0.2.3`), and TX/RX stats |
| `ping <ip>` | Send 3 ICMP Echo requests (default: `10.0.2.2`) |
| `nslookup <host>` | Resolve a domain name to IPv4 via DNS (`10.0.2.3:53`) over UDP |
| `httpget <host> [p]` | Fetch an HTTP/1.0 response over TCP port 80 (default path: `/`) |
| `cpuinfo` | Display ACPI, Local APIC/IOAPIC routing, SMP cores, and per-CPU counters |
| `stress` | Run 2 SMP worker tasks across online CPU cores and report execution stats |
| `fbinfo` | Display BGA `640x480x32` LFB, font, back buffer, and double-buffering state |
| `gui` | Launch Safira v5.0 Desktop (Services, `spkg`, Ring 3 Apps, Security Lab, Browser, Multimedia, IDE, Control Panel) |
| `date` | Show current CMOS RTC date and time (UTC offset) |
| `cal [m] [y]` | Print a Gregorian calendar month (default: current month) |
| `tz [off]` | View or set UTC timezone offset (`-12..+14`) |
| `mouse` | Display PS/2 mouse status, X/Y cursor coordinates, buttons, and packet count |
| `clear` | Clear the console (linear framebuffer or VGA `80x25` fallback) |
| `test` | Run a live allocation/R-W/free self-check on PMM and Heap |
| `reboot` | Reboot the virtual machine via the 8042 controller |
| `shutdown` / `poweroff` | Power off the virtual machine via ACPI S5 (`PM1a`, `0x0604`, `0xB004`, `0x4004`) |

### Available Syscalls (`int 0x80`, 39 total)

| `rax` | Name | Summary |
| :--- | :--- | :--- |
| `1`–`6` | `SYS_WRITE`, `SYS_YIELD`, `SYS_EXIT`, `SYS_GETPID`, `SYS_UPTIME`, `SYS_READ` | Core console I/O, scheduling, PID, and 100 Hz uptime |
| `7`–`11` | `SYS_SLEEP`, `SYS_PIPE`, `SYS_READ_FD`, `SYS_WRITE_FD`, `SYS_CLOSE_FD` | Sleep, IPC pipes, and console/file/pipe FD operations |
| `12`–`15` | `SYS_GET_ARGS`, `SYS_FILE_READ`, `SYS_FILE_WRITE`, `SYS_CONSOLE_CTRL` | Ring 3 CLI args, VFS file R/W (`32 KB` max), and full-screen console control |
| `16`–`17` | `SYS_FB_INFO`, `SYS_FB_BLIT` | Query framebuffer geometry and blit validated pixel rects from Ring 3 |
| `18`–`22` | `SYS_OPEN`, `SYS_STAT`, `SYS_WAITPID`, `SYS_SPAWN`, `SYS_SBRK` | POSIX-style FDs, spawn/waitpid (`WNOHANG = $80000000` in bit 31), and dynamic heap |
| `23`–`25` | `SYS_SYSINFO`, `SYS_TIME`, `SYS_BEEP` | Kernel telemetry, CMOS RTC time, and PC Speaker tone playback |
| `26`–`29` | `SYS_READDIR`, `SYS_UNLINK`, `SYS_RENAME`, `SYS_MKDIR` | Real VFS directory enumeration, deletion, rename, and mkdir |
| `30`–`33` | `SYS_FW_CTL`, `SYS_NET_DNS`, `SYS_NET_PING`, `SYS_NET_TCP` | Kernel packet firewall control and Ring 3 DNS / ICMP / TCP HTTP |
| `34`–`37` | `SYS_MOUSE_STATE`, `SYS_FB_DRAW`, `SYS_KEY_POLL`, `SYS_AUDIO_PLAY` | Ring 3 GUI/Mouse/Keyboard/AC97 audio SDK (`32 KB` `.wav`) |
| `38`–`39` | `SYS_PROC_LIST`, `SYS_KILL` | Live process table enumeration and safe Ring 3 task termination |

See [`doc/05_SYSCALLS_AND_SHELL_REFERENCE.md`](doc/05_SYSCALLS_AND_SHELL_REFERENCE.md) for the full ABI specification, every argument register, and all Ring 3 userland programs.

---

## Documentation

| Document | Description |
| :--- | :--- |
| [`doc/00_BEGINNER_GUIDE_AND_CODE_TOUR.md`](doc/00_BEGINNER_GUIDE_AND_CODE_TOUR.md) | **Start here if you're new to OS dev:** plain-English boot story, glossary, reading order, complete v2.0 file-by-file map, and 4 execution walkthroughs |
| [`doc/01_OS_THEORY.md`](doc/01_OS_THEORY.md) | Operating Systems theory from silicon to v2.0 (modes, Rings, paging, IRQs, IPC, disk, networking, SMP/IOAPIC, GUI, POSIX FDs, VirtIO DMA, FPU/SSE) |
| [`doc/02_SAFIRA_ARCHITECTURE_PHASE1.md`](doc/02_SAFIRA_ARCHITECTURE_PHASE1.md) | Foundation details (Phase 1): Multiboot 1 boot, `system.pas`, ELF32 wrapper, and initial drivers |
| [`doc/03_EXPERIMENTS_AND_STUDY_GUIDE.md`](doc/03_EXPERIMENTS_AND_STUDY_GUIDE.md) | 10 hands-on labs (framebuffer, shell cmd, InitRD, ELF64, `objdump`, DelSafe userland, SMP/ping, `edit`+`compile`, GUI/pipelines, Internet/`stress`/`shutdown`) |
| [`doc/04_COMPLETE_ARCHITECTURE_V1.md`](doc/04_COMPLETE_ARCHITECTURE_V1.md) | Full v2.0 technical reference (boot, memory map, GDT/4-TSS/IDT, PMM/Heap/VMM, SMP+FPU, SafiraFS v2, Net/DNS/TCP, GUI/Mouse, VirtIO/AHCI) |
| [`doc/05_SYSCALLS_AND_SHELL_REFERENCE.md`](doc/05_SYSCALLS_AND_SHELL_REFERENCE.md) | Complete `int 0x80` syscall ABI (`1..39`), all userland programs, and reference for all **43 shell commands** |
| [`ROADMAP.md`](ROADMAP.md) | Full development roadmap (all **43/43 phases completed**) and DelSafe compiler integration |
| [`CHANGELOG.md`](CHANGELOG.md) | Release and change history (`v0.9.0` through `v5.0.0`) |
| [`CONTRIBUTING.md`](CONTRIBUTING.md) | Contribution guidelines, conventions, and dual-backend verification checklist |

---

## Roadmap Summary (All 43/43 Phases Completed)

- **Phases 1–10:** 64-bit boot, dual-backend Pascal/C99 parity, GDT/IDT/PIC/PIT/PS2, PMM/Heap/VMM, SpinLock/Scheduler, interactive shell, VFS/TarFS, TSS/Ring 3/syscalls, and ELF64 loader (`hello.elf`).
- **Phases 11–15:** Per-process `CR3` + DelSafe userland, sleep/block + IPC pipes, PCI/ATA PIO + SafiraFS v1, E1000e + ARP/IPv4/ICMP, ACPI/APIC/SMP + BGA `640x480x32` linear framebuffer.
- **Phase 16 (`v1.6.0`):** Self-contained development — `edit.elf` visual editor and `delscc.elf` native Mini-DelSafe → x86_64 ELF64 compiler.
- **Phase 17 (`v1.7.0`):** Real Internet access — gateway routing (`10.0.2.2`), UDP, DNS (`10.0.2.3`, `nslookup`), and minimal TCP/HTTP (`httpget`).
- **Phase 18 (`v1.8.0`):** True multi-core SMP scheduling — per-CPU TSS/`IA32_GS_BASE`/LAPIC timers, IOAPIC routing, IPIs/TLB shootdown, `stress`, and ACPI S5 `shutdown`/`poweroff`.
- **Phase 19 (`v1.9.0`):** PS/2 mouse (`IRQ 12`), RAM double buffering, Safira Window Compositor (`gui`), and `SYS_FB_INFO`/`SYS_FB_BLIT` (`gfx_demo.elf`).
- **Phase 20 (`v1.10.0`):** Hierarchical `SafiraFS v2` (subdirs, 32 KB/file, 8-slot sector cache), per-process FDs, `SYS_OPEN`/`STAT`/`WAITPID`/`SPAWN`/`SBRK` (`posix_demo.elf`), `pwd`/`cd`/`mkdir`/`mv`/`wc`, `|`, and `>`.
- **Phase 21 (`v2.0.0`):** Legacy `VirtIO-Blk` DMA + `VirtIO-Net`/AHCI probing (`virtio`), `FXSAVE`/`FXRSTOR` FPU/SSE context switching (`fpu_demo.elf`), `SYS_SYSINFO`, and `top.elf`.

### Completed v3.0 Desktop OS Milestones (Phases 22–27)

See [`ROADMAP.md`](ROADMAP.md) for full checklists:
- **Phase 22 (`v2.1.0`):** Console scrollback buffer (`PageUp`/`PageDown`, `Shift+Up`/`Shift+Down`, 200 lines) and 16-entry shell command history (`Up`/`Down`).
- **Phase 23 (`v2.2.0`):** Window Manager v2 — clickable Minimize (`_`), Maximize/Restore (`[]`), and Close (`X`) buttons, compact taskbar restore tabs, Start Menu with Reboot/Shutdown power controls, and desktop shortcut icons.
- **Phase 24 (`v2.3.0`):** Real interactive GUI terminal window wired to `ShellExecuteLine` (`33` commands, `|`, `>`, Ring 3 stdout capture), clickable vertical scrollbar, `PageUp`/`PageDown` scrollback, and `Up`/`Down` command history.
- **Phase 25 (`v2.4.0`):** GUI File Manager (`+Dir`, `+File`, `Open` in IDE/Terminal, `Del` to `/trash`) and Recycle Bin (`Restore`, `Empty Trash`) on `SafiraFS v2`.
- **Phase 26 (`v2.5.0`):** Self-hosted **DelSafe Graphical IDE** (syntax highlighting, line numbers, mouse cursor placement, New/Open/Save/Compile/Run/Build&Run, integrated `delscc.elf` + Ring 3 output pane).
- **Phase 27 (`v3.0.0`):** Tabbed **Control Panel** (live `Sapphire`/`Emerald`/`Obsidian` themes, grid toggle, dynamic `640x480x32`/`800x600x32` BGA mode, System & CPU, Storage & Devices, Network, Power) and v3.0 documentation.

### Completed v3.1 → v5.0.0 Milestones (Phases 28–43)

See [`ROADMAP.md`](ROADMAP.md) and [`CHANGELOG.md`](CHANGELOG.md) for full checklists:
- **Phase 28 (`v3.1.0`):** CMOS RTC hardware clock (`src/drivers/rtc.dels`), `date`/`cal`/`tz`, `SYS_TIME (24)`, live taskbar clock, and Calendar window.
- **Phase 29 (`v3.2.0`):** Persistent `sys/config.ini`, system clipboard (`src/gui/clipboard.dels`, `Ctrl+C`/`X`/`V`), and right-click context menus.
- **Phase 30 (`v3.3.0`):** GUI utilities — Calculator (`calc.dels`), Task Manager (`taskmgr.dels`), and persistent Notes (`notes.dels`).
- **Phase 31 (`v3.4.0`):** Native compiler v2 (`user/delscc.dels`): functions, 1D arrays, `for`/`downto`, `if`/`else if`, syscalls, and inline x86_64 `asm ... end asm;`.
- **Phase 32 (`v3.5.0`):** Native toolchain — strict DelSafe `v0.7.0` `delscc.elf`, 2-pass Intel assembler `sasm.elf`, `.sobj` linker `slink.elf`, and bidirectional `DelSafe <-> ASM` calls.
- **Phase 33 (`v3.6.0`):** IRQ-driven PC Speaker (`src/drivers/speaker.dels`), `beep`, `SYS_BEEP (25)`, and Ring 3 graphical `snake.elf`.
- **Phase 34 (`v4.0.0`):** Graphical HTTP/Text Browser (`src/gui/browser.dels`) and persistent `boot_gui=1` auto-boot.
- **Phase 35 (`v4.1.0`):** BMP/PPM Image Viewer (`src/gui/imgview.dels`) and Chiptune `.mel` Music Player (`src/gui/player.dels`).
- **Phase 36 (`v4.2.0`):** Intel **AC97 PCI DMA** audio driver (`src/drivers/ac97.dels`), `play <file.wav>`, and `.wav` playback in Music Player / File Manager.
- **Phase 37 (`v4.3.0`):** `delscc.elf` v3 (`16 KB` -> `24 KB`, byte arrays, `const`, `StrPtr`, `break`/`continue`) and VFS syscalls `26..29` (`vfs_demo.dels`).
- **Phase 38 (`v4.4.0`):** Kernel Packet Firewall (`src/net/firewall.dels`, 49th module), Ring 3 net/fw syscalls `30..33`, `fw` command, and `safira_fw.dels`.
- **Phase 39 (`v4.5.0`):** Ring 3 GUI/Mouse/Keyboard/Audio SDK syscalls `34..37` and native graphical `safira_web.dels` browser.
- **Phase 40 (`v4.6.0`):** Native Security Lab — contained `sim_sample.dels`, `safira_av.dels` (baseline/scan/clean/vaccinate/quarantine/`--gui`), and `safira_fw.dels --gui`.
- **Phase 41 (`v4.7.0`):** Process syscalls `38..39`, migrated Ring 3 desktop apps (`calc_app`, `notes_app`, `media_app`, `taskmgr_app`), and Desktop ELF Launcher (`WmLaunchElf`).
- **Phase 42 (`v4.8.0`):** `pacman`-style package manager **`spkg.elf`** (`-Sy`/`-Ss`/`-S`/`-Q`/`-Qi`/`-V`/`-R`, `depends=`, FNV-1a verification, `initrd/repo.db`).
- **Phase 43 (`v5.0.0`):** `systemd`-style Service Manager (**`safirad.elf`** & **`svcctl.elf`**), non-blocking `SYS_WAITPID` (`WNOHANG`), declarative `.svc` units, dependency-ordered boot, auto-restart, `sys/service.log`, `heartbeat.dels`, and `svcctl` shell command.

---

## License

Licensed under the **MIT License** — see [`LICENSE`](LICENSE).
