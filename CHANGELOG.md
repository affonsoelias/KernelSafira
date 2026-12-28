# Changelog

All notable changes to **Kernel Safira** are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versioning follows [Semantic Versioning](https://semver.org/lang/en/).

## [Unreleased]

## [6.3.0] — Phase 53 (Graphical Security & Pentest Suite + GUI Terminal Polish)

### Added
- **Security & Pentest Suite (`src/gui/secsuite.dels`, 50th kernel module / 13th GUI module):** tabbed desktop app (`1:Tools`, `2:Firewall`, `3:Sniffer`, `4:Pentest`, `5:SOC/IDS`) accessible from the **Safira** Start Menu (`Security Suite`) and the Column 2 desktop icon **`SecLab`**.
- **Integrated Controls:** target picker with live `VfsDetectMagic` / extension-mismatch badge, 1-click **Cutter GUI / Info / Disasm**, **Debugger demo**, **Firewall rules & policy** (`Toggle FW`, `Policy`, `+Deny ICMP`, `+Deny HTTP`, `Clear`), **color-coded Sniffer ring** (`TCP`/`UDP`/`ICMP`/`FWD`, `Ping GW`), **8-port TCP scanner** (`22, 23, 25, 80, 110, 443, 2222, 8080`) with open/closed badges, **ICMP TTL=64**, **SHA-256 / ChaCha20**, **L3 Forwarding toggle**, **IDS Scan+Ban**, **Audit**, and **`svcctl`** buttons.
- **Self-Tests & Release Bump (`src/gui/wm.dels`, `src/kernel.dels`, `src/drivers/fb.dels`, `src/shell/shell.dels`, `scripts/build.{ps1,sh}`, `delsafe.json`, `tests/expected_serial.log`):** bumped `WM_MAX_WINDOWS = 16`, added `RunPhase53SelfTests` (zero PMM leaks), marked Phase 53 `[COMPLETED]` in `ROADMAP.md`, and bumped version banners to `v6.3.0`.
- **Cutter GUI Scrollbar, Compiler Output Headroom & `/bin` Shell Routing (`initrd/cutter.dels`, `user/delscc.dels`, `src/shell/shell.dels`):** added a clickable vertical scrollbar (`^`/`v`, proportional thumb, track jump), `Strings` tab scrolling, titlebar offset/item counters, and keyboard shortcuts (`1-4`, `Up/Dn`, `PgUp/PgDn`, `Home/End`, `Esc/Q`) to Mini Cutter; raised `OUT_MAX_BYTES` in `delscc.elf` (`24576 -> 32768 B`); routed all 15 auto-compiled shell apps (`spkg`, `svcctl`, `cutter`, `dbg`, `fw --gui`, and all `ShellRunNativeElf` tools) into `/bin/<app>.elf` on `SafiraFS v2`; and added `fw --gui` to launch `bin/fw.elf`.

### Fixed
- **GUI Terminal Wrap, Buffers & `help` Alignment (`src/gui/wm.dels`, `src/shell/shell.dels`):** raised `WM_TERM_MAX_LINES` (`64 -> 128`), `WmTermOutBuf`/`ShellGuiCapBuf` (`4096 -> 8192 B`), changed `wrapCols` (`44 -> 76`) with an amber `>` overflow indicator on narrow windows, and aligned all 62 lines of `ShellCmdHelp` (max `59` chars, `3,316 B`).
- **Cutter GUI Wait-Loop Flicker (`src/shell/shell.dels`):** replaced the artificial `guard < 4000` wait timeout in `ShellCmdCutter` with `while SchedGetTaskState(tid) <> TASK_FINISHED do TaskYield(); HaltCpu(); end while;`, preventing premature return and window flicker/freeze during prolonged `cutter --gui` mouse/keyboard sessions.

## [6.2.0] — Phase 52 (Unix/FHS Directory Hierarchy `/bin`, `/etc`, `/media`, `/src`, `/sys`, `/users` & VFS Search Path)

### Added
- **Structured `initrd.tar` FHS Packing (`scripts/build.ps1`, `scripts/build.sh`):** organizes built-in `user/*.elf` binaries into `bin/`, `.dels`/`.s` sources into `src/`, `.bmp`/`.ppm`/`.wav`/`.mel` assets into `media/`, and `.db`/`.svc`/`.txt`/`.html` files into `etc/` (keeping host `initrd/` layout unchanged).
- **System Mount Points & Transparent Search Path (`src/fs/vfs.dels`, `tarfs.dels`, `diskfs.dels`):** added permanent read-only `VfsRegisterSystemDir` mount points for `/bin`, `/etc`, `/media`, `/src`, `/sys`, and `/users`, `VfsFindExactBySpan` for exact mutating/check operations, idempotent `VfsCreateDir`, DiskFS directory deduplication, and `bin/` -> `etc/` -> `src/` -> `media/` fallback in `VfsFindBySpan`.
- **Self-Tests & Release Bump (`src/kernel.dels`, `src/gui/files.dels`, `src/drivers/fb.dels`, `src/gui/wm.dels`, `delsafe.json`, `tests/expected_serial.log`):** exported `FilesGoUp`, updated `RunPhase25SelfTests` / `RunPhase51SelfTests` to browse `src/`, `etc/`, and `bin/`, added `RunPhase52SelfTests` (zero PMM leaks), added Phase 52 (`[COMPLETED]`) and Phase 53 (`[PLANNED]`) to `ROADMAP.md`, and bumped version banners to `v6.2.0`.

### Changed
- Reorganized documentation into a Diátaxis layout under `docs/` (`README.md`, `guide/`, `architecture/`, `reference/`, `labs/`), added `docs/reference/toolchain.md`, updated all docs to `v6.1.0` (`51/51` phases, `44` syscalls, `60` shell commands, `23` `spkg` packages), streamlined root `README.md`, and removed legacy `doc/`.

## [6.1.0] — Phase 51 (File Extensions, `sys/assoc.db`, `open`, Magic-Byte `file` & GUI Badges)

### Added
- **Extension Registry & Magic-Byte Inspector (`src/fs/vfs.dels`, `initrd/assoc.db`):** added `VfsAssoc*` (`VfsAssocInitDefaults`, `Load`, `Save`, `Set`, `Lookup`, `ParseApp`, `AppName`, `GetEntry`) backed by `sys/assoc.db`, plus `VfsDetectMagic` (`ELF64`, `SOBJ`, `BMP`, `PPM`, `WAV`, `HTML`, `ASCII`, `BINARY`), `VfsMagicName`, and `VfsIsExtMismatch` for forensics/security checks.
- **GUI Viewers, Color Badges & "Open With..." (`src/gui/browser.dels`, `notes.dels`, `files.dels`, `wm.dels`):** added `BrowserLoadFile` and `NotesLoadFile`, association-driven `FilesEnterOrOpenSelected` + `FilesOpenSelectedWith` + `FilesInspectSelected`, 5-char color-coded badges (`[ELF]`, `[DEL]`, `[OBJ]`, `[ASM]`, `[IMG]`, `[AUD]`, `[WEB]`, `[SVC]`, `[DB ]`, `[LOG]`, `[TXT]`), and a 6-item `WM_CTX_FILES` menu (`Open`, `IDE`, `Cutter`, `Inspect`, `Copy Path`, `Trash`).
- **Shell & Self-Tests (`src/shell/shell.dels`, `src/kernel.dels`):** added `assoc`, `open`, and `file` commands (**`60` total**), auto-loaded `VfsAssocLoad()` on boot, added `RunPhase51SelfTests` (zero PMM leaks), and bumped version banners/manifest to `v6.1.0`.

## [6.0.0] — Phase 50 (Multi-VM Cyber Range, Multiboot `-append` & Dual-NIC L3 Router/Firewall)

### Added
- **Multiboot `-append` Support (`src/mm/multiboot.dels`):** added `MB_FLAG_CMDLINE`, `MbHasCmdline`, and `MbReadCmdline`, verified in `MbVerifyLayout()`.
- **Dual-NIC E1000/E1000e Driver (`src/drivers/e1000.dels`):** generalized state to 2 NICs (`eth0`/`eth1`, `E1000GetNicCount`/`IsNicPresent`/`GetNicMac`/`SendPacketOn`/`PollRxOn`/`GetNicTxCount`/`GetNicRxCount`) while preserving full single-NIC backwards compatibility and excluding VirtIO-Net (`$1AF4`).
- **L3 IPv4 Forwarding & `FW_DIR_FWD` (`src/net/firewall.dels`, `src/net/net.dels`):** added `FW_DIR_FWD = 3`, per-NIC ARP cache (`8` slots), `NetApplyCmdline` (`ip=`, `mask=`, `gw=`, `dns=`, `ip1=`, `mask1=`, `role=red|blue|router`, `fwd=1|0`), `NetSelectOutNic`, `NetForwardIpv4Frame` (TTL decrement + checksum + firewall check), and `NetRouterPollOnce`.
- **Shell, Cyber Range Launchers & Lab Guide (`src/shell/shell.dels`, `scripts/cyberrange.ps1`, `scripts/cyberrange.sh`, `doc/06_CYBER_RANGE_LAB_GUIDE.md`):** added `router` command (`57` total), Dual-NIC/role output in `netinfo`, 1-command `Red <-> Router/FW <-> Blue` QEMU launchers (`-DryRun`/`--dry-run` and `-HostFwd`/`--hostfwd`), `RunPhase50SelfTests` (zero PMM leaks), and `v6.0.0` banners/manifest.

## [5.6.0] — Phase 49 (Blue Team SOC: Mini IDS / Fail2Ban `safira_ids` & Log Aggregator `safira_audit`)

### Added
- **Loopback SYN Visibility (`src/net/tcp.dels`):** moved `FwRecordCapture` before the listener lookup in `TcpSockConnect` so closed-port loopback TCP SYN scans are captured by the sniffer ring and visible to the IDS.
- **Mini IDS / Fail2Ban (`initrd/safira_ids.dels`, `initrd/ids.svc`):** detects `PORTSCAN` (`>=3` distinct SYN ports), `FLOOD` (`>=8` packets), `HONEYPOT_HIT` (`TRAP`), and `WEB_ATTACK` (`TRAVERSAL`/`401`), logs to `sys/ids.log`, plays the AC97 alert chime, and auto-bans offending IPs via `FwCtl` (`--ban`).
- **SOC Log Aggregator (`initrd/safira_audit.dels`):** unifies firewall drops with `service`, `httpd`, `mail`, `honeypot`, `av`, and `ids` logs (`summary`, `dump`, `report` saving `sys/audit_report.txt`).
- **Shell, `spkg` & Self-Tests (`src/shell/shell.dels`, `initrd/repo.db`, `src/kernel.dels`):** added `ids` and `audit` shell commands (`56` total), registered both in `repo.db` (`23` packages), added `RunPhase49SelfTests` (zero PMM leaks), and bumped version banners/manifest to `v5.6.0`.

## [5.5.0] — Phase 48 (Target Services `.svc`: `safira_httpd`, `safira_maild` & `honeypot`)

### Added
- **Socket Ownership & Capacity (`src/net/tcp.dels`, `src/sched/syscall.dels`, `src/fs/tarfs.dels`, `src/fs/vfs.dels`):** added `ownerTid`, `TcpSetSockOwner`, and `TcpCloseByOwner` on `SYS_EXIT`/`SYS_KILL` so `safirad --stop-all` cleanly releases listening sockets; raised `TCP_MAX_SOCKS` (`8 -> 12`), `TARFS_MAX_FILES` (`64 -> 96`), and `VFS_MAX_NODES` (`96 -> 128`).
- **Multi-Word `snc` Client (`initrd/snc.dels`):** widened `argsBuf`/`t3Buf` so client commands preserve spaces for HTTP, SMTP, and POP3 payloads.
- **Target Daemons & Units (`initrd/index.html`, `safira_httpd.dels`, `httpd.svc`, `safira_maild.dels`, `maild.svc`, `honeypot.dels`, `honeypot.svc`):** HTTP/1.0 server (port `80`, `--lab` path traversal vs. safe `403`, `POST /login` against `safira_db`), cleartext SMTP (`25`) / POP3 (`110`) mail daemon backed by `sys/db/messages.db`, and decoy Telnet (`23`) / fake SSH (`2222`) honeypot.
- **Shell, `spkg` & Self-Tests (`src/shell/shell.dels`, `initrd/repo.db`, `src/kernel.dels`):** added `httpd`, `maild`, `honeypot` shell commands (`54` total), registered all 3 in `repo.db` (`21` packages), added `RunPhase48SelfTests` (zero PMM leaks), and bumped version banners/manifest to `v5.5.0`.

## [5.4.0] — Phase 47 (Applied Cryptography `shash.elf` & Structured Database `safira_db.elf`)

### Added
- **Applied Cryptography (`initrd/shash.dels`):** native Ring 3 utility compiled by `delscc.elf` implementing FIPS 180-4 SHA-256 (`sha256`, `file`), salted SHA-256 (`salt`), repeating-key `xor`, and RFC 8439 `chacha20` stream cipher round-trips.
- **Structured Database (`initrd/safira_db.dels`):** `SafiraFS v2`-backed `users` (`sys/db/users.db`) and `messages` (`sys/db/messages.db`) database supporting selectable `plain` vs. `sha256` (salted) modes (`init`, `mode`, `useradd`, `auth`, `users`, `query`, `msgadd`, `msgs`).
- **Shell, `spkg` & Self-Tests (`src/shell/shell.dels`, `initrd/repo.db`, `src/kernel.dels`):** added `shash` and `db` shell commands (`51` total), registered both in `repo.db` (`18` packages), widened `RunElfExactHelper` `runArgs` (`48 -> 64`), added `RunPhase47SelfTests` (zero PMM leaks), and bumped version banners/manifest to `v5.4.0`.

## [5.3.0] — Phase 46 (Passive TCP Sockets `41..44`, Sniffer, Netcat `snc`, Port Scanner & Packet Crafter)

### Added
- **Packet Capture Ring & Custom-TTL IPv4 (`src/net/firewall.dels`, `src/net/net.dels`):** added 32-entry `FwPktCapture` (`48 B`, L3/L4 metadata + 24 B payload preview) hooked into TX/RX paths, plus `NetSendIpv4Ttl` and `NetPingTtl`.
- **8-Slot TCP Socket Table (`src/net/tcp.dels`):** added SMP-safe `TcpInit`, `TcpSockPumpWire`, `TcpSockListen`, `TcpSockAccept`, `TcpSockConnect`, `TcpSockSend`, `TcpSockRecv`, `TcpSockClose`, and `TcpProbePort` supporting both `127.0.0.1` loopback and real E1000 wire connections.
- **Syscalls `41..44` & Userland Builtins (`src/sched/syscall.dels`, `user/crt0.s`, `user/libuser.dels`, `user/delscc.dels`):** added `SYS_TCP_LISTEN`, `SYS_TCP_SOCK`, `SYS_NET_SNIFF`, `SYS_NET_CRAFT` and `TcpListen`/`TcpSock`/`NetSniff`/`NetCraft` in `delscc.elf`.
- **Native Tools, Shell & Self-Tests (`initrd/sniffer.dels`, `portscan.dels`, `snc.dels`, `pktcraft.dels`, `repo.db`, `src/shell/shell.dels`, `src/kernel.dels`):** added 4 Ring 3 networking tools, `ShellRunNativeElf` helper (`49` shell commands), `16` `repo.db` packages, `RunPhase46SelfTests` (zero PMM leaks), and `v5.3.0` banners/manifest.

## [5.2.0] — Phase 45 (Mini Debugger `safira_dbg.elf`, `INT 3`/`RFLAGS.TF` & `SYS_DEBUG = 40`)

### Added
- **Kernel Debug Trap & Breakpoint Engine (`src/arch/idt.dels`, `src/sched/sched.dels`):** enabled Ring 3 `#BP` (`INT 3` / `0xCC`, vector `3`, `DPL = 3`) and `#DB` (`RFLAGS.TF` single-step, vector `1`), added `TASK_STOPPED`, 4 per-task software breakpoints (`bpUsed`/`bpAddr`/`bpOrig`), automatic original-opcode restore on `#BP` hit, `SchedTaskVirtToPhys`, `SchedDebugAttachStopped`, `SchedOnDebugTrap`, `SchedDebugGetRegs`, `SchedDebugSetBp`/`ClearBp`, `SchedDebugResume`, `SchedDebugPeekByte`.
- **`SYS_DEBUG (40)` & Wrappers (`src/sched/syscall.dels`, `user/crt0.s`, `user/libuser.dels`, `user/delscc.dels`):** implemented `DBG_OP_SPAWN_STOPPED`..`DBG_OP_PEEK_BYTE` and exposed `SysDebug` / `DebugCtl` in `delscc.elf`.
- **Native Ring 3 Debugger & Shell Integration (`initrd/safira_dbg.dels`, `initrd/repo.db`, `src/shell/shell.dels`, `src/kernel.dels`):** interactive `dbg>` prompt (`regs`/`step`/`cont`/`bp`/`peek`/`quit`), automated `--demo` mode, `dbg` shell command (`45` total), `dbg` added to `repo.db` (`12` packages), `RunPhase45SelfTests` (zero PMM leaks), and `v5.2.0` banners/manifest.

## [5.1.0] — Phase 44 (Mini Cutter `cutter.elf`, CrackMe Lab & `v5.1 -> v6.0` Cyber Range Roadmap)

### Added
- **Mini Cutter (`initrd/cutter.dels`, `src/shell/shell.dels`):** native Ring 3 reverse-engineering tool using `SYS_SBRK` (`28 KB` dynamic buffer + entropy table) with ELF64 header inspection (`e_entry`, `PT_LOAD`, FNV-1a), hex dump + ASCII, printable strings extraction, integer Shannon entropy (`bits/byte`), x86_64 disassembler with control-flow/syscall highlighting, binary hex patcher (`patch`), interactive `--gui` / `--gui-demo` (with smooth cursor movement redraw), and the **`cutter`** shell command (`44` total).
- **CrackMe Lab & `spkg` Integration (`initrd/crackme1.dels`, `initrd/crackme2.dels`, `initrd/repo.db`):** added `crackme1` (plaintext key `"SAFIRA_KEY_44"`), `crackme2` (XOR `0x5A`-encoded `"REX44"`), and registered `cutter` and `ctf_pack` in `repo.db` (`11` packages).
- **Roadmap & Self-Tests (`ROADMAP.md`, `src/kernel.dels`, `delsafe.json`):** added the full `v5.1 -> v6.0` Cyber Range roadmap (Phases `44–50`), added `RunPhase44SelfTests` (zero PMM leaks), and bumped version banners/manifest to `v5.1.0`.

## [5.0.0] — Phase 43 (`systemd`-Style Service Manager `safirad.elf` & `svcctl.elf`)

### Added
- **Non-Blocking `WNOHANG` & Compiler Headroom (`src/sched/syscall.dels`, `user/libuser.dels`, `user/delscc.dels`):** encoded `WNOHANG = $80000000` in bit 31 of `SYS_WAITPID (20)` `arg0` (returns `0` immediately when a child is still running while staying 100% backwards-compatible with 2-arg callers), raised `SYS_FILE_READ`/`SYS_FILE_WRITE` max length checks to `32 KB` (matching `SyscallFileBuf`), and expanded `delscc.elf` `SRC_MAX_BYTES`/`OUT_MAX_BYTES` to `24 KB`.
- **Native Service Supervisor, CLI & Sample Daemon (`initrd/safirad.dels`, `initrd/svcctl.dels`, `initrd/heartbeat.dels`, `initrd/heartbeat.svc`, `initrd/crash_svc.svc`, `initrd/repo.db`):** declarative `.svc` unit files (`name=`, `exec=`, `args=`, `autostart=`, `restart=always|on-failure`, `depends=`), dependency-ordered `--boot`, non-blocking `WNOHANG` `--tick` with auto-restart, `--stop-all`, `svcctl` CLI (`list`/`status`/`start`/`stop`/`restart`/`logs`), persistent `sys/services/state.db` + `sys/service.log`, and `heartbeat` added to `repo.db` (`9` packages).
- **Shell, Self-Tests & `v5.0.0` Release (`src/shell/shell.dels`, `src/kernel.dels`, `src/drivers/fb.dels`, `src/gui/wm.dels`, `delsafe.json`, `scripts/run.ps1`, `scripts/run.sh`):** added the `svcctl` shell command (`43` total), bumped headless QEMU test timeout to `10 s`, added `RunPhase43SelfTests` verifying the full boot → crash → `WNOHANG` auto-restart → CLI → clean stop/reap lifecycle with zero PMM leaks, and bumped version banners/manifest to `v5.0.0` (`43/43` phases complete).

## [4.8.0] — Phase 42 (`pacman`-Style Package Manager `spkg.elf`)

### Added
- **`delscc.elf` Process Builtins (`user/delscc.dels`):** exposed `Spawn` (`SYS_SPAWN = 21`) and `WaitPid` (`SYS_WAITPID = 20`) so Ring 3 apps can build and supervise child ELF64 processes.
- **Native Package Manager (`initrd/spkg.dels`, `initrd/repo.db`, `src/shell/shell.dels`):** `pacman`-style Ring 3 package manager supporting `-Sy [host]` (local/HTTP repo sync), `-Ss <query>`, `-S <pkg>` (2-step `depends=` install + `delscc.elf` build), `-Q` / `-Qi <pkg>`, `-V` (streaming 1 KB-chunk FNV-1a 32-bit integrity check), and `-R <pkg>` (reverse-dependency guard), plus the `spkg` shell command (`42` total).
- **Self-Tests & Docs (`src/kernel.dels`, `delsafe.json`):** added `RunPhase42SelfTests` testing the full `-Sy -> -Ss -> -S demo (depends=calc) -> -Q -> -Qi -> -V -> -R calc (blocked) -> -R demo -> -R calc -> -Q` lifecycle with clean VFS teardown and zero PMM leaks; bumped manifest to `4.8.0`.

## [4.7.0] — Phase 41 (Process Syscalls `38..39`, Migrated Ring 3 Desktop Apps & WM ELF Launcher)

### Added
- **Process Syscalls `38..39` (`src/sched/syscall.dels`, `user/crt0.s`, `user/libuser.dels`, `user/delscc.dels`):** added `SYS_PROC_LIST (38)` (`UserProcInfo`) and `SYS_KILL (39)` (refuses idle/kernel/self tasks), exposed as `SysProcList`/`SysKill` and `ProcList`/`ProcKill` in `delscc.elf`.
- **Migrated Native Ring 3 Apps (`initrd/calc_app.dels`, `initrd/notes_app.dels`, `initrd/media_app.dels`, `initrd/taskmgr_app.dels`):** graphical Ring 3 Calculator, persistent Notes, PPM `P6` + AC97 Media App, and Task Manager compiled natively inside Kernel Safira by `delscc.elf` v3.
- **Desktop ELF Launcher & Self-Tests (`src/gui/wm.dels`, `src/kernel.dels`, `delsafe.json`):** added `WmLaunchElf`/`WmLaunchElfCStr`/`WmGetLaunchedElfCount` to spawn Ring 3 graphical `.elf` apps and restore/redraw the double-buffered desktop cleanly on exit, added `RunPhase41SelfTests`, and bumped manifest to `4.7.0`.

## [4.6.0] — Phase 40 (Native Security Lab: `sim_sample.dels`, `safira_av.dels` & `safira_fw.dels --gui`)

### Added
- **Headroom Upgrades (`src/mm/heap.dels`, `src/fs/elf64.dels`):** raised `HEAP_INITIAL_PAGES` to `48` (`192 KB`) and `ELF_MAX_FILE_SIZE` to `262144` (`256 KB`) for growing native Ring 3 toolchains.
- **Native Security Lab (`initrd/sim_sample.dels`, `initrd/safira_av.dels`, `initrd/safira_fw.dels`):** benign EICAR-style test simulator restricted strictly to writable `lab/*.txt` files, Ring 3 Antivirus & Vaccine (`baseline`, `scan`, `--clean`, `--vaccinate`, `--quarantine`, `--gui`, `--gui-demo`) with FNV-1a integrity DB (`sys/av_db.txt`) and AC97 alert chime, plus `--gui`/`--gui-demo` modes in `safira_fw.dels`.
- **Self-Tests & Docs (`src/kernel.dels`, `delsafe.json`):** added `RunPhase40SelfTests` covering the full baseline → mark → scan → clean → vaccinate → re-test → quarantine → GUI demo lifecycle with clean VFS teardown and zero PMM leaks; bumped manifest to `4.6.0`.

## [4.5.0] — Phase 39 (Ring 3 GUI, Mouse & AC97 Audio SDK `34..37` & Native `safira_web.dels`)

### Added
- **Ring 3 GUI, Mouse, Keyboard & Audio Syscalls `34..37` (`src/sched/syscall.dels`, `user/crt0.s`, `user/libuser.dels`):** raised `SyscallFileBuf` to `32 KB` and added `SYS_MOUSE_STATE (34)`, `SYS_FB_DRAW (35)` (accelerated `clear`, `rect`, `border`, `text` with `8x16` font, `present`, `exit_gfx`), `SYS_KEY_POLL (36)`, and `SYS_AUDIO_PLAY (37)` (Intel AC97 `.wav` path/buffer playback and stop from Ring 3).
- **`delscc.elf` SDK Builtins & Native Browser (`user/delscc.dels`, `initrd/safira_web.dels`):** added `MouseX`/`MouseY`/`MouseBtns`, `KeyPoll`, `FbClear`/`FbRect`/`FbBorder`/`FbText`/`FbPresent`/`FbEndGfx`, and `AudioPlay`/`AudioStop`, plus the native Ring 3 graphical browser `safira_web.dels` compiled inside Kernel Safira by `delscc.elf`.
- **Self-Tests & Docs (`src/kernel.dels`, `delsafe.json`):** added `RunPhase39SelfTests` verifying compilation, GUI render, mouse/key poll, AC97 audio play/stop, DNS, framebuffer restore, and zero PMM leaks; bumped manifest to `4.5.0`.

## [4.4.0] — Phase 38 (Real Kernel Packet Firewall, Ring 3 Net Syscalls `30..33` & `safira_fw.dels`)

### Added
- **Kernel Packet Firewall (`src/net/firewall.dels`, `src/net/net.dels`):** 49th kernel module hooked into `NetSendIpv4`, `NetPollIpv4`, and `NetPing` with 16 rules (`IN`/`OUT`, `ICMP`/`TCP`/`UDP`/`ANY`, IP/wildcard, port/wildcard, `ALLOW`/`DENY`), default policy, allow/drop counters, and 16-entry drop ring log.
- **Ring 3 Firewall & Network Syscalls `30..33` (`src/sched/syscall.dels`, `src/sched/sched.dels`, `user/crt0.s`, `user/libuser.dels`):** added `SchedIsPreemptEnabled`, `SYS_FW_CTL (30)`, `SYS_NET_DNS (31)`, `SYS_NET_PING (32)`, and `SYS_NET_TCP (33)` with `VmmIsUserRange` validation and safe IRQ-enabled polling while preemption is temporarily suspended.
- **`delscc.elf`, Shell & Native Firewall Tool (`user/delscc.dels`, `src/shell/shell.dels`, `initrd/safira_fw.dels`):** added `Peek16`/`Poke16` and `FwCtl`/`NetDns`/`NetPing`/`NetHttpGet` builtins, added the `fw` shell command (`41` total), shipped `safira_fw.dels` (compiled by `delscc.elf`), synced `scripts/build.ps1` and `scripts/build.sh` (`49` modules), bumped `delsafe.json` to `4.4.0`, and added `RunPhase38SelfTests`.

## [4.3.0] — Phase 37 (`delscc.elf` v3 Compiler Upgrade & Real Ring 3 VFS Syscalls `26..29`)

### Added
- **Expanded Ring 3 Address Space & 16 KB Stack (`src/sched/sched.dels`, `src/fs/elf64.dels`):** raised `USER_MAX_MAPPED_PAGES` to `64` (`USER_HEAP_BASE = 0x40040000`, `USER_HEAP_MAX = 0x40060000`, `USER_STACK_VADDR = 0x40070000`) and mapped `4` contiguous user stack pages (`16 KB`) for ELF64 binaries.
- **Real Ring 3 VFS Syscalls `26..29` (`src/sched/syscall.dels`, `user/crt0.s`, `user/libuser.dels`):** raised `SyscallFileBuf` and `SYS_FILE_READ`/`SYS_FILE_WRITE` max size to `16 KB`, and added `SYS_READDIR (26)`, `SYS_UNLINK (27)`, `SYS_RENAME (28)`, and `SYS_MKDIR (29)` validated with `VmmIsUserRange`, plus `UserDirEntry` and `SysReadDir`/`SysUnlink`/`SysRename`/`SysMkDir`.
- **`delscc.elf` v3 Native Compiler (`user/delscc.dels`):** expanded limits to `16 KB` source and `16 KB` ELF64/SOBJ output, `64` symbols, `32` functions, and `1024` frame slots; added `array[N] of UInt8`/`Char` byte buffers, module-level `const` declarations, `StrPtr("...")`, `StrLen`, `PrintBuf`, `BitAnd`/`BitOr`/`BitNot`, `break`/`continue` loop control, and direct builtins (`GetArgs`, `FileRead`, `FileWrite`, `Stat`, `ReadDir`, `FileRemove`, `FileRename`, `MkDir`).
- **Demo, Self-Tests & Docs (`initrd/vfs_demo.dels`, `src/kernel.dels`, `delsafe.json`):** added `vfs_demo.dels` exercising every new v3 compiler feature and VFS syscall end-to-end with zero PMM leaks (`RunPhase37SelfTests`) and bumped manifest to `4.3.0`.

## [4.2.0] — Phase 36 (Intel AC97 PCI DMA Audio Driver & `.wav` PCM Player)

### Added
- **Intel AC97 PCI Bus-Master DMA Driver (`src/drivers/ac97.dels`):** probes PCI `8086:2415` (fallback class `04:01`), enables I/O + Bus Master, resets codec/mixer, unmutes Master + PCM Out, enables Variable Rate Audio (VRA) when supported, pre-allocates BDL (1 page) + contiguous stereo DMA buffer (`16` pages = `64 KB`) once at boot, and converts 8/16-bit mono/stereo PCM `.wav` files (`8000–48000 Hz`) into 16-bit stereo DMA descriptors.
- **Shell, GUI & QEMU Audio Integration (`src/shell/shell.dels`, `src/gui/player.dels`, `src/gui/files.dels`, `src/gui/wm.dels`, `scripts/run.ps1`, `scripts/run.sh`):** added `play <file.wav>` / `play stop` (`40` shell commands), `[chime.wav]` quick-load + `PLAYER_MODE_WAV` in Music Player, `.wav` auto-open in File Manager, `-audiodev none,id=snd0 -device AC97,audiodev=snd0` for headless tests, host audio (`dsound`/`coreaudio`) for interactive sessions, and sample `initrd/chime.wav` (`16,044 B`).
- **Builds, Self-Tests & Docs (`scripts/build.ps1`, `scripts/build.sh`, `src/kernel.dels`, `tests/expected_serial.log`):** synced `48` kernel modules across Windows/Linux/macOS, bumped `delsafe.json` to `4.2.0`, removed duplicate `boot_gui` launch block inside `ShellTaskMain`, and added `RunPhase36SelfTests`.

## [4.1.0] — Phase 35 (Image Viewer `BMP`/`PPM` & Chiptune Music Player `.mel`)

### Added
- **Image Viewer (`src/gui/imgview.dels`):** decodes uncompressed **BMP 24/32-bit** (bottom-up and top-down) and **PPM (`P6`)** images up to `160×120`, with `1x`/`2x`/`4x` zoom, centered canvas clipping, and sample `initrd/logo.bmp` + `initrd/pattern.ppm`.
- **Chiptune Music Player (`src/gui/player.dels`):** non-blocking `.mel` melody player driven by `PlayerTick()` and the IRQ-driven PC Speaker driver (`Play`, `Pause`, `Stop`, 16-bar visualizer, progress bar, sample `initrd/safira.mel` + `initrd/scale.mel`).
- **File Manager, WM, Builds & Self-Tests (`src/gui/files.dels`, `src/gui/wm.dels`, `scripts/build.ps1`, `scripts/build.sh`, `src/kernel.dels`):** wired `.bmp`/`.ppm` and `.mel` auto-open from File Manager, bumped `WM_MAX_WINDOWS = 15` and `WM_MENU_ITEMS = 17` (preserving Phase 23 power coordinates), synced `47` kernel modules across Windows/Linux/macOS, bumped `delsafe.json` to `4.1.0`, and added `RunPhase35SelfTests`.

## [4.0.0] — Phase 34 (Graphical HTTP/Text Browser, Optional `boot_gui=1` & v4.0 Release)

### Added
- **Graphical HTTP/Text Browser (`src/gui/browser.dels`):** native `"Safira Web"` window on top of `dns.dels` / `tcp.dels` with URL bar (`Go`, `Home`, `Clr`), `about:safira` home page, HTTP/1.0 status/header parsing, basic HTML tag rendering (`title`, `h1`–`h3`, `p`, `br`, `li`, `div`, `script`/`style` skip), entity decoding, clickable scrollbar, and clipboard shortcuts (`Ctrl+C`/`Ctrl+V`).
- **Optional Boot-to-GUI (`src/gui/settings.dels`, `src/shell/shell.dels`):** added `Boot GUI: ON/OFF` toggle on the Control Panel Appearance tab and automatic GUI launch in `ShellTaskMain` when `sys/config.ini` persists `boot_gui=1`.
- **Window Manager, Builds, Self-Tests & v4.x Roadmap (`src/gui/wm.dels`, `scripts/build.ps1`, `scripts/build.sh`, `src/kernel.dels`, `ROADMAP.md`):** bumped `WM_MAX_WINDOWS = 13` and `WM_MENU_ITEMS = 15` (preserving Phase 23 power-button coordinates), synced `45` kernel modules across Windows/Linux/macOS, bumped `delsafe.json` to `4.0.0`, added `RunPhase34SelfTests`, and added the v4.x Roadmap (Phases 35–37: Image Viewer, Chiptune Player, Intel AC97 `.wav`, and Ring 3 networking syscalls).

## [3.6.0] — Phase 33 (PC Speaker Sound Driver, `SYS_BEEP`, `beep` & Ring 3 Graphical Snake)

### Added
- **IRQ-Driven PC Speaker Driver (`src/drivers/speaker.dels`, `src/arch/idt.dels`):** PIT Channel 2 (`0x42`/`0x43`) + port `0x61` tone generator with non-blocking `SpeakerStartTimed`, IRQ 0 auto-stop (`SpeakerOnTick`), and blocking Ring 0 `SpeakerBeep(hz, ms)`.
- **Syscall `SYS_BEEP (25)` & Userland Bindings (`src/sched/syscall.dels`, `user/crt0.s`, `user/libuser.dels`, `user/delscc.dels`):** non-blocking syscall safe inside `int 0x80`, `SysBeep(hz, ms)` helper, inline `Beep(hz, ms)` in `delscc.elf`, and `beep [hz] [ms]` shell command (`39` total).
- **Ring 3 Graphical Snake Game (`user/snake.dels`):** `20×15` tiled `16×16` arena (`SYS_FB_BLIT`) with `WASD`/Arrow controls, `SYS_TIME`-seeded food placement, `SYS_BEEP` SFX (eat/collision), and `--demo` self-test mode.
- **Builds, Self-Tests & Docs (`scripts/build.ps1`, `scripts/build.sh`, `src/kernel.dels`):** synced `44` kernel modules and `14` Ring 3 ELF64 binaries, added `RunPhase33SelfTests`, and bumped `delsafe.json` to `3.6.0`.

## [3.5.0] — Phase 32 (Native Toolchain: Strict DelSafe v0.7.0, `sasm.elf` Intel x86_64 Assembler & `slink.elf` `.sobj` Linker)

### Added
- **Strict DelSafe `v0.7.0` + `.sobj` Output (`user/delscc.dels`):** requires `module <name>;`, `program Main;`, and `end <name>.`; adds `extern asm "<sym>"` imports, `export [extern c]` exports, and relocatable `.sobj` v1 emission.
- **2-Pass Intel x86_64 Assembler (`user/sasm.dels`):** standalone assembler (`sasm.elf`) supporting `global`/`extern`, `equ`, labels, forward/backward branches, `[base +/- disp]` memory operands, RIP-relative `lea`, `db`/`dq`, and `.elf` / `.sobj` output.
- **Native `.sobj` Linker (`user/slink.dels`):** links multiple `.sobj` objects (`slink.elf`) with `SOBJ_REL32`/`SOBJ_ABS64` relocations into a single Ring 3 `ELF64` executable.
- **Shell, IDE, Demos & Self-Tests (`src/shell/shell.dels`, `src/gui/ide.dels`, `initrd/*`, `src/kernel.dels`):** added `sasm` and `slink` shell commands (`38` total), updated DelSafe IDE starter template to strict DelSafe `v0.7.0` and `.s` build support, added `hello_asm.s`, `math.s`, and `mix.dels`, synced `scripts/build.ps1` and `scripts/build.sh` (`13` Ring 3 ELF64 binaries), bumped `delsafe.json` to `3.5.0`, and added `RunPhase32SelfTests`.

## [3.4.0] — Phase 31 (Native Compiler v2 `delscc.elf`: Structured Language, Kernel Syscalls & Inline x86_64 ASM)

### Added
- **Mini-DelSafe v2 (`user/delscc.dels`):** added `$hex`/`0x`/`'c'` literals, global (`R12`) + local (`RBP`) 1 KB stack frames, 1D `array[N] of Int64`, `if`/`else if`/`else`, `for ... to`/`downto`, `shl`/`shr`/`xor`, `true`/`false`, user-defined `procedure`/`function` (with recursion), and `return`.
- **Kernel Syscalls & Hardware Builtins (`user/delscc.dels`):** added `PrintHex`, `Syscall(num, ...)`, `Rdtsc()`, `TimeYear/Month/Day/Hour/Min/Sec()`, `FbWidth()`/`FbHeight()`, `FbPixel(x, y, rgb)`, `FbBlit(...)`, `AddrOf(var)`, `Peek8/32/64`, and `Poke8/32/64`.
- **Inline x86_64 Assembly (`asm ... end asm;` in `user/delscc.dels`):** educational inline assembler supporting `mov`, `lea`, `add`/`sub`/`xor`/`and`/`or`/`cmp`, `shl`/`shr`, `push`/`pop`, `inc`/`dec`/`not`/`neg`/`mul`/`imul`, `nop`/`ret`/`rdtsc`/`cpuid`/`pause`/`cqo`, `int`, raw `db` bytes, and `cli`/`sti`/`hlt` (for testing Ring 3 `#GP` protection).
- **Demo, IDE & Self-Tests (`initrd/asm_demo.dels`, `src/gui/ide.dels`, `src/kernel.dels`):** added `asm_demo.dels`, expanded DelSafe IDE syntax highlighting, bumped `delsafe.json` to `3.4.0`, and added `RunPhase31SelfTests`.

## [3.3.0] — Phase 30 (GUI Utilities Suite: Calculator, Task Manager & Notes)

### Added
- **Scheduler Helpers (`src/sched/sched.dels`):** added `SchedIsTaskUser(taskId)` and IRQ/SMP-safe `SchedKillTask(taskId)` (refuses idle task `0`, active tasks running on any CPU, and already unused/finished slots).
- **Calculator (`src/gui/calc.dels`):** 64-bit integer calculator with clickable 5×4 keypad (`+`, `-`, `*`, `/`, `%`, `+/-`, `BS`, `C`, `HEX/DEC`, `=`), divide-by-zero `"ERR"` state, keyboard support, and LCD click / `Ctrl+C` copy to shared clipboard.
- **Graphical Task Manager (`src/gui/taskmgr.dels`):** live RAM and CPU/task load gauges, switch counters, clickable Ring 0/Ring 3 TCB list, and **End Task**, **Reap**, **Spawn Demo** (`exec fib.elf`), and **Refresh** toolbar buttons.
- **Persistent Notes (`src/gui/notes.dels`):** 32×48 scratchpad backed by `notes.txt` on `SafiraFS v2` with **Load**, **Save**, **Clear**, **Copy**, **Paste**, mouse cursor placement, and `Ctrl+S`/`Ctrl+C`/`Ctrl+V` shortcuts.
- **Window Manager, Builds & Self-Tests (`src/gui/wm.dels`, `scripts/build.ps1`, `scripts/build.sh`, `src/kernel.dels`):** expanded `WM_MAX_WINDOWS = 12` and Start Menu (`WM_MENU_ITEMS = 14`, preserving Phase 23 power-control Y positions), synced `43` modules across Windows/Linux/macOS build scripts, bumped `delsafe.json` to `3.3.0`, and added `RunPhase30SelfTests`.

## [3.2.0] — Phase 29 (Persistent `sys/config.ini`, System Clipboard & Right-Click Menus)

### Added
- **Shared System Clipboard (`src/gui/clipboard.dels`):** 256-byte clipboard module wired to `Ctrl+C`/`Ctrl+X`/`Ctrl+V` in **DelSafe IDE** (`src/gui/ide.dels`), `Ctrl+C`/`Ctrl+V` in **GUI Terminal** (`src/gui/wm.dels`), and `Ctrl+C` path copy in **File Manager** (`src/gui/files.dels`).
- **Persistent Settings (`src/gui/settings.dels`):** `SettingsSaveConfig` / `SettingsLoadConfig` persisting `theme`, `grid`, `width`, `height`, `tz`, and `boot_gui` in `sys/config.ini` on `SafiraFS v2`, auto-loaded by `WmRunInteractive`, plus clickable `Save Config` / `Load Config` buttons in the Appearance tab.
- **Right-Click Context Menus (`src/gui/wm.dels`):** context menus for the desktop (`New Terminal`, `DelSafe IDE`, `File Manager`, `Control Panel`), File Manager (`Open Selected`, `Copy Path`, `Move to Trash`, `Refresh`), and DelSafe IDE (`Copy Line`, `Cut Line`, `Paste`, `Save File`).
- **Cross-Platform Builds & Self-Tests (`scripts/build.ps1`, `scripts/build.sh`, `src/kernel.dels`):** added `clipboard.dels` (`40` modules), bumped `delsafe.json` to `3.2.0`, and added `RunPhase29SelfTests` covering `sys/config.ini` roundtrip, IDE/Terminal clipboard shortcuts, and desktop/IDE right-click context menus.

## [3.1.0] — Phase 28 (CMOS RTC Clock, `SYS_TIME`, `date`/`cal`/`tz` & Interactive GUI Calendar)

### Added
- **CMOS RTC Driver (`src/drivers/rtc.dels`):** ports `0x70`/`0x71`, UIP wait + double-read stabilization, BCD/binary and 12h/24h decoding, century register (`0x32`), leap-year/month-length math, Sakamoto weekday calculation, and timezone offset rollover (`-12..+14`).
- **Syscall `SYS_TIME (24)` (`src/sched/syscall.dels`, `user/crt0.s`, `user/libuser.dels`):** copies validated 8-byte `RtcDateTime` to Ring 3 (`SysTime`).
- **Shell Commands (`src/shell/shell.dels`):** `date`, `cal [month] [year]`, and `tz [offset]` (36 commands total).
- **Live Taskbar Clock & GUI Calendar (`src/gui/calendar.dels`, `src/gui/wm.dels`):** clickable `HH:MM` clock on the far right of the taskbar toggling the `Calendar` window (`<`, `Today`, `>`, 6×7 grid with today highlight, digital `HH:MM:SS` + `YYYY-MM-DD`, `-1h`/`+1h` timezone buttons), plus Start Menu entry (`WM_MAX_WINDOWS = 9`).
- **Cross-Platform Build Scripts & Self-Tests (`scripts/build.ps1`, `scripts/build.sh`, `src/kernel.dels`):** added `rtc.dels` & `calendar.dels` to both Windows and Linux/macOS builds and added `RunPhase28SelfTests` verifying RTC sanity, leap-year math, `cal 2 2024`, taskbar clock toggle, month navigation, and TZ buttons; bumped `delsafe.json` to `3.1.0`.

## [3.0.0] — Phase 27 (Control Panel, Live Themes, Dynamic `800x600x32` BGA & v3.0 Desktop Release)

### Added
- **Dynamic `640x480x32` / `800x600x32` BGA Mode (`src/drivers/fb.dels`, `src/drivers/mouse.dels`):** pre-mapped/pre-allocated `469` contiguous 4 KB pages (`FB_MAX_PAGES`), added `FbSetMode(w, h)` and `MouseSetBounds(w, h)` so live resolution switching requires zero PMM churn and restores `640x480x32` cleanly on GUI exit.
- **Tabbed Control Panel & Live Themes (`src/gui/settings.dels`, `src/gui/wm.dels`, `scripts/build.ps1`):** 5-tab Control Panel (`Appear`, `System`, `Storage`, `Network`, `Power`) with live `Sapphire`, `Emerald`, and `Obsidian` themes, desktop grid toggle, `640x480x32`/`800x600x32` switcher, clickable `Run SMP Stress`, `Ping Gateway`, `Reboot System`, `Shutdown (ACPI)`, and `Exit to Shell`. Increased `WM_MAX_WINDOWS` to `8` and added the `Prefs` desktop icon and Start Menu entry (preserving Phases 23–26 coordinates).
- **Self-tests, Manifest & Docs (`src/kernel.dels`, `delsafe.json`, `README.md`, `ROADMAP.md`, `doc/*`):** `RunPhase27SelfTests` verifying desktop icon launch, live themes, grid toggle, `640x480` → `800x600` → `640x480` switch, all 5 tabs, and Power `Shutdown (ACPI)` pending action; bumped `delsafe.json` to `3.0.0` and synchronized documentation.

## [2.5.0] — Phase 26 (DelSafe Graphical IDE)

### Added
- **Self-Hosted DelSafe Graphical IDE (`src/gui/ide.dels`, `src/gui/wm.dels`, `scripts/build.ps1`):** `64×64` line editor with gutter line numbers, mouse-clickable cursor positioning, Mini-DelSafe syntax highlighting (keywords, builtins, comments, strings, numbers), toolbar (`New`, `Open`, `Save`, `Compile`, `Run`, `Build&Run`), `Ctrl+S` save, and an integrated bottom output pane for `delscc.elf` diagnostics and Ring 3 stdout.
- **IDE Integration (`src/gui/files.dels`, `src/gui/wm.dels`):** non-`.elf` files clicked with `Open` in File Manager now open directly in the DelSafe IDE (`FILES_ACT_OPEN_IDE`). Increased `WM_MAX_WINDOWS` to `7`, added `IDE` desktop icon and Start Menu entry (preserving Phase 23/25 coordinates).
- **Self-tests & Banners (`src/kernel.dels`, `src/drivers/fb.dels`, `src/shell/shell.dels`):** `RunPhase26SelfTests` testing desktop icon launch, `Open` (`demo.dels`), mouse cursor placement, `New` template, `Save` (`ide_app.dels`), `Build&Run` (`delscc.elf` -> `ide_app.elf` -> `[IDE] OK x=42`, `exit=42`) with zero PMM/Heap leaks and clean disk teardown; updated banners to `v2.5`.

## [2.4.0] — Phase 25 (GUI File Manager & Recycle Bin `/trash`)

### Added
- **VFS Recycle Bin (`src/fs/vfs.dels`):** `VfsMoveToTrash`, `VfsRestoreFromTrash`, `VfsEmptyTrash`, and `VfsGetTrashCount` backed by persistent `SafiraFS v2` (`'/'` encoded as `'~'` under `trash/` so nested paths survive soft-delete and restore; read-only `TarFS` files and non-empty directories are protected).
- **GUI File Manager & Trash (`src/gui/files.dels`, `src/gui/wm.dels`, `scripts/build.ps1`):** browse subdirectories, create folders (`+Dir`) and files (`+File`) with inline creation input, open text files or execute `.elf` binaries in the GUI Terminal (`Open`), move writable items to `/trash` (`Del`), and restore or permanently empty deleted items in the `Trash` window. Added `Files`/`Trash` desktop shortcut icons and Start Menu entries while keeping Phase 23 menu/icon coordinates intact.
- **Self-tests & Banners (`src/kernel.dels`, `src/drivers/fb.dels`, `src/shell/shell.dels`):** `RunPhase25SelfTests` covering TarFS read-only rejection, launching File Manager via desktop icon, `+Dir`/`+File` creation, navigating into `p25dir`, soft-delete to `/trash`, opening Trash, `Restore`, and `Empty Trash` with clean disk teardown; updated banners to `v2.4`.

## [2.3.0] — Phase 24 (Real Interactive GUI Terminal Window)

### Added
- **Syscall Stdout Capture (`src/sched/syscall.dels`):** `SyscallSetCaptureTarget` / `SyscallClearCaptureTarget` redirecting Ring 3 `SYS_WRITE` / `SYS_WRITE_FD` (fd 1/2) output into a kernel buffer when running inside the GUI Terminal so ELF64 programs (`fib.elf`, `top.elf`, etc.) display cleanly inside the window without corrupting the desktop or serial stream.
- **Interactive GUI Terminal (`src/gui/wm.dels`, `src/shell/shell.dels`):** C-ABI shell executor hook (`WmShellHooks`, `WmSetShellExecutor`, `ShellExecCaptured`, `ShellRegisterGuiHooks`) executing all 33 shell commands, pipelines (`|`), and redirection (`>`). Includes a 64-line × 76-col ring buffer, prompt/input bar, clickable vertical scrollbar (`^`/`v` + proportional thumb), `PageUp`/`PageDown`/`Shift+Up`/`Shift+Down` scroll, and 16-entry `Up`/`Down` history.
- **Self-tests & Banners (`src/kernel.dels`, `src/drivers/fb.dels`):** `RunPhase24SelfTests` verifying `pwd`, `cat version.txt | wc`, `exec fib.elf` stdout capture with zero PMM/Heap leaks, history recall, clickable scrollbar buttons, `PageUp`/`PageDown`, and `clear`; updated banners to `v2.3`.

## [2.2.0] — Phase 23 (Window Manager v2 — Min/Max/Close, Start Menu, Power Controls & Desktop Icons)

### Added
- **Window Manager v2 (`src/gui/wm.dels`):** expanded `WM_MAX_WINDOWS` to `6`, added `minimized`/`maximized`/`savedX,Y,W,H`/`appKind` fields, interactive `_` (Minimize), `[]` (Maximize/Restore), and `X` (Close) titlebar buttons, and compact taskbar tabs with restore-on-click (`_` marker).
- **Start Menu & Power Controls (`src/gui/wm.dels`):** clickable bottom-left `Safira` Start button opening a popup launcher (`Safira Terminal`, `System Monitor`, `About Safira`, `Exit to Shell`, `Reboot System`, `Shutdown (ACPI)`) backed by testable `WmPendingAction` state wired to `0x64`/`0xFE` reboot and `AcpiShutdown()` in `WmRunInteractive`.
- **Desktop Shortcut Icons (`src/gui/wm.dels`):** clickable `Term`, `Monitor`, and `About` icon badges in the left desktop column launching or restoring built-in apps via `WmOpenApp`.
- **Self-tests & Banners (`src/kernel.dels`, `src/drivers/fb.dels`, `src/shell/shell.dels`):** `RunPhase23SelfTests` verifying maximize/restore geometry, minimize/taskbar restore, close, Start Menu Shutdown/Reboot pending actions, and desktop icon launch; updated banners to `v2.2` and `gui` help line.

## [2.1.0] — Phase 22 (Console Scrollback Buffer & Shell Command History)

### Added
- **Scroll & History Keys (`src/drivers/keyboard.dels`):** exported `KEY_UP`..`KEY_SHIFT_DN` constants and added `PageUp` (`0xE0 0x49`), `PageDown` (`0xE0 0x51`), `Shift+Up`, and `Shift+Down`.
- **200-Line Text-Cell Scrollback (`src/drivers/fb.dels`, `src/drivers/console.dels`):** flat `200 × 80` ring buffer (`FbSbChar`/`Fg`/`Bg`), yellow `[SCROLL -NL]` header badge, flicker-free double-buffered `FbRenderViewport`, auto-snap on new output, and `ConsoleScrollView`/`GetScrollOffset`/`GetHistoryLines`.
- **16-Entry Shell History (`src/shell/shell.dels`):** `ShellHistoryClear`/`Push`/`Get`/`GetCount` (deduplicating consecutive commands), `Up`/`Down` navigation with line erase/echo, and `PageUp`/`PageDown`/`Shift+Up`/`Shift+Down` scroll handling in `ShellTaskMain`.
- **Self-tests (`src/kernel.dels`):** `RunPhase22SelfTests` verifying 35+ line scrollback, scroll up/down clamping, auto-snap to bottom, and history deduplication/recall.

## [2.0.0] — Phase 21 (VirtIO-Blk DMA, AHCI Probe, FPU/SSE Context & Userland Toolkit)

### Added
- **FPU/SSE Context Switching (`src/arch/isr.s`, `src/arch/apic.dels`, `src/sched/sched.dels`):** `fpu_init` (CR0/CR4 + `fninit` on BSP & APs), `fpu_save` (`fxsave`), `fpu_restore` (`fxrstor`), dynamically 16-byte aligned per-task 512 B buffers (`TaskFpuStorage`), and `SchedGetFpuSwitches`/`SchedIsFpuReady`.
- **VirtIO-Blk DMA & AHCI Probe (`src/drivers/pci.dels`, `src/drivers/virtio.dels`):** enabled PCI I/O+Mem+BusMaster (`$07`), implemented legacy split-virtqueue `VirtIO-Blk` DMA sector R/W (`VirtioBlkReadSector`/`WriteSector`), plus `VirtIO-Net` and `AHCI/SATA` HBA (`VS`/`PI`) probing.
- **Syscall `SYS_SYSINFO (23)` & Userland (`src/sched/syscall.dels`, `user/crt0.s`, `user/libuser.dels`, `user/fpu_demo.dels`, `user/top.dels`):** added `SYS_SYSINFO`, SSE/Float64 helpers, concurrent `fpu_demo.elf` (`3.25 + 1.50 = 4.75` + `xmm0` isolation), and `top.elf` system monitor.
- **Shell, Scripts & Self-Tests:** `virtio` command (33 commands total), `virtio.img`/`virtio_test.img` in `scripts/build.ps1` & `scripts/run.ps1`, `v2.0` banner, `delsafe.json` bumped to `2.0.0`, and `RunPhase21SelfTests` in `src/kernel.dels`.

## [1.10.0] — Phase 20 (SafiraFS v2, POSIX FDs, Process Lifecycle & Shell Pipelines)

### Added
- **Hierarchical VFS & SafiraFS v2 (`src/fs/vfs.dels`, `src/fs/diskfs.dels`):** `VFS_MAX_NODES = 64`, `VFS_TYPE_DIR = 2`, non-empty directory removal protection, `VfsCreateDir`, `VfsRename`, `32` entries across LBAs `1..4`, `248 x 4 KB` block allocator (files up to `32 KB`), offset-aware multi-block writes, and an 8-slot `512 B` sector block cache (keeping magic `SAFF` and Boot #1/#2 host check compatibility).
- **Per-Process FDs, `sbrk` & Single-Task Reap (`src/sched/sched.dels`):** `USER_MAX_MAPPED_PAGES = 32`, `USER_HEAP_BASE = 0x40020000`, `fdType/fdTarget/fdOffset/fdFlags[16]` (`0/1/2` console streams), `SchedSbrkCurrent`, and `SchedReapTask`.
- **POSIX Syscalls & Ring 3 Demo (`src/sched/syscall.dels`, `user/crt0.s`, `user/libuser.dels`, `user/posix_demo.dels`):** `SYS_OPEN (18)`, `SYS_STAT (19)`, `SYS_WAITPID (20)`, `SYS_SPAWN (21)`, `SYS_SBRK (22)`, file/console-aware `SYS_READ_FD`/`SYS_WRITE_FD`/`SYS_CLOSE_FD`, and `posix_demo.elf` spawning `fib.elf`.
- **Shell Hierarchy, Pipelines & Redirection (`src/shell/shell.dels`):** `pwd`, `mkdir`, `cd`, `mv`, `wc` (32 commands total), path normalization (`ShellResolvePath`), `|`, and `>` (including chained `cmd1 | cmd2 > file`).
- **Self-tests (`src/kernel.dels`):** `RunPhase20SelfTests` covering `SafiraFS v2` subdirs, 6 KB multi-block R/W + cache hit, rename, `cat | wc > file`, and `posix_demo.elf` with zero PMM/Heap leaks.

## [1.9.0] — Phase 19 (PS/2 Mouse, Double-Buffered Graphics & Window Compositor)

### Added
- **Fast 64-bit blit (`src/arch/isr.s`):** exported `fb_memcpy64` (`rep movsq`) for tear-free double-buffer presentation.
- **PS/2 Mouse Driver (`src/drivers/mouse.dels`, `src/drivers/keyboard.dels`, `src/arch/apic.dels`, `src/arch/idt.dels`):** AUX device initialization, `IRQ 12` (IOAPIC GSI 12 -> vector `44`), 3-byte packet decoder with overflow check and sign extension, cursor clamping (`640x480`), `SpinLock`-protected state, and `0x20` AUX status guard in `KeyboardOnIrq`.
- **Double-Buffered Framebuffer & Primitives (`src/drivers/fb.dels`):** `PmmAllocContiguous(300)` RAM back buffer (`FbBackAddr`), `FbSetDoubleBuffer`, `FbPresent`, `FbReadFrontPixel`, `FbDrawRectBorder`, `FbDrawText`, `FbDrawCursorSprite` (`10x14` arrow), and `FbBlitRect`.
- **Safira Window Compositor (`src/gui/wm.dels`):** draggable windows (`MAX = 4`), Z-order focus (`Tab` or click), taskbar with window tabs and live `UP`/`CPU`/`RAM` telemetry, and interactive `gui` mode (`Esc` or `Ctrl+Q` to exit).
- **Graphical Syscalls & Ring 3 Demo (`src/sched/syscall.dels`, `user/crt0.s`, `user/libuser.dels`, `user/gfx_demo.dels`):** `SYS_FB_INFO (16)`, `SYS_FB_BLIT (17)` (validated with `VmmIsUserRange`), and `gfx_demo.elf` rendering a `32x32` tile from Ring 3.
- **Shell & self-tests:** `gui` and `mouse` commands (27 total), `back_buf=`/`double_buf=` in `fbinfo`, and `RunPhase19SelfTests` in `src/kernel.dels`.

## [1.8.0] — Phase 18 (True Multi-Core SMP Scheduling, IOAPIC, GS Base & ACPI S5)

### Added
- **MSR & Per-CPU `GS` helpers (`src/arch/isr.s`, `src/arch/apic.dels`):** `cpu_wrmsr`, `cpu_rdmsr`, `cpu_read_gs_u32`, `cpu_read_gs_u64`, ISR stubs `64` (LAPIC timer), `65` (IPI), `255` (spurious), and `PerCpuBlock` mapped via `IA32_GS_BASE` on BSP and APs (written after `GdtLoadForCpu`).
- **Per-CPU TSS & GDT (`src/arch/gdt.dels`):** expanded to `13` descriptors (`0x28`/`0x38`/`0x48`/`0x58` for up to 4 CPUs), `GdtLoadForCpu`, and `GdtSetKernelStackForCpu`.
- **IOAPIC Routing, LAPIC Timers & IPIs (`src/arch/pic.dels`, `src/arch/acpi.dels`, `src/arch/apic.dels`, `src/arch/idt.dels`):** `PicMaskAll`, MADT Type 2 ISO parsing (`AcpiGetIrqGsi`), `ApicEnableIoApic` (IRQ 0/1 -> vectors 32/33), calibrated per-CPU periodic LAPIC timers (vector 64), and cross-core TLB shootdown / wakeup IPIs (`ApicSendIpi`, `ApicSendTlbShootdown`).
- **ACPI S5 Power-Off (`src/arch/acpi.dels`):** FADT (`"FACP"`) `PM1a_CNT_BLK` parsing and `@noreturn procedure AcpiShutdown` (`0x0604`, FADT port, `0xB004`, `0x4004`, `HaltForever()`).
- **SMP Scheduler (`src/sched/sched.dels`):** `CpuCurrentTask[4]`, `CpuIdleRsp[4]`, `TASK_EXITING = 6` safe cross-core exit handshake (`ApIdleSeq`), `TaskSpawnSmp`, `SchedSelectForAp`, `SchedOnApicTimerTick`, `SchedOnIpi`, and `SchedGetTaskLastCpu`.
- **Shell & self-tests:** `shutdown` / `poweroff`, `stress` (25 commands total), `| cpu=` in `tasks`, `routed=` and per-CPU counters in `cpuinfo`, and `RunPhase18SelfTests` in `src/kernel.dels`.

## [1.7.0] — Phase 17 (Real Internet Access: Routing, UDP, DNS & TCP/HTTP)

### Added
- **Gateway routing & UDP (`src/net/net.dels`):** `NetIsSameSubnet` (`10.0.2.0/24`), `NetResolveNextHopMac` (forwards off-subnet IPs via `10.0.2.2`), `NetHtonl`/`NetNtohl`, `NetPseudoChecksum16` (RFC 768/793), `NetSendIpv4`/`NetPollIpv4`, `UdpHeader`, and `NetSendUdp`/`NetPollUdp`.
- **DNS Client (`src/net/dns.dels`):** `DnsHeader`, label encoder (`DnsEncodeName`), compression-aware parser (`DnsParseResponse`, handles CNAMEs and `0xC0` pointers), and `DnsResolve` querying `10.0.2.3:53`.
- **Minimal TCP & HTTP/1.0 (`src/net/tcp.dels`):** `TcpHeader`, 3-way handshake (`SYN`/`SYN-ACK`/`ACK`), in-order payload receipt with ACKs, `FIN|ACK` close, and `TcpHttpGet`.
- **Shell & self-tests:** `nslookup <host>`, `httpget <host> [path]`, `DNS=10.0.2.3` in `netinfo`, and offline-deterministic `RunPhase17SelfTests` (subnet routing, DNS CNAME/compression parsing, TCP pseudo-header checksum verification).

## [1.6.0] — Phase 16 (Self-Contained Development: `edit.elf` & `delscc.elf`)

### Added
- **Stage A (`edit.elf`):** Ring 3 argument passing (`TASK_ARGS_MAX = 128`, `SYS_GET_ARGS (12)`), VFS file syscalls (`SYS_FILE_READ (13)`, `SYS_FILE_WRITE (14)`), console control syscall (`SYS_CONSOLE_CTRL (15)`), extended PS/2 keys (`Ctrl+A..Z`, `Esc`, `Del`, `Home`, `End`, arrows), `exec <elf> [args]` / `execbg <elf> [args]`, `edit <file>`, and the full-screen Ring 3 visual editor (`user/edit.dels` -> `edit.elf`).
- **Stage B (`delscc.elf`):** Single-pass native **Mini-DelSafe -> x86_64 ELF64** compiler (`user/delscc.dels` -> `delscc.elf`) emitting x86_64 machine code + minimal 120-byte ELF64 header (`0x40000000`) directly to `SafiraFS` with zero external assembler or linker, shell shortcut `compile <src.dels> [out.elf]`, and `initrd/demo.dels`.
- Bumped `USER_MAX_MAPPED_PAGES` from `16` to `24` (`src/sched/sched.dels`) and `ELF_MAX_FILE_SIZE` from `64 KB` to `96 KB` (`src/fs/elf64.dels`).
- Added deterministic boot self-tests (`RunPhase16ASelfTests` and `RunPhase16BSelfTests`: compiles `jit.dels` -> `504 B` `jit.elf` and executes it in Ring 3 verifying `[JIT] sum=55 OK!` and exit code `55` with zero PMM/Heap leaks).

### Documentation
- Added `doc/00_BEGINNER_GUIDE_AND_CODE_TOUR.md`: beginner-friendly boot story, plain-English glossary, 5-stage reading order, complete file-by-file tour (every source, userland, asset, script, and test file), and 3 end-to-end ASCII execution walkthroughs.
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
