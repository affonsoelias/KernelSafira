<p align="center">
  <img src="docs/assets/logo.png" alt="Kernel Safira Logo" width="260" />
</p>

<h1 align="center">Kernel Safira (x86_64)</h1>

<p align="center">
  <img src="https://img.shields.io/badge/arch-x86__64%20bare--metal-blue" alt="Architecture" />
  <img src="https://img.shields.io/badge/language-DelSafe%20v0.7.0%20%2B%20GAS%20Intel-purple" alt="Language" />
  <img src="https://img.shields.io/badge/backends-Free%20Pascal%203.2.2%20%7C%20Clang%20C99-success" alt="Backends" />
  <img src="https://img.shields.io/badge/tested%20on-QEMU%2011.2.0-orange" alt="Emulation" />
  <img src="https://img.shields.io/badge/version-v6.3.0%20(53%2F53%20Phases)-brightgreen" alt="Version" />
  <img src="https://img.shields.io/badge/license-MIT-green" alt="License" />
</p>

**Kernel Safira** is an educational, self-contained **x86_64** operating system kernel (Ring 0) and **Cyber Range / Reverse-Engineering Laboratory** written in **DelSafe `v0.7.0`** and **GAS Intel Assembly**. The exact same `.dels` codebase compiles unchanged on two *freestanding* backends (zero `libc`, zero host RTL):
- **Free Pascal `3.2.2` (`ppcx64`)** with a minimal [`src/rtl/system.pas`](src/rtl/system.pas) unit
- **Bare-Metal Clang C99 (`clang --target=x86_64-none-elf`)**

