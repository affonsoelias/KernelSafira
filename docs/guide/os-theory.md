# Operating Systems Theory — From Silicon to Cyber Range (`v6.1`)

This document provides a complete theoretical reference for understanding how a computer works at the machine level and what an **Operating System** does behind the scenes — with direct pointers to where each concept lives in **Kernel Safira `v6.1.0`**.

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
3. **I/O Devices:** drivers for keyboard, display, timers, storage, audio, and networking.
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
                       |
                       v
           +--------------------------+
           |        Real Mode         |  (16-bit, 1 MB limit,
           |         (16-bit)         |   no memory protection)
           +------------+-------------+
                        | Set PE bit in CR0
                        v
           +--------------------------+
           |      Protected Mode      |  (32-bit, 4 GB limit,
           |         (32-bit)         |   GDT, basic paging)
           +------------+-------------+
                        | Enable PAE, EFER.LME, and Paging
                        v
           +--------------------------+
           |        Long Mode         |  (64-bit, RAX-R15 registers,
           |         (64-bit)         |   mandatory 4-level paging)
           +--------------------------+
```

### A. Real Mode (16-bit)
- Initial state at power-on. Addresses up to **1 MB of RAM** (`segment * 16 + offset`). No memory protection.

### B. Protected Mode (32-bit)
- 32-bit registers and up to **4 GB of RAM**. Introduces the **GDT** and privilege rings (0–3).
- When a **Multiboot 1** bootloader (`qemu -kernel`) hands control to Kernel Safira, the CPU is already in this mode.

### C. Long Mode (64-bit)
- 64-bit registers (`RAX`–`RSP`, `RBP`, `R8`–`R15`). **4-level paging (PML4)** is mandatory.
- In Safira, this transition is implemented in [`src/boot/boot.s`](../../src/boot/boot.s).

---

## 4. Privilege Levels: CPU Rings

```text
               +-----------------------------+
               |    Ring 3: Applications     |  (hello.elf, User Mode apps)
               |   +-----------------------+ |
               |   |    Ring 1 and 2:      | |  (Rarely used today)
               |   |   +-----------------+ | |
               |   |   | Ring 0: Kernel  | | |  (Full Hardware Control)
               |   |   +-----------------+ | |
               |   +-----------------------+ |
               +-----------------------------+
```

- **Ring 0 (Supervisor / Kernel):** full authority (`cli`, `sti`, `hlt`, `in`, `out`, `lidt`, `ltr`, `CR0`/`CR3`/`CR4`). Selectors `0x08`/`0x10`.
- **Ring 3 (User Mode):** runs ordinary applications. Privileged instructions or unauthorized memory access raise `#GP` or `#PF`. Selectors `0x1B`/`0x23` ([`src/arch/gdt.dels`](../../src/arch/gdt.dels)).

---

## 5. How the Kernel Talks to Hardware

### 1. Memory-Mapped I/O (MMIO)
Hardware exposes registers or buffers at physical memory addresses. Reads and writes must be **volatile** (`VolatileRead`/`VolatileWrite`) so compiler optimizations never remove or reorder them. Example: VGA text buffer at `0x000B8000` ([`src/drivers/console.dels`](../../src/drivers/console.dels)).

### 2. Port-Mapped I/O (PMIO)
Separate I/O port space (`0x0000`–`0xFFFF`) accessed via `in`/`out` ([`src/arch/ports.dels`](../../src/arch/ports.dels)):
- `0x03F8`: UART COM1 ([`src/drivers/serial.dels`](../../src/drivers/serial.dels))
- `0x03D4`/`0x03D5`: VGA CRTC cursor ([`src/drivers/console.dels`](../../src/drivers/console.dels))
- `0x0020`/`0x00A0`: PIC 8259A controllers ([`src/arch/pic.dels`](../../src/arch/pic.dels))
- `0x0040`/`0x0043`: PIT 8254 timer ([`src/drivers/pit.dels`](../../src/drivers/pit.dels))
- `0x0060`: PS/2 keyboard data port ([`src/drivers/keyboard.dels`](../../src/drivers/keyboard.dels))

