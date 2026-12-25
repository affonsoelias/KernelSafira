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
│   │   ├── isr.s                # GDT/IDT/TSS, int 0x30/0x80, port helpers, CR3/CR2, ISR stubs
│   │   ├── ap_trampoline.s      # 16 -> 32 -> 64-bit AP core startup trampoline (0x8000)
│   │   ├── ports.dels           # x86 port I/O (8/16/32-bit, io_wait, sti/cli/hlt)
│   │   ├── gdt.dels             # 64-bit GDT (Kernel + User 0x1B/0x23) & TSS (0x28, rsp0)
│   │   ├── pic.dels             # PIC 8259A Master/Slave remapping, masking, and EOI
│   │   ├── idt.dels             # IDT (0..48 + DPL=3 gate at int 0x80), #PF (CR2), IsrDispatch
│   │   ├── acpi.dels            # ACPI parser (RSDP -> RSDT -> MADT)
│   │   └── apic.dels            # Local APIC, IOAPIC probe, INIT-SIPI-SIPI SMP boot
│   ├── drivers/
│   │   ├── font8x16.s           # 95-glyph ASCII (0x20..0x7E) 8x16 bitmap font (1520 B)
│   │   ├── fb.dels              # Bochs VBE linear framebuffer (640x480x32) + header bar
│   │   ├── console.dels         # Unified console (BGA framebuffer + VGA 0xB8000 fallback)
│   │   ├── serial.dels          # UART COM1 driver (0x3F8 TX/RX, hex/dec)
│   │   ├── pit.dels             # PIT 8254 timer driver (IRQ 0 at 100 Hz)
│   │   ├── keyboard.dels        # IRQ-safe PS/2 keyboard (128 B ring buffer + SpinLock)
│   │   ├── pci.dels             # PCI Bus 0 enumerator + Bus Master enable
│   │   ├── ata.dels             # Primary Master ATA PIO disk driver (28-bit LBA)
│   │   └── e1000.dels           # Intel E1000e/E1000 NIC driver (32 RX / 8 TX rings)
│   ├── mm/
│   │   ├── multiboot.dels       # Multiboot 1 parser (MultibootInfo, MmapEntry, Module)
│   │   ├── pmm.dels             # Physical Memory Manager (4 KB bitmap, InitRD protection)
│   │   ├── heap.dels            # Kernel Heap (GetMem/FreeMem with split and coalescing)
│   │   └── vmm.dels             # 4 KB VMM, shared MMIO PD, per-process CR3 spaces
│   ├── fs/
│   │   ├── vfs.dels             # VFS layer (read/write C-ABI VfsOps in packed record)
│   │   ├── tarfs.dels           # POSIX USTAR (512 B) InitRD reader via Multiboot module
│   │   ├── diskfs.dels          # Persistent SafiraFS (SAFF magic, 16 x 4 KB files)
│   │   └── elf64.dels           # ELF64 loader (per-process CR3, PT_LOAD, .bss zero, rollback)
│   ├── ipc/
│   │   └── pipe.dels            # Shared IPC pipes (8 x 256 B ring buffers + SpinLock)
│   ├── net/
│   │   └── net.dels             # Ethernet II, ARP cache, IPv4, ICMP Echo (ping)
│   ├── sched/
│   │   ├── spinlock.dels        # Freestanding & SMP SpinLock (atomics + fences)
│   │   ├── sched.dels           # TCB, sleep/block/wake, CR3 switch, TSS rsp0, and reap
│   │   └── syscall.dels         # int 0x80 syscall dispatcher (syscalls 1..11)
│   ├── shell/
│   │   └── shell.dels           # Interactive shell (19 commands, Span<UInt8>)
│   └── kernel.dels              # Kernel entry point (kmain), self-tests, and DelSafePanic
├── user/
│   ├── hello.s                  # Real ELF64 Ring 3 assembly program (.text/.rodata/.bss)
│   ├── crt0.s                   # Startup stub for DelSafe Ring 3 binaries
│   ├── user.ld                  # User linker script (base 0x40000000, 4 KB page alignment)
│   ├── libuser.dels             # Ring 3 syscall wrappers + DelSafePanic
│   ├── fib.dels                 # DelSafe Ring 3 Fibonacci demo (fib(10)=55)
│   ├── shell_user.dels          # Mini interactive Ring 3 shell
│   ├── pipe_prod.dels           # IPC pipe producer demo
│   └── pipe_cons.dels           # IPC pipe consumer demo
├── initrd/                      # InitRD assets (+ build/hello.elf) packed into build/initrd.tar
├── generated/                   # DelSafe-generated Pascal units (.pas)
├── generated_c/                 # DelSafe-generated C99 sources/headers (.h/.c)
├── build/                       # Compiled binaries (.o, .ppu, kernel64.elf, kernel.elf)
├── tests/
│   └── expected_serial.log      # Serial output baseline for QEMU regression
├── scripts/
│   ├── build.ps1                # GAS Intel + delsafec + ppcx64/clang + ld + objcopy
│   └── run.ps1                  # QEMU runner (includes headless -Test flag)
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

