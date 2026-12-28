# Architecture Overview — Kernel Safira `v6.3.0` (Phases 1–53)

This document is the complete technical architecture reference for **Kernel Safira `v6.3.0`**: **`50`** kernel `.dels` modules (+ `4` GAS Intel `.s` files + `system.pas`), **`44`** syscalls (`int 0x80`), **`60`** shell commands, **`14`** built-in `user/` ELF64 binaries, **`23`** `spkg` packages, Unix/FHS root hierarchy (`/bin`, `/etc`, `/media`, `/src`, `/sys`, `/users`) with search path, **5-tab Graphical Security & Pentest Suite (`secsuite.dels`)**, Dual-NIC E1000 L3 forwarding, Ring 3 `#BP`/`#DB` debugging, `sys/assoc.db` extension/magic-byte forensics, and dual-backend **Free Pascal `3.2.2`** / **Clang C99** compilation.

> Looking for the early minimal boot snapshot? See [Phase 1 History](phase1-history.md).

---

## 1. Layered System Diagram

```text
+-----------------------------------------------------------------------------+
|             Userland (Ring 3 / CPL = 3, Isolated per-process CR3)           |
|  14 built-in ELFs: hello · fib · shell_user · pipe_* · edit · delscc v3     |
|  sasm · slink · snake · gfx_demo · posix_demo · fpu_demo · top              |
|  Native delscc apps (initrd/): spkg (23 pkgs) · safirad · svcctl · cutter   |
|  safira_dbg · sniffer · portscan · snc · pktcraft · shash · safira_db       |
|  safira_httpd · safira_maild · honeypot · safira_ids · safira_audit         |
|  safira_web · safira_fw · safira_av · calc/notes/media/taskmgr apps         |
+-----------------------------------------------------------------------------+
                    |  int 0x80 (DPL = 3, syscalls 1..44, WNOHANG)
                    |  #DB (vec 1) / #BP (vec 3, DPL = 3, TASK_STOPPED)
                    v
+-----------------------------------------------------------------------------+
|                  Kernel Safira — Modular Monolithic (Ring 0)                |
|                                                                             |
|  shell/    shell.dels   (60 cmds, history, scrollback, | and >, cwd)        |
|  gui/      wm (128-line Term, SecLab, WM_CTX_FILES) · secsuite (5 tabs)     |
|            files (badges) · ide · settings · calendar · calc · taskmgr      |
|            notes · browser · imgview · player · clipboard                   |
|  net/      firewall (16 rules, FW_DIR_FWD=3, 32-slot capture ring)          |
|            net (Dual-NIC ARP/IPv4/ICMP/UDP, cmdline, L3 forwarding)         |
|            dns (10.0.2.3:53, CNAME/0xC0) · tcp (12 sockets + ownerTid)      |
|  ipc/      pipe.dels    (8 x 256 B ring buffers + SpinLock)                 |
|  fs/       vfs (128 nodes, FHS search path, sys/assoc.db, magic bytes)      |
|            tarfs (96 files, /bin /etc /media /src /sys /users)              |
|            diskfs (SafiraFS v2, 32 KB/file, 8-slot cache) · elf64 (256 KB)  |
|  sched/    spinlock · sched (16 TCBs, SMP, FPU/SSE, FDs, sbrk, #BP/#DB)     |
|            syscall (1..44, VmmIsUserRange, TcpCloseByOwner)                 |
|  mm/       multiboot (-initrd, -append) · pmm · heap (192 KB) · vmm         |
|  drivers/  fb (BGA 640x480/800x600) · font8x16.s · console · serial · pit   |
|            speaker · rtc · keyboard · mouse · pci · ata · virtio · ac97     |
|            e1000 (Dual-NIC eth0/eth1, 32 RX / 8 TX rings each)              |
|  arch/     ports · gdt (4 TSS) · pic · idt · isr.s · acpi (S5) · apic       |
|            ap_trampoline.s (16 -> 32 -> 64-bit SMP)                         |
|  boot/     boot.s (Multiboot 1 -> Long Mode) · linker.ld (1 MB)             |
|  rtl/      system.pas (Free Pascal backend only)                            |
+-----------------------------------------------------------------------------+
                    |  MMIO / PMIO / DMA / IRQs / IPIs / mcast
                    v
 [ x86_64 Hardware / QEMU (-smp 2, e1000e x2, IDE, VirtIO, AC97, BGA) ]
```