---

## 6. Paging and Virtual Memory

Paging translates a **Virtual Address** (seen by code) into a **Physical Address** (real RAM) via `CR3`:
1. **PML4** (root table referenced by `CR3`)
2. **PDPT** (level 3)
3. **PD** (level 2)
4. **PT** (level 1, **4 KB** pages)

During early boot ([`src/boot/boot.s`](../../src/boot/boot.s)), Safira identity-maps the first **128 MB** using 2 MB Huge Pages. [`src/mm/vmm.dels`](../../src/mm/vmm.dels) immediately replaces that map with **4 KB pages** (`[0x1000 .. 128 MB)`), leaving page `0x0` **unmapped** (*NULL guard*) and applying per-page `PRESENT`, `WRITABLE`, and `USER` bits.

---

## 7. Interrupts, Exceptions, IDT, PIC, and PIT

- **Vectors `0..31`:** internal CPU exceptions (`#PF` vector `14` reads `CR2`; `#DB` vector `1` and `#BP` vector `3` support Ring 3 debugging — see Section 21).
- **Vectors `32..47`:** hardware IRQs remapped by the **PIC 8259A** (later replaced by **IOAPIC**).
- **Vector `0x30` (48):** cooperative yield (`TaskYield`).
- **Vector `0x80` (128):** syscall gate with **`DPL=3`**.
- **PIT 8254 (IRQ 0):** configured at **100 Hz** (10 ms/tick) for uptime and preemption.

See [`src/arch/idt.dels`](../../src/arch/idt.dels), [`src/arch/isr.s`](../../src/arch/isr.s), [`src/arch/pic.dels`](../../src/arch/pic.dels), and [`src/drivers/pit.dels`](../../src/drivers/pit.dels).

---

## 8. Memory Management (PMM, Heap, and VMM)

1. **PMM:** tracks 4 KB physical frames via a bitmap, protecting `_kernel_end`, Multiboot info, and InitRD ([`src/mm/pmm.dels`](../../src/mm/pmm.dels)).
2. **Kernel Heap (`GetMem`/`FreeMem`):** variable-sized allocations with 16 B alignment, splitting, and coalescing ([`src/mm/heap.dels`](../../src/mm/heap.dels)).
3. **VMM:** manages `PML4 -> PDPT -> PD -> PT`, `invlpg`, and `VmmIsUserRange` ([`src/mm/vmm.dels`](../../src/mm/vmm.dels)).

---

## 9. Multitasking, Context Switching, and SpinLocks

- Each task owns a **TCB** and a 16 KB **kernel stack**.
- On interrupt entry, registers form a 176-byte `TaskContextFrame`; the scheduler selects the next `READY` task, swaps `rsp`, and returns via `iretq`.
- Shared IRQ/SMP state is guarded by an **IRQ-safe `SpinLock`** (`AtomicCompareExchange` + `MemoryFence` + `pause`, [`src/sched/spinlock.dels`](../../src/sched/spinlock.dels)).

---

## 10. VFS and InitRD (TarFS)

- **TarFS** parses 512-byte **POSIX USTAR** headers passed via Multiboot `-initrd` ([`src/fs/tarfs.dels`](../../src/fs/tarfs.dels)).
- **VFS** abstracts storage behind a common C-ABI `VfsOps` table (`128` nodes), keeping callers independent of whether a file lives in RAM or on disk ([`src/fs/vfs.dels`](../../src/fs/vfs.dels)).

---

## 11. User Mode (Ring 3), TSS, Syscalls, and ELF64

- **TSS** holds `rsp0` so interrupts in Ring 3 switch safely to the task's kernel stack.
- **Entering Ring 3:** synthetic `iretq` frame with `cs = 0x1B`, `ss = 0x23`, `rip = entryPoint`, `rsp = userStack`.
- **Syscalls (`int 0x80`):** validated gateway (`VmmIsUserRange`) in [`src/sched/syscall.dels`](../../src/sched/syscall.dels).
- **ELF64:** loads `PT_LOAD` segments at `0x40000000`, zeroes `.bss`, and starts in Ring 3 ([`src/fs/elf64.dels`](../../src/fs/elf64.dels)).

