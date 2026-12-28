# Getting Started — Beginner's Guide to Kernel Safira

Never built an operating system before? Don't know what `GDT`, `CR3`, `APIC`, `VirtIO`, `INT 3`, or `ELF64` mean? **You are in the right place.**

This guide explains **Kernel Safira `v6.3.0` (`53/53 Phases`)** in plain English — from the moment QEMU powers on the virtual PC to the moment you compile code in the **DelSafe Graphical IDE**, play `.wav` audio over **Intel AC97**, install packages with **`spkg`**, supervise `.svc` daemons with **`safirad` / `svcctl`**, explore the clean Unix/FHS root folders (`/bin`, `/etc`, `/media`, `/src`, `/sys`, `/users`), use the tabbed **Security & Pentest Suite (`SecLab`)**, or launch a **3-VM Red vs. Blue Cyber Range** with Dual-NIC L3 routing and magic-byte forensics.

> Looking for the full file-by-file map of every source file? Jump to [Code Tour](code-tour.md).

---

## 1. What Happens When You Run `.\scripts\run.ps1` (or `./scripts/run.sh`)?

Think of **Kernel Safira** as a small, self-contained brain running directly on a virtual x86_64 PC inside **QEMU** (no Windows, no Linux, no standard library underneath). Here is what happens during the first few hundred milliseconds after boot:

1. **QEMU simulates a complete PC:** 2 CPU cores (`-smp 2`), a 1 MB IDE hard drive (`build/disk.img`), a 64 KB VirtIO DMA disk (`build/virtio.img`), Intel network cards (`e1000e` / Dual-NIC in Cyber Range mode), a Bochs graphics card (`640x480x32` / `800x600x32`), an Intel AC97 audio card, a PS/2 mouse, and an initial RAM bundle (`build/initrd.tar`).
2. **QEMU loads `build/kernel.elf` at physical address 1 MB (`0x100000`)** and jumps to `_start` in [`src/boot/boot.s`](../../src/boot/boot.s).
3. **`boot.s` promotes the CPU to 64-bit Long Mode.** It creates a temporary 128 MB identity map using 2 MB Huge Pages, enables `PAE`, `EFER.LME`, and `CR0.PG`, loads a bootstrap 64-bit GDT, sets up a 16 KB stack, and calls **`kmain(mbMagic, mbInfoAddr)`** in [`src/kernel.dels`](../../src/kernel.dels).
4. **`kmain` wakes up every subsystem one by one** and runs deterministic self-tests right away so bugs fail loudly:
   - **Serial & Console:** opens UART `COM1` (`0x3F8`) and VGA text fallback (`0xB8000`).
   - **Privilege & Interrupt Tables:** installs the 13-entry `GDT`, **4 per-CPU `TSS` descriptors**, `IDT` (including Ring 3 `#BP`/`#DB` debug gates, `int 0x30` yield, `int 0x80` syscall gate), and `PIC 8259A`.
   - **Memory:** reads Multiboot info (including `-append` kernel command line for Cyber Range roles), initializes the 4 KB `PMM` bitmap, coalescing `Heap`, and 4 KB `VMM` (leaving `0x0` unmapped as a NULL guard and sharing supervisor-only MMIO `PDPT0[3]`).
   - **Filesystems & Extensions:** mounts read-only `TarFS` (`96` slots) into **6 clean FHS root directories (`/bin`, `/etc`, `/media`, `/src`, `/sys`, `/users`)** with transparent search-path lookup, enumerates PCI Bus 0, initializes `VirtIO-Blk` DMA and `ATA PIO`, mounts persistent hierarchical **`SafiraFS v2`** (`VFS` `128` nodes, up to `32 KB/file`), and loads extension associations from **`sys/assoc.db`**.
   - **Scheduling, Debug & Syscalls:** starts the 100 Hz `PIT`, PS/2 keyboard, SMP scheduler with `FXSAVE`/`FXRSTOR` FPU/SSE context saving, `#BP`/`#DB` Ring 3 debug traps (`TASK_STOPPED`), per-process POSIX FDs, IPC pipes, and syscalls **`1..44`**.
   - **Networking & Security:** initializes Dual-NIC **`e1000e`/`e1000`** (`eth0`/`eth1`), packet firewall (`FW_DIR_FWD`), 32-entry sniffer capture ring, 12-slot passive TCP socket table (`ownerTid` auto-cleanup), ARP/IPv4/ICMP/UDP/DNS/TCP, and Multiboot `-append` role/IP configuration (`red`, `blue`, `router`).
   - **SMP, Graphics & Audio:** parses `ACPI` (`RSDP`/`RSDT`/`MADT`/`ISO`/`FADT`), boots secondary CPU cores via `INIT-SIPI-SIPI`, switches to `IOAPIC` + per-CPU `IA32_GS_BASE` + LAPIC timers, enables the double-buffered BGA framebuffer (`font8x16`), PS/2 mouse (`IRQ 12`), CMOS RTC, PC Speaker, and Intel AC97 `.wav` audio.
   - **Self-Tests (Phases 4–53):** verifies Ring 3 ELF64 apps, IPC pipes, `edit.elf`, `delscc.elf`/`sasm.elf`/`slink.elf`, GUI apps & window manager, `spkg.elf`, `safirad.elf`/`svcctl.elf` (`WNOHANG`), `cutter.elf`, `safira_dbg.elf`, `sniffer`/`portscan`/`snc`/`pktcraft`, `shash`/`safira_db`, target services (`httpd`/`maild`/`honeypot`), SOC tools (`ids`/`audit`), Dual-NIC L3 forwarding, `assoc`/`open`/`file` magic-byte detection, FHS root folders + search path (Phase 52), and the 5-tab **Security & Pentest Suite** (Phase 53).
