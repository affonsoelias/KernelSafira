# Changelog

All notable changes to **Kernel Safira** are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versioning follows [Semantic Versioning](https://semver.org/lang/en/).

## [Unreleased]

### Documentation
- Added [`doc/00_BEGINNER_GUIDE_AND_CODE_TOUR.md`](doc/00_BEGINNER_GUIDE_AND_CODE_TOUR.md): beginner-friendly boot story, plain-English glossary, 5-stage reading order, complete file-by-file tour (every source, userland, asset, script, and test file), and 3 end-to-end ASCII execution walkthroughs.
- Updated `README.md`, `ROADMAP.md`, `doc/01_OS_THEORY.md`, `doc/03_EXPERIMENTS_AND_STUDY_GUIDE.md`, `doc/04_COMPLETE_ARCHITECTURE_V1.md`, and `doc/05_SYSCALLS_AND_SHELL_REFERENCE.md` to v1.5 (all 15 phases, 19 shell commands, 11 syscalls).

## [1.5.0] — Phases 11 to 15 (All Roadmap Phases Completed)

### Added
- **Phase 11 (Per-Process `CR3` & DelSafe Userland):** isolated per-process `PML4`/`CR3` spaces (`src/mm/vmm.dels`, `src/sched/sched.dels`, `src/fs/elf64.dels`), freestanding DelSafe userland (`user/crt0.s`, `user/libuser.dels`, `user/fib.dels`, `user/shell_user.dels`), and `SYS_UPTIME (5)` / `SYS_READ (6)`.
- **Phase 12 (Sleep/Blocking & IPC Pipes):** `TASK_SLEEPING` / `TASK_BLOCKED` states, shared 256 B IPC pipes (`src/ipc/pipe.dels`), `SYS_SLEEP (7)`..`SYS_CLOSE_FD (11)` with `rip -= 2` retry on block, `execbg <elf>`, and `user/pipe_prod.dels` / `user/pipe_cons.dels`.
- **Phase 13 (PCI, ATA PIO & Persistent SafiraFS):** 16/32-bit port I/O, Bus 0 PCI scanner (`src/drivers/pci.dels`), Primary Master ATA PIO (`src/drivers/ata.dels`), writable VFS hooks, persistent **SafiraFS** (`src/fs/diskfs.dels`, magic `SAFF`), `write`/`rm`/`lspci` commands, and 2-boot persistence tests in `scripts/run.ps1 -Test`.
- **Phase 14 (Bare-Metal Networking):** Intel E1000e/E1000 NIC driver (`src/drivers/e1000.dels`), Ethernet II / ARP / IPv4 / ICMP stack (`src/net/net.dels`), `netinfo` and `ping <ip>` commands, verified live against QEMU SLIRP (`10.0.2.2`, `-nic user,model=e1000e`).
- **Phase 15 (ACPI, APIC/SMP & Linear Framebuffer):** shared `[3 GB .. 4 GB)` MMIO PD (`PDPT0[3]`), ACPI `RSDP`/`RSDT`/`MADT` parser (`src/arch/acpi.dels`), `INIT-SIPI-SIPI` AP trampoline (`src/arch/ap_trampoline.s`), Local APIC/IOAPIC & multi-core `SpinLock` verification (`src/arch/apic.dels` under `qemu -smp 2`), Bochs VBE `640x480x32` linear framebuffer (`src/drivers/fb.dels`), `8x16` bitmap font (`src/drivers/font8x16.s`), unified console integration (`src/drivers/console.dels`), and `cpuinfo`/`fbinfo` commands.

### Verified
- `delsafec check` & `delsafec lint src\kernel.dels`: `0 errors`, `1 clean` (all earlier DelSafe workarounds removed after upstream compiler fixes).
- `build.ps1 -Backend pascal` + `run.ps1 -Test`: `build/kernel.elf` (`248,228 bytes`), `build/initrd.tar` (`144,384 bytes`) — `[PASS]` (2-boot persistence + `-smp 2`).
- `build.ps1 -Backend c` + `run.ps1 -Test`: `build/kernel.elf` (`105,852 bytes`), `build/initrd.tar` (`56,832 bytes`) — `[PASS]` (2-boot persistence + `-smp 2`).

### Changed
- Migrated external ABI syntax from `cdecl` / `export cdecl` to `extern c` / `export extern c` (DelSafe `v0.6.0` / Phase 89, commit `d798d49`) across `src/arch/idt.dels`, `src/fs/tarfs.dels`, `src/fs/vfs.dels`, `src/kernel.dels`, `src/sched/sched.dels`, and `src/shell/shell.dels`.
- Translated the entire repository (documentation, doc filenames, code comments, runtime messages, scripts, `initrd/motd.txt`, `initrd/readme.txt`, and `tests/expected_serial.log`) to English for GitHub publication.
- Bumped `delsafe.json` version from `0.2.0` to `1.0.0`.
- Updated `.gitignore` with common OS and editor ignore rules.

### Documentation (v1.0 prep)
- Rewrote `README.md` in English for GitHub (badges, architecture diagram, module matrix, commands, syscalls, and dual-backend guide).
- Added `LICENSE` (MIT), `CHANGELOG.md`, `CONTRIBUTING.md`, and `ROADMAP.md` (replacing `PLANO_SAFIRA.md`).
- Translated and modernized `doc/01_OS_THEORY.md`, `doc/02_SAFIRA_ARCHITECTURE_PHASE1.md`, `doc/03_EXPERIMENTS_AND_STUDY_GUIDE.md`, `doc/04_COMPLETE_ARCHITECTURE_V1.md`, and `doc/05_SYSCALLS_AND_SHELL_REFERENCE.md`.

## [1.0.0] — Commit `9751904`

### Added (Phase 10 — ELF64 Loader in Ring 3)
- ELF64 loader in `src/fs/elf64.dels` (`Elf64Ehdr`, `Elf64Phdr`, `Elf64VerifyLayout`, `Elf64SpawnFromVfs`) supporting `PT_LOAD`, user address-range validation, `.bss` zeroing, and full rollback on error.
- Real x86_64 user-mode program (`user/hello.s` and `user/user.ld`, base `0x40000000`) verifying zeroed `.bss` and exercising `SYS_GETPID`, `SYS_WRITE`, `SYS_YIELD`, and `SYS_EXIT(77)`.
- Automatic packing of `build/hello.elf` into `build/initrd.tar` in `scripts/build.ps1`.
- Multi-page user memory tracking in `src/sched/sched.dels` (`TaskSpawnUserMapped`, `userVirtPages`/`userPhysPages`, stack at `0x40040000`, and cleanup in `SchedReapFinished`).
- `exec <elf>` command in `src/shell/shell.dels` and automated self-tests in `src/kernel.dels`.
- Planned Phases 11–15 roadmap.

### Verified
- `build.ps1 -Backend pascal`: `build/kernel.elf` (`151,380 bytes`) — `[PASS]` in QEMU.
- `build.ps1 -Backend c`: `build/kernel.elf` (`58,508 bytes`) — `[PASS]` in QEMU.

## [0.9.0] — Commit `6a8973a`

### Added (Phases 1 to 9 — Foundation through Ring 3 and Syscalls)
- **Phase 1:** Multiboot 1 boot and transition to 64-bit Long Mode (`src/boot/boot.s`, `src/boot/linker.ld`), minimal bare-metal `src/rtl/system.pas`, and initial DelSafe drivers (`ports.dels`, `serial.dels`, `console.dels`, `kernel.dels`).
- **Phase 1.5:** Full bare-metal C99 backend parity (`scripts/build.ps1 -Backend c`, `generated_c/`).
- **Phase 2:** Hardware VGA cursor (`0x3D4`/`0x3D5`), `\r`/`\b`/`\t`, auto-scroll, and decimal printing in console and serial.
- **Phase 3:** 64-bit GDT (`src/arch/gdt.dels`), IDT with 48 ISR stubs (`src/arch/idt.dels`, `src/arch/isr.s`), PIC 8259A (`src/arch/pic.dels`), PIT 8254 at 100 Hz (`src/drivers/pit.dels`), and PS/2 Set 1 keyboard (`src/drivers/keyboard.dels`).
- **Phase 4:** Multiboot 1 parser (`src/mm/multiboot.dels`), 4 KB bitmap PMM protecting `_kernel_end`/Multiboot (`src/mm/pmm.dels`), and dynamic heap `GetMem`/`FreeMem` with coalescing (`src/mm/heap.dels`).
- **Phase 5:** IRQ-safe freestanding `SpinLock` with atomics and fences (`src/sched/spinlock.dels`), TCBs, and cooperative (`int 0x30`) + preemptive (`IRQ 0`, `SCHED_QUANTUM = 2`) scheduler (`src/sched/sched.dels`).
- **Phase 6:** IRQ-safe keyboard ring buffer, serial RX support, and dedicated interactive shell task (`src/shell/shell.dels`, zero-copy `Span<UInt8>` parsing).
- **Phase 7:** 4 KB VMM (`src/mm/vmm.dels`) with `PteBits`/`PteEntry` (`union` + bitfields), page `0x0` NULL guard, and `#PF` handler reading `CR2`.
- **Phase 8:** VFS layer (`src/fs/vfs.dels`) and 512 B POSIX USTAR TarFS InitRD reader (`src/fs/tarfs.dels`), plus `ls` and `cat <file>` commands.
- **Phase 9:** 64-bit TSS (dynamic `rsp0`), user segments (`0x1B`/`0x23`), real Ring 3 entry via `iretq`, `int 0x80` gate (`DPL=3`), syscall dispatcher (`src/sched/syscall.dels`), and `user` command.
