# Complete File-by-File Code Tour (`v6.3.0`)

Every source file, assembly helper, Ring 3 program, InitRD application, unit file, script, and test baseline in **Kernel Safira `v6.3.0` (`53/53 Phases`)** is listed below with its plain-English role and key symbols.

> New to OS terminology? Read [Getting Started](getting-started.md) first for the boot story and glossary.

---

## 1. Boot & Bare-Metal Runtime (`src/boot/`, `src/rtl/`)

| File | Role & Key Symbols |
| :--- | :--- |
| [`src/boot/linker.ld`](../../src/boot/linker.ld) | Linker script placing kernel at **1 MB (`0x100000`)**, keeping `.multiboot` in the first 8 KB, aligning sections to 4 KB, and exporting `_kernel_end`. |
| [`src/boot/boot.s`](../../src/boot/boot.s) | Multiboot 1 header (`0x1BADB002`), saves `mb_magic`/`mb_info_addr`, builds initial 128 MB identity map (2 MB Huge Pages), transitions 32-bit -> 64-bit Long Mode, sets 16 KB stack, calls `kmain`. |
| [`src/rtl/system.pas`](../../src/rtl/system.pas) | Minimal freestanding `System` unit (`-Us`) required by Free Pascal only (zero host OS calls). Unused by Clang C99. |

---

## 2. CPU Architecture & Interrupts (`src/arch/`) — 7 `.dels` + 2 `.s`

| File | Role & Key Symbols |
| :--- | :--- |
| [`src/arch/ports.dels`](../../src/arch/ports.dels) | 8/16/32-bit port I/O (`InPortB`/`OutPortB`, `InPortW`/`OutPortW`, `InPortL`/`OutPortL`), `IoWait`, `EnableInterrupts`/`DisableInterrupts`, `HaltCpu`, `HaltForever` (`@noreturn`). |
| [`src/arch/gdt.dels`](../../src/arch/gdt.dels) | 13-entry 64-bit GDT (`0x08`/`0x10` kernel, `0x1B`/`0x23` user) + **4 per-CPU TSS descriptors** (`0x28`, `0x38`, `0x48`, `0x58`). `GdtInit`, `GdtSetKernelStack`, `GdtLoadForCpu`. |
| [`src/arch/isr.s`](../../src/arch/isr.s) | GAS Intel glue: `gdt_load`, `idt_load`, `tss_load`, `sched_yield_int` (`int 0x30`), `irq_save_disable`/`irq_restore`, `vmm_*`, MSR/`GS_BASE`, `fpu_init`/`save`/`restore`, `fb_memcpy64`, ISR stubs (`0..48`, `64`, `65`, `128`, `255`), `isr_common_stub`, embedded Ring 3 demo. |
| [`src/arch/pic.dels`](../../src/arch/pic.dels) | Legacy 8259A controller: `PicRemap`, `PicSetMask`/`ClearMask`, `PicMaskAll` (used during IOAPIC handoff), `PicSendEoi`. |
| [`src/arch/idt.dels`](../../src/arch/idt.dels) | 256-entry IDT & central `IsrDispatch`. Configures **Ring 3 `DPL=3` gates** for **`#DB` (`1`)**, **`#BP` (`3`)** (Phase 45 debugger), and **`int 0x80` (`128`)**; reads `CR2` on `#PF` (`14`); routes `IRQ 0`/`1`/`12`, LAPIC timer (`64`), and IPI (`65`). |
| [`src/arch/acpi.dels`](../../src/arch/acpi.dels) | Firmware table parser (`RSDP` -> `RSDT` -> `MADT` + ISO overrides + `FADT`). Temporarily maps `0x0` only to read BDA `0x040E`. Implements `AcpiShutdown` (S5 `PM1a_CNT_BLK` + emulator fallbacks). |
| [`src/arch/ap_trampoline.s`](../../src/arch/ap_trampoline.s) | Copied to physical `0x8000` (`SIPI` vector `0x08`). Brings secondary CPU cores from 16-bit Real Mode -> 32-bit -> 64-bit Long Mode using mailbox `0x8F00` and jumps to `ApMain`. |
| [`src/arch/apic.dels`](../../src/arch/apic.dels) | Local APIC, IOAPIC redirection (MADT ISO), `INIT-SIPI-SIPI` SMP boot, per-CPU `IA32_GS_BASE` blocks, calibrated periodic LAPIC timers, and cross-core IPIs / TLB shootdowns. |