5. **Interactive Prompt:** `kmain` spawns `ShellTaskMain` and prints `safira>` on screen and serial (`COM1`). The kernel runs until you type `reboot`, `shutdown`, or close QEMU.

---

## 2. Plain-English Glossary of OS & Security Terms

| Term | Plain-English Meaning | Everyday Analogy |
| :--- | :--- | :--- |
| **Bare-Metal** | Code running directly on CPU hardware with no host OS and no `libc` / standard library underneath. | Cooking from raw ingredients instead of ordering takeout. |
| **Ring 0 / Ring 3** | Hardware privilege levels. Ring 0 (kernel) controls everything; Ring 3 (apps) is sandboxed and must ask the kernel for services. | Pilot cockpit (Ring 0) vs. passenger cabin (Ring 3). |
| **Multiboot 1 & `-append`** | Handshake standard between QEMU (`-kernel`) and the kernel, passing RAM maps, `-initrd` modules, and an optional kernel command line (`ip=`, `role=`, `fwd=`). | A shipping manifest plus setup instructions on delivery. |
| **GDT** (*Global Descriptor Table*) | Table telling the CPU which memory segments are 64-bit code/data and which belong to Ring 0 vs. Ring 3. | Access badge definitions for a building. |
| **TSS** (*Task State Segment*) | 104-byte struct storing `rsp0` (the kernel stack top) the CPU switches to automatically when a Ring 3 app traps into Ring 0. | An emergency landline straight to the front desk. |
| **IDT** (*Interrupt Descriptor Table*) | 256-slot lookup table mapping hardware events, CPU faults, and syscalls to handler functions. | A reception directory ("if alarm X rings, call handler Y"). |
| **IRQ / PIC / IOAPIC** | **IRQ**: electrical device signal. **PIC (8259A)**: legacy mapper masked once the modern **IOAPIC** switchboard routes IRQs (`0`, `1`, `12`) to CPU cores using MADT **ISO** overrides. | A smart receptionist forwarding desk extensions. |
| **PIT (8254)** | Legacy timer ticking **100 times per second** (every 10 ms) for uptime and preemption. | A metronome keeping the system on schedule. |
| **PMM / Heap / VMM** | **PMM**: 4 KB physical frame bitmap (`128 MB`). **Heap**: variable-sized kernel allocator (`GetMem`/`FreeMem`) with coalescing. **VMM**: 4-level page tables (`PML4 -> PDPT -> PD -> PT`) translating virtual to physical addresses. | Hotel room board (PMM), bread slices (Heap), private street GPS (VMM). |
| **`CR3` & `#PF`** | `CR3` points to the active process's `PML4` table (isolating apps). `#PF` (Page Fault, vector `14`) fires on invalid memory access; `CR2` holds the guilty address. | Private apartment floorplans (`CR3`) and bumping into a locked door (`#PF`). |
| **MMIO vs. PMIO** | **MMIO** talks to hardware via volatile memory reads/writes; **PMIO** uses special `in`/`out` port instructions. | Leaving notes in a mailbox (MMIO) vs. dialing an extension (PMIO). |
| **VFS / TarFS / `SafiraFS v2`** | **VFS**: unified layer (`128` nodes). **TarFS**: read-only POSIX USTAR InitRD (`96` files). **`SafiraFS v2`**: persistent disk filesystem (`SAFF` v2, subdirs, `32 KB/file`, 8-slot cache). | One file explorer hiding RAM toolboxes (TarFS) and a real notebook (DiskFS). |
| **ELF64 & `.sobj`** | **ELF64**: standard 64-bit executable loaded at `0x40000000`. **`.sobj`**: Safira's relocatable object format produced by `delscc`/`sasm` and linked by `slink`. | Ready-to-run blueprint (ELF64) vs. Lego modules waiting to snap together (`.sobj`). |
| **Syscall (`int 0x80`)** | Controlled trap allowing Ring 3 apps to call kernel services (`1..44`) while validating every pointer with `VmmIsUserRange`. | Passing a request slip under security glass. |
| **IPC Pipe** | Shared 256-byte kernel ring buffer connecting a producer and a consumer; blocks transparently when empty/full. | A pneumatic tube between two offices. |
| **ACPI / Local APIC / SMP** | **ACPI** (`RSDP`/`RSDT`/`MADT`/`FADT`) describes CPU cores and **S5 power-off**. **Local APIC** wakes secondary cores (**SMP** via `INIT-SIPI-SIPI`) and delivers per-core timers & **IPIs**. | Owner's manual (ACPI), desk intercoms (LAPIC), waking extra chefs (SMP). |
| **`IA32_GS_BASE` & `SpinLock`** | `IA32_GS_BASE` points each core to its private `PerCpuBlock`. `SpinLock` uses atomics + `pause` so cores and IRQs never corrupt shared data. | Personal clipboard per worker + single-person restroom key. |
| **Double Buffering & VirtIO-Blk** | **Double Buffering**: draw to RAM first, then copy (`fb_memcpy64`) to VRAM for flicker-free GUIs. **VirtIO-Blk DMA**: shared ring queues moving disk sectors without port loops. | Painting backstage before curtain up; dropping shipping orders on a dock. |
| **FPU/SSE (`FXSAVE`/`FXRSTOR`)** | Saves/restores each task's 512-byte floating-point and `XMM` registers on context switch so concurrent math never collides. | Bookmarking each chef's scale setting. |
| **Software Breakpoint (`INT 3` / `#BP`) & Single-Step (`#DB`)** | A debugger temporarily writes opcode `0xCC` (`INT 3`) at a target address. When the CPU hits it, `#BP` (vector `3`) pauses the task (`TASK_STOPPED`). Setting `RFLAGS.TF` triggers `#DB` (vector `1`) after **one** instruction. | Putting a sticky-note pause bookmark in code, then reading one line at a time. |
| **Disassembler & Shannon Entropy** | A **disassembler** turns raw machine bytes back into readable x86_64 instructions. **Shannon entropy** (`0..8 bits/byte`) measures randomness — plain text is low, encrypted/compressed data is high. | Translating secret codes back to words; measuring how scrambled a book looks. |
| **Cryptographic Hash (`SHA-256` + Salt) vs. Stream Cipher (`ChaCha20`)** | **SHA-256** is a one-way fingerprint (adding a random **salt** defeats precomputed tables). **ChaCha20** is reversible encryption that turns plaintext into ciphertext using a key + nonce. | Tamper-proof wax seal (hash) vs. locked suitcase you can unlock with the key (cipher). |
| **Honeypot** | A decoy service (Safira's fake Telnet `23` / SSH `2222`) with no legitimate users — any connection is immediately suspicious. | A bait bicycle left in front of a security camera. |
| **IDS & Fail2Ban** | **IDS** (*Intrusion Detection System*) watches captured packets and service logs for attacks (`PORTSCAN`, `FLOOD`, `HONEYPOT_HIT`, `WEB_ATTACK`). **Fail2Ban** automatically adds firewall `DENY` rules against offending IPs. | Motion sensors + automatic deadbolt lock. |
| **L3 IPv4 Forwarding (`TTL` + Checksum)** | Routing packets between two separate network cards (`eth0` <-> `eth1`): decrement **TTL** (*Time To Live*, prevents infinite loops), recompute the IPv4 header checksum, and check **`FW_DIR_FWD`** rules. | A postal hub stamping "-1 hop" on envelopes before forwarding between neighborhoods. |
| **Multicast Virtual Network (`mcast`)** | QEMU connects multiple VMs on a virtual Ethernet switch using UDP multicast addresses (`230.0.0.1:1234`, `230.0.0.2:1235`). | Plugging virtual cables from three PCs into two imaginary network switches. |
| **Magic Bytes & File Associations (`sys/assoc.db`)** | **Magic bytes** are signature bytes at the start of a file (e.g. `0x7F 'E' 'L' 'F'` for ELF64) revealing its *true* type even if renamed to `.txt`. **`sys/assoc.db`** maps extensions (`.dels`, `.wav`, `.bmp`) to default apps. | Checking what is actually inside a box (magic bytes) vs. trusting the sticky label on the outside (extension). |
| **FHS Mount Points & VFS Search Path** | The root `/` shows only 6 organized folders (`/bin`, `/etc`, `/media`, `/src`, `/sys`, `/users`). Typing a bare name like `hello.elf` or `version.txt` still works because the VFS automatically searches `bin/`, `etc/`, `src/`, and `media/`. | Putting kitchenware in labeled drawers instead of one pile — and still knowing which drawer to grab from. |

---

## 3. Recommended 5-Stage Reading Order

| Stage | Goal | Files to Read |
| :--- | :--- | :--- |
| **1. First Light** | See how the PC boots and prints text | `src/boot/linker.ld` -> `src/boot/boot.s` -> `src/arch/ports.dels` -> `src/drivers/serial.dels` -> `src/kernel.dels` (`kmain`) |
| **2. Safety & Interrupts** | See how errors, keys, mouse, and debug traps reach code | `src/arch/gdt.dels` -> `src/arch/pic.dels` -> `src/drivers/pit.dels` -> `src/drivers/keyboard.dels` -> `src/arch/isr.s` -> `src/arch/idt.dels` |
| **3. Memory & Tasks** | Learn how RAM is tracked, isolated, and scheduled | `src/mm/multiboot.dels` -> `src/mm/pmm.dels` -> `src/mm/heap.dels` -> `src/mm/vmm.dels` -> `src/sched/spinlock.dels` -> `src/sched/sched.dels` |
| **4. Apps, Toolchain & Shell** | See how Ring 3 programs, compilers, daemons, and pipes work | `src/fs/vfs.dels` -> `src/fs/tarfs.dels` -> `src/fs/elf64.dels` -> `src/ipc/pipe.dels` -> `src/sched/syscall.dels` -> `src/shell/shell.dels` -> `user/*` |
| **5. Hardware, GUI & Cyber Range** | Explore storage, Dual-NIC L3 routing, firewall, SMP, and desktop apps | `src/drivers/pci.dels` -> `ata.dels` -> `virtio.dels` -> `ac97.dels` -> `e1000.dels` -> `src/net/*` -> `src/arch/acpi.dels` -> `apic.dels` -> `src/gui/*` |

---

## 4. Four End-to-End Execution Walkthroughs

### Walkthrough 1: Pressing a Key on the Keyboard
```text
[Physical Key Press]
        |  IRQ 1 -> IOAPIC -> vector 33
        v
src/arch/isr.s (isr_stub_33 -> isr_common_stub)
        |  saves all registers onto stack
        v
src/arch/idt.dels: IsrDispatch(frame)
        |  calls KeyboardOnIrq() + ApicSendEoi()
        v
src/drivers/keyboard.dels: KeyboardOnIrq()
        |  InPortB(0x60) -> scancode -> ASCII (AUX guard 0x20 protects mouse!)
        |  SpinLock -> pushes byte into 128 B ring buffer
        v
src/shell/shell.dels: ShellTaskMain()
        |  KeyboardTryReadChar(@ch) -> echoes char
        v
console.dels -> fb.dels (draws 8x16 glyph) + serial.dels (COM1 UART)
```

### Walkthrough 2: Running `exec fib.elf` in Isolated Ring 3
```text
safira> exec fib.elf
        |
        v
elf64.dels: Elf64SpawnFromVfs("fib.elf")
   1. Reads fib.elf bytes from TarFS (VFS)
   2. Validates ELF64 magic, ET_EXEC, EM_X86_64
   3. VmmCreateAddressSpace() -> brand new CR3 (shares kernel + MMIO PD)
   4. Copies PT_LOAD, zeroes .bss, maps user stack @ 0x40040000
   5. TaskSpawnUserMappedWithArgs(...)
        |
        v
sched.dels switches CR3 + TSS.rsp0 -> iretq drops CPU to Ring 3 (CPL = 3)
        |
        v
user/crt0.s -> user/fib.dels: user_main()
   calls SysGetPid(), SysUptime(), SysYield(), SysWrite(), returns 55
        |  each call runs `int 0x80` -> idt.dels -> syscall.dels (VmmIsUserRange!)
        v
user/crt0.s calls SYS_EXIT(55)
        |  TcpCloseByOwner() cleans any sockets; SchedReapFinished() frees RAM/CR3
```

### Walkthrough 3: Self-Hosted Compilation (`edit` -> `compile` -> `exec`)
```text
safira> edit myprog.dels
        |  runs edit.elf in Ring 3 (Ctrl+S saves to SafiraFS v2)
safira> compile myprog.dels myprog.elf
        |  runs delscc.elf v3 in Ring 3 (strict DelSafe v0.7.0, 24 KB max):
        |  1. Reads myprog.dels via SYS_FILE_READ
        |  2. Single-pass parse -> emits native x86_64 machine code
        |  3. Prepends 120-byte ELF64 header (base 0x40000000)
        |  4. Writes myprog.elf to SafiraFS v2 via SYS_FILE_WRITE
safira> exec myprog.elf
        |  elf64.dels loads the newly compiled binary in its own CR3!
```

### Walkthrough 4: Red vs. Blue Cyber Range, Fail2Ban & Spoofed File Forensics
```text
[Red VM: 10.10.10.10]
   1. portscan 10.10.20.10 20 120
   2. snc 10.10.20.10 23 admin:1234    (hits Honeypot decoy!)
        |  mcast 230.0.0.1:1234
        v
[Router/FW VM: eth0 10.10.10.1 <-> eth1 10.10.20.1]
   NetRouterPollOnce() -> NetForwardIpv4Frame():
   - Checks FW_DIR_FWD rules + logs to 32-entry sniffer capture ring
   - Decrements IPv4 TTL by 1, recomputes header checksum, selects eth1
        |  mcast 230.0.0.2:1235
        v
[Blue VM: 10.10.20.10]
   - honeypot.elf logs TRAP -> sys/honeypot.log
   - safira_ids.elf (--scan --ban) correlates sniffer + logs:
       * Detects PORTSCAN (>=3 SYN ports) & HONEYPOT_HIT
       * Plays AC97 alert chime & writes sys/ids.log
       * Injects DENY rule via SYS_FW_CTL (Fail2Ban)
   - safira_audit.elf report consolidates all logs -> sys/audit_report.txt
   - Analyst checks suspicious file renamed to "notes.txt":
       safira> file notes.txt   -> Magic: ELF64 | MISMATCH WARNING!
       safira> cutter info notes.txt  -> inspects ELF64 header & entropy
```

---

## Where to Go Next

- Browse every single file in the repo: [Code Tour](code-tour.md)
- Dive into deeper CS & security concepts: [OS Theory](os-theory.md)
- Check the technical blueprint: [Architecture Overview (`v6.3.0`)](../architecture/overview.md)
- Look up syscalls, shell commands, or native tools: [Reference Hub](../README.md#choose-your-reading-track)
- Practice hands-on: [OS Experiments](../labs/os-experiments.md) and [Cyber Range Lab Guide](../labs/cyber-range.md)