## 3.5 Future Roadmap (v2.0 — Phases 16 to 20)

### Phase 16: Real Internet Access — Gateway Routing, UDP, DNS & Minimal TCP (`httpget`)
- [ ] Add subnet routing (`10.0.2.0/24`) with default gateway forwarding (`10.0.2.2`) so packets destined for external IPs resolve the gateway MAC via ARP while preserving the remote IPv4 destination.
- [ ] Implement **UDP** (`UdpHeader`, RFC 768) and a **DNS client** (`src/net/dns.dels`) querying QEMU SLIRP's built-in resolver (`10.0.2.3:53`), plus the `nslookup <host>` shell command.
- [ ] Implement a minimal **TCP** state machine (`SYN` / `SYN-ACK` / `ACK` / data / `FIN`, `src/net/tcp.dels`) and an `httpget <host> <path>` shell command fetching live HTTP/1.0 responses through QEMU SLIRP (keeping `run.ps1 -Test` offline-deterministic via protocol self-tests).

### Phase 17: True Multi-Core SMP Scheduling, IOAPIC Routing & Per-CPU `GS` Base
- [ ] Replace single-core PIT scheduling with **per-CPU Local APIC timers**, **per-CPU `TSS`**, and `IA32_GS_BASE` per-CPU control blocks so secondary AP cores actively schedule Ring 0 and Ring 3 tasks.
- [ ] Route external hardware IRQs (keyboard, timer/devices) through the **IOAPIC** (masking legacy 8259 PIC) and add **IPI** support for cross-core rescheduling and TLB shootdowns.
- [ ] Implement ACPI S5 power-off (`shutdown` / `poweroff` shell command via FADT PM1a, with QEMU `0x0604`, Bochs `0xB004`, VirtualBox `0x4004`, and `HaltForever()` fallbacks).
- [ ] Extend `tasks` and `cpuinfo` to display per-core load/affinity and add a multi-core `stress` benchmark.

### Phase 18: PS/2 Mouse, Double-Buffered Graphics & Window Compositor
- [ ] Add **PS/2 Mouse driver** (`IRQ 12`, 3-byte packet decoder, cursor tracking) and RAM back-buffer double buffering in `src/drivers/fb.dels` for tear-free rendering.
- [ ] Build a lightweight **Safira Window Compositor** (`src/gui/wm.dels`) with draggable terminal windows, taskbar (uptime/CPU/RAM), and keyboard focus switching.
- [ ] Expose graphical syscalls (`SYS_FB_INFO`, `SYS_FB_BLIT`) so Ring 3 DelSafe applications can render directly to windows.

