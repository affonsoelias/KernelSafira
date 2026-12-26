# Beginner's Guide & Complete Code Tour — Kernel Safira

Never built an operating system before? Don't know what `GDT`, `CR3`, `APIC`, `VirtIO`, or `ELF64` mean? **You are in the right place.**

This guide explains **Kernel Safira v5.0 (43/43 Phases)** in plain English, from the moment QEMU powers on the virtual PC to the moment you edit/compile code inside the **DelSafe Graphical IDE**, play `.wav` audio over **Intel AC97**, configure the **kernel packet firewall**, install packages with **`spkg`**, supervise background daemons with **`safirad` / `svcctl`**, or run commands in the **GUI Terminal** — and gives you a complete **file-by-file map** of every source file, assembly helper, user program, asset, and script in the repository.

---

## 1. Welcome — What Happens When You Run `.\scripts\run.ps1`?

Think of **Kernel Safira** as a tiny, self-contained brain that runs directly on an imaginary x86_64 PC inside **QEMU** (no Windows, no Linux, no standard library underneath). Here is the story of the first ~300 milliseconds after you hit Enter on `.\scripts\run.ps1`:

1. **QEMU pretends to be a PC with 2 CPU cores (`-smp 2`), a 1 MB IDE hard drive (`build/disk.img`), a 64 KB VirtIO DMA disk (`build/virtio.img`), a virtual network card (`e1000e`), a graphics card (`640x480x32`), a PS/2 mouse, and an in-memory bundle of files (`build/initrd.tar`).**
2. **QEMU loads [`build/kernel.elf`](../src/boot/linker.ld) at physical address 1 MB (`0x100000`)** and jumps to `_start` in [`src/boot/boot.s`](../src/boot/boot.s).
3. **`boot.s` wakes up the CPU into 64-bit mode.** The CPU starts in 32-bit mode, so `boot.s` turns on basic memory mapping (first 128 MB), flips the 64-bit switches (`PAE`, `EFER.LME`, `CR0.PG`), and calls **`kmain`** in [`src/kernel.dels`](../src/kernel.dels).
4. **`kmain` wakes up every part of the OS one by one** (and immediately self-tests each one so bugs crash loudly instead of hiding):
   - Opens the **serial log (`COM1`)** and **text console (`VGA`)** so the kernel can talk to you.
   - Installs the **security & permission tables (`GDT`, 4 per-CPU `TSS` descriptors)** defining "kernel power" (Ring 0) vs "app sandbox" (Ring 3).
   - Counts free RAM (**`PMM`**), creates a general-purpose allocator (**`Heap`**), and upgrades memory translation to 4 KB pages (**`VMM`**) while leaving address `0x0` unmapped to catch NULL bugs.
   - Mounts the read-only startup files (**`VFS` + `TarFS`** from `initrd.tar`).
   - Scans the **PCI bus**, initializes the **VirtIO-Blk DMA disk** (and probes **VirtIO-Net** / **AHCI**), talks to the **ATA hard drive**, and mounts the hierarchical writable filesystem (**`SafiraFS v2`** with subdirectories, files up to `32 KB`, and an 8-slot sector cache).
   - Sets up **interrupts (`IDT`, `PIC`)**, the **100 Hz clock (`PIT`)**, the **PS/2 keyboard**, the **task scheduler with `FXSAVE`/`FXRSTOR` FPU/SSE saving**, **per-process POSIX FDs**, **IPC pipes**, and **syscalls (`int 0x80`, `1..23`)**.
   - Runs **real sandboxed apps (Ring 3)**: an assembly demo, `hello.elf`, two isolated apps sharing virtual address `0x40000000` with separate `CR3` page tables, DelSafe programs (`fib.elf`, `shell_user.elf`), and a producer/consumer pair talking over a pipe (`pipe_prod.elf`, `pipe_cons.elf`).
   - Starts the **Intel E1000e network card**, resolves the virtual router's MAC via **ARP**, and actually **pings `10.0.2.2`** using ICMP Echo.
   - Reads the PC's hardware blueprint (**`ACPI`** `RSDP`/`RSDT`/`MADT`/`ISO`/`FADT`), turns on the **Local APIC**, wakes up **CPU core #2** (`INIT-SIPI-SIPI`), and verifies both cores can safely share a lock (**`SpinLock`**).
   - Switches the display to a **`640x480x32` graphical framebuffer** with a custom `8x16` bitmap font and initializes the **PS/2 mouse (`IRQ 12`)** and RAM back buffer for double buffering.
   - Self-tests **all v2.0 subsystems**: `edit.elf` visual editor, `delscc.elf` native Mini-DelSafe → x86_64 compiler (`jit.dels` → `504 B` `jit.elf` → `sum=55`), gateway routing/UDP/DNS/TCP, **IOAPIC routing + per-CPU `IA32_GS_BASE` + LAPIC timers + TLB shootdown IPIs + true SMP scheduling on AP #1**, **window compositor (`wm.dels`) + `gfx_demo.elf`**, **`SafiraFS v2` 6 KB multi-block R/W + shell `|`/`>` + `posix_demo.elf` (`sbrk`, `open`/`stat`, `spawn`/`waitpid`)**, and **`VirtIO-Blk` DMA + concurrent `fpu_demo.elf` (`FXSAVE`/`FXRSTOR`) + `top.elf`**.
5. **Finally, `kmain` spawns the interactive shell (`ShellTaskMain`)** and prints the `safira>` prompt on screen and in your terminal. From that point on, the kernel runs forever until you type `reboot`, `shutdown`/`poweroff`, or close QEMU.

---

## 2. Plain-English Glossary of OS & Hardware Acronyms

Whenever you see an acronym in the code, look it up here:

