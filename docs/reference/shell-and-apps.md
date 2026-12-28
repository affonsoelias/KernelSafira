# Shell, Desktop Apps, Extensions & `spkg` Reference (`v6.3.0`)

Single source of truth for all **`60` shell commands** (`safira>`), the **Unix/FHS directory tree**, the **5-tab Security & Pentest Suite (`SecLab`)**, file extension associations (**`sys/assoc.db`**), magic-byte signatures, GUI badges, and all **`23` packages** in **`etc/repo.db`**.

---

## 1. Interactive Shell (`safira>`) & GUI Terminal

The shell runs as a dedicated kernel task (`ShellTaskMain` in [`src/shell/shell.dels`](../../src/shell/shell.dels)):
- Reads from both the IRQ-safe PS/2 keyboard queue and UART `COM1` RX.
- Supports Backspace editing, **16-entry command history** (`Up`/`Down`), and **200-line console scrollback** (`PageUp`/`PageDown` or `Shift+Up`/`Shift+Down`).
- Uses zero-copy `Span<UInt8>` parsing (`SHELL_LINE_MAX = 128` bytes), normalized paths (`/`, `.`, `..`), **pipelines (`|`)**, and **output redirection (`>`)**.
- **GUI `Safira Terminal`:** **`128`-line** scrollback buffer, **`8,192 B`** capture buffer, and **`76`-column** full logical line width (narrow windows show an amber `>` overflow marker; maximize displays all `76` columns without wrapping). All `62` lines of `help` are aligned to an 18-char command column (`max 59 chars`).

---

## 2. All `60` Commands Grouped by Category

### System, Diagnostics & Power (10)
| Command | Syntax | Description |
| :--- | :--- | :--- |
| `help` | `help` | Lists all commands supported by the kernel. |
| `mem` | `mem` | Shows **PMM** frames, **Heap** usage/blocks, and **VMM** `cr3`/mapped pages. |
| `tasks` | `tasks` | Lists occupied TCBs, states (`RUNNING`/`READY`/`SLEEPING`/`BLOCKED`/`STOPPED`/`FINISHED`), ticks, and CPU. |
| `uptime` | `uptime` | Displays uptime (`s.cs`) and **100 Hz** PIT ticks. |
| `cpuinfo` | `cpuinfo` | ACPI addresses, Local APIC/IOAPIC info, online SMP cores, LAPIC ticks, IPIs. |
| `stress` | `stress` | Spawns 2 SMP workers (`TaskSpawnSmp`) across online cores. |
| `clear` | `clear` | Clears the console (BGA framebuffer or VGA fallback). |
| `test` | `test` | Live PMM + Heap allocate/R/W/free sanity test. |
| `reboot` | `reboot` | Reboots via 8042 keyboard controller pulse (`0xFE` -> `0x64`). |
| `shutdown` | `shutdown` / `poweroff` | Clean ACPI S5 soft power-off (FADT `PM1a_CNT_BLK` + emulator ports). |

### Filesystem, Extensions & Magic-Byte Forensics (12)
| Command | Syntax | Description |
| :--- | :--- | :--- |
| `ls` | `ls` | Lists direct children of current directory (`[DIR]` prefix for directories). |
| `cat` | `cat <file>` | Prints a VFS file (or stdin when piped). Supports `\|` and `>`. |
| `write` | `write <file> <text>` | Creates/overwrites a file on persistent `SafiraFS v2`. |
| `rm` | `rm <file>` | Deletes a writable file or empty directory (refuses TarFS). |
| `pwd` | `pwd` | Prints the current working directory. |
| `cd` | `cd <dir>` | Changes working directory (`/`, `.`, `..`, relative paths). |
| `mkdir` | `mkdir <dir>` | Creates a subdirectory on `SafiraFS v2`. |
| `mv` | `mv <old> <new>` | Renames or moves a file or directory on `SafiraFS v2`. |
| `wc` | `wc [file]` | Counts lines, words, and bytes (file or piped stdin). |
| `assoc` | `assoc [list\|set <ext> <app>\|get <ext>\|save]` | Views or edits extension-to-app rules in `sys/assoc.db`. |
| `open` | `open <file>` | Dispatches `<file>` to its associated app from `sys/assoc.db`. |
| `file` | `file <path>` | Runs magic-byte inspection (`ELF64`, `SOBJ`, `BMP`, `PPM`, `WAV`, `HTML`, `ASCII`, `BINARY`) and warns on extension mismatch. |