---

## 12. Per-Process Address Spaces (`CR3`) & Userland Libraries

- Each process gets its own `PML4` loaded into `CR3`, sharing supervisor-only kernel (`PDPT0[0]`) and MMIO (`PDPT0[3]`) mappings while isolating user pages (`0x40000000+`).
- [`user/crt0.s`](../../user/crt0.s) + [`user/libuser.dels`](../../user/libuser.dels) let apps be written in DelSafe instead of raw assembly.

---

## 13. Sleeping/Blocking Tasks & IPC Pipes

- **`TASK_SLEEPING`:** pauses until `PitGetTicks() >= wakeTick` (`SYS_SLEEP`).
- **`TASK_BLOCKED`:** sleeps with zero CPU usage until `SchedWakeChannel` fires.
- **IPC Pipes:** bounded 256 B kernel ring buffers ([`src/ipc/pipe.dels`](../../src/ipc/pipe.dels)). Empty readers/full writers rewind `rip -= 2` (`int 0x80` length) so the syscall retries automatically on wakeup.

---

## 14. PCI Bus Discovery, ATA PIO & Persistent Filesystems

- Scans PCI Bus 0 via `0xCF8`/`0xCFC` ([`src/drivers/pci.dels`](../../src/drivers/pci.dels)).
- **ATA PIO** (`0x1F0..0x1F7`, [`src/drivers/ata.dels`](../../src/drivers/ata.dels)) reads/writes 512 B sectors via 28-bit LBA.
- **`SafiraFS v2`** ([`src/fs/diskfs.dels`](../../src/fs/diskfs.dels)) layers a `SAFF` superblock, directories, and 4 KB data blocks on raw sectors.

---

## 15. Bare-Metal Networking (`E1000e` + Ethernet / ARP / IPv4 / ICMP)

1. **Driver (`E1000e`):** circular DMA **RX/TX descriptor rings** ([`src/drivers/e1000.dels`](../../src/drivers/e1000.dels)).
2. **Ethernet II (14 B):** local frame delivery by 6-byte MAC address.
3. **ARP (28 B):** resolves IPv4 addresses to MACs.
4. **IPv4 (20 B) + ICMP (8 B):** logical addressing and `ping` Echo protected by RFC 1071 checksums ([`src/net/net.dels`](../../src/net/net.dels)).

---

## 16. ACPI, Local APIC / SMP Multi-Core & Linear Framebuffer

- **ACPI (`RSDP -> RSDT -> MADT`):** discovers CPU APIC IDs, `LAPIC`, and `IOAPIC` ([`src/arch/acpi.dels`](../../src/arch/acpi.dels)).
- **SMP (`INIT-SIPI-SIPI`):** wakes secondary cores via [`src/arch/ap_trampoline.s`](../../src/arch/ap_trampoline.s) at `0x8000` ([`src/arch/apic.dels`](../../src/arch/apic.dels)).
- **BGA Linear Framebuffer:** flat 32-bit RGB pixel grid rendered with an `8x16` bitmap font ([`src/drivers/fb.dels`](../../src/drivers/fb.dels), [`src/drivers/font8x16.s`](../../src/drivers/font8x16.s)).

---

## 17. Self-Contained Tooling (Ring 3 Editors & Native Compilation)

- **Visual Editor (`edit.elf`):** combines `SYS_GET_ARGS`, `SYS_FILE_READ`/`WRITE`, and `SYS_CONSOLE_CTRL`.
- **Direct Native Compiler (`delscc.elf`):** emits a 120-byte ELF64 header followed by raw x86_64 machine code directly onto `SafiraFS v2` ([`user/delscc.dels`](../../user/delscc.dels)).