| Term | Plain-English Meaning | Everyday Analogy |
| :--- | :--- | :--- |
| **Bare-Metal** | Code running directly on CPU hardware with no OS and no `libc` / standard library underneath. | Cooking from raw ingredients instead of ordering takeout. |
| **Ring 0 / Ring 3** | Hardware privilege levels. Ring 0 (kernel) can touch everything; Ring 3 (apps) is boxed in and must ask the kernel for help. | Pilot cockpit (Ring 0) vs passenger cabin (Ring 3). |
| **Multiboot 1** | A simple handshake standard between a bootloader (like QEMU `-kernel`) and the kernel, passing RAM maps and extra files (`-initrd`). | A shipping manifest handed over at delivery. |
| **GDT** (*Global Descriptor Table*) | Table telling the CPU which memory segments are 64-bit code/data and which belong to Ring 0 vs Ring 3. | Access badge definitions for a building. |
| **TSS** (*Task State Segment*) | Small 104-byte struct storing the kernel stack pointer (`rsp0`) the CPU automatically switches to when a Ring 3 app traps into Ring 0. | An emergency landline straight to the front desk. |
| **IDT** (*Interrupt Descriptor Table*) | Lookup table of 256 slots mapping each hardware event or error (keyboard, timer, divide-by-zero, syscall) to a handler function. | A reception directory ("if alarm X rings, call person Y"). |
| **IRQ** (*Interrupt Request*) | Electrical signal from a device (clock, keyboard) telling the CPU: "pause what you're doing and handle me now." | Someone tapping you on the shoulder. |
| **PIC** (*8259A*) | Legacy chip that routes device IRQs (`IRQ 0..15`) to IDT slots (`0x20..0x2F`) so they don't clash with CPU error codes. | A mail sorter renumbering incoming letters. |
| **PIT** (*8254*) | Hardware timer ticking **100 times per second** (every 10 ms) to track uptime and switch between tasks. | A metronome keeping everyone on schedule. |
| **PMM** (*Physical Memory Manager*) | Tracks which 4 KB slices (*frames*) of real RAM are free or taken, using a compact 1-bit-per-frame bitmap. | A hotel board showing which rooms are vacant. |
| **Heap** (`GetMem` / `FreeMem`) | Carves arbitrarily sized chunks (e.g., 64 B, 128 B) out of free PMM pages and merges neighbors back when freed. | Cutting slices from a loaf of bread and reusing the crumbs. |
| **VMM** (*Virtual Memory Manager*) | Maps fake "virtual" addresses seen by code to real "physical" RAM addresses in 4 KB pages using 4-level tables (`PML4 -> PDPT -> PD -> PT`). | Street nicknames translated by a private GPS map. |
| **`CR3`** | CPU register pointing to the active `PML4` table. Giving each app its own `CR3` isolates its memory completely. | Each tenant gets their own private apartment floorplan. |
| **`#PF`** (*Page Fault*) | CPU alarm (vector `14`) raised when code touches an unmapped or forbidden address. Register `CR2` holds the guilty address. | Bumping into a locked door; `CR2` tells you which door. |
| **MMIO vs PMIO** | Two ways to talk to hardware: **MMIO** reads/writes magic memory addresses (needs `VolatileRead`/`Write`); **PMIO** uses special `in`/`out` port instructions. | Leaving notes in a mailbox (MMIO) vs dialing an extension (PMIO). |
| **VFS** (*Virtual File System*) | Unified layer (`ls`, `cat`, `write`, `rm`) that hides whether a file lives in RAM (`TarFS`) or on disk (`SafiraFS`). | A single file-explorer window for USB drives and cloud folders. |
| **TarFS / InitRD** | Read-only initial files bundled into RAM (`build/initrd.tar`) using the simple 512-byte POSIX USTAR archive format. | A toolbox strapped to the rocket before launch. |
| **DiskFS (`SafiraFS`)** | Kernel Safira's own tiny persistent filesystem stored on `build/disk.img` (superblock magic `SAFF`, 16 files × 4 KB max). | A notebook that remembers what you wrote after reboot. |
| **ELF64** | Standard Linux/Unix 64-bit executable file format containing code, read-only data, zeroed `.bss`, and the entry address. | A blueprint telling the OS where to load an app and start it. |
| **Syscall (`int 0x80`)** | Controlled trap instruction allowing Ring 3 apps to safely ask the kernel for services (`write`, `read`, `sleep`, `pipe`, `exit`). | Passing a request slip under the security glass. |
| **IPC Pipe** | Shared 256-byte ring buffer in kernel memory letting one process write bytes while another blocks and waits to read them. | A pneumatic tube between two offices. |
| **PCI** | Standard motherboard bus where expansion devices (IDE disk, network card, graphics card) announce their Vendor/Device IDs and memory addresses (`BAR`s). | The motherboard's roll-call list of plugged-in cards. |
| **ATA PIO** | Simple port-based protocol (`0x1F0..0x1F7`) to read and write 512-byte disk sectors one word at a time. | Moving books from storage one handful at a time. |
| **E1000 / E1000e** | Popular Intel Gigabit Ethernet card emulated by QEMU; sends and receives network packets using circular descriptor rings in RAM. | A loading dock with "outgoing" and "incoming" conveyor belts. |
| **Ethernet II / ARP / IPv4 / ICMP** | Network layers: **Ethernet** moves frames between local cards (MAC); **ARP** finds a MAC from an IP; **IPv4** addresses hosts (`10.0.2.2`); **ICMP** sends `ping` Echo packets. | Envelope (Ethernet), phonebook (ARP), street address (IPv4), postcard (ICMP). |
| **ACPI (`RSDP`/`RSDT`/`MADT`)** | Read-only tables published by firmware describing motherboard hardware — especially how many CPU cores exist and where APICs live. | The PC's printed owner's manual in memory. |
| **Local APIC / IOAPIC** | Modern interrupt controllers: each CPU core has its own **Local APIC** (used to wake other cores); the **IOAPIC** routes external device interrupts. | Each desk has its own intercom (Local APIC) plus a main switchboard (IOAPIC). |
| **SMP (`INIT-SIPI-SIPI`)** | *Symmetric Multi-Processing* — waking secondary CPU cores ("APs") from the main core ("BSP") via a reset + startup sequence. | Waking up the rest of the kitchen staff at opening time. |
| **SpinLock** | Atomic lock where a waiting CPU loops briefly (`pause`) until another CPU or core finishes touching shared data. | Holding the key to a single-person restroom. |
| **BGA Framebuffer** | Simple QEMU/Bochs graphics card mode exposing a flat array of `640×480` 32-bit RGB pixels in memory so the kernel can draw anything directly. | A giant pixel grid you paint one dot at a time. |
| **IOAPIC & ISO** | The modern switchboard routing external device IRQs (`IRQ 0`, `1`, `12`) to CPU cores. **MADT Type 2 ISO** entries tell us when an ISA IRQ maps to a different GSI number (e.g., IRQ 0 → GSI 2). | A smart receptionist forwarding extensions. |
| **`IA32_GS_BASE`** | A CPU register (`MSR 0xC0000101`) pointing each core's `gs:` segment to its own private `PerCpuBlock` struct (`cpuIdx`, `apicId`, ticks, IPIs). | Each worker's personal clipboard. |
| **IPI / TLB Shootdown** | An *Inter-Processor Interrupt* sent from one CPU core to another (vector `65`) to wake it up or tell it to flush a stale page-table cache entry (`invlpg`). | Tapping a coworker's desk to say "refresh your map!" |
| **ACPI S5** | Firmware-defined "soft power-off" state invoked by writing to `PM1a_CNT_BLK` (or emulator ports like `0x0604`) for the `shutdown` command. | Pressing the computer's real power button in software. |
| **UDP / DNS / TCP** | **UDP** sends lightweight datagrams; **DNS** (`10.0.2.3:53`) turns names like `example.com` into IPs; **TCP** adds handshakes and reliable byte streams for `httpget`. | Postcard (UDP), phonebook lookup (DNS), registered parcel (TCP). |
| **Double Buffering & Compositor** | Drawing an entire frame into a hidden RAM back buffer first, then copying it to VRAM in one fast burst (`fb_memcpy64`) so windows never flicker when dragged. | Painting a backdrop backstage before raising the curtain. |
| **POSIX FDs & `sbrk`** | Per-process integer handles (`0=stdin`, `1=stdout`, `2=stderr`, `3+=files/pipes`) plus `sbrk` to grow an app's private heap page-by-page. | Numbered file tabs and expanding shelf space. |
| **VirtIO-Blk DMA** | A paravirtualized disk driver where the guest drops descriptors into shared RAM rings (`desc`/`avail`/`used`) and kicks the device to transfer sectors via DMA. | Leaving a shipping order on the loading dock. |
| **FPU/SSE (`FXSAVE`/`FXRSTOR`)** | Saving and restoring each task's 512-byte floating-point and `XMM` vector registers on every context switch so two apps doing math never overwrite each other. | Bookmarking each chef's kitchen scale setting. |
| **`delscc.elf`** | Kernel Safira's own tiny single-pass native compiler that reads Mini-DelSafe source and writes runnable x86_64 ELF64 machine code directly to disk. | A workshop inside the workshop that builds new tools. |

