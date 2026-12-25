# Operating Systems Theory — From Silicon to Kernel

This document provides a complete theoretical reference for understanding how a computer works at the machine level and what an **Operating System** does behind the scenes — with direct pointers to where each concept lives in **Kernel Safira**.

---

## 1. What Is an Operating System?

In simple terms, an Operating System (OS) is the first program that takes full control of the computer after boot and acts as a **bridge between hardware and software**.

Without an OS, every program would need to:
- Issue raw commands to disk or SSD controllers just to store files.
- Talk directly to video hardware to draw pixels or characters.
- Handle every electrical signal from the keyboard or network card.

The core of the OS is the **Kernel**. The kernel manages:
1. **CPU:** task scheduling, time-slicing, and context switching.
2. **RAM:** physical allocation, virtual memory, and isolation between programs.
3. **I/O Devices:** drivers for keyboard, display, timers, storage, and networking.
4. **Security & Privileges:** memory protection so one program cannot corrupt another or crash the kernel.

---

## 2. What Does "Bare-Metal" Mean?

**Bare-metal** development means writing code that runs **directly on CPU and motherboard hardware**, with:
- No host operating system underneath (no Windows, no Linux).
- No standard runtime library (no C `libc`, no Windows DLLs, no host Pascal RTL).
- No ready-made high-level routines like `writeln` or `malloc`/`GetMem`.

In bare-metal programming, placing a character on screen means writing bytes directly to video memory or sending them to a display/serial controller.

---

## 3. x86 / x86_64 CPU Operating Modes

Modern Intel and AMD processors preserve backward compatibility with the 1978 Intel 8086. Because of this, a CPU transitions through three main modes during boot:

```text
                    Power On
                       │
                       ▼
           ┌──────────────────────────┐
           │        Real Mode         │  (16-bit, 1 MB limit,
           │         (16-bit)         │   no memory protection)
           └────────────┬─────────────┘
                        │ Set PE bit in CR0
                        ▼
           ┌──────────────────────────┐
           │      Protected Mode      │  (32-bit, 4 GB limit,
           │         (32-bit)         │   GDT, basic paging)
           └────────────┬─────────────┘
                        │ Enable PAE, EFER.LME, and Paging
                        ▼
           ┌──────────────────────────┐
           │        Long Mode         │  (64-bit, RAX–R15 registers,
           │         (64-bit)         │   mandatory 4-level paging)
           └──────────────────────────┘
```

### A. Real Mode (16-bit)
- Initial state at power-on.
- Addresses up to **1 MB of RAM** (`segment * 16 + offset`).
- No memory protection: any instruction can overwrite any address.

### B. Protected Mode (32-bit)
- Introduced with the Intel 80386 (1985).
- 32-bit registers (`EAX`, `EBX`, `ESP`, etc.) and up to **4 GB of RAM**.
- Introduces the **GDT (Global Descriptor Table)** and privilege rings (Ring 0 to Ring 3).
- When a **Multiboot 1** bootloader (such as GRUB or `qemu -kernel`) hands control to Kernel Safira, the CPU is already in this mode.

### C. Long Mode (64-bit)
- Introduced by AMD (AMD64 / x86_64).
- 64-bit registers (`RAX`–`RSP`, `RBP`) plus new general-purpose registers (`R8`–`R15`).
- **4-level paging (PML4)** is **mandatory** — Long Mode cannot run without paging enabled.
- In Safira, this transition is implemented in [`src/boot/boot.s`](../src/boot/boot.s).

---

## 4. Privilege Levels: CPU Rings

The x86 architecture defines 4 privilege levels called *Rings*:

```text
               ┌─────────────────────────────┐
               │    Ring 3: Applications     │  (hello.elf, User Mode demo)
               │   ┌───────────────────────┐ │
               │   │    Ring 1 and 2:      │ │  (Rarely used today)
               │   │   ┌─────────────────┐ │ │
               │   │   │ Ring 0: Kernel  │ │ │  (Full Hardware Control)
               │   │   └─────────────────┘ │ │
               │   └───────────────────────┘ │
               └─────────────────────────────┘
```

- **Ring 0 (Supervisor / Kernel):** full authority. Executes privileged instructions (`cli`, `sti`, `hlt`, `in`, `out`, `lidt`, `ltr`) and modifies control registers (`CR0`, `CR3`, `CR4`).
- **Ring 3 (User Mode):** runs ordinary applications. Attempting privileged instructions or accessing memory without the `U/S` (User) bit raises `#GP` (General Protection Fault) or `#PF` (Page Fault).
- In Safira, the kernel runs in **Ring 0** (selectors `0x08`/`0x10`) and user programs run in **Ring 3** (selectors `0x1B`/`0x23`, see [`src/arch/gdt.dels`](../src/arch/gdt.dels)).