### Hardware, RTC & Multimedia (9)
| Command | Syntax | Description |
| :--- | :--- | :--- |
| `lspci` | `lspci` | Lists PCI Bus 0 devices with vendor/device IDs and classes. |
| `virtio` | `virtio` | VirtIO-Blk DMA status/stats, VirtIO-Net/AHCI probes, FPU/SSE switch count. |
| `fbinfo` | `fbinfo` | BGA framebuffer address, resolution, pitch, font, and double-buffer state. |
| `mouse` | `mouse` | PS/2 mouse presence, X/Y coordinates, buttons, and packet count. |
| `gui` | `gui` | Launches Safira Desktop (WM, apps, Terminal, Files, IDE, Settings, Browser). |
| `date` | `date` | Current CMOS RTC date and time (`YYYY-MM-DD HH:MM:SS UTC+/-N`). |
| `cal` | `cal [month] [year]` | Formatted Gregorian calendar month grid (leap-year aware). |
| `tz` | `tz [offset]` | Gets or sets UTC timezone offset (`-12..+14`). |
| `beep` / `play` | `beep [hz] [ms]` · `play <wav\|stop>` | PC Speaker tone (`0` silences) / Intel AC97 DMA `.wav` playback. |

### Execution, Native Toolchain, Packages & Services (9)
| Command | Syntax | Description |
| :--- | :--- | :--- |
| `user` | `user` | Runs the embedded Ring 3 demo task. |
| `exec` | `exec <elf> [args]` | Runs an ELF64 binary in isolated Ring 3 (foreground). |
| `execbg` | `execbg <elf> [args]` | Spawns an ELF64 binary in background. |
| `edit` | `edit <file>` | Full-screen Ring 3 editor (`Ctrl+S` save, `Ctrl+Q` quit). |
| `compile` | `compile <src.dels> [out.elf\|.sobj]` | Compiles strict DelSafe `v0.7.0` via `delscc.elf`. |
| `sasm` | `sasm <src.s> [out.elf\|.sobj]` | Assembles Intel x86_64 `.s` via `sasm.elf`. |
| `slink` | `slink <obj...> <out.elf>` | Links `.sobj` objects into ELF64 via `slink.elf`. |
| `spkg` | `spkg <-Sy\|-Ss\|-S\|-Q\|-Qi\|-V\|-R> [pkg]` | `pacman`-style native package manager (`initrd/repo.db`). |
| `svcctl` | `svcctl <list\|status\|start\|stop\|restart\|logs\|boot\|tick\|stop-all> [name]` | `systemd`-style service supervisor CLI (`safirad.elf`). |

### Networking, Firewall & L3 Router (6)
| Command | Syntax | Description |
| :--- | :--- | :--- |
| `netinfo` | `netinfo` | Shows Dual-NIC (`eth0`/`eth1`) MACs, IPs, gateway, role, and TX/RX stats. |
| `ping` | `ping [ip]` | Sends 3 ICMP Echo requests (default `10.0.2.2`) and prints RTT. |
| `nslookup` | `nslookup <host>` | Resolves domain name via UDP DNS (`10.0.2.3:53`). |
| `httpget` | `httpget <host> [path]` | HTTP/1.0 GET over TCP port 80 (prints first 512 B). |
| `fw` | `fw [status\|on\|off\|clear\|deny-icmp\|deny-http\|--gui]` | Configures kernel packet firewall (`16` rules + drop log); `--gui` launches native Ring 3 window `bin/fw.elf`. |
| `router` | `router [status\|on\|off\|run]` | Inspects/toggles Dual-NIC L3 IPv4 forwarding (`FW_DIR_FWD`) or runs forwarding loop. |