---

## 3. Recommended 5-Stage Reading Order

Don't try to read all 40+ files alphabetically! Follow this path from easiest to deepest:

| Stage | Goal | Files to Read |
| :--- | :--- | :--- |
| **1. First Light** | See how the PC boots and prints text | `src/boot/linker.ld` → `src/boot/boot.s` → `src/arch/ports.dels` → `src/drivers/serial.dels` → `src/kernel.dels` (`kmain`) |
| **2. Safety & Interrupts** | See how errors, keys, and timer ticks reach code | `src/arch/gdt.dels` → `src/arch/pic.dels` → `src/drivers/pit.dels` → `src/drivers/keyboard.dels` → `src/arch/isr.s` → `src/arch/idt.dels` |
| **3. Memory & Tasks** | Learn how RAM is tracked and apps share the CPU | `src/mm/multiboot.dels` → `src/mm/pmm.dels` → `src/mm/heap.dels` → `src/mm/vmm.dels` → `src/sched/spinlock.dels` → `src/sched/sched.dels` |
| **4. Apps, Files & Shell** | See how user programs, pipes, and commands work | `src/fs/vfs.dels` → `src/fs/tarfs.dels` → `src/fs/elf64.dels` → `src/ipc/pipe.dels` → `src/sched/syscall.dels` → `src/shell/shell.dels` → `user/*` |
| **5. Real Hardware & GUI** | Explore disk, VirtIO, networking, multi-core, and graphics | `src/drivers/pci.dels` → `src/drivers/ata.dels` → `src/drivers/virtio.dels` → `src/fs/diskfs.dels` → `src/drivers/e1000.dels` → `src/net/net.dels` → `src/net/dns.dels` → `src/net/tcp.dels` → `src/arch/acpi.dels` → `src/arch/ap_trampoline.s` → `src/arch/apic.dels` → `src/drivers/font8x16.s` → `src/drivers/fb.dels` → `src/drivers/mouse.dels` → `src/gui/wm.dels` → `src/drivers/console.dels` |

---

## 4. Complete File-by-File Code Tour

Every single file in the repository is listed below with its plain-English role, key types/functions, and when it runs.

### A. Boot & Bare-Metal Runtime (`src/boot/`, `src/rtl/`)

- **[`src/boot/linker.ld`](../src/boot/linker.ld)** — *Memory map for the linker.*
  - Places the kernel starting at **1 MB (`0x100000`)**, guarantees `.multiboot` is in the first 8 KB, aligns `.text`/`.rodata`/`.data`/`.bss` to 4 KB pages, and exports `_kernel_end` so the PMM never hands out memory occupied by the kernel itself.
- **[`src/boot/boot.s`](../src/boot/boot.s)** — *Very first instructions the CPU executes.*
  - Embeds the Multiboot 1 header (`0x1BADB002`), saves `mb_magic` (`eax`) and `mb_info_addr` (`ebx`), creates a temporary 128 MB identity page map using 2 MB Huge Pages, enables PAE + Long Mode + Paging, loads a bootstrap 64-bit GDT, sets up a 16 KB stack, and calls `kmain(mbMagic, mbInfoAddr)`.
- **[`src/rtl/system.pas`](../src/rtl/system.pas)** — *Tiny fake standard library for Free Pascal (`-Us`).*
  - Free Pascal refuses to compile without a `System` unit. This file provides only the bare primitives and compiler helper hooks needed by the Pascal backend (zero OS calls, zero libc). Not used by the C99 backend.

### B. CPU Architecture & Interrupts (`src/arch/`)

- **[`src/arch/ports.dels`](../src/arch/ports.dels)** — *Low-level x86 port I/O and CPU control.*
  - Key functions: `OutPortB`/`InPortB` (8-bit inline asm), `InPortW`/`OutPortW` (16-bit), `InPortL`/`OutPortL` (32-bit), `IoWait`, `EnableInterrupts` (`sti`), `DisableInterrupts` (`cli`), `HaltCpu` (`hlt`), `HaltForever` (`@noreturn`).
  - Used by nearly every hardware driver.
- **[`src/arch/gdt.dels`](../src/arch/gdt.dels)** — *Privilege rings & TSS setup.*
  - Key types: `GdtEntry`, `GdtPointer`, `Tss64` (104 bytes).
  - Key functions: `GdtInit` (installs null, kernel `0x08`/`0x10`, user `0x1B`/`0x23`, and TSS `0x28`), `GdtSetKernelStack` (updates `TSS.rsp0` on task switch), `GdtGetKernelStack`, `GdtVerifyTssLayout`.
- **[`src/arch/isr.s`](../src/arch/isr.s)** — *Assembly glue for interrupts, mode switches, and port helpers.*
  - Exports `gdt_load`, `idt_load`, `tss_load`, `sched_yield_int` (`int 0x30`), `irq_save_disable`/`irq_restore`, `vmm_load_cr3`/`vmm_read_cr3`/`vmm_read_cr2`/`vmm_invlpg`, `io_inw`/`io_outw`/`io_inl`/`io_outl`, `kernel_end_addr`, all ISR stubs (`0..48` + `128`), `isr_common_stub` (saves all 15 GPRs, calls `IsrDispatch`, swaps `rsp` with returned `nextRsp`, runs `iretq`), and the tiny embedded Ring 3 demo (`user_demo_start`..`user_demo_end`).
- **[`src/arch/pic.dels`](../src/arch/pic.dels)** — *Legacy 8259A interrupt controller.*
  - Key functions: `PicRemap(offset1, offset2)` (moves IRQs to `0x20`/`0x28`), `PicSetMask`, `PicClearMask` (enables IRQ 0 timer and IRQ 1 keyboard), `PicSendEoi` (acknowledges handled IRQ so future IRQs keep firing).