---

## 2. Boot & Self-Test Sequence (`kmain`)

When booted with `qemu -smp 2 -kernel build/kernel.elf -initrd build/initrd.tar` (plus IDE `disk.img`, `virtio.img`, `e1000e`, `AC97`, and optional `-append`):

1. **`src/boot/boot.s` (`_start` -> `long_mode_entry`):** saves Multiboot `EAX`/`EBX`, builds a temporary 128 MB identity map (2 MB Huge Pages), enables `PAE`, `EFER.LME`, `CR0.PG`, loads 64-bit GDT, sets 16 KB stack, and calls `kmain(mbMagic, mbInfoAddr)`.
2. **Core Bring-Up (`src/kernel.dels`):**
   - `SerialInit` (`COM1 0x3F8`) & `ConsoleInit` (VGA `0xB8000` fallback)
   - `GdtInit` (13-entry GDT + 4 per-CPU TSS descriptors)
   - `PmmInit` + `HeapInit` + `VmmInit` (4 KB paging, NULL guard `0x0`, shared MMIO PD `PDPT0[3]`)
   - `VfsInit` + `TarFsMountFromMultiboot` (`96` files) + `VfsAssocLoad()` (`sys/assoc.db`, Phase 51)
   - `PciInit` + `VirtioInit` + `AtaInit` + `DiskFsMount` (`SafiraFS v2`)
   - `PicRemap` + `PitInit(100)` + `KeyboardInit` + `SchedInit` (FPU/SSE `FXSAVE`/`FXRSTOR`) + `PipeInit` + `SyscallInit` + `IdtInit` + `EnableInterrupts`
   - `E1000Init` (Dual-NIC `eth0`/`eth1`) + `NetInit` + `NetApplyCmdline` (parses Multiboot `-append`)
   - `AcpiInit` + `ApicInit` (`INIT-SIPI-SIPI`, `IOAPIC`, `IA32_GS_BASE`, LAPIC timers, IPI) + `FbInit` + `MouseInit` + `Ac97Init` + `RtcInit`
3. **Self-Tests (Phases 4–53):** validates memory, VMM, VFS/TarFS, DiskFS persistence, scheduler/SpinLocks, Ring 3 ELF64, IPC pipes, ARP/ICMP/DNS/TCP, SMP AP #1, double-buffered GUI/mouse, `VirtIO-Blk` DMA, FPU/SSE isolation, scrollback/history, WM v2, Terminal, File Manager/`/trash`, IDE, Control Panel, RTC, AC97, firewall, `delscc`/`sasm`/`slink`, `safira_web`/`fw`/`av`, `spkg`, `safirad`/`svcctl` (`WNOHANG`), `cutter` + CrackMes (Phase 44), `safira_dbg` `#BP`/`#DB` (Phase 45), TCP sockets + sniffer/portscan/snc/pktcraft (Phase 46), `shash`/`safira_db` (Phase 47), `httpd`/`maild`/`honeypot` (Phase 48), `ids`/`audit` (Phase 49), Dual-NIC L3 forwarding + `-append` (Phase 50), `assoc`/`open`/`file` magic-byte checks (Phase 51), FHS root mount points + VFS search path (Phase 52), and the 5-tab Graphical Security & Pentest Suite (Phase 53).
4. **Handoff:** prints the `v6.3.0` banner on the framebuffer and calls `TaskSpawn(ShellTaskMain, 0)`.