### Reverse Engineering, Network Recon, Crypto & Database (8)
| Command | Syntax | Description |
| :--- | :--- | :--- |
| `cutter` | `cutter [info\|hex\|strings\|entropy\|disasm\|patch\|--gui] <file>` | ELF64 inspector, hex dump, strings, Shannon entropy, disassembler, patcher; `--gui` adds a clickable vertical scrollbar and keyboard navigation (`1-4`, `Up/Dn`, `PgUp/PgDn`, `Home/End`, `Esc/Q`). |
| `dbg` | `dbg <elf> [args]` / `dbg --demo` | Dynamic x86_64 Ring 3 debugger (`regs`, `step`, `cont`, `bp`, `peek`, `quit`). |
| `snc` | `snc <ip> <port> [payload...]` / `-l <port>` | Multi-word minimalist Netcat TCP client/server. |
| `sniffer` | `sniffer [count\|dump\|clear]` | Inspects the kernel's 32-entry `FwPktCapture` packet ring. |
| `portscan` | `portscan <ip> <startPort> <endPort>` | TCP port scanner backed by `SYS_NET_CRAFT`. |
| `pktcraft` | `pktcraft <ip> <ttl>` | Sends custom-TTL ICMP probes (`SYS_NET_CRAFT`). |
| `shash` | `shash <sha256\|file\|salt\|xor\|chacha20> ...` | FIPS 180-4 SHA-256, salted hash, repeating XOR, and RFC 8439 ChaCha20. |
| `db` | `db <init\|mode\|useradd\|auth\|users\|query\|msgadd\|msgs> ...` | `SafiraFS v2` users/messages database (`plain` vs. salted `sha256`). |

### Target Services & Blue Team SOC (5)
| Command | Syntax | Description |
| :--- | :--- | :--- |
| `httpd` | `httpd [--lab]` | Starts HTTP/1.0 target daemon on port `80` (`--lab`: path traversal vs. `403`, `POST /login`). |
| `maild` | `maild` | Starts cleartext SMTP (`25`) / POP3 (`110`) daemon backed by `sys/db/messages.db`. |
| `honeypot` | `honeypot` | Starts decoy Telnet (`23`) / fake SSH (`2222`) trap logger. |
| `ids` | `ids [--scan\|--daemon] [--ban]` | Mini IDS / Fail2Ban: detects `PORTSCAN`, `FLOOD`, `HONEYPOT_HIT`, `WEB_ATTACK`, chimes AC97, auto-bans via `FwCtl`. |
| `audit` | `audit [summary\|dump\|report]` | Consolidates firewall + service/httpd/mail/honeypot/av/ids logs (`sys/audit_report.txt`). |

---

## 3. File Associations (`sys/assoc.db`), Magic Bytes & GUI Badges

Default rules shipped in [`initrd/assoc.db`](../../initrd/assoc.db) and loaded into `sys/assoc.db` at boot (`VfsAssocLoad()`):

| Extension(s) | Default App | Magic Signature (`VfsDetectMagic`) | File Manager Badge |
| :--- | :--- | :--- | :--- |
| *(directory)* | navigate | `DIR` | `[DIR]` |
| `.elf` | `exec` | `0x7F 'E' 'L' 'F' 0x02` (`ELF64`) | `[ELF]` |
| `.sobj` | `cutter` | `'S' 'O' 'B' 'J'` (`SOBJ`) | `[OBJ]` |
| `.dels` | `ide` | `ASCII` | `[DEL]` |
| `.s` | `ide` | `ASCII` | `[ASM]` |
| `.bmp` / `.ppm` | `imgview` | `'B' 'M'` (`BMP`) / `'P' '6'` (`PPM`) | `[IMG]` |
| `.wav` / `.mel` | `player` | `'R' 'I' 'F' 'F' ... 'W' 'A' 'V' 'E'` (`WAV`) / `ASCII` | `[AUD]` |
| `.html` / `.htm` | `browser` | `<A..Z\|a..z\|!>` (`HTML`) | `[WEB]` |
| `.svc` | `notes` | `ASCII` | `[SVC]` |
| `.db` | `db` | `ASCII` | `[DB ]` |
| `.log` | `notes` | `ASCII` | `[LOG]` |
| `.txt`, `.cfg`, `.ini` | `notes` | `ASCII` (`EMPTY` / `BINARY` fallback) | `[TXT]` |