- **[`src/arch/idt.dels`](../src/arch/idt.dels)** — *Central interrupt & fault dispatcher.*
  - Key types: `IdtEntry`, `IdtPointer`, `InterruptFrame` (176 bytes matching `isr.s`).
  - Key functions: `IdtInit` (wires vectors `0..48` plus `DPL=3` gate at `int 0x80`), `IsrDispatch` (called by `isr.s`: prints CPU exceptions, reads `CR2` on `#PF`, handles `IRQ 0` timer/preemption, `IRQ 1` keyboard, `int 0x30` yield, and `int 0x80` syscalls).
- **[`src/arch/acpi.dels`](../src/arch/acpi.dels)** — *Hardware table discovery (`RSDP -> RSDT -> MADT`).*
  - Key types: `AcpiRsdp` (20 B), `AcpiSdtHeader` (36 B).
  - Key functions: `AcpiVerifyLayout`, `AcpiInit` (temporarily maps page `0x0` just to read the EBDA segment at `0x040E`, then unmaps it to keep the NULL guard; scans EBDA and BIOS ROM `0xE0000..0xFFFF0`), `AcpiIsPresent`, `AcpiGetRsdpAddr`/`RsdtAddr`/`MadtAddr`/`LapicAddr`/`IoApicAddr`, `AcpiGetCpuCount`, `AcpiGetCpuApicId`.
- **[`src/arch/ap_trampoline.s`](../src/arch/ap_trampoline.s)** — *Startup code for secondary CPU cores.*
  - Copied to physical `0x8000` (SIPI vector `0x08`). Transitions an Application Processor from **16-bit Real Mode -> 32-bit Protected Mode -> 64-bit Long Mode**, reads its `CR3`, stack top, entry function (`ApMain`), and APIC ID from mailbox `0x8F00`, and jumps into DelSafe code.
- **[`src/arch/apic.dels`](../src/arch/apic.dels)** — *Local APIC, IOAPIC probing, and SMP multi-core boot.*
  - Key functions: `ApicInit` (maps LAPIC/IOAPIC MMIO, enables BSP Local APIC, copies trampoline, sends `INIT-SIPI-SIPI` to secondary cores, runs synchronized `1000`-increment-per-CPU `SpinLock` stress test), `ApMain` (entry point executed on each secondary core), `ApicIsEnabled`, `ApicGetBspId`, `ApicGetLapicAddr`/`IoApicAddr`/`IoApicMaxRedir`, `ApicGetOnlineCpuCount`, `ApicGetSmpCounter`.

### C. Hardware Drivers (`src/drivers/`)

- **[`src/drivers/serial.dels`](../src/drivers/serial.dels)** — *UART COM1 (`0x3F8`) serial port.*
  - Lets the kernel log text straight to your Windows PowerShell terminal and powers automated testing (`-serial file:...`).
  - Key functions: `SerialInit` (38400 baud, 8N1), `SerialWriteChar`/`Str`/`Ln`/`Hex`/`Dec`, `SerialHasData`, `SerialTryReadChar`.
- **[`src/drivers/console.dels`](../src/drivers/console.dels)** — *Unified screen console (BGA framebuffer or VGA `0xB8000`).*
  - Delegates `ConsoleClear` and `ConsoleWriteChar` to `fb.dels` when the graphical framebuffer is active; otherwise falls back to classic `80x25` VGA text memory with hardware cursor (`0x3D4`/`0x3D5`) and scrolling.
  - Key functions: `ConsoleInit`, `ConsoleClear`, `ConsoleEnableCursor`/`DisableCursor`/`SetCursor`, `ConsoleSetColor` (with `require` contracts), `ConsoleWriteChar`/`Str`/`Ln`/`Hex`/`Dec`.
- **[`src/drivers/font8x16.s`](../src/drivers/font8x16.s)** — *Bitmap font data.*
  - Embeds 95 printable ASCII characters (`0x20..0x7E`), 16 bytes per character (`1520 bytes` total, 1 bit per pixel). Exports `font8x16_addr` and `font8x16_size`.
- **[`src/drivers/fb.dels`](../src/drivers/fb.dels)** — *Bochs VBE (`0x1234:0x1111`) linear framebuffer & double buffering.*
  - Maps 300 4 KB pages (`640×480×32` = `1,228,800 B`), allocates a contiguous RAM back buffer for tear-free `FbPresent()` (`fb_memcpy64`), draws a deep-sapphire theme with header bar, renders `8x16` text, draws the `10x14` mouse cursor sprite, and blits validated Ring 3 rectangles (`FbBlitRect`).
  - Key functions: `FbInit`, `FbIsActive`, `FbGetBaseAddr`/`BackAddr`/`Width`/`Height`/`Bpp`/`Pitch`/`FontSize`, `FbSetDoubleBuffer`, `FbPresent`, `FbReadFrontPixel`, `FbPutPixel`/`GetPixel`, `FbFillRect`, `FbDrawRectBorder`, `FbDrawChar`, `FbDrawText`, `FbDrawCursorSprite`, `FbBlitRect`, `FbConsoleClear`, `FbConsoleSetCursor`, `FbConsoleWriteChar`.
- **[`src/drivers/pit.dels`](../src/drivers/pit.dels)** — *PIT 8254 timer (100 Hz).*
  - Key functions: `PitInit(freqHz)` (programs divisor for 100 ticks/sec), `PitOnTick` (increments tick counter on IRQ 0), `PitGetTicks`.
- **[`src/drivers/keyboard.dels`](../src/drivers/keyboard.dels)** — *PS/2 keyboard driver (IRQ 1).*
  - Converts Set 1 scancodes (including Shift, `Ctrl+A..Z`, `Esc`, `Del`, `Home`, `End`, and `0xE0` arrows) into bytes in a 128-byte circular ring buffer protected by an IRQ-safe `SpinLock`. Includes an `0x20` AUX status guard so it never steals mouse bytes.
  - Key functions: `KeyboardInit`, `KeyboardOnIrq`, `KeyboardPushChar`, `KeyboardHasChar`, `KeyboardTryReadChar`, `KeyboardGetCount`.
- **[`src/drivers/mouse.dels`](../src/drivers/mouse.dels)** — *PS/2 mouse driver (IRQ 12 / IOAPIC GSI 12 → vector 44).*
  - Enables the 8042 AUX port, decodes 3-byte PS/2 packets with overflow rejection and sign extension, clamps cursor coordinates to `640×480`, and protects state with a `SpinLock`.
  - Key functions: `MouseInit`, `MouseOnIrq`, `MouseFeedByte`, `MouseIsPresent`, `MouseGetX`/`GetY`/`GetButtons`/`GetPacketCount`, `MouseConsumeDirty`, `MouseSetPos`.