---

## 3. Hardware Drivers (`src/drivers/`) — 13 `.dels` + 1 `.s`

| File | Role & Key Symbols |
| :--- | :--- |
| [`src/drivers/font8x16.s`](../../src/drivers/font8x16.s) | 95 printable ASCII glyphs (`0x20..0x7E`), 16 B/glyph (`1,520 B` total) for linear framebuffer rendering. |
| [`src/drivers/fb.dels`](../../src/drivers/fb.dels) | Bochs VBE (`0x1234:0x1111`) LFB (`640x480x32` / `800x600x32`), RAM back-buffer double buffering (`FbPresent` via `fb_memcpy64`), drawing primitives, cursor sprite, validated `FbBlitRect`. |
| [`src/drivers/console.dels`](../../src/drivers/console.dels) | Unified console delegating to `fb.dels` when active or falling back to `80x25` VGA text (`0xB8000`). Includes 200-line scrollback buffer (Phase 22). |
| [`src/drivers/serial.dels`](../../src/drivers/serial.dels) | UART `COM1` (`0x3F8`, 38400 baud, 8N1) TX/RX, hex/dec logging, and headless QEMU test output channel. |
| [`src/drivers/pit.dels`](../../src/drivers/pit.dels) | PIT 8254 programmable timer running at **100 Hz** (10 ms/tick). `PitInit`, `PitOnTick`, `PitGetTicks`. |
| [`src/drivers/speaker.dels`](../../src/drivers/speaker.dels) | PC Speaker driver (PIT Channel 2 + port `0x61`) with IRQ-driven auto-stop (`SpeakerPlay`, `SpeakerTick`). |
| [`src/drivers/rtc.dels`](../../src/drivers/rtc.dels) | CMOS Real-Time Clock (`0x70`/`0x71`) with BCD decoding, UTC timezone offset, and leap-year Gregorian calendar helpers. |
| [`src/drivers/keyboard.dels`](../../src/drivers/keyboard.dels) | PS/2 Set 1 keyboard (`IRQ 1`): Shift, `Ctrl+A..Z`, `Esc`, `Del`, `Home`/`End`, `PageUp`/`PageDown`, `0xE0` arrows, 128 B IRQ-safe ring buffer, and `0x20` AUX guard so it never steals mouse packets. |
| [`src/drivers/mouse.dels`](../../src/drivers/mouse.dels) | PS/2 mouse (`IRQ 12` / vector `44`): enables 8042 AUX port, decodes 3-byte packets with overflow rejection, clamps to screen bounds. |
| [`src/drivers/pci.dels`](../../src/drivers/pci.dels) | PCI Bus 0 enumerator (`0xCF8`/`0xCFC`), reads vendor/device IDs, classes, and BARs, enables I/O + Memory + DMA Bus Mastering (`$07`). |
| [`src/drivers/ata.dels`](../../src/drivers/ata.dels) | Primary Master ATA PIO disk driver (`0x1F0..0x1F7`), 28-bit LBA 512 B sector R/W + `CACHE FLUSH`. |
| [`src/drivers/virtio.dels`](../../src/drivers/virtio.dels) | Legacy `VirtIO-Blk` split-virtqueue DMA driver (`build/virtio.img`) plus `VirtIO-Net` and `AHCI` (`BAR5`) probing. |
| [`src/drivers/ac97.dels`](../../src/drivers/ac97.dels) | Intel AC97 PCI Bus-Master DMA audio driver for PCM `.wav` playback (alerts, IDS chime, media player). |
| [`src/drivers/e1000.dels`](../../src/drivers/e1000.dels) | **Dual-NIC** Intel E1000e/E1000 driver (`E1000_MAX_NICS = 2`, `eth0`/`eth1`, 32 RX / 8 TX rings each, excludes VirtIO `$1AF4`). Added per-NIC APIs in Phase 50: `E1000GetNicCount`, `IsNicPresent`, `GetNicMac`, `SendPacketOn`, `PollRxOn`. |

