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
│   │   ├── isr.s                # GDT/IDT/TSS, ISRs (0..48,64,65,128,255), MSR/GS, FPU, fb_memcpy64
│   │   ├── ap_trampoline.s      # 16 -> 32 -> 64-bit AP core startup trampoline (0x8000)
│   │   ├── ports.dels           # x86 port I/O (8/16/32-bit, io_wait, sti/cli/hlt)
│   │   ├── gdt.dels             # 13-entry 64-bit GDT + 4 per-CPU TSS descriptors (0x28..0x58)
│   │   ├── pic.dels             # PIC 8259A remapping, masking (`PicMaskAll`), and EOI
│   │   ├── idt.dels             # IDT (0..48, 44, 64, 65, 128, 255), #PF (CR2), IsrDispatch
│   │   ├── acpi.dels            # ACPI parser (RSDP/RSDT/MADT/ISO/FADT) + S5 shutdown
│   │   └── apic.dels            # Local APIC, IOAPIC routing, GS_BASE, timers, IPI/TLB shootdown
│   ├── drivers/
│   │   ├── font8x16.s           # 95-glyph ASCII (0x20..0x7E) 8x16 bitmap font (1520 B)
│   │   ├── fb.dels              # BGA 640x480x32 LFB, double buffering, primitives, cursor sprite
│   │   ├── console.dels         # Unified console (BGA framebuffer + VGA 0xB8000 fallback)
│   │   ├── serial.dels          # UART COM1 driver (0x3F8 TX/RX, hex/dec)
│   │   ├── pit.dels             # PIT 8254 timer driver (IRQ 0 at 100 Hz)
│   │   ├── keyboard.dels        # IRQ-safe PS/2 keyboard (extended keys, Ctrl+A..Z, AUX guard)
│   │   ├── mouse.dels           # PS/2 mouse driver (IRQ 12, 3-byte packet decoder)
│   │   ├── pci.dels             # PCI Bus 0 enumerator + I/O/Mem/BusMaster enable
│   │   ├── ata.dels             # Primary Master ATA PIO disk driver (28-bit LBA)
│   │   ├── virtio.dels          # Legacy VirtIO-Blk DMA driver + VirtIO-Net/AHCI probe
│   │   └── e1000.dels           # Intel E1000e/E1000 NIC driver (32 RX / 8 TX rings)
│   ├── mm/
│   │   ├── multiboot.dels       # Multiboot 1 parser (MultibootInfo, MmapEntry, Module)
│   │   ├── pmm.dels             # Physical Memory Manager (4 KB bitmap, InitRD protection)
│   │   ├── heap.dels            # Kernel Heap (GetMem/FreeMem with split and coalescing)
│   │   └── vmm.dels             # 4 KB VMM, shared MMIO PD, per-process CR3 spaces
│   ├── fs/
│   │   ├── vfs.dels             # Hierarchical VFS (128 nodes, FHS mount pts, search path, assoc.db, magic)
│   │   ├── tarfs.dels           # POSIX USTAR InitRD reader (96 entries, FHS /bin /etc /media /src /sys /users)
│   │   ├── diskfs.dels          # SafiraFS v2 (SAFF, 32 entries, subdirs, 32 KB/file, 8-slot cache)
│   │   └── elf64.dels           # ELF64 loader (per-process CR3, PT_LOAD, args, 256 KB max)
│   ├── ipc/
│   │   └── pipe.dels            # Shared IPC pipes (8 x 256 B ring buffers + SpinLock)
│   ├── gui/                     # 13 desktop modules (wm, secsuite, files, ide, settings, browser, ...)
│   │   ├── wm.dels              # Double-buffered Compositor, SecLab icon, 128-line Terminal, WM_CTX_FILES
│   │   ├── secsuite.dels        # 5-tab Security & Pentest Suite (Tools/Firewall/Sniffer/Pentest/SOC)
│   │   └── files.dels           # File Manager, /trash, 5-char color badges, Open With
│   ├── net/
│   │   ├── firewall.dels        # 16-rule packet firewall (FW_DIR_FWD=3) + 32-slot capture ring
│   │   ├── net.dels             # Dual-NIC ARP/IPv4/ICMP/UDP, Multiboot -append, L3 forwarding
│   │   ├── dns.dels             # DNS client (10.0.2.3:53, CNAME + 0xC0 compression)
│   │   └── tcp.dels             # Minimal HTTP/1.0 client + 12-slot TCP socket table (ownerTid)
│   ├── sched/
│   │   ├── spinlock.dels        # Freestanding & SMP SpinLock (atomics + fences)
│   │   ├── sched.dels           # SMP TCBs, FPU/SSE, FDs, sbrk, #BP/#DB TASK_STOPPED
│   │   └── syscall.dels         # int 0x80 syscall dispatcher (syscalls 1..44, WNOHANG)
│   ├── shell/
│   │   └── shell.dels           # Interactive shell (60 commands, history, scrollback, | and >)
│   └── kernel.dels              # kmain, Phase 4–53 self-tests, DelSafePanic
├── user/                        # 14 built-in Ring 3 ELF64 binaries + runtime
│   ├── hello.s · crt0.s · user.ld · libuser.dels
│   ├── delscc.dels · sasm.dels · slink.dels        # Native DelSafe/ASM/.sobj toolchain
│   ├── fib.dels · shell_user.dels · pipe_prod.dels · pipe_cons.dels
│   └── edit.dels · snake.dels · gfx_demo.dels · posix_demo.dels · fpu_demo.dels · top.dels
├── initrd/                      # Native delscc apps, .svc units, repo.db (23), assoc.db, assets
├── docs/                        # Diataxis docs (guide/, architecture/, reference/, labs/)
├── generated/                   # DelSafe-generated Pascal units (.pas)
├── generated_c/                 # DelSafe-generated C99 sources/headers (.h/.c)
├── build/                       # Compiled binaries (.o, .ppu, kernel64.elf, kernel.elf)
├── tests/
│   └── expected_serial.log      # Golden COM1 serial output baseline (Phases 1–53)
├── scripts/
│   ├── build.ps1 · build.sh     # Dual-backend build pipeline (Windows / Linux / macOS)
│   ├── run.ps1 · run.sh         # Interactive QEMU or 2-boot regression test runner
│   └── cyberrange.ps1 · cyberrange.sh # 1-command 3-VM Red <-> Router/FW <-> Blue launcher
├── CHANGELOG.md
├── CONTRIBUTING.md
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

### Phase 11: Per-Process Address Spaces (`CR3`) + DelSafe Userland [COMPLETED]
- [x] Cloned kernel space in `src/mm/vmm.dels` (`VmmCreateAddressSpace`, `VmmDestroyAddressSpace`, `VmmSwitchAddressSpace`, `VmmMapPageIn`/`UnmapPageIn`/`VirtToPhysIn`/`IsUserRangeIn`) and switched `CR3` in `sched.dels` so multiple ELF64/Ring 3 processes share `0x40000000` in full isolation (direct `CR3` R/W isolation + concurrent dual Ring 3 tasks self-tested).
- [x] Updated `src/fs/elf64.dels` to copy `PT_LOAD` segments directly into physical frames mapped in the process's `CR3`, and `SchedReapFinished` to reclaim user frames and page tables with zero leaks.
- [x] Created freestanding DelSafe userland (`user/crt0.s`, `user/libuser.dels`, `user/fib.dels`, `user/shell_user.dels`) compiled with the active backend (`pascal` or `c`) and packed as `fib.elf` / `shell_user.elf` in `build/initrd.tar`.
- [x] Extended `src/sched/syscall.dels` with `SYS_UPTIME (5)` and `SYS_READ (6)` (validated via `VmmIsUserRange`), and removed the execution cap in `ShellCmdExec` so interactive Ring 3 programs run until exit.