- **[`src/drivers/pci.dels`](../src/drivers/pci.dels)** — *PCI Bus 0 hardware scanner (`0xCF8`/`0xCFC`).*
  - Discovers plugged-in devices (including multi-function chips like QEMU's PIIX3 IDE), reads their Vendor/Device ID, class/subclass, and `BAR0`/`BAR1` addresses, and enables I/O + Memory + DMA Bus Mastering (`$07`).
  - Key types: `PciDeviceInfo` (20 B).
  - Key functions: `PciVerifyLayout`, `PciConfigRead32`/`16`/`8`, `PciConfigWrite32`, `PciInit`, `PciGetDeviceCount`/`Device`, `PciFindByClass`/`ByVendorDevice`, `PciEnableBusMaster`, `PciHasIdeController`.
- **[`src/drivers/ata.dels`](../src/drivers/ata.dels)** — *ATA PIO Primary Master hard disk driver (`0x1F0..0x1F7`).*
  - Key functions: `AtaInit` (runs `IDENTIFY` command to get sector count), `AtaIsPresent`, `AtaGetTotalSectors`, `AtaReadSector(lba, dstAddr)`, `AtaWriteSector(lba, srcAddr)` (28-bit LBA + `CACHE FLUSH`).
- **[`src/drivers/virtio.dels`](../src/drivers/virtio.dels)** — *Legacy VirtIO-Blk DMA driver + VirtIO-Net & AHCI/SATA probe.*
  - Sets up a split virtqueue (`desc`/`avail`/`used`) and DMA request page in PMM memory, performs polled sector R/W on `virtio-blk-pci`, and probes for `VirtIO-Net` and `AHCI` HBA (`VS`/`PI` via BAR5).
  - Key types: `VirtqDesc` (16 B), `VirtioBlkReqHdr` (16 B).
  - Key functions: `VirtioVerifyLayout`, `VirtioInit`, `VirtioBlkIsPresent`/`GetSectors`/`GetIoBase`/`GetQueueSize`/`GetIoCount`, `VirtioBlkReadSector`/`WriteSector`, `VirtioNetIsPresent`, `AhciIsPresent`/`GetVersion`/`GetPortsImpl`.
- **[`src/drivers/e1000.dels`](../src/drivers/e1000.dels)** — *Intel E1000e / E1000 network card driver.*
  - Prefers `0x8086:0x10D3` (`e1000e`), falls back to `0x8086:0x100E` (`e1000`). Enables PCI Bus Mastering, maps 128 KB of `BAR0` MMIO, resets the NIC, reads the MAC address, and sets up 32 RX / 8 TX descriptor rings (polled mode).
  - Key types: `E1000RxDesc`, `E1000TxDesc`.
  - Key functions: `E1000VerifyLayout`, `E1000Init`, `E1000IsPresent`, `E1000GetMac`, `E1000SendPacket`, `E1000PollRx`, `E1000GetTxCount`/`RxCount`.

### D. Memory Management (`src/mm/`)

- **[`src/mm/multiboot.dels`](../src/mm/multiboot.dels)** — *Reads boot info handed over by QEMU.*
  - Parses total RAM, memory map entries, and `-initrd` module start/end addresses.
  - Key types: `MultibootInfo`, `MultibootMmapEntry`, `MultibootModule`.
  - Key functions: `MbIsValid`, `MbHasMemoryInfo`/`Mmap`/`Modules`, `MbGetModuleCount`/`ModulePtr`, `MbTotalRamBytes`, `MbVerifyLayout`.
- **[`src/mm/pmm.dels`](../src/mm/pmm.dels)** — *Physical frame allocator (4 KB bitmap, up to 128 MB).*
  - Marks the kernel image (`_kernel_end`), Multiboot tables, and InitRD as used so they are never overwritten, then hands out/reclaims 4 KB physical pages.
  - Key functions: `PmmInit`, `PmmMarkRangeUsed`/`Free`, `PmmAllocFrame`, `PmmAllocContiguous`, `PmmFreeFrame`, `PmmGetTotalFrames`/`UsedFrames`/`FreeFrames`/`BitmapAddr`/`KernelEnd`.
- **[`src/mm/heap.dels`](../src/mm/heap.dels)** — *Dynamic kernel allocator (`GetMem` / `FreeMem`).*
  - Manages an intrusive doubly-linked list of blocks (`HeapBlock`, 16 B aligned), expands via `PmmAllocContiguous`, splits oversized free blocks, and merges adjacent free blocks on `FreeMem` to avoid fragmentation.
  - Key functions: `HeapInit`, `GetMem`, `FreeMem`, `HeapGetUsedBytes`/`FreeBytes`/`BlockCount`/`BaseAddr`.
- **[`src/mm/vmm.dels`](../src/mm/vmm.dels)** — *4-level virtual memory & per-process isolation.*
  - Replaces boot Huge Pages with 4 KB pages (`32,767` identity-mapped pages in `[0x1000 .. 128 MB)`, leaving `0x0` unmapped), pre-allocates shared supervisor-only MMIO PD `PDPT0[3]` (`[3 GB .. 4 GB)`), and creates/destroys isolated per-process `CR3` address spaces.
  - Key types: `PteBits` (bitfield `packed record`), `PteEntry` (`union`).
  - Key functions: `VmmInit`, `VmmCreateAddressSpace`/`DestroyAddressSpace`/`SwitchAddressSpace`, `VmmMapPageIn`/`UnmapPageIn`/`VirtToPhysIn`/`IsUserRangeIn`, `VmmMapPage`/`UnmapPage`/`VirtToPhys`/`IsUserRange`, `VmmReadFaultAddr` (`CR2`), `VmmGetCr3`/`Pml4Phys`/`MappedPages`, `VmmVerifyPteLayout`.

### E. Filesystems & ELF64 Loader (`src/fs/`)

- **[`src/fs/vfs.dels`](../src/fs/vfs.dels)** — *Hierarchical virtual file layer (`VfsOps` table).*
  - Holds up to 64 file and directory nodes (`VFS_TYPE_FILE = 1`, `VFS_TYPE_DIR = 2`). Refuses to overwrite or delete read-only TarFS entries or non-empty directories.
  - Key types: `VfsOps` (contains C-ABI `readFn`/`writeFn` function pointers), `VfsNode`.
  - Key functions: `VfsInit`, `VfsRegisterFile`/`RegisterWritableFile`/`RegisterDir`/`SetWritableBackend`/`SetHierarchyBackend`, `VfsGetNodeCount`/`NodeType`/`IsDir`/`NodeSize`/`NodeName`, `VfsIsWritable`, `VfsFindBySpan`, `VfsRead`, `VfsWrite`, `VfsCreateAndWrite`, `VfsCreateDir`, `VfsRename`, `VfsRemoveBySpan`.
- **[`src/fs/tarfs.dels`](../src/fs/tarfs.dels)** — *POSIX USTAR archive reader (InitRD).*
  - Parses 512-byte tar headers directly from RAM passed via `-initrd` and registers every bundled file (`demo.dels`, `motd.txt`, `readme.txt`, `version.txt`, and all 11 compiled `.elf` apps) into VFS as read-only.
  - Key types: `TarHeader` (512 B), `TarEntry`.
  - Key functions: `TarFsVerifyLayout`, `TarFsMountFromMultiboot`.
- **[`src/fs/diskfs.dels`](../src/fs/diskfs.dels)** — *Persistent hierarchical filesystem (`SafiraFS v2`).*
  - Formats or mounts `build/disk.img` via `ata.dels`: `SAFF` magic superblock (`0x53414646`, version `2`) at `LBA 0`, 32 × 64 B directory/file entries across `LBA 1..4`, 248 × 4 KB block allocator (files up to **32 KB**, offset-aware multi-block writes) starting at `LBA 16`, and an 8-slot `512 B` sector block cache.
  - Key types: `DiskFsSuperblock`, `DiskFsEntry`.
  - Key functions: `DiskFsVerifyLayout`, `DiskFsMount`, `DiskFsIsMounted`, `DiskFsWasFormatted`, `DiskFsGetVersion`/`MaxFileBytes`/`CacheHits`/`CacheMisses`.
- **[`src/fs/elf64.dels`](../src/fs/elf64.dels)** — *Loads and starts Ring 3 executables from VFS.*
  - Validates the ELF64 header (up to `96 KB`), creates a fresh per-process `CR3`, allocates physical frames, copies `PT_LOAD` segments directly into those frames, zeroes `.bss`, maps the user stack at `0x40040000`, copies CLI arguments (`TASK_ARGS_MAX = 128`), rolls back cleanly on any error, and spawns the Ring 3 task.
  - Key types: `Elf64Ehdr`, `Elf64Phdr`.
  - Key functions: `Elf64VerifyLayout`, `Elf64SpawnFromVfs`, `Elf64SpawnFromVfsWithArgs`.

### F. IPC, GUI & Networking (`src/ipc/`, `src/gui/`, `src/net/`)

- **[`src/ipc/pipe.dels`](../src/ipc/pipe.dels)** — *Inter-process communication pipes.*
  - Manages 8 shared pipes (`fd 3..10`), each with a 256-byte circular buffer protected by a `SpinLock`. Returns `PIPE_STATUS_BLOCK` when a reader hits an empty open pipe or a writer hits a full pipe so `syscall.dels` can sleep and retry transparently.
  - Key functions: `PipeInit`, `PipeOpen`, `PipeTryRead`, `PipeTryWrite`, `PipeClose`.
- **[`src/gui/wm.dels`](../src/gui/wm.dels)** — *Double-buffered Safira Window Compositor (`gui`).*
  - Manages up to `4` draggable windows with Z-order focus (`Tab` or mouse click), flat 1D text buffers, a bottom taskbar with window tabs and live `UP`/`CPU`/`RAM` telemetry, and mouse cursor rendering via `FbPresent()`.
  - Key types: `WmWindow`.
  - Key functions: `WmInit`, `WmCreateWindow`, `WmSetWindowLine`, `WmFocusWindow`, `WmHandleMouseEvent`, `WmHandleKey`, `WmRenderFrame`, `WmRunInteractive`.
- **[`src/net/net.dels`](../src/net/net.dels)** — *Core network stack (Ethernet II / ARP / IPv4 / ICMP / UDP).*
  - Implements big-endian packed headers, RFC 1071/768/793 checksums, subnet routing (`10.0.2.0/24` with gateway `10.0.2.2`), 4-entry ARP cache, IPv4 parser, UDP TX/RX, and live ICMP ping (defaults: guest `10.0.2.15`, gateway `10.0.2.2`, DNS `10.0.2.3`).
  - Key types: `EthHeader`, `ArpPacket`, `Ipv4Header`, `IcmpHeader`, `UdpHeader`.
  - Key functions: `NetVerifyLayouts`, `NetInit`, `NetIsReady`, `NetIsSameSubnet`, `NetResolveNextHopMac`, `NetSendIpv4`/`PollIpv4`, `NetSendUdp`/`PollUdp`, `NetParseIpv4`, `NetResolveArp`, `NetPing`.
- **[`src/net/dns.dels`](../src/net/dns.dels)** — *UDP DNS resolver (`10.0.2.3:53`).*
  - Encodes domain labels, handles `CNAME` records and `0xC0` pointer compression, and resolves `A` records for `nslookup` and `httpget`.
  - Key functions: `DnsVerifyLayout`, `DnsEncodeName`, `DnsParseResponse`, `DnsResolve`.
- **[`src/net/tcp.dels`](../src/net/tcp.dels)** — *Minimal TCP state machine & HTTP/1.0 client.*
  - Performs the 3-way handshake (`SYN`/`SYN-ACK`/`ACK`), sends HTTP/1.0 `GET`, acknowledges in-order payload data, and closes cleanly with `FIN|ACK`.
  - Key functions: `TcpVerifyLayout`, `TcpSendSegment`, `TcpHttpGet`.

### G. Concurrency, Scheduling & Syscalls (`src/sched/`)

- **[`src/sched/spinlock.dels`](../src/sched/spinlock.dels)** — *Mutual exclusion lock for IRQs and multi-core SMP.*
  - Uses `AtomicCompareExchange<UInt32>`, `AtomicStore`, `AtomicLoad`, `MemoryFence`, `CompilerFence`, `CpuRelax` (`pause`), and `irq_save_disable`/`irq_restore`.
  - Key functions: `SpinLockInit`, `SpinLockTryAcquire`, `SpinLockAcquire`, `SpinLockRelease`, `SpinLockAcquireIrqSave`, `SpinLockReleaseIrqRestore`, `SpinLockIsLocked`.
- **[`src/sched/sched.dels`](../src/sched/sched.dels)** — *Multi-core SMP scheduler, FPU/SSE context & per-process FDs.*
  - Manages up to `16` TCBs (16 KB kernel stacks, optional per-process `CR3`, up to `32` tracked user pages, `TASK_ARGS_MAX = 128`, `16` POSIX-style FDs, dynamic heap `0x40020000..0x40038000`, and 512 B dynamically 16-byte aligned `FXSAVE`/`FXRSTOR` state). Supports `UNUSED`, `READY`, `RUNNING`, `FINISHED`, `SLEEPING`, `BLOCKED`, and `TASK_EXITING` (safe cross-core AP exit handshake).
  - Key types: `TaskContextFrame` (176 B), `TaskControlBlock`.
  - Key functions: `SchedInit`, `SchedSetPreempt`, `TaskSpawn`, `TaskSpawnSmp`, `TaskSpawnUser`, `TaskSpawnUserMappedWithArgs`, `SchedSelectForAp`, `SchedOnApicTimerTick`, `SchedOnIpi`, `SchedSbrkCurrent`, `SchedFd*`, `SchedReapFinished`, `SchedReapTask`, `SchedGetFpuSwitches`/`IsFpuReady`.
- **[`src/sched/syscall.dels`](../src/sched/syscall.dels)** — *Ring 3 -> Ring 0 gateway (`int 0x80`).*
  - Handles all **39 syscalls** (`1..39`: console I/O, sleep, pipes, CLI args, VFS R/W up to `32 KB`, console control, framebuffer info/blit, POSIX `open`/`stat`/`waitpid` with `WNOHANG`/`spawn`/`sbrk`, `SYS_SYSINFO`, `SYS_TIME`, `SYS_BEEP`, VFS `26..29`, Firewall/Net `30..33`, GUI/Mouse/Key/AC97 Audio SDK `34..37`, and Process list/kill `38..39`), validating every user pointer with `VmmIsUserRange`.
  - Key functions: `SyscallInit`, `SyscallDispatch`, `SyscallSpawnUserDemo`, plus syscall counters.

### H. Shell & Kernel Entry (`src/shell/`, `src/kernel.dels`)

- **[`src/shell/shell.dels`](../src/shell/shell.dels)** — *Interactive command prompt (`safira>`).*
  - Runs as a dedicated kernel task reading from PS/2 keyboard and serial RX, supports path normalization (`pwd`/`cd`/`mkdir`/`mv`), **pipelines (`|`)**, **redirection (`>`)**, and all **43 commands**.
  - Key functions: `ShellTrimSpan`, `ShellSpanEqualsCStr`, `ShellMatchCommandId`, `ShellResolvePath`, `ShellExecuteLine`, `ShellGetLastWcBytes`, `ShellRunSelfTests`, `ShellTaskMain`.
- **[`src/kernel.dels`](../src/kernel.dels)** — *Orchestrator & self-test suite.*
  - Contains `DelSafePanic` and `kmain` (initializes every subsystem, runs deterministic self-tests for **Phases 4–43**, draws the v5.0 banner on the graphical framebuffer, and spawns `ShellTaskMain`).

### I. v3.1–v5.0 Additions (`rtc`, `speaker`, `ac97`, `firewall`, GUI Apps, Toolchain & Services)

- **Kernel Drivers & Firewall:** `src/drivers/rtc.dels` (CMOS RTC + calendar), `src/drivers/speaker.dels` (PC Speaker PIT Ch2), `src/drivers/ac97.dels` (Intel AC97 PCI Bus-Master DMA `.wav` audio), `src/net/firewall.dels` (49th module, 16-rule packet firewall + drop log).
- **Desktop GUI Suite (`src/gui/`):** `clipboard.dels`, `files.dels` (`/trash`), `ide.dels` (DelSafe syntax-highlighted IDE), `settings.dels` (`sys/config.ini`, themes, `800x600x32`), `calendar.dels`, `calc.dels`, `taskmgr.dels`, `notes.dels`, `browser.dels` (`boot_gui=1`), `imgview.dels` (BMP/PPM), `player.dels` (`.mel`/`.wav`), and `wm.dels` (with `WmLaunchElf`).
- **Native Toolchain (`user/`):** `delscc.dels` v3 (strict DelSafe `v0.7.0`, `24 KB` capacity, inline ASM, `.sobj`), `sasm.dels` (2-pass Intel x86_64 assembler), `slink.dels` (`.sobj` linker), and `snake.dels` (graphical Ring 3 game).
- **Native `delscc.elf`-Compiled `initrd/` Suite:** `safira_web.dels` (graphical browser), `safira_fw.dels` (firewall CLI/GUI), `safira_av.dels` (FNV-1a antivirus + vaccine/quarantine) + contained `sim_sample.dels`, `calc_app.dels`, `notes_app.dels`, `media_app.dels`, `taskmgr_app.dels`, `vfs_demo.dels`, `spkg.dels` + `repo.db` (`9` packages), and **`safirad.dels` + `svcctl.dels` + `heartbeat.dels` + `heartbeat.svc`/`crash_svc.svc`**.
- **Cross-Platform Scripts:** `scripts/build.sh` and `scripts/run.sh` (Bash equivalents for Linux and macOS, pure LF line endings).

### I. Ring 3 User Programs (`user/`)

All **11** user binaries are linked at virtual base **`0x40000000`** with stack at **`0x40040000`** and dynamic heap starting at **`0x40020000`**, packed into `build/initrd.tar`, and run in isolated Ring 3 processes:

- **[`user/user.ld`](../user/user.ld)** — Linker script placing user programs at `0x40000000` (4 KB aligned).
- **[`user/hello.s`](../user/hello.s)** — Pure GAS assembly demo verifying zeroed `.bss`, then calling `SYS_GETPID`, `SYS_WRITE`, `SYS_YIELD`, and `SYS_EXIT(77)`.
- **[`user/crt0.s`](../user/crt0.s)** — Minimal startup stub for DelSafe user programs: calls `user_main()`, wraps `int 0x80` (`1..23`), provides `memset` (for Clang C99) and SSE/Float64 helpers.
- **[`user/libuser.dels`](../user/libuser.dels)** — Tiny Ring 3 standard library wrapping all 23 syscalls plus `UserStat`, `FbUserInfo`, `SysInfoRec`, SSE helpers, and user-mode `DelSafePanic`.
- **[`user/fib.dels`](../user/fib.dels)** — Computes `fib(10) = 55`, checks `SysGetPid()` / `SysUptime()`, yields, prints result, and exits with `55`.
- **[`user/shell_user.dels`](../user/shell_user.dels)** — Mini interactive shell running entirely in Ring 3 (`help`, `pid`, `uptime`, `fib`, `exit`).
- **[`user/pipe_prod.dels`](../user/pipe_prod.dels)** & **[`user/pipe_cons.dels`](../user/pipe_cons.dels)** — Concurrent IPC demo: producer sleeps briefly then writes `"HELLO_IPC_PIPE"` to shared pipe `fd 3`; consumer blocks waiting on `fd 3`, prints the message, and exits.
- **[`user/edit.dels`](../user/edit.dels)** — Full-screen Ring 3 visual text editor (`Ctrl+S` save to `SafiraFS v2`, `Ctrl+Q`/`Esc` quit).
- **[`user/delscc.dels`](../user/delscc.dels)** — Single-pass native **Mini-DelSafe → x86_64 ELF64** compiler emitting machine code + 120-byte ELF64 header directly to disk (shortcut: `compile <src.dels> [out.elf]`).
- **[`user/gfx_demo.dels`](../user/gfx_demo.dels)** — Queries `SYS_FB_INFO` and blits a `32×32` sapphire/cyan checkerboard tile via `SYS_FB_BLIT`.
- **[`user/posix_demo.dels`](../user/posix_demo.dels)** — Exercises `SysSbrk`, `SysOpen`/`WriteFd`/`Stat`/`ReadFd`/`CloseFd`, and `SysSpawn`/`WaitPid` on `fib.elf`.
- **[`user/fpu_demo.dels`](../user/fpu_demo.dels)** — Verifies IEEE 754 `3.25 + 1.50 = 4.75` and `xmm0` register isolation across concurrent Ring 3 yields (`FXSAVE`/`FXRSTOR`).
- **[`user/top.dels`](../user/top.dels)** — Live Ring 3 system monitor displaying CPUs, tasks, RAM, uptime, and FPU switch count via `SYS_SYSINFO`.

### J. Assets, Build Scripts & Tests (`initrd/`, `scripts/`, `tests/`)

- **[`initrd/demo.dels`](../initrd/demo.dels)**, **[`initrd/motd.txt`](../initrd/motd.txt)**, **[`initrd/readme.txt`](../initrd/readme.txt)**, **[`initrd/version.txt`](../initrd/version.txt)** — Assets packed into `build/initrd.tar` (`demo.dels` compiles natively via `compile demo.dels demo.elf`). *(Do not alter `initrd/version.txt`; `RunVfsSelfTests` checks its `safira-0.8` prefix.)*
- **[`scripts/build.ps1`](../scripts/build.ps1)** — Automated build pipeline (`-Backend pascal | c`): assembles `.s` files, transpiles `.dels` via `delsafec`, compiles kernel + 11 userland ELFs, wraps `kernel64.elf` into Multiboot 1 `build/kernel.elf`, packs `build/initrd.tar`, and creates `build/disk.img` (1 MB) and `build/virtio.img` (64 KB) if missing.
- **[`scripts/run.ps1`](../scripts/run.ps1)** — Launches QEMU (`-smp 2`, IDE `disk.img`, `virtio-blk-pci`, `e1000e` user NIC, `initrd.tar`). With `-Test`, runs **Boot #1** on fresh disks, checks `SAFF` persistence on the host, then runs **Boot #2** and compares COM1 output against `tests/expected_serial.log`.
- **[`tests/expected_serial.log`](../tests/expected_serial.log)** — Golden serial output baseline proving every phase (1 through 21) booted and passed its self-tests cleanly.

---

## 5. Three End-to-End Execution Walkthroughs

### Walkthrough 1: Pressing a Key on the Keyboard
```text
[Physical Key Press]
        │  electrical signal (IRQ 1 -> vector 33)
        ▼
isr.s (isr_stub_33 -> isr_common_stub)
        │  saves all registers onto stack
        ▼
idt.dels: IsrDispatch(frame)
        │  calls KeyboardOnIrq() + ApicSendEoi() (when IOAPIC is active)
        ▼
keyboard.dels: KeyboardOnIrq()
        │  InPortB(0x60) -> scancode -> ASCII char
        │  acquires SpinLock -> pushes byte into 128 B ring buffer
        ▼
shell.dels: ShellTaskMain()   (running in its scheduled task)
        │  KeyboardTryReadChar(@ch) -> echoes char
        ▼
console.dels -> fb.dels (draws 8x16 glyph at 640x480x32)
             -> serial.dels (sends byte over COM1 UART)
```

### Walkthrough 2: Running `exec fib.elf` in Isolated Ring 3
```text
safira> exec fib.elf
        │
        ▼
shell.dels: ShellCmdExec("fib.elf")
        │
        ▼
elf64.dels: Elf64SpawnFromVfs("fib.elf")
   1. VfsFindBySpan + VfsRead (copies fib.elf bytes from TarFS)
   2. Validates ELF64 magic, ET_EXEC, EM_X86_64
   3. VmmCreateAddressSpace() -> brand new CR3 (shares kernel + MMIO PD)
   4. Allocates PMM frames, copies PT_LOAD, zeroes .bss, maps stack @ 0x40040000
   5. TaskSpawnUserMapped(procCr3, entryRip, userRsp, ...)
        │
        ▼
sched.dels switches CR3 + TSS.rsp0 -> iretq drops CPU to Ring 3 (CPL = 3)
        │
        ▼
user/crt0.s -> user/fib.dels: user_main()
   calls SysGetPid(), SysUptime(), SysYield(), SysWrite(), returns 55
        │  each call runs `int 0x80` -> idt.dels -> syscall.dels (validates ptrs!)
        ▼
user/crt0.s calls SYS_EXIT(55)
        │
        ▼
sched.dels: SchedReapFinished() frees kernel stack, user frames, and CR3 tables
```

### Walkthrough 3: Running `ping 10.0.2.2`
```text
safira> ping 10.0.2.2
        │
        ▼
shell.dels: ShellCmdPing("10.0.2.2")
        │
        ▼
net.dels: NetParseIpv4 -> [10, 0, 2, 2]
        │
        ▼
net.dels: NetResolveArp(10, 0, 2, 2)   (skipped if cached)
   builds Ethernet II (14 B) + ARP Request (28 B)
        │
        ▼
e1000.dels: E1000SendPacket() -> copies into TX ring -> updates TDT register
        │  QEMU SLIRP replies with Gateway MAC
        ▼
e1000.dels: E1000PollRx() <- reads RX ring -> caches MAC in ArpCache
        │
        ▼
net.dels: NetPing()
   builds Ethernet II + IPv4 + ICMP Echo Request (RFC 1071 checksum)
   sends via E1000SendPacket -> polls E1000PollRx for Echo Reply
   computes RTT from PitGetTicks() (10 ms/tick) -> prints reply!
```

### Walkthrough 4: Self-Hosted Compilation (`edit` -> `compile` -> `exec`)
```text
safira> edit myprog.dels
        │  runs edit.elf in Ring 3 (SYS_FILE_READ/WRITE + SYS_CONSOLE_CTRL)
        ▼  user types Mini-DelSafe code and presses Ctrl+S -> saved to SafiraFS v2
safira> compile myprog.dels myprog.elf
        │  runs delscc.elf in Ring 3:
        │  1. reads myprog.dels via SYS_FILE_READ
        │  2. parses expressions/loops/if and emits x86_64 opcodes directly
        │  3. prepends 120-byte ELF64 header (base 0x40000000)
        │  4. saves myprog.elf to SafiraFS v2 via SYS_FILE_WRITE
        ▼
safira> exec myprog.elf
        │  elf64.dels loads the freshly compiled binary in an isolated CR3 -> runs in Ring 3!
```

---

## Where to Go Next

- Want deeper CS concepts behind each subsystem? Read [`01_OS_THEORY.md`](01_OS_THEORY.md).
- Want the exact technical tables (GDT/IDT/memory map/build pipeline)? Read [`04_COMPLETE_ARCHITECTURE_V1.md`](04_COMPLETE_ARCHITECTURE_V1.md).
- Want to learn by editing the OS yourself? Try the hands-on labs in [`03_EXPERIMENTS_AND_STUDY_GUIDE.md`](03_EXPERIMENTS_AND_STUDY_GUIDE.md).
- Want every syscall argument and shell command? Check [`05_SYSCALLS_AND_SHELL_REFERENCE.md`](05_SYSCALLS_AND_SHELL_REFERENCE.md).