---

## 4. Memory Management (`src/mm/`) — 4 `.dels`

| File | Role & Key Symbols |
| :--- | :--- |
| [`src/mm/multiboot.dels`](../../src/mm/multiboot.dels) | Multiboot 1 parser for RAM map, `-initrd` modules, and **`-append` command line** (`MB_FLAG_CMDLINE`, `MbHasCmdline`, `MbReadCmdline`, Phase 50). |
| [`src/mm/pmm.dels`](../../src/mm/pmm.dels) | 4 KB physical frame allocator (bitmap covering up to `128 MB`), protecting kernel, Multiboot tables, and InitRD. |
| [`src/mm/heap.dels`](../../src/mm/heap.dels) | Dynamic kernel heap (`GetMem`/`FreeMem`, `192 KB` initial, 16 B alignment, block splitting and coalescing). |
| [`src/mm/vmm.dels`](../../src/mm/vmm.dels) | 4-level paging (`PML4 -> PDPT -> PD -> PT`), 4 KB pages, NULL guard at `0x0`, shared supervisor-only MMIO PD (`PDPT0[3]`), per-process `CR3` spaces, `VmmIsUserRange`. |

---

## 5. Filesystems & ELF64 Loader (`src/fs/`) — 4 `.dels`

| File | Role & Key Symbols |
| :--- | :--- |
| [`src/fs/vfs.dels`](../../src/fs/vfs.dels) | Hierarchical VFS (**`VFS_MAX_NODES = 128`**), C-ABI `VfsOps` table, **`VfsRegisterSystemDir` FHS mount points**, **`VfsFindExactBySpan` + search-path `VfsFindBySpan`** (`bin/` -> `etc/` -> `src/` -> `media/`), idempotent `VfsCreateDir`, **`sys/assoc.db` registry** (`VfsAssoc*`), and **magic-byte forensics** (`VfsDetectMagic`, `VfsMagicName`, `VfsIsExtMismatch`). |
| [`src/fs/tarfs.dels`](../../src/fs/tarfs.dels) | Read-only POSIX USTAR InitRD parser (**`TARFS_MAX_FILES = 96`**). Pre-registers permanent FHS root mount points (`bin`, `etc`, `media`, `src`, `sys`, `users`) and parent directory prefixes (Phase 52). |
| [`src/fs/diskfs.dels`](../../src/fs/diskfs.dels) | Persistent **`SafiraFS v2`** (`SAFF` magic v2, 32 entries, subdirs, rename, `248 × 4 KB` blocks = `32 KB/file`, 8-slot `512 B` sector cache) backed by `build/disk.img`; skips duplicate dirs on remount (Phase 52). |
| [`src/fs/elf64.dels`](../../src/fs/elf64.dels) | ELF64 loader (`256 KB` max): validates headers, builds isolated `CR3`, loads `PT_LOAD`, zeroes `.bss`, maps stack at `0x40040000`, copies CLI args (`TASK_ARGS_MAX = 128`). |

---

## 6. IPC, Desktop GUI & Networking (`src/ipc/`, `src/gui/`, `src/net/`)

### IPC (`src/ipc/`) — 1 `.dels`
- [`src/ipc/pipe.dels`](../../src/ipc/pipe.dels): `8` shared 256 B ring-buffer IPC pipes (`fd 3..10`) protected by `SpinLock`, returning `PIPE_STATUS_BLOCK` for transparent blocking reads/writes.