Inspired by the clarity of [Toro Kernel](https://github.com/torokernel/torokernel), Safira is also a real-world systems programming testbed for DelSafe (`packed record`, `union` bitfields, `VolatileRead`/`VolatileWrite`, atomics, `Span<T>`, `extern c`, `extern asm`, `@noreturn`, `@align`, `@cfg(freestanding)`, and `require`/`ensure` contracts lowered to `DelSafePanic`).

> **New here?** Start at the [Documentation Hub (`docs/README.md`)](docs/README.md) or jump straight into [Getting Started](docs/guide/getting-started.md) for a plain-English boot walkthrough and glossary.

---

## Highlights (`v6.3.0` — `53 / 53` Phases)

- **Kernel, Memory & SMP:** Multiboot 1 (`-initrd`, `-append`) -> 64-bit Long Mode, 13-entry GDT + 4 per-CPU TSS descriptors, 4 KB paging (`PMM` bitmap, `Heap` `192 KB`, NULL guard `0x0`, shared MMIO `PDPT0[3]`), `ACPI` (`MADT`/`ISO`/`FADT` + S5 power-off), `INIT-SIPI-SIPI` multi-core boot, `IOAPIC`, per-CPU `IA32_GS_BASE`, LAPIC timers, IPI/TLB shootdowns, `FXSAVE`/`FXRSTOR` FPU/SSE isolation, and `44` validated `int 0x80` syscalls (`WNOHANG` on `SYS_WAITPID`).
- **Desktop GUI, FHS Filesystem & Multimedia:** double-buffered `640x480x32`/`800x600x32` BGA framebuffer, PS/2 keyboard & mouse, CMOS RTC & PC Speaker, Intel AC97 DMA `.wav` audio, **`13` GUI modules** (WM, `128`-line / `8192 B` / `76`-col Terminal, IDE, Files/`/trash`, **Security Suite**, Control Panel, Calendar, Calc, TaskMgr, Notes, Browser, Image Viewer, Player, Clipboard), clean **Unix/FHS root hierarchy (`/bin`, `/etc`, `/media`, `/src`, `/sys`, `/users`)** with transparent VFS search path (`VFS` `128` nodes, `TarFS` `96` files, persistent **`SafiraFS v2`** `32 KB/file` + 8-slot cache), **`sys/assoc.db`**, color badges, **"Open With..."**, and magic-byte **`file`** inspection.
- **Self-Hosted Ring 3 Toolchain & Services:** **`14`** built-in `user/` ELF64 binaries including strict DelSafe `v0.7.0` **`delscc.elf` v3** (`24 KB` source / `32 KB` output, inline ASM, `.sobj`), 2-pass Intel assembler **`sasm.elf`**, `.sobj` linker **`slink.elf`**, `pacman`-style **`spkg.elf`** (**`23`** packages in `etc/repo.db`), and `systemd`-style **`safirad.elf` / `svcctl.elf`** (declarative `.svc` units).
- **Reverse Engineering, Crypto, SOC & Cyber Range:** tabbed **Security & Pentest Suite (`SecLab` icon / Start Menu → `Security Suite`)** uniting **Cutter**, **Firewall**, **Sniffer**, **PortScan/Crypto**, and **SOC/IDS/L3 Router**; plus **`cutter.elf`** + `crackme1`/`2`, **`safira_dbg.elf`** (`#BP`/`#DB`), **`12`-slot passive TCP sockets** (`ownerTid`), `sniffer`/`portscan`/`snc`/`pktcraft`, **`shash.elf`** (`SHA-256`, salt, XOR, `ChaCha20`), **`safira_db.elf`** (`plain` vs. `sha256`), target daemons (`httpd`, `maild`, `honeypot`), Blue Team SOC (`safira_ids` Fail2Ban + `safira_audit`), and **Dual-NIC E1000 L3 IPv4 router/firewall** (`FW_DIR_FWD`) for 1-command **3-VM Red vs. Blue** QEMU labs.

---

## High-Level Architecture

```text
+-----------------------------------------------------------------------------+
|             Userland (Ring 3 / CPL = 3, Isolated per-process CR3)           |
|  14 built-in ELFs: hello · fib · shell_user · pipe_* · edit · delscc v3     |
|  sasm · slink · snake · gfx_demo · posix_demo · fpu_demo · top              |
|  Native delscc apps: spkg (23) · safirad · svcctl · cutter · dbg · shash    |
|  safira_db · snc · sniffer · portscan · pktcraft · httpd · maild · honeypot |
|  safira_ids · safira_audit · safira_web · safira_fw · safira_av             |
+-----------------------------------------------------------------------------+
                    |  int 0x80 (syscalls 1..44) | #DB / #BP (DPL = 3)
                    v
+-----------------------------------------------------------------------------+
|                  Kernel Safira — Modular Monolithic (Ring 0)                |
|  shell (60 cmds) · gui (13, incl. Security Suite) · net (Dual-NIC/L3/TCP-12) |
|  ipc (pipes) · fs (FHS /bin /etc /media /src /sys /users, VFS 128, assoc.db) |
|  sched (SMP, FPU/SSE, #BP/#DB, syscalls 1..44) · mm (Multiboot -append)     |
|  drivers (BGA, VGA, COM1, PIT, RTC, Speaker, AC97, VirtIO, ATA, E1000 x2)   |
|  arch (GDT/4 TSS, IDT, PIC/IOAPIC, ACPI S5, LAPIC/SMP) · boot · system.pas  |
+-----------------------------------------------------------------------------+
                    v
   [ x86_64 Hardware / QEMU (-smp 2, e1000e x2, IDE, VirtIO, AC97, BGA) ]
```

See the full breakdown in [Architecture Overview (`v6.3.0`)](docs/architecture/overview.md).

---

## Quick Start

### Windows (PowerShell + MSYS2 UCRT64)
```powershell
# 1. Build (default: Free Pascal; or pass -Backend c for Clang C99)
.\scripts\build.ps1 -Backend pascal
.\scripts\build.ps1 -Backend c

# 2. Boot interactively (type 'gui' for desktop, 'help' for all 60 commands)
.\scripts\run.ps1

# 3. Run automated 2-boot headless regression test (Boot #1 + DiskFS + Boot #2)
.\scripts\run.ps1 -Test

# 4. Launch 3-VM Red <-> Router/FW <-> Blue Cyber Range
.\scripts\cyberrange.ps1 -HostFwd     # or -DryRun to preview QEMU commands
```

### Linux / macOS (Bash)
```bash
# 1. Build
./scripts/build.sh --backend pascal
./scripts/build.sh --backend c

# 2. Boot interactively or run 2-boot regression test
./scripts/run.sh
./scripts/run.sh --test

# 3. Launch 3-VM Cyber Range
./scripts/cyberrange.sh --hostfwd     # or --dry-run to preview QEMU commands
```

### Verified `v6.3.0` Build Artifacts
| Backend | `build/kernel.elf` | `build/initrd.tar` | Regression Status |
| :--- | ---: | ---: | :--- |
| **Free Pascal `3.2.2`** | `866,212 B` | `1,076,224 B` | `[PASS]` |
| **Clang C99 (`x86_64-none-elf`)** | `515,028 B` | `636,416 B` | `[PASS]` |

---

## Windows Setup (Step-by-Step)

1. **Install MSYS2 (`C:\msys64`)** from https://www.msys2.org/, open **MSYS2 UCRT64**, run `pacman -Syu`, then install:
   ```bash
   pacman -S --needed \
     mingw-w64-ucrt-x86_64-x86_64-elf-binutils \
     mingw-w64-ucrt-x86_64-clang \
     mingw-w64-ucrt-x86_64-qemu
   ```
2. **Install DelSafe (`delsafec >= 0.7.0`)** from https://github.com/affonsoelias/DelSafe and add its `bin/` folder to `PATH`.
3. **Install Free Pascal `3.2.2` (`ppcx64.exe`)** *(optional for C99-only builds)* — default path `C:\lazarus\fpc\3.2.2\bin\x86_64-win64\ppcx64.exe`.
4. **Verify QEMU DLL health:**
   ```powershell
   delsafec doctor --check-dlls=C:\msys64\ucrt64\bin\qemu-system-x86_64.exe
   ```

---

## Documentation Hub

All detailed documentation lives under [`docs/`](docs/README.md) (Diátaxis structure):

| Section | Document | What You'll Find |
| :--- | :--- | :--- |
| **Portal** | [docs/README.md](docs/README.md) | 3 reading tracks (Beginner, Kernel Dev, Cyber Range) |
| **Guide** | [Getting Started](docs/guide/getting-started.md) | Boot story, jargon-free glossary & 4 walkthroughs |
| **Guide** | [Code Tour](docs/guide/code-tour.md) | Complete file-by-file map (`src/`, `user/`, `initrd/`, `scripts/`) |
| **Guide** | [OS Theory](docs/guide/os-theory.md) | Silicon to Cyber Range theory (Sections 1–23) |
| **Architecture** | [Overview (`v6.3.0`)](docs/architecture/overview.md) | Memory map, GDT/IDT, `#BP`/`#DB`, Dual-NIC L3, FHS, `SecSuite`, build pipeline |
| **Architecture** | [Phase 1 History](docs/architecture/phase1-history.md) | Minimal early-boot study case |
| **Reference** | [Syscall ABI (`1..44`)](docs/reference/syscalls.md) | Calling convention, `WNOHANG`, structs & opcodes |
| **Reference** | [Shell, Apps & Packages](docs/reference/shell-and-apps.md) | All `60` shell commands, `sys/assoc.db`, magic badges & `23` `spkg` packages |
| **Reference** | [Toolchain & Services](docs/reference/toolchain.md) | `delscc`, `sasm`, `slink` (`.sobj`), `safirad`/`svcctl` (`.svc`), `spkg` |
| **Labs** | [OS Experiments](docs/labs/os-experiments.md) | 14 hands-on labs (MMIO, shell, Ring 3, RE, crypto, SOC, spoofing) |
| **Labs** | [Cyber Range Guide](docs/labs/cyber-range.md) | 3-VM `Red <-> Router/FW <-> Blue` topology, `-append` & 6 labs |

---

## Roadmap & Project Status

All **`53 / 53` planned phases** (`v0.1` -> `v6.3.0`) are complete and verified on both backends.
- Full checklist & directory tree: [ROADMAP.md](ROADMAP.md)
- Release history: [CHANGELOG.md](CHANGELOG.md)
- How to contribute & run checks: [CONTRIBUTING.md](CONTRIBUTING.md)

## License

Licensed under the [MIT License](LICENSE).