Right-clicking a file in the File Manager (`WM_CTX_FILES`) opens the 6-item context menu: **`Open`**, **`IDE`**, **`Cutter`**, **`Inspect`**, **`Copy Path`**, and **`Trash`**.

---

## 4. `spkg` Package Catalog (`initrd/repo.db` — `23` Packages)

| Package | Source (`initrd/`) | Output Binary | Depends | Description |
| :--- | :--- | :--- | :--- | :--- |
| `calc` | `calc_app.dels` | `bin/calc.elf` | — | Graphical Ring 3 calculator |
| `notes` | `notes_app.dels` | `bin/notes.elf` | — | Persistent Ring 3 notes editor |
| `media` | `media_app.dels` | `bin/media.elf` | — | PPM image viewer and AC97 player |
| `taskmgr` | `taskmgr_app.dels` | `bin/taskmgr.elf` | — | Ring 3 process task manager |
| `web` | `safira_web.dels` | `bin/web.elf` | — | Native Ring 3 graphical browser |
| `fw` | `safira_fw.dels` | `bin/fw.elf` | — | Kernel packet firewall CLI/GUI |
| `av` | `safira_av.dels` | `bin/av.elf` | — | Antivirus integrity monitor and vaccine |
| `demo` | `vfs_demo.dels` | `bin/demo.elf` | `calc` | VFS demo package |
| `heartbeat` | `heartbeat.dels` | `bin/heartbeat.elf` | — | Background heartbeat service daemon |
| `cutter` | `cutter.dels` | `bin/cutter.elf` | — | ELF64 inspector, disassembler & hex patcher |
| `ctf_pack` | `crackme1.dels` | `bin/crackme1.elf` | — | Reverse-engineering CrackMe challenge #1 |
| `dbg` | `safira_dbg.dels` | `bin/dbg.elf` | — | x86_64 dynamic debugger (`INT 3` / single-step) |
| `sniffer` | `sniffer.dels` | `bin/sniffer.elf` | — | Ring 3 packet sniffer (firewall capture ring) |
| `portscan` | `portscan.dels` | `bin/portscan.elf` | — | TCP port scanner (`SYS_NET_CRAFT`) |
| `snc` | `snc.dels` | `bin/snc.elf` | — | Minimalist Netcat TCP client/server |
| `pktcraft` | `pktcraft.dels` | `bin/pktcraft.elf` | — | Custom-TTL ICMP/TCP packet crafter |
| `shash` | `shash.dels` | `bin/shash.elf` | — | SHA-256, salted hash, XOR & ChaCha20 CLI |
| `safira_db` | `safira_db.dels` | `bin/safira_db.elf` | — | `SafiraFS v2` users/messages DB (`plain\|sha256`) |
| `httpd` | `safira_httpd.dels` | `bin/safira_httpd.elf` | — | HTTP/1.0 target server (`--lab` path traversal) |
| `maild` | `safira_maild.dels` | `bin/safira_maild.elf` | — | Cleartext SMTP (`25`) / POP3 (`110`) mail daemon |
| `honeypot` | `honeypot.dels` | `bin/honeypot.elf` | — | Decoy Telnet (`23`) / fake SSH (`2222`) honeypot |
| `ids` | `safira_ids.dels` | `bin/safira_ids.elf` | — | Mini IDS / Fail2Ban daemon (AC97 + auto-ban) |
| `audit` | `safira_audit.dels` | `bin/safira_audit.elf` | — | SOC log aggregator and incident-response report |