### Desktop GUI (`src/gui/`) — 13 `.dels`
| File | Role & Key Highlights |
| :--- | :--- |
| [`src/gui/wm.dels`](../../src/gui/wm.dels) | Double-buffered Window Compositor (`WM_MAX_WINDOWS = 16`): min/max/close, drag/focus/Z-order, Start Menu (`Security Suite`, power actions), Column 2 **`SecLab`** icon, taskbar telemetry, **`128`-line / `8192 B` / `76`-col Terminal** (with amber `>` overflow marker), `WmLaunchElf`, and 6-item `WM_CTX_FILES` "Open With..." menu. |
| [`src/gui/secsuite.dels`](../../src/gui/secsuite.dels) | **5-tab Security & Pentest Suite** (Phase 53): `1:Tools` (target picker, `VfsDetectMagic` badge, Cutter/Dbg/FW/AV/DB), `2:Firewall` (live rules/policy), `3:Sniffer` (color-coded `FwPktCapture` ring), `4:Pentest` (8-port TCP scan, ICMP TTL=64, SHA-256, ChaCha20), `5:SOC/IDS` (L3 Fwd toggle, IDS Scan+Ban, Audit, `svcctl`). |
| [`src/gui/clipboard.dels`](../../src/gui/clipboard.dels) | Shared desktop clipboard (`Ctrl+C` / `Ctrl+X` / `Ctrl+V`). |
| [`src/gui/files.dels`](../../src/gui/files.dels) | File Manager & `/trash` Recycle Bin: scrollable listing, `+Dir`/`+File`, soft-delete/restore, **5-char color badges** (`[DIR]`, `[ELF]`, `[DEL]`, `[OBJ]`, `[ASM]`, `[IMG]`, `[AUD]`, `[WEB]`, `[SVC]`, `[DB ]`, `[LOG]`, `[TXT]`), `FilesOpenSelectedWith`, `FilesInspectSelected`. |
| [`src/gui/ide.dels`](../../src/gui/ide.dels) | DelSafe Graphical IDE with syntax highlighting, mouse cursor placement, `New`/`Save`, and `Build & Run` via `delscc.elf`. |
| [`src/gui/settings.dels`](../../src/gui/settings.dels) | Control Panel: 5 tabs, live themes, grid toggle, dynamic `640x480x32`/`800x600x32` BGA switching, persisted in `sys/config.ini`. |
| [`src/gui/calendar.dels`](../../src/gui/calendar.dels) | Interactive Gregorian calendar window & taskbar clock. |
| [`src/gui/calc.dels`](../../src/gui/calc.dels) | Built-in 64-bit calculator (`DEC` / `HEX`). |
| [`src/gui/taskmgr.dels`](../../src/gui/taskmgr.dels) | Task Manager with live CPU/RAM bars and `End Task` / reap action. |
| [`src/gui/notes.dels`](../../src/gui/notes.dels) | Persistent Notes editor (`NotesLoadFile` added in Phase 51 for `.txt`/`.log`/`.svc` launch). |
| [`src/gui/browser.dels`](../../src/gui/browser.dels) | Graphical HTTP/text browser (`boot_gui=1`; `BrowserLoadFile` added in Phase 51 for `.html`/`.htm`). |
| [`src/gui/imgview.dels`](../../src/gui/imgview.dels) | BMP/PPM image viewer with `1x`/`2x`/`4x` zoom. |
| [`src/gui/player.dels`](../../src/gui/player.dels) | Chiptune (`.mel`) & AC97 PCM (`.wav`) music player. |

### Networking & Firewall (`src/net/`) — 4 `.dels`
| File | Role & Key Highlights |
| :--- | :--- |
| [`src/net/firewall.dels`](../../src/net/firewall.dels) | 16-rule packet firewall (`FW_DIR_IN`, `FW_DIR_OUT`, **`FW_DIR_FWD = 3`**), drop log (`16` entries), and **32-entry `FwPktCapture` (`48 B`) sniffer ring** (Phase 46). |
| [`src/net/net.dels`](../../src/net/net.dels) | Ethernet II, **per-NIC ARP cache** (`8` slots), IPv4, ICMP (`NetPingTtl`), UDP, **`NetApplyCmdline`** (`ip=`, `mask=`, `gw=`, `dns=`, `ip1=`, `mask1=`, `role=`, `fwd=`), **`NetSelectOutNic`**, **`NetForwardIpv4Frame`** (`TTL - 1` + checksum + `FW_DIR_FWD`), **`NetRouterPollOnce`**. |
| [`src/net/dns.dels`](../../src/net/dns.dels) | UDP DNS resolver (`10.0.2.3:53`) supporting `CNAME` chains and `0xC0` pointer compression. |
| [`src/net/tcp.dels`](../../src/net/tcp.dels) | Minimal TCP HTTP/1.0 client (`TcpHttpGet`) plus **12-slot SMP-safe socket table** (`TCP_MAX_SOCKS = 12`) with loopback + wire support, `ownerTid` auto-cleanup (`TcpCloseByOwner`), `TcpProbePort`, and loopback SYN capture for IDS visibility. |