### Phase 12: Sleep/Blocking States & IPC Pipes [COMPLETED]
- [x] Added `TASK_SLEEPING` (`wakeTick: UInt64`) and `TASK_BLOCKED` (`blockChannel: UInt32`) states to `TaskControlBlock` (`src/sched/sched.dels`), waking sleeping tasks inside `SchedSelectNextAndSwitch` on PIT ticks and blocked tasks via `SchedWakeChannel`.
- [x] Implemented `SYS_SLEEP (7)` and **IPC pipes** (`src/ipc/pipe.dels`: 256 B ring buffer + `SpinLock`, `SYS_PIPE (8)`, `SYS_READ_FD (9)`, `SYS_WRITE_FD (10)`, `SYS_CLOSE_FD (11)`) with `rip - 2` syscall retry on blocking.
- [x] Added `execbg <elf>` and `SLEEPING`/`BLOCKED` task display to `src/shell/shell.dels`, plus concurrent Ring 3 producer/consumer binaries (`user/pipe_prod.dels`, `user/pipe_cons.dels`) verified with zero PMM/Heap leaks on both backends.

### Phase 13: PCI Bus + Disk Storage (`ATA PIO`) + Persistent FS [COMPLETED]
- [x] Added 16/32-bit port I/O helpers (`src/arch/isr.s`, `src/arch/ports.dels`) and Bus 0 PCI enumerator (`src/drivers/pci.dels`, detecting multifunction devices including QEMU's PIIX3 IDE controller).
- [x] Implemented ATA PIO Primary Master driver (`src/drivers/ata.dels`: `IDENTIFY`, 28-bit LBA `READ SECTORS`, `WRITE SECTORS` + `CACHE FLUSH`).
- [x] Extended VFS (`src/fs/vfs.dels`) with writable hooks (`writeFn`, `VfsCreateAndWrite`, `VfsRemoveBySpan`, read-only TarFS protection) and implemented **SafiraFS** (`src/fs/diskfs.dels`: `SAFF` superblock, 16 files × 4 KB) persisted on `build/disk.img` (1 MB).
- [x] Added `write <file> <text>`, `rm <file>`, and `lspci` shell commands plus two-boot persistence verification in `scripts/run.ps1 -Test` (Boot #1 -> host image check -> Boot #2 reboot persistence) on both backends.

### Phase 14: Bare-Metal Networking (`E1000`) + Ethernet / ARP / IPv4 / ICMP [COMPLETED]
- [x] Extended `src/drivers/pci.dels` with `PciConfigWrite32`, `PciFindByVendorDevice`, and `PciEnableBusMaster`.
- [x] Implemented Intel E1000/E1000e NIC driver (`src/drivers/e1000.dels`: BAR0 MMIO mapping, software reset, MAC read via `RAL0`/`RAH0`/EEPROM, 32 RX / 8 TX descriptor rings, polled TX/RX; validated with QEMU `-nic user,model=e1000e`).
- [x] Implemented network stack (`src/net/net.dels`: big-endian `packed record` headers for **Ethernet II**, **ARP**, **IPv4**, and **ICMP Echo**, RFC 1071 checksum, ARP cache, and `NetParseIpv4`).
- [x] Added `netinfo` and `ping <ip>` shell commands and verified live ARP + ICMP ping replies from QEMU SLIRP (`10.0.2.2`) on both backends.

### Phase 15: ACPI + APIC / SMP Multi-Core + Linear Framebuffer [COMPLETED]
- [x] Parsed basic **ACPI** tables (`RSDP` -> `RSDT` -> `MADT` in `src/arch/acpi.dels`) to discover CPU cores and **Local APIC / IOAPIC** addresses.
- [x] Initialized **Local APIC** and booted secondary cores (`AP` via `INIT-SIPI-SIPI` using `src/arch/ap_trampoline.s` and `src/arch/apic.dels` under `qemu -smp 2`) synchronized with DelSafe atomic `SpinLock`s.
- [x] Configured a linear graphical framebuffer (`BGA 640x480x32` in `src/drivers/fb.dels`) with 8x16 bitmap font rendering (`src/drivers/font8x16.s`), sapphire header bar, console integration, and `cpuinfo`/`fbinfo` shell commands.

---

## 3.5 v2.0 Milestones (Phases 16 to 21 — All Completed)

### Phase 16: Self-Contained Development — Visual Editor (`edit.elf`) & Native Mini-DelSafe Compiler (`delscc.elf`) [COMPLETED]
- [x] **Stage A (`edit.elf`):** Added Ring 3 argument passing (`SYS_GET_ARGS (12)`), VFS file syscalls (`SYS_FILE_READ (13)`, `SYS_FILE_WRITE (14)`), console control syscall (`SYS_CONSOLE_CTRL (15)`), extended PS/2 keys (`Ctrl+S`, `Ctrl+Q`, `Esc`, `Del`, `Home`, `End`, arrows), `exec <elf> [args]` / `edit <file>`, and the full-screen Ring 3 editor (`user/edit.dels` -> `edit.elf`) with boot self-test.
- [x] **Stage B (`delscc.elf`):** Implemented a single-pass native **Mini-DelSafe -> x86_64 ELF64** compiler (`user/delscc.dels` -> `delscc.elf`, shell shortcut `compile <src.dels> [out.elf]`, demo `initrd/demo.dels`) emitting x86_64 machine code + minimal 120-byte ELF64 header (`0x40000000`) directly to disk with zero external assembler or linker, verified end-to-end on boot (`jit.dels` -> `504 B` `jit.elf` -> `[JIT] sum=55 OK!`, exit `55`).

### Phase 17: Real Internet Access — Gateway Routing, UDP, DNS & Minimal TCP (`httpget`) [COMPLETED]
- [x] Added subnet routing (`10.0.2.0/24`) with default gateway forwarding (`10.0.2.2`) so packets destined for external IPs resolve the gateway MAC via ARP while preserving the remote IPv4 destination.
- [x] Implemented **UDP** (`UdpHeader`, RFC 768) and a **DNS client** (`src/net/dns.dels`) querying QEMU SLIRP's built-in resolver (`10.0.2.3:53`), plus the `nslookup <host>` shell command.
- [x] Implemented a minimal **TCP** state machine (`SYN` / `SYN-ACK` / `ACK` / data / `FIN`, `src/net/tcp.dels`) and an `httpget <host> [path]` shell command fetching HTTP/1.0 responses through QEMU SLIRP, with offline-deterministic protocol self-tests in `run.ps1 -Test`.

### Phase 18: True Multi-Core SMP Scheduling, IOAPIC Routing & Per-CPU `GS` Base [COMPLETED]
- [x] Replaced single-core PIT scheduling with **per-CPU Local APIC timers**, **per-CPU `TSS`** (`0x28`/`0x38`/`0x48`/`0x58`), and `IA32_GS_BASE` per-CPU control blocks so secondary AP cores actively schedule Ring 0 SMP tasks (`TaskSpawnSmp`, `TASK_EXITING` safe exit handshake via `ApIdleSeq`).
- [x] Routed external hardware IRQs (IRQ 0 -> GSI 2 -> vector 32, IRQ 1 -> vector 33 via MADT Type 2 ISO) through the **IOAPIC** (masking legacy 8259 PIC via `PicMaskAll`) and added **IPI** support (vector 65) for cross-core wakeup and TLB shootdowns (`ApicSendTlbShootdown`).
- [x] Implemented ACPI S5 power-off (`shutdown` / `poweroff` shell command via FADT PM1a, with QEMU `0x0604`, Bochs `0xB004`, VirtualBox `0x4004`, and `HaltForever()` fallbacks).
- [x] Extended `tasks` (`| cpu=<id>`) and `cpuinfo` (`routed=yes/no` + per-CPU `lapic_ticks`/`ipis`/`sched`) and added a multi-core `stress` benchmark.

### Phase 19: PS/2 Mouse, Double-Buffered Graphics & Window Compositor [COMPLETED]
- [x] Added **PS/2 Mouse driver** (`src/drivers/mouse.dels`, `IRQ 12`, IOAPIC GSI 12 -> vector 44, 3-byte packet decoder, cursor tracking, keyboard AUX byte guard) and RAM back-buffer double buffering (`FbBackAddr`, `FbSetDoubleBuffer`, `FbPresent`, `fb_memcpy64`) in `src/drivers/fb.dels` for tear-free rendering.
- [x] Built a lightweight **Safira Window Compositor** (`src/gui/wm.dels`) with draggable terminal/monitor windows, Z-order focus switching (`Tab`/click), taskbar (window tabs + live uptime/CPU/RAM), and `gui` / `mouse` shell commands.
- [x] Exposed graphical syscalls (`SYS_FB_INFO = 16`, `SYS_FB_BLIT = 17`) so Ring 3 DelSafe applications (`user/gfx_demo.dels` -> `gfx_demo.elf`) can query the framebuffer and blit directly with validated user pointers.

### Phase 20: Hierarchical Filesystem (`FAT32` / `ext2`), POSIX-Style FDs & Process Lifecycle [COMPLETED]
- [x] Upgraded `build/disk.img` from flat 16-file `SafiraFS v1` to hierarchical **SafiraFS v2** (`src/fs/diskfs.dels`, magic `SAFF`, 32 entries, 248 x 4 KB blocks, files up to **32 KB**, subdirectories, rename, and an 8-slot sector block cache; `mkdir`, `cd`, `pwd`, `mv`, `wc`).
- [x] Added per-process **file descriptor tables** (`0=stdin`, `1=stdout`, `2=stderr`, files, pipes) and process/heap syscalls (`SYS_OPEN = 18`, `SYS_STAT = 19`, `SYS_WAITPID = 20`, `SYS_SPAWN = 21`, `SYS_SBRK = 22`), verified by `user/posix_demo.dels` -> `posix_demo.elf`.
- [x] Supported shell pipelines (`cmd1 | cmd2`) and output redirection (`cat file > out.txt`, including chained `cmd1 | cmd2 > out.txt`).

### Phase 21: Modern Virtualization (`VirtIO` / `AHCI`), FPU/SSE Context & Userland Toolkit [COMPLETED]
- [x] Added legacy PCI **VirtIO-Blk DMA** driver (`src/drivers/virtio.dels`: split virtqueue, polled `used.idx`, `build/virtio.img`) plus **VirtIO-Net** and **AHCI/SATA** probing, exposed via the `virtio` shell command.
- [x] Enabled and saved/restored **FPU/SSE (`FXSAVE`/`FXRSTOR`)** state on BSP/AP startup and context switches (`16`-byte dynamically aligned buffers in `src/sched/sched.dels`), verified with concurrent Ring 3 `fpu_demo.elf` (`3.25 + 1.50 = 4.75` IEEE 754 + `xmm0` isolation across yields).
- [x] Added `SYS_SYSINFO (23)` and grew `user/` with `top.elf` (live system monitor) and `fpu_demo.elf`.

---

## 3.6 v3.0 Roadmap — Functional Desktop OS & Self-Hosted Workstation (Phases 22 to 27)

### Phase 22 (`v2.1`): Console Scrollback Buffer & Shell Command History [COMPLETED]
- [x] Added `PageUp` (`0xE0 0x49`), `PageDown` (`0xE0 0x51`), `Shift+Up`, and `Shift+Down` key codes in `src/drivers/keyboard.dels`.
- [x] Added a circular text-cell scrollback buffer (`200` lines × `80` columns) in `src/drivers/fb.dels` / `src/drivers/console.dels` so users can scroll up/down (`PageUp`/`PageDown` or `Shift+Up`/`Shift+Down`) to inspect earlier CLI output, with a yellow header scroll indicator (`[SCROLL -NL]`), double-buffered viewport redraw, and auto-snap to bottom on new output.
- [x] Added a 16-entry shell command history ring buffer in `src/shell/shell.dels` (deduplicating consecutive entries) navigable with `Up`/`Down` arrow keys.

### Phase 23 (`v2.2`): Window Manager v2 — Minimize, Maximize/Restore, Close, Start Menu & Power Controls [COMPLETED]
- [x] Upgraded `src/gui/wm.dels` (`WM_MAX_WINDOWS = 6`) with clickable `_` (Minimize), `[]` (Maximize/Restore preserving pre-maximize geometry), and `X` (Close) titlebar buttons, plus compact taskbar tabs with restore-on-click (`_` indicator for minimized windows).
- [x] Added a clickable **Start Menu** (`Safira` button on the bottom-left taskbar) launching built-in apps (`Safira Terminal`, `System Monitor`, `About Safira`) and exposing **Exit to Shell**, **Reboot System** (`0x64`/`0xFE`), and **Shutdown (ACPI)** (`AcpiShutdown`) power controls, plus clickable desktop shortcut icons (`Term`, `Monitor`, `About`).

### Phase 24 (`v2.3`): Real Interactive GUI Terminal Window [COMPLETED]
- [x] Embedded a working interactive terminal window (`WM_APP_TERMINAL`) inside `src/gui/wm.dels` wired via C-ABI callback (`WmSetShellExecutor` / `ShellExecCaptured`) to `ShellExecuteLine` (running all 33 shell commands, pipelines `|`, and redirection `>`).
- [x] Added Ring 3 `SYS_WRITE` / `SYS_WRITE_FD` stdout capture hooks (`SyscallSetCaptureTarget` / `SyscallClearCaptureTarget` in `src/sched/syscall.dels`), a 64-line × 76-col scrollback buffer with clickable scrollbar (`^`/`v` buttons + thumb), `PageUp`/`PageDown`/`Shift+Up`/`Shift+Down` scrolling, and 16-entry `Up`/`Down` command history.

### Phase 25 (`v2.4`): GUI File Manager & Recycle Bin (Trash) [COMPLETED]
- [x] Added `/trash` soft-delete (`VfsMoveToTrash`), restore (`VfsRestoreFromTrash`), count (`VfsGetTrashCount`), and permanent empty-trash (`VfsEmptyTrash`) support in `src/fs/vfs.dels` backed by `SafiraFS v2` (encoding `'/'` as `'~'` to preserve original paths and protecting read-only `TarFS` entries).
- [x] Built the **File Manager** GUI window (`src/gui/files.dels`) to browse directories, create folders (`+Dir`), create files (`+File`), open/run files or `.elf` apps in the GUI Terminal (`Open`), move items to Trash (`Del`), and open Trash (`Trash`).
- [x] Built the **Trash** GUI window listing deleted items with decoded original paths and clickable **Restore**, **Empty Trash**, and **Refresh** buttons, plus `Files`/`Trash` desktop icons and Start Menu entries.

### Phase 26 (`v2.5`): DelSafe Graphical IDE [COMPLETED]
- [x] Built a self-hosted **DelSafe IDE** window (`src/gui/ide.dels`) with line numbers, mouse-clickable cursor positioning, Mini-DelSafe syntax highlighting (keywords, builtins, comments, strings, numbers), toolbar buttons (**New**, **Open**, **Save**, **Compile**, **Run**, **Build&Run**), `Ctrl+S` save, and an integrated bottom output pane showing `delscc.elf` compiler diagnostics and Ring 3 program stdout.
- [x] Wired **File Manager** (`Open`) to load source/text files directly into the IDE, added the `IDE` desktop shortcut icon and Start Menu entry, and verified end-to-end `ide_app.dels` -> `delscc.elf` -> `ide_app.elf` (`[IDE] OK x=42`, `exit=42`) with zero PMM/Heap leaks on both backends.

### Phase 27 (`v3.0`): Control Panel, Live Themes & Desktop Polish [COMPLETED]
- [x] Built a tabbed **Control Panel** GUI window (`src/gui/settings.dels`) with **Appearance** (live `Sapphire`/`Emerald`/`Obsidian` themes, optional desktop grid toggle, dynamic `640x480x32`/`800x600x32` BGA mode switch), **System & CPU** (SMP telemetry + clickable `Run SMP Stress`), **Storage & Devices** (`SafiraFS v2` cache stats, `VirtIO-Blk` DMA, `VirtIO-Net`/`AHCI`, PCI Bus 0 list), **Network** (`E1000e`/MAC/IP/DNS + clickable `Ping Gateway`), and **Power** (`Reboot System`, `Shutdown (ACPI)`, `Exit to Shell`).
- [x] Added dynamic `640x480x32`/`800x600x32` BGA mode support (`FbSetMode` in `src/drivers/fb.dels`, `MouseSetBounds` in `src/drivers/mouse.dels`, dynamic viewport helpers in `src/gui/wm.dels`), bumped `delsafe.json` to `3.0.0`, and verified full dual-backend parity (`pascal` & `c`) + v3.0 documentation.

---

## 3.7 v4.0 Roadmap — Real-Time Clock, Calendar, Productivity Suite & Compiler v2 (Phases 28 to 33)

### Phase 28 (`v3.1`): CMOS RTC Hardware Clock, Live Taskbar Clock & Interactive GUI Calendar [COMPLETED]
- [x] Added a **CMOS RTC** driver (`src/drivers/rtc.dels`, ports `0x70`/`0x71`, BCD/binary decoding, update-in-progress guard, configurable timezone offset) and exposed `SYS_TIME (24)` to Ring 3 (`src/sched/syscall.dels`, `user/crt0.s`, `user/libuser.dels`).
- [x] Added `date`, `cal [month] [year]`, and `tz <offset>` shell commands (supporting Gregorian leap-year calculation via Sakamoto's algorithm).
- [x] Displayed a live clickable **`HH:MM`** clock on the right side of the taskbar (`src/gui/wm.dels`) that toggles an interactive **Calendar** window (`src/gui/calendar.dels`) with `<`, `Today`, `>` month navigation, weekday headers, current-day highlight, and `-1h`/`+1h` timezone buttons.

### Phase 29 (`v3.2`): Persistent Settings (`sys/config.ini`), System Clipboard & Right-Click Menus [COMPLETED]
- [x] Persisted desktop preferences (`theme`, `grid`, `width`, `height`, `tz`, `boot_gui`) in `sys/config.ini` on `SafiraFS v2` (`SettingsSaveConfig`/`SettingsLoadConfig` + `[Save Config]`/`[Load Config]` buttons in `src/gui/settings.dels`), auto-loaded when launching the GUI.
- [x] Added a shared kernel **clipboard** module (`src/gui/clipboard.dels`, 256 B) wired to `Ctrl+C`, `Ctrl+X`, and `Ctrl+V` across **DelSafe IDE**, **GUI Terminal**, and **File Manager**.
- [x] Added clickable **right-click context menus** (`WM_CTX_DESKTOP`, `WM_CTX_FILES`, `WM_CTX_IDE`) in `src/gui/wm.dels` with clean dismissal on left-click outside or `Esc`.

### Phase 30 (`v3.3`): GUI Utilities Suite — Calculator, Graphical Task Manager & Notes [COMPLETED]
- [x] Built a clickable **Calculator** GUI window (`src/gui/calc.dels`) supporting 64-bit integer arithmetic (`+`, `-`, `*`, `/`, `%`), divide-by-zero error handling, `HEX`/`DEC` view toggle, LCD click / `Ctrl+C` clipboard copy, and full keyboard input.
- [x] Built a graphical **Task Manager** (`src/gui/taskmgr.dels`) showing live RAM/CPU/task gauges, active Ring 0/Ring 3 task list (`SchedIsTaskUser`), and clickable **End Task** (`SchedKillTask` with idle/current task protection), **Reap**, **Spawn Demo** (`exec fib.elf`), and **Refresh** controls.
- [x] Built a lightweight persistent **Notes** widget (`src/gui/notes.dels`) backed by `notes.txt` on `SafiraFS v2` with **Load**, **Save**, **Clear**, **Copy**, **Paste**, mouse cursor placement, and `Ctrl+S`/`Ctrl+C`/`Ctrl+V` shortcuts.

### Phase 31 (`v3.4`): Native Compiler v2 (`delscc.elf`) — Structured Language, Kernel Syscalls & Inline x86_64 Assembly [COMPLETED]
- [x] Expanded the self-hosted **Mini-DelSafe -> x86_64 ELF64** compiler (`user/delscc.dels`) with `$hex`/`0x`/'char' literals, global + local frames (`R12`/`RBP`), 1D `array[N] of Int64`, `if`/`else if`/`else`, `for ... to`/`downto`, `shl`/`shr`/`xor`, `procedure`/`function` (including recursion), and `return`.
- [x] Added full kernel syscall & hardware bindings (`Syscall`, `PrintHex`, `Rdtsc`, `TimeYear`..`TimeSec`, `FbWidth`/`FbHeight`, `FbPixel`, `FbBlit`, `AddrOf`, `Peek8/32/64`, `Poke8/32/64`).
- [x] Added educational inline **`asm ... end asm;`** x86_64 blocks inside `delscc.elf` (`mov`, `lea`, `add`/`sub`/`xor`/`and`/`or`/`cmp`, `shl`/`shr`, `push`/`pop`, `inc`/`dec`/`not`/`neg`/`mul`/`imul`, `nop`/`ret`/`rdtsc`/`cpuid`/`pause`/`cqo`/`int`, `db`, and Ring 0 privilege-fault instructions `cli`/`sti`/`hlt` for `#GP` experimentation).
- [x] Added `initrd/asm_demo.dels`, updated **DelSafe IDE** syntax highlighting (`src/gui/ide.dels`), and added `RunPhase31SelfTests` verifying recursive `Fib(6)`, 1D arrays, `for`, `Syscall(4)`, `cpuid`, `db $90`, and raw `int $80` inside Ring 3.

### Phase 32 (`v3.5`): Native Toolchain — Strict DelSafe v0.7.0 (`delscc.elf`), Intel x86_64 Assembler (`sasm.elf`) & Linker (`slink.elf`) [COMPLETED]
- [x] Enforced strict **DelSafe `v0.7.0`** module syntax in `user/delscc.dels` (`module <name>;`, `program Main;`, `end <name>.`, `extern asm "<sym>"`, `export [extern c]`) and added relocatable `.sobj` v1 output mode alongside direct `ELF64`.
- [x] Built a standalone 2-pass **Intel x86_64 assembler** (`user/sasm.dels`) supporting `global`/`extern`, `equ`, labels, forward/backward branches (`jmp`/`jcc`/`call`), `[base +/- disp]` memory operands, RIP-relative `lea`, `db`/`dq`, and direct `ELF64` or `.sobj` emission.
- [x] Built a native **`.sobj` linker** (`user/slink.dels`) merging multiple DelSafe and Assembly objects with `SOBJ_REL32`/`SOBJ_ABS64` relocations and bidirectional **`DelSafe -> ASM -> DelSafe`** calls.
- [x] Added `sasm` and `slink` shell commands (`38` total), updated **DelSafe IDE** template (`module ide_app; ... program Main; ... end ide_app.`) and `.s` syntax/build integration, added `initrd/hello_asm.s`, `initrd/math.s`, `initrd/mix.dels`, and `RunPhase32SelfTests`.

### Phase 33 (`v3.6`): Hardware Sound (`PC Speaker` / `PIT Ch2`) & Interactive Ring 3 Mini-Games [COMPLETED]
- [x] Added an IRQ-driven **PC Speaker** driver (`src/drivers/speaker.dels` via PIT channel 2 + port `0x61` + `SpeakerOnTick` in IRQ 0), `beep [hz] [ms]` shell command (`39` commands total), `SYS_BEEP (25)` (non-blocking inside `int 0x80`), and `Beep(hz, ms)` builtin in `delscc.elf`.
- [x] Built an interactive Ring 3 graphical **Snake** mini-game (`user/snake.dels` -> `snake.elf`, `14` ELF64 binaries) using `SYS_FB_BLIT`, `SYS_TIME`, `SYS_READ` (WASD/Arrows), `SYS_SLEEP`, and non-blocking `SYS_BEEP` sound effects, plus deterministic `--demo` mode verified by `RunPhase33SelfTests`.

### Phase 34 (`v4.0`): Simple Graphical HTTP Viewer, Optional Boot-to-GUI & v4.0 Release [COMPLETED]
- [x] Built a native **Graphical HTTP/Text Browser** (`src/gui/browser.dels`, `"Safira Web"`) on top of `dns.dels` / `tcp.dels` with an editable URL bar (`Go`, `Home`, `Clr`), built-in `about:safira` welcome page, HTTP/1.0 header parsing, `<title>`/`<h1>`–`<h3>`/`<p>`/`<br>`/`<li>`/`<div>` stripping, HTML entity decoding (`&amp;`, `&lt;`, `&gt;`, `&quot;`, `&nbsp;`), clickable scrollbar, and `Ctrl+C`/`Ctrl+V` clipboard support.
- [x] Added a clickable **`Boot GUI: ON/OFF`** toggle in the Control Panel (`src/gui/settings.dels`) and automatic startup in `ShellTaskMain` (`src/shell/shell.dels`) when `sys/config.ini` sets `boot_gui=1`.
- [x] Verified full dual-backend parity (`pascal` & `c`) across Phases 1–34 (`45` kernel modules, `14` Ring 3 ELF64 binaries, `39` shell commands) and finalized v4.0 documentation.

---

## 3.8 v4.x → v5.0 Roadmap — Multimedia, Userland SDK, Security Lab, Ring 3 Migration, Package & Service Manager (Phases 35 to 43)

### Phase 35 (`v4.1`): Image Viewer (`BMP`/`PPM`) & Chiptune Music Player (PC Speaker) [COMPLETED]
- [x] Built a graphical **Image Viewer** (`src/gui/imgview.dels`) decoding **BMP 24/32-bit** (bottom-up/top-down) and **PPM (`P6`)** directly into the 32-bit RGB framebuffer (`1x`/`2x`/`4x` zoom, File Manager `Open` integration, and sample `initrd/logo.bmp` + `initrd/pattern.ppm`).
- [x] Built a **Chiptune Music Player** (`src/gui/player.dels`) playing text melody files (`.mel`, e.g., `initrd/safira.mel` + `initrd/scale.mel`) over the IRQ-driven PC Speaker driver with **Play/Pause/Stop**, 16-bar visualizer, progress bar, and File Manager `Open` integration.

### Phase 36 (`v4.2`): Intel AC97 PCI DMA Audio Driver & `.wav` PCM Player [COMPLETED]
- [x] Implemented an **Intel AC97** PCI bus-master DMA audio driver (`src/drivers/ac97.dels`, tested with QEMU `-device AC97`, pre-allocated BDL + 64 KB contiguous DMA buffer, Variable Rate Audio support).
- [x] Decodes and plays **PCM `.wav`** audio files (8/16-bit, mono/stereo, 8000–48000 Hz) via the `play <file.wav>` shell command, GUI Music Player (`[chime.wav]`), File Manager `Open` auto-launch, and sample `initrd/chime.wav`.

### Phase 37 (`v4.3`): `delscc.elf` v3 Compiler Upgrade & Real Ring 3 VFS Syscalls (`26..29`) [COMPLETED]
- [x] Added real kernel VFS syscalls validated with `VmmIsUserRange`: `SYS_READDIR (26)`, `SYS_UNLINK (27)`, `SYS_RENAME (28)`, and `SYS_MKDIR (29)`, exposed in `user/crt0.s` and `user/libuser.dels`.
- [x] Upgraded `user/delscc.dels` to **`16 KB` source and `16 KB` ELF64/SOBJ capacity**, `64` symbols, `32` functions, and `1024` frame slots, plus raised Ring 3 address space (`USER_MAX_MAPPED_PAGES = 64`, 16 KB stack, `16 KB` `SyscallFileBuf`).
- [x] Added new language features to `delscc.elf`: `array[N] of UInt8`/`Char` byte buffers, module-level `const`, `StrPtr("...")`, `StrLen`, `PrintBuf`, `BitAnd`/`BitOr`/`BitNot`, `break`, and `continue`.
- [x] Exposed direct VFS and argument builtins in `delscc.elf`: `GetArgs`, `FileRead`, `FileWrite`, `Stat`, `ReadDir`, `FileRemove`, `FileRename`, and `MkDir`, verified by `initrd/vfs_demo.dels`.

### Phase 38 (`v4.4`): Real Kernel Packet Firewall & Ring 3 Networking Syscalls (`30..33`) [COMPLETED]
- [x] Implemented a real kernel packet firewall (`src/net/firewall.dels`, 49th module) hooked into `net.dels` (`ICMP`, `UDP`, `TCP`): up to 16 rules (`IN`/`OUT`, protocol, IP/wildcard, port/wildcard, `ALLOW`/`DENY`), default policy, allow/drop counters, and 16-entry drop ring log.
- [x] Added real networking and firewall syscalls: `SYS_FW_CTL (30)`, `SYS_NET_DNS (31)`, `SYS_NET_PING (32)`, and `SYS_NET_TCP (33)` (all traffic enforced by the kernel firewall), exposed in `user/libuser.dels` and `user/delscc.dels` (plus `Peek16`/`Poke16`).
- [x] Shipped the shell `fw` command (`41` commands) and native Ring 3 firewall CLI manager **`initrd/safira_fw.dels`**, compiled and self-tested inside Kernel Safira by `delscc.elf`.

### Phase 39 (`v4.5`): Ring 3 GUI, Mouse & AC97 Audio SDK (`34..37`) + Native Graphical Browser (`delscc.elf`) [COMPLETED]
- [x] Added real interactive Ring 3 GUI and audio syscalls: `SYS_MOUSE_STATE (34)`, `SYS_FB_DRAW (35)` (kernel-accelerated `clear`, `rect`, `border`, `text` using the `8x16` font, `present`, `exit_gfx`), `SYS_KEY_POLL (36)` (non-blocking keyboard poll), and `SYS_AUDIO_PLAY (37)` (Intel AC97 `.wav` playback/stop from Ring 3), raising `SyscallFileBuf` to `32 KB`.
- [x] Exposed GUI, mouse, keyboard, and audio builtins in `user/libuser.dels` and `user/delscc.dels` (`MouseX/Y/Btns`, `KeyPoll`, `FbClear/Rect/Border/Text/Present/EndGfx`, `AudioPlay/Stop`).
- [x] Built a native Ring 3 graphical HTTP browser (**`initrd/safira_web.dels`**) compiled with `delscc.elf`, combining mouse + keyboard + framebuffer UI + DNS + TCP/HTTP + AC97 audio.

### Phase 40 (`v4.6`): Native Security Lab (`delscc.elf`) — EICAR-Safira Simulator, Antivirus/Vaccine & Graphical Firewall [COMPLETED]
- [x] Built a benign, VFS-contained EICAR-style test sample (**`initrd/sim_sample.dels`**) restricted strictly to `lab/*.txt`, appending a harmless test marker (`[SAFIRA-SIG-01]`) to non-vaccinated test files.
- [x] Built a native Ring 3 Antivirus & Vaccine (**`initrd/safira_av.dels`**) compiled with `delscc.elf`, supporting CLI and `--gui` modes: byte-signature scan, FNV-1a 32-bit integrity database (`sys/av_db.txt`), quarantine (`quarantine/` via `SYS_MKDIR` + `SYS_RENAME`), byte-accurate disinfection/vaccination restoring the original hash, and AC97 alert chime.
- [x] Added `--gui` and `--gui-demo` modes to **`initrd/safira_fw.dels`** for live visual firewall rule management, and raised `HEAP_INITIAL_PAGES = 48` (`192 KB`) and `ELF_MAX_FILE_SIZE = 262144` (`256 KB`).

### Phase 41 (`v4.7`): Progressive Ring 3 App Migration (`delscc.elf`) & Desktop ELF Launcher [COMPLETED]
- [x] Added process-management syscalls `SYS_PROC_LIST (38)` and `SYS_KILL (39)` (`UserProcInfo`, `ProcList`, `ProcKill` in `libuser.dels` / `delscc.elf`) with kernel/idle/self task protection.
- [x] Migrated standalone Ring 3 `.dels` desktop apps compiled natively by `delscc.elf`: **`initrd/calc_app.dels`** (Calculator), **`initrd/notes_app.dels`** (persistent Notes), **`initrd/media_app.dels`** (PPM `P6` + AC97 Audio Player), and **`initrd/taskmgr_app.dels`** (Task Manager), alongside `safira_web.dels`, `safira_av.dels`, and `safira_fw.dels`.
- [x] Added the Desktop ELF Launcher (`WmLaunchElf` / `WmLaunchElfCStr` in `src/gui/wm.dels`) that spawns Ring 3 graphical `.elf` apps cleanly and restores/redraws the double-buffered desktop on exit.

### Phase 42 (`v4.8`): `pacman`-Style Package Manager (`spkg.elf`) [COMPLETED]
- [x] Built a native Ring 3 package manager (**`initrd/spkg.dels`**, compiled by `delscc.elf`, plus `spkg` shell command — `42` commands total) supporting `-Sy [host]`, `-Ss <q>`, `-S <pkg>`, `-Q`, `-Qi <pkg>`, `-V` (streaming FNV-1a 32-bit integrity check), and `-R <pkg>` (with reverse-dependency guard).
- [x] Shipped **`initrd/repo.db`** (8 packages) and persistent `sys/pkg/installed.db` + `sys/pkg/repo.db` on `SafiraFS v2`, with 2-step `depends=` resolution and source builds via `Spawn("delscc.elf")` + `WaitPid`.

### Phase 43 (`v5.0`): `systemd`-Style Service Manager (`safirad.elf` & `svcctl.elf`) [COMPLETED]
- [x] Extended `SYS_WAITPID (20)` with a backwards-compatible non-blocking **`WNOHANG`** flag (bit 31 of `arg0`, exported in `user/libuser.dels`) and raised `delscc.elf` capacity to `24 KB` (`SRC_MAX_BYTES`/`OUT_MAX_BYTES = 24576`) plus `32 KB` `SYS_FILE_READ`/`SYS_FILE_WRITE` checks.
- [x] Built a native Ring 3 init/service supervisor (**`initrd/safirad.dels`** -> `safirad.elf`) reading declarative unit files in `sys/services/*.svc` (`name=`, `exec=`, `args=`, `autostart=`, `restart=always|on-failure`, `depends=`), spawning services in dependency order, polling with `WNOHANG`, auto-restarting crashed daemons (`initrd/heartbeat.dels` + `heartbeat.svc`/`crash_svc.svc`), persisting `sys/services/state.db`, and logging deterministic lifecycle events to `sys/service.log`.
- [x] Built **`initrd/svcctl.dels`** -> `svcctl.elf` (`list`, `status`, `start`, `stop`, `restart`, `logs`), added the **`svcctl`** shell command (`43` total), registered `heartbeat` in **`initrd/repo.db`** (`9` packages), and verified the full boot/crash/auto-restart/CLI/stop lifecycle with zero PMM leaks (`RunPhase43SelfTests`).

---

## 3.9 v5.1 → v6.0 Roadmap — Reverse Engineering, Target Services & Red vs. Blue Cyber Range (Phases 44 to 50)

### Phase 44 (`v5.1`): Mini Cutter (`cutter.elf`) & CrackMe Lab (`crackme1`/`crackme2`) [COMPLETED]
- [x] Built native Ring 3 **Mini Cutter** (`initrd/cutter.dels` -> `cutter.elf`, `28 KB` dynamic `SYS_SBRK` buffer): ELF64 header inspector (`e_entry`, `PT_LOAD`, FNV-1a), hex dump + ASCII, printable strings extractor, integer Shannon entropy (`bits/byte`), x86_64 disassembler with control-flow (`jmp`/`call`/`jcc`/`ret`) and syscall (`int 0x80`/`int3`) highlighting, binary hex patcher (`patch`), and interactive `--gui` + CLI.
- [x] Shipped two reverse-engineering CrackMe challenges (`initrd/crackme1.dels` plaintext key `"SAFIRA_KEY_44"`, `initrd/crackme2.dels` XOR `0x5A`-encoded `"REX44"`), added the **`cutter`** shell command (`44` total), registered `cutter` and `ctf_pack` in `initrd/repo.db` (`11` packages), and verified everything with zero PMM leaks (`RunPhase44SelfTests`).

### Phase 45 (`v5.2`): Mini Debugger (`safira_dbg.elf`) & Dynamic Analysis [COMPLETED]
- [x] Added Ring 3 `#BP` (`INT 3` / `0xCC`, vector `3`, `DPL = 3`) and `#DB` (`RFLAGS.TF` single-step, vector `1`) trap hooks in `src/arch/idt.dels` and `src/sched/sched.dels` (`TASK_STOPPED`, 4 software breakpoints per task, virtual-to-physical patching without CR3 switch).
- [x] Exposed `SYS_DEBUG (40)` (`DBG_OP_SPAWN_STOPPED`, `GET_REGS`, `SET_BP`, `CLEAR_BP`, `STEP`, `CONT`, `WAIT`, `PEEK_BYTE`) across `src/sched/syscall.dels`, `user/crt0.s`, `user/libuser.dels`, and `user/delscc.dels` (`DebugCtl`).
- [x] Built native Ring 3 **`initrd/safira_dbg.dels`** (interactive `dbg>` + `--demo`), added the **`dbg`** shell command (`45` total), registered `dbg` in `initrd/repo.db` (`12` packages), and verified full entry -> `#DB` step -> `0xCC` breakpoint -> `#BP` hit/restore -> exit/reap with zero PMM leaks (`RunPhase45SelfTests`).

### Phase 46 (`v5.3`): Passive TCP Server, Ring 3 Sockets, Sniffer, Netcat, Port Scanner & Packet Crafter [COMPLETED]
- [x] Added 32-slot packet capture ring buffer (`FwPktCapture`, `48 B`) in `src/net/firewall.dels`, custom-TTL IPv4/ICMP (`NetSendIpv4Ttl`, `NetPingTtl`) in `src/net/net.dels`, and an 8-slot SMP-safe TCP socket table (`TcpSockListen`/`Accept`/`Connect`/`Send`/`Recv`/`Close`, loopback + E1000 wire) in `src/net/tcp.dels`.
- [x] Exposed syscalls `41..44` (`SYS_TCP_LISTEN`, `SYS_TCP_SOCK`, `SYS_NET_SNIFF`, `SYS_NET_CRAFT`) across `src/sched/syscall.dels`, `user/crt0.s`, `user/libuser.dels`, and `user/delscc.dels` (`TcpListen`/`TcpSock`/`NetSniff`/`NetCraft`).
- [x] Built **`sniffer.elf`**, **`portscan.elf`**, **`snc.elf`** (minimalist TCP client/server), and **`pktcraft.elf`** (custom-TTL ICMP Echo), added shell commands (`49` total), registered all 4 in `initrd/repo.db` (`16` packages), and verified full end-to-end tests with zero PMM leaks (`RunPhase46SelfTests`).

### Phase 47 (`v5.4`): Applied Cryptography (`shash.elf`) & Structured Database (`safira_db`) [COMPLETED]
- [x] Built **`shash.elf`** (`initrd/shash.dels`): FIPS 180-4 SHA-256 (`sha256`, `file`), salted SHA-256 (`salt`), repeating-key `xor`, and RFC 8439 `chacha20` cipher utility.
- [x] Built structured **`SafiraFS v2`** database **`safira_db.elf`** (`initrd/safira_db.dels`, `users`/`messages` tables) supporting selectable `plain` vs. `sha256` (salted) authentication modes, added `shash`/`db` shell commands (`51` total), registered both in `initrd/repo.db` (`18` packages), and verified via `RunPhase47SelfTests` with zero PMM leaks.

### Phase 48 (`v5.5`): Target Services (`.svc`) — HTTP Server, Mail Server & Honeypot [COMPLETED]
- [x] Built `safirad.elf`-supervised target daemons: **`safira_httpd.elf`** (`initrd/safira_httpd.dels`, port `80`, `GET`/`POST /login`, `--lab` path traversal vs. safe `403`, `index.html`), **`safira_maild.elf`** (`initrd/safira_maild.dels`, cleartext SMTP `25` / POP3 `110` backed by `safira_db`), and **`honeypot.elf`** (`initrd/honeypot.dels`, decoy Telnet `23` / fake SSH `2222`).
- [x] Added TCP socket owner tracking (`ownerTid` + `TcpCloseByOwner` on `SYS_EXIT`/`SYS_KILL`), raised `TARFS_MAX_FILES=96`/`VFS_MAX_NODES=128`/`TCP_MAX_SOCKS=12`, widened `snc.elf` client payloads, added `httpd`/`maild`/`honeypot` shell commands (`54` total) and `repo.db` packages (`21` total), and verified via `RunPhase48SelfTests` with zero PMM leaks.

### Phase 49 (`v5.6`): Blue Team SOC — Mini IDS / Fail2Ban (`safira_ids.elf`) & Log Aggregator (`safira_audit.elf`) [COMPLETED]
- [x] Built **`safira_ids.elf`** (`initrd/safira_ids.dels` + `initrd/ids.svc`): detects `PORTSCAN`, `FLOOD`, `HONEYPOT_HIT`, and `WEB_ATTACK`, logs to `sys/ids.log`, plays AC97 alert chime, and supports `--ban` Fail2Ban auto-injection into the kernel firewall (with loopback TCP SYN capture in `src/net/tcp.dels`).
- [x] Built **`safira_audit.elf`** (`initrd/safira_audit.dels`): aggregates firewall drops plus `service`, `httpd`, `mail`, `honeypot`, `av`, and `ids` logs (`summary`/`dump`/`report` -> `sys/audit_report.txt`), added `ids`/`audit` shell commands (`56` total) and `repo.db` packages (`23` total), and verified via `RunPhase49SelfTests` with zero PMM leaks.

### Phase 50 (`v6.0`): Multi-VM Cyber Range & Dual-NIC L3 Router/Firewall [COMPLETED]
- [x] Parsed Multiboot `-append` (`ip=`, `mask=`, `gw=`, `dns=`, `ip1=`, `mask1=`, `role=red|blue|router`, `fwd=1|0`) in `src/mm/multiboot.dels` and `src/net/net.dels` for single-binary multi-role boots.
- [x] Generalized `src/drivers/e1000.dels` to Dual-NIC (`eth0`/`eth1`) with per-NIC ARP cache and L3 IPv4 Forwarding (`TTL` decrement, checksum recalculation, `FW_DIR_FWD` hook in `src/net/firewall.dels`), plus the `router` shell command (`57` total).
- [x] Shipped `scripts/cyberrange.ps1`, `scripts/cyberrange.sh` (1-command `Red <-> Router/FW <-> Blue` QEMU topology + optional `hostfwd`), and `docs/labs/cyber-range.md`, verified via `RunPhase50SelfTests` with zero PMM leaks.

### Phase 51 (`v6.1`): File Extensions, Configurable Associations (`sys/assoc.db`), `open` & Magic-Byte `file` Inspector [COMPLETED]
- [x] Added a configurable extension-to-app registry (`src/fs/vfs.dels`, default `initrd/assoc.db` / persistent `sys/assoc.db`, `assoc` shell command) mapping `.dels`/`.s` → DelSafe IDE, `.html`/`.htm` → Safira Web, `.txt`/`.log`/`.cfg`/`.ini`/`.svc` → Notes, `.bmp`/`.ppm` → Image Viewer, `.wav`/`.mel` → Music Player, `.elf` → `exec`, `.sobj` → Mini Cutter, and `.db` → `safira_db`.
- [x] Added the `open <file>` command (shell & File Manager using `sys/assoc.db`), `BrowserLoadFile` / `NotesLoadFile`, and an **"Open With..."** right-click context menu (`WM_CTX_FILES`, 6 items) in `src/gui/wm.dels`.
- [x] Added a magic-byte **`file <path>`** inspector (`ELF64`, `SOBJ`, `BMP`, `PPM`, `WAV`, `HTML`, `ASCII`/`BINARY`) flagging extension-vs-header mismatches for forensics and security labs.
- [x] Added color-coded 5-char extension badges (`[DIR]`, `[ELF]`, `[OBJ]`, `[DEL]`, `[ASM]`, `[IMG]`, `[AUD]`, `[WEB]`, `[SVC]`, `[DB ]`, `[LOG]`, `[TXT]`) in `src/gui/files.dels` (`60` shell commands total).

### Phase 52 (`v6.2`): Unix/FHS Directory Hierarchy (`/bin`, `/etc`, `/media`, `/src`, `/sys`, `/users`) & VFS Search Path [COMPLETED]
- [x] Pack `initrd.tar` (`scripts/build.ps1` and `scripts/build.sh`) into structured FHS folders: `bin/` (`14` built-in `user/*.elf` binaries), `etc/` (`.db`, `.svc`, `.txt`, `.html`), `media/` (`.bmp`, `.ppm`, `.wav`, `.mel`), and `src/` (`.dels`, `.s`).
- [x] Add permanent read-only system mount points (`VfsRegisterSystemDir`) in `src/fs/vfs.dels` + `tarfs.dels` for `/bin`, `/etc`, `/media`, `/src`, `/sys`, and `/users`, plus deduplication in `diskfs.dels`.
- [x] Add `VfsFindExactBySpan` and transparent FHS search-path resolution (`bin/`, `etc/`, `src/`, `media/`) in `VfsFindBySpan` so existing bare-name commands, Ring 3 apps, and self-tests keep working unchanged.
- [x] Add `RunPhase52SelfTests` (zero PMM leaks) and verify on both Free Pascal and Clang C99 backends.

### Phase 53 (`v6.3`): Graphical Security & Pentest Suite (`Security Suite` in Desktop WM) [COMPLETED]
- [x] Added `src/gui/secsuite.dels` (50th kernel module, 13th GUI module) with **5 clickable tabs** (`1:Tools`, `2:Firewall`, `3:Sniffer`, `4:Pentest`, `5:SOC/IDS`), Start Menu entry **`Security Suite`**, and Column 2 desktop shortcut **`SecLab`**.
- [x] Integrated live kernel firewall control (`FwGetStats`/`FwAddRule`/`FwClearRules`), color-coded `FwPktCapture` sniffer ring, target picker + `VfsDetectMagic` mismatch badge, 1-click **Cutter GUI/Info/Disasm**, **Debugger demo**, **8-port TCP scanner (`TcpProbePort`)**, **ICMP TTL=64 crafter**, **SHA-256 / ChaCha20**, **L3 Forwarding toggle**, **IDS Scan+Ban**, **Audit**, and **`svcctl`** buttons.
- [x] Verified via `RunPhase53SelfTests` (zero PMM leaks) on both Free Pascal and Clang C99 backends.

### DelSafe Tooling Improvements (Linter Rule `L007`) [COMPLETED]
- [x] `L007` (`ptr-from-addr-style`) checking integer-to-raw-pointer conversions (`PtrFromAddr<T>(addr)` vs `addr as ^T`) with 3-level hierarchy (`--ptr-style`, `@allow(ptr-from-addr-style)`, `lint.overrides`, global `lint.ptr_from_addr_style`) and `--fix` support.

### DelSafe Language Features Tracked via Kernel Safira
- [x] **MMIO `volatile`** (`VolatileRead<T>` / `VolatileWrite<T>`, Phase 62.1) — adopted in `src/drivers/console.dels` and `src/mm/vmm.dels`.
- [x] **System attributes** (`@noreturn`, `@naked`) and C-ABI function pointers in `packed record`.
- [x] **Explicit alignment and sections** (`@align(N)`, `@section("...")`, Phase 62.2); FPC 3.2.2 16-byte `.bss` alignment limit noted in `pmm.dels` (new `--emit-sections-asm` option available in DelSafe `0.7.0`).
- [x] **Zero-allocation views (`Span<T>` / `Slice<T>`), `AlignOf(T)`, `OffsetOf(T, field)`, `union`, and bit helpers** (`BitTest`/`BitSet`/`BitClear`/`BitExtract`/`BitInsert`).
- [x] **Freestanding atomics and memory barriers** (`AtomicLoad`/`Store`/`FetchAdd`/`CompareExchange`, `MemoryFence`, `CompilerFence`, `CpuRelax`).
- [x] **Compiler fixes verified via Kernel Safira:** `Default(array[N] of T)` in `shell.dels`, C99 `DelSafeCFn_*` typedef guard, FPC `@align(4096)` warning, Pascal `DelSafeSpanAt`/`DelSafeSubSpan` semicolons, C99 `DELSAFE_BITPACKED` in `.h`, Pascal cross-unit `Span<T>`/`CFn` aliasing, `extern c` without `export`, `paths.delsafe` in single-file `check`/`fix`, `L002` lint false positives, DelSafe `0.7.x` fixes (`SpanFromArray` on global arrays in Pascal, bitwise `USize and $FFFFFFFF` in C99, `IsPointerTarget` exact matching for `GdtPointer`/`IdtPointer`, `E0382` borrow-checker fix for indexed `return arr[idx]`), and the $O(2^N)$ / $O(3^N)$ long binary `or`/`and`/`+` chain fix in both emitters.
- [x] **Local variable `fn` vs lambda syntax collision (`E0001`):** `var fn: extern c procedure(...)` compiles on declaration, while `fn(arg)` triggers `Expected "=>" or "begin" in lambda body` *(pending re-test; `sched.dels` uses `entryFn`)*.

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
