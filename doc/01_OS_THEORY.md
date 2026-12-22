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

To see how all these pieces fit together in the current codebase, continue to [`04_COMPLETE_ARCHITECTURE_V1.md`](04_COMPLETE_ARCHITECTURE_V1.md).