---

## 7. Concurrency, Scheduling, Syscalls, Shell & Kernel Entry

| File | Role & Key Symbols |
| :--- | :--- |
| [`src/sched/spinlock.dels`](../../src/sched/spinlock.dels) | IRQ/SMP-safe `SpinLock` using `AtomicCompareExchange`, `MemoryFence`, `CompilerFence`, and `CpuRelax` (`pause`). |
| [`src/sched/sched.dels`](../../src/sched/sched.dels) | `16`-TCB SMP scheduler: `FXSAVE`/`FXRSTOR`, per-process FDs (`16`/task), `sbrk`, `TASK_SLEEPING`/`BLOCKED`/`EXITING`, plus **Phase 45 debug engine** (`TASK_STOPPED`, 4 software breakpoints per task, `SchedDebugAttachStopped`, `OnDebugTrap`, `GetRegs`, `SetBp`/`ClearBp`, `Resume`, `PeekByte`). |
| [`src/sched/syscall.dels`](../../src/sched/syscall.dels) | `int 0x80` dispatcher handling **all `44` syscalls (`1..44`)**, `WNOHANG` on `SYS_WAITPID (20)`, `TcpCloseByOwner` cleanup on `SYS_EXIT`/`SYS_KILL`, and strict `VmmIsUserRange` pointer validation. |
| [`src/shell/shell.dels`](../../src/shell/shell.dels) | Interactive `safira>` kernel task: **60 commands**, `|` pipes, `>` redirection, path normalization (`pwd`/`cd`), 16-entry history, 200-line scrollback, and `ShellRunNativeElf` helper. |
| [`src/kernel.dels`](../../src/kernel.dels) | `kmain` orchestrator, `DelSafePanic`, `VfsAssocLoad()`, and deterministic self-tests for **Phases 4–53**. |

---

## 8. Ring 3 Userland (`user/`) — 14 Built-In ELFs + Runtime

- **Runtime & Linking:** [`user/user.ld`](../../user/user.ld) (base `0x40000000`), [`user/crt0.s`](../../user/crt0.s) (startup + `int 0x80` wrappers `1..44` + `memset` + SSE helpers), [`user/libuser.dels`](../../user/libuser.dels) (Ring 3 library, structs, `WNOHANG`, `DebugCtl`/`Tcp*`/`Net*`, user `DelSafePanic`).
- **Native Toolchain:**
  - [`user/delscc.dels`](../../user/delscc.dels) — strict DelSafe `v0.7.0` -> x86_64 ELF64 / `.sobj` compiler (`24 KB` source / `32 KB` output capacity, inline ASM, Ring 3 SDK builtins).
  - [`user/sasm.dels`](../../user/sasm.dels) — 2-pass Intel-syntax x86_64 assembler (emits ELF64 or `.sobj`).
  - [`user/slink.dels`](../../user/slink.dels) — `.sobj` linker supporting bidirectional DelSafe <-> ASM calls.
- **Core Demos & Utilities:** [`hello.s`](../../user/hello.s), [`fib.dels`](../../user/fib.dels), [`shell_user.dels`](../../user/shell_user.dels), [`pipe_prod.dels`](../../user/pipe_prod.dels), [`pipe_cons.dels`](../../user/pipe_cons.dels), [`edit.dels`](../../user/edit.dels) (full-screen editor), [`snake.dels`](../../user/snake.dels) (graphical Snake + PC Speaker SFX), [`gfx_demo.dels`](../../user/gfx_demo.dels), [`posix_demo.dels`](../../user/posix_demo.dels), [`fpu_demo.dels`](../../user/fpu_demo.dels), [`top.dels`](../../user/top.dels).