Any failed `require` contract or `Assert` triggers `DelSafePanic(msg, fileName, line)` -> COM1 + red screen -> `HaltForever()`.

---

## 3. Physical & Virtual Memory Map

| Address | Size / Range | Purpose | Module |
| :--- | :--- | :--- | :--- |
| `0x00000000` | `4 KB` | **Unmapped** (*NULL guard*) — briefly mapped only to read BDA `0x040E` in `AcpiInit` | `vmm.dels`, `acpi.dels` |
| `0x00008000` | `< 4 KB` | AP real-to-long-mode trampoline (`SIPI` vector `0x08`) | `ap_trampoline.s`, `apic.dels` |
| `0x00008F00` | `32 B` | SMP AP startup mailbox (`pml4Phys`, `apStackTop`, `apEntryAddr`, `apId`) | `ap_trampoline.s`, `apic.dels` |
| `0x000B8000` | `4 KB` | Legacy VGA text buffer `80x25` (fallback when BGA inactive) | `console.dels` |
| `0x00100000`–`_kernel_end` | Variable | Kernel Safira image (`.multiboot`, `.text`, `.rodata`, `.data`, `.bss`) | `linker.ld` |
| `_kernel_end`–`0x08000000` | Up to `128 MB` | Free 4 KB physical frames (`32,768` max, 4 KB bitmap) | `pmm.dels` |
| Dynamic region | `300+` pages | Double-buffer RAM back buffer (`FbBackAddr`) | `fb.dels` |
| Dynamic region | Split VQ + `4 KB` | Legacy `VirtIO-Blk` split virtqueue + DMA page | `virtio.dels` |
| Dynamic region | `192 KB`+ | Kernel heap (`HEAP_MAGIC = 0x53414648`, 16 B aligned) | `heap.dels` |
| `0x40000000`–`0x40020000` | Up to `32` pages | Private per-process ELF64 `PT_LOAD` area (`CR3` isolated) | `elf64.dels`, `user/user.ld` |
| `0x40020000`–`0x40038000` | Up to `96 KB` | Private per-process dynamic heap (`SYS_SBRK`, reclaimed on exit) | `sched.dels` |
| `0x40040000` | `4 KB` | Private per-process Ring 3 stack (`USER_STACK_VADDR`, `VMM_USER`) | `sched.dels` |
| `0xC0000000`–`0xFFFFFFFF` | `PDPT0[3]` | **Shared supervisor-only MMIO PD** (E1000 `BAR0`, `IOAPIC`, `LAPIC`, BGA LFB, AC97, AHCI) | `vmm.dels` |

---

## 4. CPU Structures (GDT, Per-CPU TSS, IDT & FPU/SSE)

### 64-bit GDT (`src/arch/gdt.dels`, 13 entries, `limit = 103`)

| Index | Selector | Type | Privilege |
| :--- | :--- | :--- | :--- |
| `0` | `0x00` | Null descriptor | — |
| `1` | `0x08` | 64-bit Code (Kernel) | Ring 0 (`CPL=0`) |
| `2` | `0x10` | 64-bit Data (Kernel) | Ring 0 (`CPL=0`) |
| `3` | `0x18` -> `0x1B` | 64-bit Code (User) | Ring 3 (`CPL=3`) |
| `4` | `0x20` -> `0x23` | 64-bit Data (User) | Ring 3 (`CPL=3`) |
| `5–12` | `0x28`, `0x38`, `0x48`, `0x58` | **4 per-CPU 64-bit TSS** descriptors (`16 B` each, `Tss64 = 104 B`) | Ring 0 |

### IDT Vectors (`src/arch/idt.dels`, `src/arch/isr.s`)