---

## 18. Gateway Routing, UDP, DNS & Minimal TCP

- **Default Gateway Routing:** off-subnet packets ARP-resolve the gateway MAC while keeping the remote destination IP.
- **UDP & DNS (`10.0.2.3:53`):** encodes domain labels and decodes `CNAME` + `0xC0` compression ([`src/net/dns.dels`](../../src/net/dns.dels)).
- **Minimal TCP:** 3-way handshake (`SYN`/`SYN-ACK`/`ACK`), RFC 793 checksums, HTTP/1.0 GET, `FIN|ACK` teardown ([`src/net/tcp.dels`](../../src/net/tcp.dels)).

---

## 19. True Multi-Core SMP Scheduling, IOAPIC, `IA32_GS_BASE` & ACPI S5

- **IOAPIC & MADT ISO:** replaces legacy 8259 PIC routing using MADT Type 2 Interrupt Source Overrides.
- **Per-CPU `IA32_GS_BASE`:** binds MSR `0xC0000101` to each core's `PerCpuBlock` after loading its own TSS.
- **LAPIC Timers & IPIs:** periodic per-core timer (vector `64`) and cross-core IPIs/TLB shootdowns (vector `65`).
- **Safe Cross-Core Exit (`TASK_EXITING`):** avoids freeing an AP task's kernel stack until the AP returns to its idle loop (`ApIdleSeq`).
- **ACPI S5 Power-Off:** parses FADT `PM1a_CNT_BLK` for clean software shutdown.

---

## 20. Double-Buffered GUIs, `SafiraFS v2`, POSIX FDs, VirtIO DMA & FPU/SSE

- **Double Buffering:** renders to `FbBackAddr`, copies via `rep movsq` (`fb_memcpy64`) for tear-free window dragging.
- **`SafiraFS v2`:** subdirectories, rename, `248 × 4 KB` blocks (`32 KB/file`), and 8-slot sector cache.
- **POSIX FDs & `sbrk`:** per-process `0/1/2` + `3..15` FDs and page-tracked dynamic heap (`SYS_SBRK`).
- **VirtIO-Blk DMA:** shared descriptor rings (`desc`/`avail`/`used`) for paravirtualized sector I/O.
- **FPU/SSE (`FXSAVE`/`FXRSTOR`):** 512-byte 16-byte-aligned register snapshot per task on every context switch.

---

## 21. Hardware Debug Traps (`#BP`/`#DB`), Disassembly & Magic-Byte Forensics

Reverse engineering and security auditing require looking *inside* running and static binaries:

- **Software Breakpoints (`#BP` / `INT 3`):** On x86_64, `0xCC` is a 1-byte trap instruction. A debugger saves the original instruction byte at address `vaddr`, patches in `0xCC`, and resumes the child. When executed, CPU vector `3` (`DPL=3` in [`src/arch/idt.dels`](../../src/arch/idt.dels)) fires. Safira restores the original byte, rewinds `RIP` by 1, and parks the task in `TASK_STOPPED` ([`src/sched/sched.dels`](../../src/sched/sched.dels)).
- **Single-Stepping (`#DB` / `RFLAGS.TF`):** Setting bit 8 (*Trap Flag*, `0x100`) in `RFLAGS` instructs the CPU to execute **exactly one instruction** and then raise vector `1` (`#DB`). Debuggers clear `TF` on trap entry and present registers (`RIP`, `RSP`, `RAX`–`R12`).
- **Disassembly & Entropy:** Translating variable-length x86_64 opcodes back into mnemonics reveals control flow (`jmp`, `call`, `je`/`jne`, `int 0x80`). **Shannon entropy** (`H = -Σ p log2(p)`) ranges from `0` (constant bytes) to `8.0 bits/byte` (encrypted/random data), flagging packed or obfuscated sections.
- **Magic-Byte Forensics:** File extensions are merely labels. Security tools inspect leading *magic bytes* (`0x7F 'E' 'L' 'F' 0x02` = ELF64, `'S','O','B','J'` = `.sobj`, `'B','M'` = BMP, `'P','6'` = PPM, `'R','I','F','F'...'W','A','V','E'` = WAV). Comparing true content against the extension catches **extension spoofing** (e.g., an executable disguised as `notes.txt` — `VfsDetectMagic` / `VfsIsExtMismatch` in [`src/fs/vfs.dels`](../../src/fs/vfs.dels)).