---

## 9. InitRD Native Apps, Daemons, Security Lab & Assets (`initrd/`)

Compiled *inside* Kernel Safira by `delscc.elf` (or assembled by `sasm.elf`), plus unit files, databases, and media assets:

| Group | Files |
| :--- | :--- |
| **Package & Service Managers** | `spkg.dels`, `repo.db` (`23` packages), `safirad.dels`, `svcctl.dels`, `heartbeat.dels`, `heartbeat.svc`, `crash_svc.svc` |
| **Desktop & Utility Apps** | `calc_app.dels`, `notes_app.dels`, `media_app.dels`, `taskmgr_app.dels`, `safira_web.dels`, `vfs_demo.dels` |
| **Firewall, AV & Reverse Eng. (Phases 40–45)** | `safira_fw.dels`, `safira_av.dels`, `sim_sample.dels`, `cutter.dels` (ELF64 inspector/disasm/entropy/patcher/GUI), `crackme1.dels`, `crackme2.dels`, `safira_dbg.dels` (`INT 3` / single-step debugger) |
| **Network Tools (Phase 46)** | `sniffer.dels`, `portscan.dels`, `snc.dels` (multi-word Netcat), `pktcraft.dels` (custom-TTL ICMP/TCP) |
| **Crypto & Database (Phase 47)** | `shash.dels` (`sha256`, `salt`, `xor`, `chacha20`), `safira_db.dels` (`SafiraFS v2` `users`/`messages`, `plain` vs. `sha256`) |
| **Target Services (Phase 48)** | `safira_httpd.dels` + `httpd.svc` + `index.html` (port 80, `--lab` path traversal), `safira_maild.dels` + `maild.svc` (SMTP 25 / POP3 110), `honeypot.dels` + `honeypot.svc` (Telnet 23 / SSH 2222) |
| **Blue Team SOC (Phase 49)** | `safira_ids.dels` + `ids.svc` (PORTSCAN/FLOOD/HONEYPOT_HIT/WEB_ATTACK, AC97 chime, Fail2Ban `--ban`), `safira_audit.dels` (unified log aggregator & report) |
| **Toolchain Demos** | `demo.dels`, `asm_demo.dels`, `mix.dels`, `math.s`, `hello_asm.s` |
| **Config & Media Assets** | `assoc.db` (`16` default extension rules -> `sys/assoc.db`), `logo.bmp`, `pattern.ppm`, `chime.wav`, `safira.mel`, `scale.mel`, `motd.txt`, `readme.txt`, `version.txt` *(do not change its `safira-0.8` prefix!)* |

---

## 10. Scripts & Regression Baseline (`scripts/`, `tests/`)

| File | Purpose |
| :--- | :--- |
| [`scripts/build.ps1`](../../scripts/build.ps1) / [`scripts/build.sh`](../../scripts/build.sh) | Dual-backend build pipeline (`pascal` / `c`): GAS Intel + `delsafec` + `ppcx64`/`clang` + `ld` + `objcopy` (`elf32-i386` Multiboot wrapper) + **FHS USTAR `initrd.tar` (`bin/`, `etc/`, `media/`, `src/`)** + blank `disk.img`/`virtio.img` creation. |
| [`scripts/run.ps1`](../../scripts/run.ps1) / [`scripts/run.sh`](../../scripts/run.sh) | Launches QEMU (`-smp 2`, IDE, VirtIO, E1000e, AC97, BGA). With `-Test` / `--test`, runs **Boot #1 + DiskFS persistence check + Boot #2** against the golden serial baseline. |
| [`scripts/cyberrange.ps1`](../../scripts/cyberrange.ps1) / [`scripts/cyberrange.sh`](../../scripts/cyberrange.sh) | 1-command **3-VM Red <-> Router/FW <-> Blue** QEMU multicast launcher (`-DryRun`/`--dry-run`, `-HostFwd`/`--hostfwd`). |
| [`tests/expected_serial.log`](../../tests/expected_serial.log) | Golden COM1 serial output baseline verifying Phases 1–53. |