| Vector(s) | Source | Flags / DPL | Behavior |
| :--- | :--- | :--- | :--- |
| `1` (`#DB`) | Hardware single-step | **`DPL=3`** | Debug trap (`RFLAGS.TF`): parks task in `TASK_STOPPED`, clears `TF` |
| `3` (`#BP`) | `INT 3` (`0xCC`) | **`DPL=3`** | Software breakpoint: restores original opcode, rewinds `RIP -= 1`, parks in `TASK_STOPPED` |
| `14` (`#PF`) | Page fault | Ring 0 | Reports faulting address from `CR2` |
| `0..31` (others) | CPU exceptions | Ring 0 | Logged to COM1 and screen |
| `32` (`IRQ 0`) | PIT 8254 (IOAPIC ISO) | Ring 0 | `PitOnTick`, `ApicSendEoi`, BSP preemption |
| `33` (`IRQ 1`) | PS/2 keyboard | Ring 0 | `KeyboardOnIrq` (AUX guard `0x20`), `ApicSendEoi` |
| `44` (`IRQ 12`) | PS/2 mouse | Ring 0 | `MouseOnIrq` (3-byte packet decoder), `ApicSendEoi` |
| `48` (`0x30`) | Software (`sched_yield_int`) | Ring 0 | `SchedOnYield` (BSP or AP) |
| `64` (`0x40`) | Local APIC timer | Ring 0 | `ApicOnTimerTick`, `ApicSendEoi`, `SchedOnApicTimerTick` |
| `65` (`0x41`) | Cross-core IPI | Ring 0 | `ApicOnIpi` (TLB shootdown `invlpg`), `ApicSendEoi`, `SchedOnIpi` |
| `128` (`0x80`) | Software (`int 0x80`) | **`0xEE` (`DPL=3`)** | `SyscallDispatch` (syscalls **`1..44`**, `WNOHANG` on `20`) |
| `255` (`0xFF`) | APIC spurious | Ring 0 | Ignored (no EOI sent) |

---

## 5. Key Architectural Subsystems (`v5.1 -> v6.3`)

### Ring 3 Debug Engine (Phase 45 — `idt.dels`, `sched.dels`, `syscall.dels`)
- Adds **`TASK_STOPPED`** state to the 16-TCB scheduler plus **4 per-task software breakpoints** (`bpUsed`, `bpAddr`, `bpOrig`).
- `DBG_OP_SPAWN_STOPPED` loads an ELF64 image and parks it at entry before its first instruction executes.
- `SchedDebugSetBp` translates virtual -> physical (`SchedTaskVirtToPhys`), records the original byte, and writes `0xCC`.
- On `#BP` (`3`), `SchedOnDebugTrap` automatically restores the original instruction byte and backs up `RIP` so resuming or single-stepping never re-executes a stale breakpoint.
- Exposed to Ring 3 via **`SYS_DEBUG (40)`** — consumed by `initrd/safira_dbg.dels`.

### Passive TCP Sockets & Capture Ring (Phases 46, 48 & 49 — `tcp.dels`, `firewall.dels`)
- **12-slot SMP-safe TCP socket table (`TCP_MAX_SOCKS = 12`)** supporting both `127.0.0.1` loopback and real E1000 wire connections (`TcpSockListen`, `Accept`, `Connect`, `Send`, `Recv`, `Close`, `ProbePort`).
- **Socket Ownership (`ownerTid`):** every accepted/listening/connected socket stores its owning task ID. `SYS_EXIT` and `SYS_KILL` invoke `TcpCloseByOwner(tid)` so stopping daemons (`safirad --stop-all`) cleanly frees bound ports.
- **32-entry Sniffer Ring (`FwPktCapture`, `48 B` packed):** hooked into RX, TX, **and closed-port loopback SYN attempts** (Phase 49) so `sniffer` and `safira_ids` observe port scans reliably.
- Exposed via **`SYS_TCP_LISTEN (41)`**, **`SYS_TCP_SOCK (42)`**, **`SYS_NET_SNIFF (43)`**, and **`SYS_NET_CRAFT (44)`**.