---

## 5. How the Kernel Talks to Hardware

### 1. Memory-Mapped I/O (MMIO)
Hardware exposes registers or internal buffers at specific physical memory addresses.
- Reads and writes must be **volatile** (`VolatileRead`/`VolatileWrite` in DelSafe) so compiler optimizations never remove or reorder accesses.
- **Example in Safira:** the VGA text buffer sits at `0x000B8000` ([`src/drivers/console.dels`](../src/drivers/console.dels)). Writing `0x1F41` there immediately displays a white `'A'` on a blue background.

### 2. Port-Mapped I/O (PMIO)
x86 provides a separate I/O port address space (`0x0000`–`0xFFFF`), accessed with `in` and `out` instructions ([`src/arch/ports.dels`](../src/arch/ports.dels)).
- **Examples in Safira:**
  - `0x03F8`: UART COM1 ([`src/drivers/serial.dels`](../src/drivers/serial.dels))
  - `0x03D4`/`0x03D5`: VGA CRTC cursor ([`src/drivers/console.dels`](../src/drivers/console.dels))
  - `0x0020`/`0x00A0`: PIC 8259A controllers ([`src/arch/pic.dels`](../src/arch/pic.dels))
  - `0x0040`/`0x0043`: PIT 8254 timer ([`src/drivers/pit.dels`](../src/drivers/pit.dels))
  - `0x0060`: PS/2 keyboard data port ([`src/drivers/keyboard.dels`](../src/drivers/keyboard.dels))

---

## 6. Paging and Virtual Memory

Paging translates a **Virtual Address** (seen by code) into a **Physical Address** (actual RAM location):

```text
   Virtual Address (Seen by Code)
                  │
                  ▼
   [ MMU - Memory Management Unit ]
   Walks the page tables pointed to by CR3
                  │
                  ▼
   Physical Address (Actual location in RAM)
```

### x86_64 4-Level Structure
1. **PML4** (Page Map Level 4): root table referenced by `CR3`.
2. **PDPT** (Page Directory Pointer Table): level 3.
3. **PD** (Page Directory): level 2.
4. **PT** (Page Table): level 1 (**4 KB** pages).

### 2 MB Huge Pages vs 4 KB Pages
- During early boot ([`src/boot/boot.s`](../src/boot/boot.s)), Safira uses 64 **2 MB Huge Pages** (`PD[0..63]` with `PS=1`) to identity-map the first **128 MB** (`virtual == physical`) with minimal tables.
- Immediately afterward, [`src/mm/vmm.dels`](../src/mm/vmm.dels) replaces that map with **4 KB pages** (`32,767` pages across `[0x1000 .. 128 MB)`), leaving page `0x0` **unmapped** (*NULL guard*) and enabling per-page permissions (`PRESENT`, `WRITABLE`, `USER`).

---

## 7. Interrupts, Exceptions, IDT, PIC, and PIT

When an internal fault (divide-by-zero, `#PF` Page Fault) or external event (timer tick, keypress) occurs, the CPU pauses normal execution, pushes hardware state (`SS`, `RSP`, `RFLAGS`, `CS`, `RIP`), and jumps to the handler listed in the **IDT (Interrupt Descriptor Table)**.

- **Vectors `0..31`:** internal CPU exceptions (in Safira, vector `14` / `#PF` reads `CR2` to report the faulting address).
- **Vectors `32..47`:** hardware IRQs remapped by the **PIC 8259A** so they do not collide with CPU exceptions.
- **Vector `0x30` (48):** software interrupt used for cooperative yielding (`TaskYield`).
- **Vector `0x80` (128):** syscall gate with **`DPL=3`**, allowing Ring 3 programs to request kernel services.
- **PIT 8254 (IRQ 0):** configured at **100 Hz** (one tick every 10 ms) to track `uptime` and drive preemption.

See [`src/arch/idt.dels`](../src/arch/idt.dels), [`src/arch/isr.s`](../src/arch/isr.s), [`src/arch/pic.dels`](../src/arch/pic.dels), and [`src/drivers/pit.dels`](../src/drivers/pit.dels).

---

## 8. Memory Management (PMM, Heap, and VMM)

A kernel organizes RAM into three complementary layers:

1. **PMM (Physical Memory Manager):** tracks which 4 KB physical *frames* are free or in use via a **bitmap** (1 bit per frame), protecting the kernel image (`_kernel_end`), Multiboot info, and InitRD ([`src/mm/pmm.dels`](../src/mm/pmm.dels)).
2. **Kernel Heap (`GetMem`/`FreeMem`):** provides variable-sized allocations backed by contiguous PMM regions, with 16 B alignment, *splitting* (carving large blocks), and bidirectional coalescing (merging adjacent free blocks) ([`src/mm/heap.dels`](../src/mm/heap.dels)).
3. **VMM (Virtual Memory Manager):** manages the `PML4 -> PDPT -> PD -> PT` hierarchy, maps/unmaps pages with `invlpg`, and validates whether Ring 3 pointers stay strictly within user-accessible pages ([`src/mm/vmm.dels`](../src/mm/vmm.dels)).

---

## 9. Multitasking, Context Switching, and SpinLocks

To run multiple tasks (such as the Shell and user programs) concurrently on a single CPU:

- Each task owns a **TCB (Task Control Block)** and a private 16 KB **kernel stack**.
- On interrupt entry (`IRQ 0` or `int 0x30`), general-purpose registers are pushed to form an `InterruptFrame`/`TaskContextFrame` (176 bytes).
- The scheduler picks the next `READY` TCB (**round-robin**), returns that task's saved `rsp` in `rax`, and executes `iretq` — resuming right where it left off.
- State shared between IRQs and tasks (e.g., the keyboard queue) is guarded by an **IRQ-safe `SpinLock`**: disables local interrupts, uses `AtomicCompareExchange` + `MemoryFence`, and calls `CpuRelax` (`pause`) while spinning ([`src/sched/spinlock.dels`](../src/sched/spinlock.dels), [`src/sched/sched.dels`](../src/sched/sched.dels)).

---

## 10. VFS and InitRD (TarFS)

Before adding disk drivers (ATA/NVMe/VirtIO), kernels load an **InitRD (Initial RAM Disk)** straight into memory via the bootloader:

- **TarFS** parses **POSIX USTAR** archives (512-byte headers with octal sizes) passed as a Multiboot module ([`src/fs/tarfs.dels`](../src/fs/tarfs.dels)).
- The **VFS (Virtual File System)** abstracts file storage behind a common C-ABI operations table (`VfsOps`), keeping the Shell (`ls`, `cat`, `exec`) independent of the underlying format ([`src/fs/vfs.dels`](../src/fs/vfs.dels)).

---

## 11. User Mode (Ring 3), TSS, Syscalls, and ELF64

To run isolated user programs safely:

- **TSS (Task State Segment):** stores `rsp0` (the top of the current task's kernel stack). When an interrupt or syscall happens in Ring 3, the CPU automatically switches to `TSS.rsp0`.
- **Entering Ring 3:** the kernel crafts a synthetic `iretq` frame with `cs = 0x1B`, `ss = 0x23`, `rip = entryPoint`, and `rsp = userStack`. Executing `iretq` drops the CPU into CPL=3.
- **Syscalls (`int 0x80`):** the sole controlled gateway for user programs to request kernel services (`SYS_WRITE`, `SYS_YIELD`, `SYS_EXIT`, `SYS_GETPID`). Every user pointer is checked with `VmmIsUserRange` ([`src/sched/syscall.dels`](../src/sched/syscall.dels)).
- **ELF64:** standard executable format on Unix/x86_64. The loader reads `PT_LOAD` program headers, copies code/data into user pages (`0x40000000`), zeroes `pMemsz - pFilesz` (`.bss`), and starts the task in Ring 3 ([`src/fs/elf64.dels`](../src/fs/elf64.dels), [`user/hello.s`](../user/hello.s)).

---

## 12. Per-Process Address Spaces (`CR3`) & Userland Libraries

Early kernels put every app in the same page table, meaning two apps cannot both live at address `0x40000000`. Real OSes solve this with **per-process page tables**:

- Each process gets its own `PML4` table whose physical address is stored in its TCB and loaded into register **`CR3`** during context switches.
- Every process **shares** the kernel's mappings (`PDPT0[0]` for RAM and `PDPT0[3]` for MMIO, both supervisor-only with `user = false`), while keeping its own private user pages (`0x40000000+`).
- Because two processes have different `CR3` values, both can read and write virtual address `0x40000000` simultaneously without ever seeing or corrupting each other's data.
- A tiny userland library ([`user/libuser.dels`](../user/libuser.dels)) plus startup stub ([`user/crt0.s`](../user/crt0.s)) lets apps be written in DelSafe instead of raw assembly.

---

## 13. Sleeping/Blocking Tasks & IPC Pipes

Busy-waiting in a `while` loop wastes CPU time. Modern schedulers support two efficient waiting states:

- **`TASK_SLEEPING`:** a task asks the kernel to pause it for *N* milliseconds (`SYS_SLEEP`). The scheduler skips it until `PitGetTicks() >= wakeTick`.
- **`TASK_BLOCKED`:** a task waits for an event (such as data arriving in a pipe). It consumes zero CPU until another task calls `SchedWakeChannel`.
- **IPC Pipes:** a **pipe** is a bounded ring buffer in kernel RAM ([`src/ipc/pipe.dels`](../src/ipc/pipe.dels)) connecting a producer and a consumer. If a reader tries to read an empty pipe, the kernel blocks the reader and rewinds its saved `rip` by 2 bytes (`int 0x80` is 2 bytes long) so the syscall automatically retries when woken.

---

## 14. PCI Bus Discovery, ATA PIO Disk I/O & Persistent Filesystems

Unlike legacy devices wired to fixed ports, modern expansion cards sit on the **PCI bus**:

- The kernel scans Bus 0 using config ports `0xCF8`/`0xCFC` ([`src/drivers/pci.dels`](../src/drivers/pci.dels)) to discover each device's Vendor/Device ID, class, and Base Address Registers (`BAR0`/`BAR1`).
- For persistent storage, **ATA PIO** ([`src/drivers/ata.dels`](../src/drivers/ata.dels)) talks to the primary IDE drive over ports `0x1F0..0x1F7` to read and write 512-byte sectors using 28-bit **LBA** (*Logical Block Addressing*).
- On top of raw sectors sits **SafiraFS** ([`src/fs/diskfs.dels`](../src/fs/diskfs.dels)), a tiny persistent filesystem with a `SAFF` superblock (`LBA 0`), a 16-entry directory (`LBA 1..2`), and 4 KB data slots (`LBA 16+`) — hooked into the same VFS interface as read-only TarFS.

---

## 15. Bare-Metal Networking (`E1000e` + Ethernet / ARP / IPv4 / ICMP)

Sending a single `ping` across a network involves four nested layers (like envelopes inside envelopes):

1. **Driver (`E1000e`):** uses circular **RX/TX descriptor rings** in RAM ([`src/drivers/e1000.dels`](../src/drivers/e1000.dels)) so the network card can copy packets via DMA directly into memory.
2. **Ethernet II (14 B):** routes frames on the local link using 6-byte hardware **MAC** addresses.
3. **ARP (28 B):** broadcasts "who has IP `10.0.2.2`?" so the gateway replies with its MAC address (cached in `ArpCache`).
4. **IPv4 (20 B) + ICMP (8 B):** carries logical IP addresses and the `ping` Echo Request/Reply payload, protected by the **RFC 1071** 16-bit Internet checksum ([`src/net/net.dels`](../src/net/net.dels)).

---

## 16. ACPI, Local APIC / SMP Multi-Core & Linear Framebuffer

To move beyond a single CPU core and plain text mode:

- **ACPI (`RSDP -> RSDT -> MADT`):** firmware tables stored in low memory listing every CPU core's APIC ID plus the MMIO addresses of the **Local APIC** and **IOAPIC** ([`src/arch/acpi.dels`](../src/arch/acpi.dels)).
- **SMP Multi-Core Boot (`INIT-SIPI-SIPI`):** the main core (*BSP*) copies a 16->32->64-bit trampoline ([`src/arch/ap_trampoline.s`](../src/arch/ap_trampoline.s)) to physical `0x8000` and sends `INIT` + `SIPI` messages via its Local APIC so secondary cores (*APs*) wake up, jump into `ApMain`, and synchronize safely with atomic `SpinLock`s ([`src/arch/apic.dels`](../src/arch/apic.dels)).
- **Linear Graphical Framebuffer (`BGA`):** instead of fixed `80x25` text cells, the Bochs VBE graphics device exposes a flat `640x480` grid of 32-bit RGB pixels ([`src/drivers/fb.dels`](../src/drivers/fb.dels)). Drawing a letter simply copies foreground/background pixels from an `8x16` bitmap font ([`src/drivers/font8x16.s`](../src/drivers/font8x16.s)).

---

## 17. Self-Contained Tooling (Ring 3 Editors & Direct ELF64 Compilation)

An OS becomes truly self-contained when you can write and compile new programs **inside** it without returning to the host PC:
- **Visual Editor (`edit.elf`):** combines CLI argument passing (`SYS_GET_ARGS`), VFS file syscalls (`SYS_FILE_READ`/`SYS_FILE_WRITE`), full-screen cursor/color control (`SYS_CONSOLE_CTRL`), and extended PS/2 scan codes (`Ctrl+S`, `Ctrl+Q`, arrows).
- **Direct Native Compiler (`delscc.elf`):** skips external assemblers and linkers by emitting a minimal **120-byte ELF64 header** (`1 x PT_LOAD` at `0x40000000`) immediately followed by raw x86_64 machine code directly onto `SafiraFS v2` ([`user/delscc.dels`](../user/delscc.dels)).

---

## 18. Gateway Routing, UDP, DNS & Minimal TCP

Reaching the real Internet requires crossing beyond the local subnet (`10.0.2.0/24`):
- **Default Gateway Routing:** if the destination IP is outside the local subnet, ARP resolves the **gateway's MAC** (`10.0.2.2`) while the IPv4 header keeps the **remote destination IP**.
- **UDP & DNS (`10.0.2.3:53`):** DNS encodes domain labels (`\x07example\x03com\x00`) inside UDP datagrams and parses replies that may contain `CNAME` chains and `0xC0` compression pointers ([`src/net/dns.dels`](../src/net/dns.dels)).
- **Minimal TCP:** uses a 3-way handshake (`SYN` / `SYN-ACK` / `ACK`), RFC 793 pseudo-header checksums, in-order `ACK`s, and `FIN|ACK` teardown to fetch HTTP/1.0 pages ([`src/net/tcp.dels`](../src/net/tcp.dels)).

---

## 19. True Multi-Core SMP Scheduling, IOAPIC, `IA32_GS_BASE` & ACPI S5

- **IOAPIC & MADT ISO:** replaces legacy 8259 PIC routing by masking both PICs and programming IOAPIC redirection entries (`IRQ 0`, `1`, `12`) using MADT Type 2 Interrupt Source Overrides.
- **Per-CPU State (`IA32_GS_BASE`):** each CPU core loads its own **TSS descriptor** (`0x28`/`0x38`/`0x48`/`0x58`) and points MSR `0xC0000101` at its private `PerCpuBlock` (*after* `lgdt`/`mov gs, ax`, which zeros `GS.base`).
- **LAPIC Timers & IPIs:** each core runs a calibrated periodic Local APIC timer (vector `64`) and handles cross-core **IPIs** (vector `65`) for task wakeups and **TLB shootdowns** (`invlpg`).
- **Safe Cross-Core Exit (`TASK_EXITING`):** a task exiting on an AP core must not have its kernel stack freed by the BSP until the AP switches back to its idle loop and bumps `ApIdleSeq`.
- **ACPI S5 Power-Off:** parses `FACP` (FADT) `PM1a_CNT_BLK` to trigger clean software shutdown (`shutdown`/`poweroff`).

---

## 20. Double-Buffered GUIs, Hierarchical Filesystems, POSIX FDs, VirtIO DMA & FPU/SSE

- **Double Buffering & Compositor:** rendering into a hidden RAM back buffer (`FbBackAddr`) and copying to VRAM with `rep movsq` (`fb_memcpy64`) prevents tearing and flicker while dragging windows with the PS/2 mouse (`IRQ 12`).
- **Hierarchical FS (`SafiraFS v2`):** extends flat fixed-slot storage into subdirectories, rename, multi-block files (`248 × 4 KB`, up to `32 KB/file`), and an 8-slot sector cache reducing repeated ATA PIO reads.
- **POSIX FDs & `sbrk`:** every process tracks `0/1/2` (console) and `3..15` (files or pipes), plus a dynamic heap (`0x40020000..0x40038000`) expanded on demand via `SYS_SBRK` and reclaimed cleanly on exit.
- **VirtIO-Blk DMA:** paravirtualized PCI block device using shared physical memory rings (`desc`, `avail`, `used`) for fast DMA transfers without port-by-port PIO loops.
- **FPU/SSE (`FXSAVE`/`FXRSTOR`):** enables `CR0`/`CR4` SSE bits and saves/restores 512-byte 16-byte-aligned register snapshots on every context switch so concurrent Ring 3 apps can safely use IEEE 754 `Float64` and `XMM` registers.

To start from a gentle, file-by-file map of the codebase, read [`00_BEGINNER_GUIDE_AND_CODE_TOUR.md`](00_BEGINNER_GUIDE_AND_CODE_TOUR.md). For exact technical tables, see [`04_COMPLETE_ARCHITECTURE_V1.md`](04_COMPLETE_ARCHITECTURE_V1.md).