---

## 5. Unix/FHS Directory Hierarchy & Security Suite (`SecLab`)

### Root Filesystem Layout (Phase 52)
| Path | Contents | Writable? |
| :--- | :--- | :--- |
| `/bin` | `14` built-in `user/*.elf` binaries + `spkg`/compiled `bin/*.elf` executables | Mount point RO; files RW on DiskFS |
| `/etc` | `assoc.db`, `repo.db`, `version.txt`, `motd.txt`, `readme.txt`, `index.html`, `.svc` units | Mount point RO |
| `/media` | Images (`logo.bmp`, `pattern.ppm`) & audio (`chime.wav`, `safira.mel`, `scale.mel`) | Mount point RO |
| `/src` | All `31` native `.dels` and `.s` source files (`demo.dels`, `cutter.dels`, `mix.dels`, `math.s`, ...) | Mount point RO |
| `/sys` | Runtime configs, databases, service units & logs (`config.ini`, `assoc.db`, `db/`, `services/`, `*.log`) | Mount point RO; children RW |
| `/users` | Personal workspace for user-created files and projects | Mount point RO; children RW |

Bare filenames (e.g., `hello.elf`, `version.txt`, `demo.dels`, `logo.bmp`) resolve transparently across **`bin/` -> `etc/` -> `src/` -> `media/`**.

> **On-Demand `/bin` Compilation:** Shell commands backed by native `src/*.dels` tools (`cutter`, `dbg`, `spkg`, `svcctl`, `fw --gui`, `snc`, `sniffer`, `portscan`, `pktcraft`, `shash`, `db`, `httpd`, `maild`, `honeypot`, `ids`, `audit`) automatically compile into `/bin/<app>.elf` on first use (persisted on `SafiraFS v2`, matching `spkg -S`), keeping `/` completely clean. Meanwhile, `SecLab` tabs (`Firewall`, `Sniffer`, `Pentest`, `SOC/IDS`) also invoke kernel APIs directly.

### Graphical Security & Pentest Suite (Phase 53 — `src/gui/secsuite.dels`)
Open from **Start Menu (`Safira` -> `Security Suite`)** or the Column 2 desktop icon **`SecLab`** (shortcuts `1`–`5` switch tabs):

| Tab | Capabilities |
| :--- | :--- |
| **`1:Tools`** | Target file picker (`Prev`/`Next`) with live `VfsDetectMagic` / mismatch badge, **Cutter GUI/Info/Disasm**, **Dbg Demo**, **File Magic**, **FW Status**, **AV Scan**, **DB Users** & output box. |
| **`2:Firewall`** | Live `FwGetStats` bar, **Toggle FW**, **Policy**, **+Deny ICMP**, **+Deny HTTP**, **Clear**, and rules table (`# DIR PROTO ACT PORT HITS`). |
| **`3:Sniffer`** | Live `/32` `FwPktCapture` ring, **Refresh**, **Clear Ring**, **Ping GW**, color-coded rows (`TCP` cyan, `UDP` purple, `ICMP` amber, `FWD` green). |
| **`4:Pentest`** | Target IP presets (`127.0.0.1`, `10.0.2.2`, `10.10.20.10`), **8-port TCP scanner** (`22, 23, 25, 80, 110, 443, 2222, 8080`) with green/red badges, **ICMP TTL=64**, **SHA-256**, **ChaCha20**. |
| **`5:SOC/IDS`** | Live `Role` / `NICs` / `L3 Fwd` / `Fwd/Drp` telemetry, **Toggle Fwd**, **IDS Scan+Ban**, **Audit Sum/Rep**, and **`svcctl`** (`Boot`/`List`/`Logs`/`StopAll`). |

---

**See also:** [Syscall ABI (`1..44`)](syscalls.md) · [Native Toolchain & Services](toolchain.md) · [Cyber Range Lab Guide](../labs/cyber-range.md)