### Dual-NIC E1000, Multiboot `-append` & L3 IPv4 Forwarding (Phase 50 — `e1000.dels`, `multiboot.dels`, `net.dels`, `firewall.dels`)
- **`multiboot.dels`:** checks `MB_FLAG_CMDLINE` (`MbHasCmdline`, `MbReadCmdline`) to parse `-append` strings such as `ip=10.10.10.1 mask=255.255.255.0 ip1=10.10.20.1 mask1=255.255.255.0 role=router fwd=1`.
- **`e1000.dels`:** generalized to **`E1000_MAX_NICS = 2`** (`eth0`/`eth1`), explicitly ignoring VirtIO-Net (`$1AF4`) while staying 100% backwards-compatible with single-NIC boots.
- **`net.dels` + `firewall.dels`:** adds an 8-slot per-NIC ARP cache, `NetSelectOutNic`, **`FW_DIR_FWD = 3`** rule direction, `NetForwardIpv4Frame` (drops if `ttl <= 1` or blocked by `FW_DIR_FWD`, decrements `TTL`, recomputes IPv4 header checksum), and `NetRouterPollOnce` (invoked via `router run`).

### VFS `128` / TarFS `96`, `sys/assoc.db` & Magic-Byte Forensics (Phases 48 & 51 — `vfs.dels`, `tarfs.dels`, `gui/*`)
- Capacity raised to **`VFS_MAX_NODES = 128`** and **`TARFS_MAX_FILES = 96`** (all `ReadDir` loops updated to `idx < 128`).
- **`initrd/assoc.db` -> `sys/assoc.db`:** 16 default extension-to-app mappings (`ide`, `browser`, `notes`, `imgview`, `player`, `exec`, `cutter`, `db`), loaded at boot via `VfsAssocLoad()` and editable via `assoc`.
- **Magic-Byte Detection (`VfsDetectMagic`):** reads the first 64 bytes to classify `DIR`, `EMPTY`, `ELF64`, `SOBJ`, `BMP`, `PPM`, `WAV`, `HTML`, `ASCII`, or `BINARY`. `VfsIsExtMismatch` flags disguised binaries (e.g., an ELF64 renamed to `.txt`).
- **GUI Integration:** `files.dels` renders 5-char color-coded badges and routes double-click/Enter through `sys/assoc.db`; `wm.dels` provides the 6-item `WM_CTX_FILES` menu (`Open`, `IDE`, `Cutter`, `Inspect`, `Copy Path`, `Trash`); `browser.dels` (`BrowserLoadFile`) and `notes.dels` (`NotesLoadFile`) accept direct file paths.

### Unix/FHS Directory Hierarchy & VFS Search Path (Phase 52 — `build.{ps1,sh}`, `vfs.dels`, `tarfs.dels`, `diskfs.dels`)
- `initrd.tar` is packed into clean FHS directories (`bin/` for `14` built-in ELFs, `src/` for `.dels`/`.s`, `media/` for `.bmp`/`.ppm`/`.wav`/`.mel`, `etc/` for `.db`/`.svc`/`.txt`/`.html`), leaving host `initrd/` files untouched.
- `TarFsMountFromMultiboot` pre-registers 6 permanent read-only system mount points via `VfsRegisterSystemDir`: **`bin`, `etc`, `media`, `src`, `sys`, `users`**.
- `VfsFindExactBySpan` handles exact/mutating checks while `VfsFindBySpan` adds a transparent search path (`bin/` -> `etc/` -> `src/` -> `media/`) for bare filenames so legacy commands keep working unchanged.
- `VfsCreateDir` is idempotent on existing dirs, and `DiskFsMount` deduplicates persisted `sys`/`bin` entries from older disks.