### Phase 19: Hierarchical Filesystem (`FAT32` / `ext2`), POSIX-Style FDs & Process Lifecycle
- [ ] Upgrade `build/disk.img` from flat 16-file `SafiraFS` to a hierarchical filesystem (**FAT32** or **ext2**) supporting subdirectories, files > 4 KB, and block caching (`mkdir`, `cd`, `pwd`, `mv`).
- [ ] Add per-process **file descriptor tables** (`0=stdin`, `1=stdout`, `2=stderr`, files, pipes) and process/heap syscalls (`SYS_OPEN`, `SYS_STAT`, `SYS_WAITPID`, `SYS_SPAWN`, `SYS_SBRK`).
- [ ] Support shell pipelines (`cmd1 | cmd2`) and output redirection (`cat file > out.txt`).

### Phase 20: Modern Virtualization (`VirtIO` / `AHCI`), FPU/SSE Context & Userland Toolkit
- [ ] Add **VirtIO** drivers (`virtio-blk` DMA storage, `virtio-net` networking) and optional PCI **AHCI/SATA** probing.
- [ ] Save/restore **FPU/SSE (`FXSAVE`/`FXRSTOR`)** state on context switches so Ring 3 DelSafe programs can safely use `Float64`.
- [ ] Grow `user/` into a freestanding DelSafe app suite (minimal text editor, `top` system monitor, `httpget` user binary, and optional minimal TLS 1.3 for HTTPS).

### DelSafe Tooling Improvements (Linter Rule `L007`) [COMPLETED]
- [x] `L007` (`ptr-from-addr-style`) checking integer-to-raw-pointer conversions (`PtrFromAddr<T>(addr)` vs `addr as ^T`) with 3-level hierarchy (`--ptr-style`, `@allow(ptr-from-addr-style)`, `lint.overrides`, global `lint.ptr_from_addr_style`) and `--fix` support.

### DelSafe Language Features Tracked via Kernel Safira
- [x] **MMIO `volatile`** (`VolatileRead<T>` / `VolatileWrite<T>`, Phase 62.1) — adopted in `src/drivers/console.dels` and `src/mm/vmm.dels`.
- [x] **System attributes** (`@noreturn`, `@naked`) and C-ABI function pointers in `packed record`.
- [x] **Explicit alignment and sections** (`@align(N)`, `@section("...")`, Phase 62.2); FPC 3.2.2 16-byte `.bss` alignment limit noted in `pmm.dels` (new `--emit-sections-asm` option available in DelSafe `0.7.0`).
- [x] **Zero-allocation views (`Span<T>` / `Slice<T>`), `AlignOf(T)`, `OffsetOf(T, field)`, `union`, and bit helpers** (`BitTest`/`BitSet`/`BitClear`/`BitExtract`/`BitInsert`).
- [x] **Freestanding atomics and memory barriers** (`AtomicLoad`/`Store`/`FetchAdd`/`CompareExchange`, `MemoryFence`, `CompilerFence`, `CpuRelax`).
- [x] **Compiler fixes verified via Kernel Safira:** `Default(array[N] of T)` in `shell.dels`, C99 `DelSafeCFn_*` typedef guard, FPC `@align(4096)` warning, Pascal `DelSafeSpanAt`/`DelSafeSubSpan` semicolons, C99 `DELSAFE_BITPACKED` in `.h`, Pascal cross-unit `Span<T>`/`CFn` aliasing, `extern c` without `export`, `paths.delsafe` in single-file `check`/`fix`, `L002` lint false positives, and DelSafe `0.7.x` fixes (`SpanFromArray` on global arrays in Pascal, bitwise `USize and $FFFFFFFF` in C99, `IsPointerTarget` exact matching for `GdtPointer`/`IdtPointer`, and `E0382` borrow-checker fix for indexed `return arr[idx]`).
- [ ] **Local variable `fn` vs lambda syntax collision (`E0001`):** `var fn: extern c procedure(...)` compiles on declaration, while `fn(arg)` triggers `Expected "=>" or "begin" in lambda body` *(pending re-test; `sched.dels` uses `entryFn`)*.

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