---

## 22. Applied Cryptography, Password Storage & Service Supervision

- **Cryptographic Hash (`SHA-256`):** Maps arbitrary-length data to a fixed 256-bit digest with avalanche sensitivity (1-bit input change scrambles ~50% of output bits) and practical irreversibility. Used for integrity checks and password verification (`initrd/shash.dels`).
- **Why Salt Passwords?** Storing plaintext passwords exposes every user on breach; storing unsalted hashes allows identical passwords to share identical digests (enabling rainbow-table lookups). Adding a per-user **salt** before hashing breaks both attacks — demonstrated side-by-side in `safira_db` (`plain` vs. `sha256` mode).
- **Stream Ciphers (`ChaCha20`):** Combines a 256-bit key, 96-bit nonce, and block counter to emit a pseudorandom keystream XORed with plaintext (RFC 8439). Unlike repeating-key XOR, reusing no key/nonce pair prevents statistical recovery.
- **Daemon Supervision (`.svc` & `WNOHANG`):** Long-running servers need dependency ordering, crash recovery, and clean shutdown. A supervisor (`safirad.elf`) spawns child daemons defined in declarative `.svc` units and polls them with **non-blocking `waitpid(WNOHANG)`** (`0x80000000` in bit 31 of `SYS_WAITPID`), restarting crashed services without freezing the whole system.

---

## 23. Passive TCP Sockets, L3 IPv4 Forwarding, Firewalls, IDS & Cyber Ranges

- **Passive TCP Sockets & Ownership:** Unlike one-shot HTTP clients, servers call `listen(port)` -> `accept()` -> `send()`/`recv()` -> `close()`. Kernel Safira tracks `12` sockets (`TCP_MAX_SOCKS = 12`) with `ownerTid` so terminating a daemon via `SYS_EXIT`/`SYS_KILL` automatically releases its bound ports ([`src/net/tcp.dels`](../../src/net/tcp.dels)).
- **L3 IPv4 Forwarding (Routers):** A host with two network interfaces (`eth0` on `10.10.10.0/24`, `eth1` on `10.10.20.0/24`) acts as a **Layer 3 router** when it receives packets destined for another subnet:
  1. Verifies the packet is not addressed to itself and `ttl > 1` (drops expired packets to prevent routing loops).
  2. Evaluates **`FW_DIR_FWD`** firewall rules before forwarding.
  3. Decrements `TTL` by `1` and recalculates the 16-bit IPv4 header checksum.
  4. Selects the egress NIC (`NetSelectOutNic`), resolves the next-hop MAC via that NIC's ARP cache, and transmits ([`src/net/net.dels`](../../src/net/net.dels)).
- **Packet Sniffing & IDS / Fail2Ban:** Capturing L3/L4 headers into a bounded ring buffer (`FwPktCapture`, `32` entries) allows user-space tools (`sniffer`, `safira_ids`) to detect signatures like **port scans** (multiple distinct destination ports from one source IP), **floods**, **honeypot traps**, and **HTTP path traversal**. Closing the loop by programmatically inserting `DENY` rules into the kernel firewall implements **Fail2Ban**.
- **Virtual Cyber Ranges:** Combining Multiboot `-append` role configuration with QEMU **UDP multicast switches** turns one single `kernel.elf` binary into an isolated Red Team vs. Router/FW vs. Blue Team network laboratory — see [Cyber Range Lab Guide](../labs/cyber-range.md).

---

**Next:** [Architecture Overview (`v6.1.0`)](../architecture/overview.md) · [OS Experiments](../labs/os-experiments.md)