### Graphical Security & Pentest Suite & Terminal Polish (Phase 53 — `src/gui/secsuite.dels`, `wm.dels`, `shell.dels`)
- **`secsuite.dels` (50th kernel module / 13th GUI module):** 5-tab window (`1:Tools`, `2:Firewall`, `3:Sniffer`, `4:Pentest`, `5:SOC/IDS`) accessible from the **Safira** Start Menu (`Security Suite`) and the Column 2 desktop icon **`SecLab`**. Bumps `WM_MAX_WINDOWS = 16` (`WM_APP_SECSUITE = 15`).
- Directly calls `FwGetStats`/`FwAddRule`/`FwClearRules`, `FwGetCapture`, `TcpProbePort`, `NetPingTtl`, `NetSetForwarding`, `VfsDetectMagic`, and delegates CLI actions (`cutter`, `dbg --demo`, `shash`, `ids --scan --ban`, `audit`, `svcctl`) via `WmShellCb.execFn`.
- **GUI Terminal polish:** raised `WM_TERM_MAX_LINES` (`64 -> 128`), `WmTermOutBuf`/`ShellGuiCapBuf` (`4096 -> 8192 B`), `wrapCols` (`44 -> 76`) with amber `>` overflow markers on narrow windows, and aligned all 62 lines of `ShellCmdHelp` (max `59` chars).

---

## 6. Dual-Backend Build Pipeline & Verified `v6.3.0` Sizes

```text
boot.s, isr.s, ap_trampoline.s, font8x16.s
        +-> x86_64-elf-as (GAS Intel) ------------------> build/*.o

src/**/*.dels  (50 modules)
        +-> (pascal) delsafec emit pascal --unit --freestanding -> generated/*.pas
        |            ppcx64 -n -Tlinux -Us (system.pas) ---------> build/*.o
        +-> (c)      delsafec emit c --unit --freestanding ------> generated_c/*.{h,c}
                     clang --target=x86_64-none-elf -std=c99
                     -ffreestanding -masm=intel -mno-red-zone ---> build/*.o

All build/*.o -> x86_64-elf-ld -T src/boot/linker.ld -> build/kernel64.elf
              -> x86_64-elf-objcopy -O elf32-i386 ----> build/kernel.elf (Multiboot 1)

user/* (14 ELFs) -> as/delsafec + crt0.s + user.ld ----> build/*.elf
initrd/* + 14 ELFs -> FHS USTAR packer ----------------> build/initrd.tar (bin/etc/media/src)
1 MB raw disk / 64 KB VirtIO disk (if missing) --------> build/disk.img, build/virtio.img
```

### Verified `v6.3.0` Artifacts

| Backend | `build/kernel.elf` | `build/initrd.tar` | Regression Status |
| :--- | ---: | ---: | :--- |
| **Free Pascal `3.2.2`** | **`866,212 B`** | **`1,076,224 B`** | `[PASS]` (Boot #1 + DiskFS + Boot #2) |
| **Clang C99 (`x86_64-none-elf`)** | **`515,028 B`** | **`636,416 B`** | `[PASS]` (Boot #1 + DiskFS + Boot #2) |

### Notable C99 Backend Flags
`clang --target=x86_64-none-elf -std=c99 -ffreestanding -masm=intel -mcmodel=small -mno-red-zone -mno-sse -mno-sse2 -mno-mmx -fno-stack-protector -fno-pic -fno-pie -O1`
- `-mno-red-zone` prevents interrupts from corrupting stack data below `rsp` in kernel code.
- `-mno-sse -mno-sse2 -mno-mmx` keeps kernel code integer-only while Ring 3 userland freely runs SSE/Float64 protected by `FXSAVE`/`FXRSTOR`.

---

**See also:** [Syscall ABI (`1..44`)](../reference/syscalls.md) · [Shell & Apps (`60` cmds)](../reference/shell-and-apps.md) · [Native Toolchain & Services](../reference/toolchain.md) · [Phase 1 History](phase1-history.md)
