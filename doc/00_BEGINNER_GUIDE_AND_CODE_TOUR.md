# Beginner's Guide & Complete Code Tour — Kernel Safira

Never built an operating system before? Don't know what `GDT`, `CR3`, `APIC`, or `ELF64` mean? **You are in the right place.**

This guide explains **Kernel Safira v1.5** in plain English, from the moment QEMU powers on the virtual PC to the moment you type commands at the `safira>` prompt — and gives you a complete **file-by-file map** of every source file, assembly helper, user program, asset, and script in the repository.

---

## 1. Welcome — What Happens When You Run `.\scripts\run.ps1`?

Think of **Kernel Safira** as a tiny, self-contained brain that runs directly on an imaginary x86_64 PC inside **QEMU** (no Windows, no Linux, no standard library underneath). Here is the story of the first ~200 milliseconds after you hit Enter on `.\scripts\run.ps1`:

1. **QEMU pretends to be a PC with 2 CPU cores (`-smp 2`), a 1 MB hard drive (`build/disk.img`), a virtual network card (`e1000e`), a graphics card (`640x480x32`), and a tiny in-memory bundle of files (`build/initrd.tar`).**
2. **QEMU loads [`build/kernel.elf`](../src/boot/linker.ld) at physical address 1 MB (`0x100000`)** and jumps to `_start` in [`src/boot/boot.s`](../src/boot/boot.s).
3. **`boot.s` wakes up the CPU into 64-bit mode.** The CPU starts in 32-bit mode, so `boot.s` turns on basic memory mapping (first 128 MB), flips the 64-bit switches (`PAE`, `EFER.LME`, `CR0.PG`), and calls **`kmain`** in [`src/kernel.dels`](../src/kernel.dels).
4. **`kmain` wakes up every part of the OS one by one** (and immediately self-tests each one so bugs crash loudly instead of hiding):
   - Opens the **serial log (`COM1`)** and **text console (`VGA`)** so the kernel can talk to you.
   - Installs the **security & permission tables (`GDT`, `TSS`)** defining "kernel power" (Ring 0) vs "app sandbox" (Ring 3).
   - Counts free RAM (**`PMM`**), creates a general-purpose allocator (**`Heap`**), and upgrades memory translation to 4 KB pages (**`VMM`**) while leaving address `0x0` unmapped to catch NULL bugs.
   - Mounts the read-only startup files (**`VFS` + `TarFS`** from `initrd.tar`).
   - Scans the **PCI bus**, talks to the **ATA hard drive**, and mounts the writable persistent filesystem (**`SafiraFS`**).
   - Sets up **interrupts (`IDT`, `PIC`)**, the **100 Hz clock (`PIT`)**, the **PS/2 keyboard**, the **task scheduler**, **IPC pipes**, and **syscalls (`int 0x80`)**.
   - Runs **real sandboxed apps (Ring 3)**: an assembly demo, `hello.elf`, two isolated apps sharing virtual address `0x40000000` with separate `CR3` page tables, DelSafe programs (`fib.elf`, `shell_user.elf`), and a producer/consumer pair talking over a pipe (`pipe_prod.elf`, `pipe_cons.elf`).
   - Starts the **Intel E1000e network card**, resolves the virtual router's MAC via **ARP**, and actually **pings `10.0.2.2`** using ICMP Echo.
   - Reads the PC's hardware blueprint (**`ACPI`**), turns on the **Local APIC**, wakes up **CPU core #2** (`INIT-SIPI-SIPI`), and verifies both cores can safely share a lock (**`SpinLock`**).
   - Switches the display from plain text to a **`640x480x32` graphical framebuffer** with a custom `8x16` bitmap font and deep-sapphire theme.
5. **Finally, `kmain` spawns the interactive shell (`ShellTaskMain`)** and prints the `safira>` prompt on screen and in your terminal. From that point on, the kernel runs forever until you type `reboot` or close QEMU.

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

---

## 3. Recommended 5-Stage Reading Order

Don't try to read all 40+ files alphabetically! Follow this path from easiest to deepest:

| Stage | Goal | Files to Read |
| :--- | :--- | :--- |
| **1. First Light** | See how the PC boots and prints text | `src/boot/linker.ld` → `src/boot/boot.s` → `src/arch/ports.dels` → `src/drivers/serial.dels` → `src/kernel.dels` (`kmain`) |
| **2. Safety & Interrupts** | See how errors, keys, and timer ticks reach code | `src/arch/gdt.dels` → `src/arch/pic.dels` → `src/drivers/pit.dels` → `src/drivers/keyboard.dels` → `src/arch/isr.s` → `src/arch/idt.dels` |
| **3. Memory & Tasks** | Learn how RAM is tracked and apps share the CPU | `src/mm/multiboot.dels` → `src/mm/pmm.dels` → `src/mm/heap.dels` → `src/mm/vmm.dels` → `src/sched/spinlock.dels` → `src/sched/sched.dels` |
| **4. Apps, Files & Shell** | See how user programs, pipes, and commands work | `src/fs/vfs.dels` → `src/fs/tarfs.dels` → `src/fs/elf64.dels` → `src/ipc/pipe.dels` → `src/sched/syscall.dels` → `src/shell/shell.dels` → `user/*` |
| **5. Real Hardware** | Explore disk, networking, multi-core, and graphics | `src/drivers/pci.dels` → `src/drivers/ata.dels` → `src/fs/diskfs.dels` → `src/drivers/e1000.dels` → `src/net/net.dels` → `src/arch/acpi.dels` → `src/arch/ap_trampoline.s` → `src/arch/apic.dels` → `src/drivers/font8x16.s` → `src/drivers/fb.dels` → `src/drivers/console.dels` |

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
- **[`src/drivers/fb.dels`](../src/drivers/fb.dels)** — *Bochs VBE (`0x1234:0x1111`) linear graphical framebuffer.*
  - Maps 300 4 KB pages (`640×480×32` = `1,228,800 B`), draws a deep-sapphire theme with a 24 px header bar and cyan accent line, renders `8x16` text with an underline cursor, and scrolls via fast 64-bit transfers.
  - Key functions: `FbInit`, `FbIsActive`, `FbGetBaseAddr`/`Width`/`Height`/`Bpp`/`Pitch`/`FontSize`, `FbPutPixel`/`GetPixel`, `FbFillRect`, `FbDrawChar`, `FbConsoleClear`, `FbConsoleWriteChar`.
- **[`src/drivers/pit.dels`](../src/drivers/pit.dels)** — *PIT 8254 timer (100 Hz).*
  - Key functions: `PitInit(freqHz)` (programs divisor for 100 ticks/sec), `PitOnTick` (increments tick counter on IRQ 0), `PitGetTicks`.
- **[`src/drivers/keyboard.dels`](../src/drivers/keyboard.dels)** — *PS/2 keyboard driver (IRQ 1).*
  - Converts Set 1 scancodes (including Shift) into ASCII and stores them in a 128-byte circular ring buffer protected by an IRQ-safe `SpinLock` so keypresses are never lost or corrupted.
  - Key functions: `KeyboardInit`, `KeyboardOnIrq`, `KeyboardPushChar`, `KeyboardHasChar`, `KeyboardTryReadChar`, `KeyboardGetCount`.
- **[`src/drivers/pci.dels`](../src/drivers/pci.dels)** — *PCI Bus 0 hardware scanner (`0xCF8`/`0xCFC`).*
  - Discovers plugged-in devices (including multi-function chips like QEMU's PIIX3 IDE), reads their Vendor/Device ID, class/subclass, and `BAR0`/`BAR1` addresses, and enables DMA Bus Mastering (required by E1000e).
  - Key types: `PciDeviceInfo` (20 B).
  - Key functions: `PciVerifyLayout`, `PciConfigRead32`/`16`/`8`, `PciConfigWrite32`, `PciInit`, `PciGetDeviceCount`/`Device`, `PciFindByClass`/`ByVendorDevice`, `PciEnableBusMaster`, `PciHasIdeController`.
- **[`src/drivers/ata.dels`](../src/drivers/ata.dels)** — *ATA PIO Primary Master hard disk driver (`0x1F0..0x1F7`).*
  - Key functions: `AtaInit` (runs `IDENTIFY` command to get sector count), `AtaIsPresent`, `AtaGetTotalSectors`, `AtaReadSector(lba, dstAddr)`, `AtaWriteSector(lba, srcAddr)` (28-bit LBA + `CACHE FLUSH`).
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

- **[`src/fs/vfs.dels`](../src/fs/vfs.dels)** — *Unified file layer (`VfsOps` table).*
  - Holds up to 32 file nodes (both read-only InitRD files and writable DiskFS files). Refuses to overwrite or delete read-only TarFS entries.
  - Key types: `VfsOps` (contains C-ABI `readFn`/`writeFn` function pointers), `VfsNode`.
  - Key functions: `VfsInit`, `VfsRegisterFile`/`RegisterWritableFile`/`SetWritableBackend`, `VfsGetNodeCount`/`NodeSize`/`NodeName`, `VfsIsWritable`, `VfsFindBySpan`, `VfsRead`, `VfsWrite`, `VfsCreateAndWrite`, `VfsRemoveBySpan`.
- **[`src/fs/tarfs.dels`](../src/fs/tarfs.dels)** — *POSIX USTAR archive reader (InitRD).*
  - Parses 512-byte tar headers directly from RAM passed via `-initrd` and registers every bundled file (`motd.txt`, `readme.txt`, `version.txt`, and all compiled `.elf` apps) into VFS as read-only.
  - Key types: `TarHeader` (512 B), `TarEntry`.
  - Key functions: `TarFsVerifyLayout`, `TarFsMountFromMultiboot`.
- **[`src/fs/diskfs.dels`](../src/fs/diskfs.dels)** — *Persistent writable filesystem (`SafiraFS`).*
  - Formats or mounts `build/disk.img` via `ata.dels`: `SAFF` magic superblock (`0x53414646`) at `LBA 0`, 16 × 64 B directory entries at `LBA 1..2`, and 4 KB data slots (8 sectors each) starting at `LBA 16`.
  - Key types: `DiskFsSuperblock`, `DiskFsEntry`.
  - Key functions: `DiskFsVerifyLayout`, `DiskFsMount`, `DiskFsIsMounted`, `DiskFsWasFormatted`.
- **[`src/fs/elf64.dels`](../src/fs/elf64.dels)** — *Loads and starts Ring 3 executables from VFS.*
  - Validates the ELF64 header, creates a fresh per-process `CR3`, allocates physical frames, copies `PT_LOAD` segments directly into those frames, zeroes `.bss`, maps the user stack at `0x40040000`, rolls back cleanly on any error, and spawns the Ring 3 task.
  - Key types: `Elf64Ehdr`, `Elf64Phdr`.
  - Key functions: `Elf64VerifyLayout`, `Elf64SpawnFromVfs`.

### F. IPC & Networking (`src/ipc/`, `src/net/`)

- **[`src/ipc/pipe.dels`](../src/ipc/pipe.dels)** — *Inter-process communication pipes.*
  - Manages 8 shared pipes (`fd 3..10`), each with a 256-byte circular buffer protected by a `SpinLock`. Returns `PIPE_STATUS_BLOCK` when a reader hits an empty open pipe or a writer hits a full pipe so `syscall.dels` can sleep and retry transparently.
  - Key functions: `PipeInit`, `PipeOpen`, `PipeTryRead`, `PipeTryWrite`, `PipeClose`.
- **[`src/net/net.dels`](../src/net/net.dels)** — *Minimal TCP/IP-family network stack.*
  - Implements big-endian packed headers for **Ethernet II** (14 B), **ARP** (28 B), **IPv4** (20 B), and **ICMP** (8 B), RFC 1071 Internet checksum, a 4-entry ARP cache, IPv4 text parsing, and live ping with RTT measurement (defaults: guest `10.0.2.15`, gateway `10.0.2.2`).
  - Key types: `EthHeader`, `ArpPacket`, `Ipv4Header`, `IcmpHeader`.
  - Key functions: `NetVerifyLayouts`, `NetInit`, `NetIsReady`, `NetGetIp`/`Gateway`, `NetParseIpv4`, `NetResolveArp`, `NetPing`.

### G. Concurrency, Scheduling & Syscalls (`src/sched/`)

- **[`src/sched/spinlock.dels`](../src/sched/spinlock.dels)** — *Mutual exclusion lock for IRQs and multi-core SMP.*
  - Uses `AtomicCompareExchange<UInt32>`, `AtomicStore`, `AtomicLoad`, `MemoryFence`, `CompilerFence`, `CpuRelax` (`pause`), and `irq_save_disable`/`irq_restore`.
  - Key functions: `SpinLockInit`, `SpinLockTryAcquire`, `SpinLockAcquire`, `SpinLockRelease`, `SpinLockAcquireIrqSave`, `SpinLockReleaseIrqRestore`, `SpinLockIsLocked`.
- **[`src/sched/sched.dels`](../src/sched/sched.dels)** — *Task scheduler & context switcher.*
  - Manages up to `16` TCBs (each with a 16 KB kernel stack, optional per-process `CR3`, and up to 16 tracked user pages). Supports states `UNUSED`, `READY`, `RUNNING`, `FINISHED`, `SLEEPING` (wakes on PIT tick), and `BLOCKED` (wakes on pipe channel), plus `TSS.rsp0` updates and full memory reclamation in `SchedReapFinished`.
  - Key types: `TaskContextFrame` (176 B), `TaskControlBlock`.
  - Key functions: `SchedInit`, `SchedSetPreempt`, `TaskSpawn`, `TaskSpawnUser`, `TaskSpawnUserMapped`, `TaskYield`, `TaskExit`, `SchedMarkCurrentFinished`, `SchedSleepCurrent`, `SchedBlockCurrent`, `SchedWakeChannel`, `SchedOnTimerTick`, `SchedOnYield`, `SchedReapFinished`, plus state/counter getters.
- **[`src/sched/syscall.dels`](../src/sched/syscall.dels)** — *Ring 3 -> Ring 0 gateway (`int 0x80`).*
  - Handles syscalls `1..11` (`SYS_WRITE`, `SYS_YIELD`, `SYS_EXIT`, `SYS_GETPID`, `SYS_UPTIME`, `SYS_READ`, `SYS_SLEEP`, `SYS_PIPE`, `SYS_READ_FD`, `SYS_WRITE_FD`, `SYS_CLOSE_FD`), validates every user buffer via `VmmIsUserRange`, and rewinds `frame^.rip := frame^.rip - 2` on blocking pipe calls so the `int 0x80` automatically retries when woken up.
  - Key functions: `SyscallInit`, `SyscallDispatch`, `SyscallSpawnUserDemo`, plus syscall counters.

### H. Shell & Kernel Entry (`src/shell/`, `src/kernel.dels`)

- **[`src/shell/shell.dels`](../src/shell/shell.dels)** — *Interactive command prompt (`safira>`).*
  - Runs as a dedicated kernel task reading from both the PS/2 keyboard queue and serial RX, supports Backspace editing, parses commands zero-copy with `Span<UInt8>`/`SubSpan`, and implements all **19 commands** (`help`, `mem`, `tasks`, `uptime`, `ls`, `cat`, `user`, `exec`, `execbg`, `write`, `rm`, `lspci`, `netinfo`, `ping`, `cpuinfo`, `fbinfo`, `clear`, `test`, `reboot`).
  - Key functions: `ShellTrimSpan`, `ShellSpanEqualsCStr`, `ShellMatchCommandId`, `ShellExecuteLine`, `ShellRunSelfTests`, `ShellTaskMain`.
- **[`src/kernel.dels`](../src/kernel.dels)** — *Orchestrator & self-test suite.*
  - Contains `DelSafePanic` (called on failed `Assert` or contract: prints red error banner and halts) and `kmain` (initializes every subsystem in order, runs deterministic self-tests for Phases 4–15, draws the v1.5 banner on the graphical framebuffer, and spawns `ShellTaskMain`).

### I. Ring 3 User Programs (`user/`)

All user binaries are linked at virtual base **`0x40000000`** with stack at **`0x40040000`**, packed into `build/initrd.tar`, and run in isolated Ring 3 processes:

- **[`user/user.ld`](../user/user.ld)** — Linker script placing user programs at `0x40000000` (4 KB aligned).
- **[`user/hello.s`](../user/hello.s)** — Pure GAS assembly demo verifying zeroed `.bss`, then calling `SYS_GETPID`, `SYS_WRITE`, `SYS_YIELD`, and `SYS_EXIT(77)`.
- **[`user/crt0.s`](../user/crt0.s)** — Minimal startup stub for DelSafe user programs: calls `user_main()`, passes its return value in `rdi`, and triggers `SYS_EXIT` (`int 0x80`).
- **[`user/libuser.dels`](../user/libuser.dels)** — Tiny Ring 3 standard library wrapping `int 0x80` (`SysWrite`, `SysWriteStr`/`Ln`/`Dec`, `SysYield`, `SysExit`, `SysGetPid`, `SysUptime`, `SysRead`, `SysSleep`, `SysPipe`, `SysReadFd`, `SysWriteFd`, `SysCloseFd`, plus user-mode `DelSafePanic`).
- **[`user/fib.dels`](../user/fib.dels)** — Computes `fib(10) = 55`, checks `SysGetPid()` / `SysUptime()`, yields, prints result, and exits with `55`.
- **[`user/shell_user.dels`](../user/shell_user.dels)** — Mini interactive shell running entirely in Ring 3 (`help`, `pid`, `uptime`, `fib`, `exit`).
- **[`user/pipe_prod.dels`](../user/pipe_prod.dels)** & **[`user/pipe_cons.dels`](../user/pipe_cons.dels)** — Concurrent IPC demo: producer sleeps briefly then writes `"HELLO_IPC_PIPE"` to shared pipe `fd 3`; consumer blocks waiting on `fd 3`, prints the message, and exits.

### J. Assets, Build Scripts & Tests (`initrd/`, `scripts/`, `tests/`)

- **[`initrd/motd.txt`](../initrd/motd.txt)**, **[`initrd/readme.txt`](../initrd/readme.txt)**, **[`initrd/version.txt`](../initrd/version.txt)** — Plain text files packed into `build/initrd.tar` and readable via `ls`/`cat`. *(Do not alter `initrd/version.txt`; `RunVfsSelfTests` checks its `safira-0.8` prefix.)*
- **[`scripts/build.ps1`](../scripts/build.ps1)** — Automated build pipeline (`-Backend pascal | c`): assembles `.s` files, transpiles `.dels` via `delsafec`, compiles kernel + userland ELFs, wraps `kernel64.elf` into Multiboot 1 `build/kernel.elf`, packs `build/initrd.tar`, and creates a 1 MB `build/disk.img` if missing.
- **[`scripts/run.ps1`](../scripts/run.ps1)** — Launches QEMU (`-smp 2`, IDE `disk.img`, `e1000e` user NIC, `initrd.tar`). With `-Test`, runs **Boot #1** on a fresh disk, checks `SAFF` persistence on the host, then runs **Boot #2** and compares COM1 output against `tests/expected_serial.log`.
- **[`tests/expected_serial.log`](../tests/expected_serial.log)** — Golden serial output baseline proving every phase (1 through 15) booted and passed its self-tests cleanly.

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
        │  calls KeyboardOnIrq() + PicSendEoi(1)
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

---

## Where to Go Next

- Want deeper CS concepts behind each subsystem? Read [`01_OS_THEORY.md`](01_OS_THEORY.md).
- Want the exact technical tables (GDT/IDT/memory map/build pipeline)? Read [`04_COMPLETE_ARCHITECTURE_V1.md`](04_COMPLETE_ARCHITECTURE_V1.md).
- Want to learn by editing the OS yourself? Try the hands-on labs in [`03_EXPERIMENTS_AND_STUDY_GUIDE.md`](03_EXPERIMENTS_AND_STUDY_GUIDE.md).
- Want every syscall argument and shell command? Check [`05_SYSCALLS_AND_SHELL_REFERENCE.md`](05_SYSCALLS_AND_SHELL_REFERENCE.md).
