# Syscalls (`int 0x80`) & Shell (`safira>`) Reference

This guide documents the **User Mode <-> Kernel** interface (`int 0x80` syscall ABI, syscalls `1..11`) and all **19 commands** supported by the **Kernel Safira v1.5** interactive shell.

---

## 1. Syscall ABI (`int 0x80`)

- **IDT vector:** `0x80` (`128`), configured with flags `0xEE` (`Present`, `Interrupt Gate`, **`DPL=3`**) in [`src/arch/idt.dels`](../src/arch/idt.dels).
- **Register convention:**
  - `rax`: syscall number (and **return value** on return to Ring 3)
  - `rdi`: argument 0 (`arg0`)
  - `rsi`: argument 1 (`arg1`)
- **Generic error value:** `$FFFFFFFFFFFFFFFF` (`-1` as unsigned 64-bit).
- **Dispatcher:** [`src/sched/syscall.dels`](../src/sched/syscall.dels) (`SyscallDispatch`).

### Syscall Table

| `rax` | Constant | Arguments | Behavior | Return (`rax`) |
| :--- | :--- | :--- | :--- | :--- |
| `1` | `SYS_WRITE` | `rdi = bufAddr`, `rsi = len` | Checks `1 <= len <= 256` and `VmmIsUserRange(bufAddr, len)`. Writes bytes to both VGA and UART COM1 (converts `\n` to `\r\n` on serial, ignores `\r`). | `len` or `$FFFFFFFFFFFFFFFF` |
| `2` | `SYS_YIELD` | — | Voluntarily yields the CPU to the scheduler (`SchedOnYield`). | `0` upon resume |
| `3` | `SYS_EXIT` | `rdi = exitCode` | Stores `exitCode`, marks task `TASK_FINISHED` (`SchedMarkCurrentFinished`), and invokes `SchedOnYield`. | Does not return |
| `4` | `SYS_GETPID` | — | Calls `SchedGetCurrentId()`. | Current task ID |
| `5` | `SYS_UPTIME` | — | Reads `PitGetTicks()`. | Elapsed PIT ticks (100 Hz) |
| `6` | `SYS_READ` | `rdi = bufAddr`, `rsi = maxLen` | Checks `1 <= maxLen <= 256` and `VmmIsUserRange(bufAddr, maxLen)`. Non-blockingly drains available bytes from `KeyboardTryReadChar` / `SerialTryReadChar`. | Bytes read (`0..maxLen`) or `$FFFFFFFFFFFFFFFF` |
| `7` | `SYS_SLEEP` | `rdi = ms` | Moves task to `TASK_SLEEPING` for `(ms + 9) / 10` PIT ticks (100 Hz). | `0` upon wakeup |
| `8` | `SYS_PIPE` | `rdi = requestedFd` | Allocates (`0`) or attaches to a shared (`3..10`) 256 B pipe in `src/ipc/pipe.dels`. | Pipe `fd` or `$FFFFFFFFFFFFFFFF` |
| `9` | `SYS_READ_FD` | `rdi = fd`, `rsi = bufAddr`, `rdx = maxLen` | Reads from pipe; if empty and open, rewinds `rip -= 2` and blocks in `TASK_BLOCKED` until a writer wakes it. | Bytes read (`0` on EOF) or `$FFFFFFFFFFFFFFFF` |
| `10` | `SYS_WRITE_FD` | `rdi = fd`, `rsi = bufAddr`, `rdx = len` | Writes to pipe and wakes blocked readers; if full, rewinds `rip -= 2` and blocks until space frees up. | Bytes written or `$FFFFFFFFFFFFFFFF` |
| `11` | `SYS_CLOSE_FD` | `rdi = fd` | Marks pipe closed and wakes waiting readers/writers. | `0` or `$FFFFFFFFFFFFFFFF` |

### Pointer Safety
Before reading any byte in `SYS_WRITE`, the kernel calls `VmmIsUserRange(bufAddr, len)` ([`src/mm/vmm.dels`](../src/mm/vmm.dels)), verifying that **every** page covered by the range is mapped with `VMM_PRESENT` and `VMM_USER`. Attempts by Ring 3 code to pass kernel pointers below `0x40000000` (or unmapped addresses) are rejected immediately with `$FFFFFFFFFFFFFFFF`.

---

## 2. Walkthrough of `user/hello.s`

[`user/hello.s`](../user/hello.s), linked at `0x40000000` by [`user/user.ld`](../user/user.ld), demonstrates the full lifecycle of an ELF64 program in Ring 3:

1. **Zeroed `.bss` check:** reads `user_bss_var`, verifies it equals `0` (guaranteed by the ELF64 loader), writes `0x55AA`, and reads it back. Exits with code `99` on failure.
2. **`SYS_GETPID` (`rax = 4`):** queries its PID from the kernel.
3. **`SYS_WRITE` (`rax = 1`):** prints `"[ELF64] Hello from hello.elf loaded from TarFS in Ring 3!\n"`.
4. **`SYS_YIELD` (`rax = 2`):** yields the CPU and waits to be rescheduled.
5. **`SYS_WRITE` (`rax = 1`):** prints `"[ELF64] Resumed after sys_yield and exiting with code 77.\n"`.
6. **`SYS_EXIT` (`rax = 3`, `rdi = 77`):** exits cleanly with code `77`.

Expected output during boot (and when running `exec hello.elf`):
```text
[ELF64] Hello from hello.elf loaded from TarFS in Ring 3!
[ELF64] Resumed after sys_yield and exiting with code 77.
```

- **DelSafe userland programs (Phase 11):**
  - `user/crt0.s` + `user/libuser.dels`: startup stub (`_start` -> `user_main` -> `SYS_EXIT`), syscall wrappers, and user-mode `DelSafePanic`.
  - `fib.elf` (`user/fib.dels`): computes `fib(10) = 55`, checks `SysGetPid() > 0` and `SysUptime() > 0`, yields, prints `[FIB] DelSafe Ring 3 fib(10)=55 (pid/uptime ok).`, and returns `55`.
  - `shell_user.elf` (`user/shell_user.dels`): interactive Ring 3 shell written in DelSafe using `SysRead`/`SysWrite` (`help`, `pid`, `uptime`, `fib`, `exit`).
  - `pipe_prod.elf` / `pipe_cons.elf` (`user/pipe_prod.dels`, `user/pipe_cons.dels`): concurrent Ring 3 producer/consumer pair exercising `TASK_SLEEPING`, `TASK_BLOCKED`, and shared pipe `fd=3`.

---

## 3. Interactive Shell Commands (`safira>`)

The shell runs as a dedicated kernel task (`ShellTaskMain` in [`src/shell/shell.dels`](../src/shell/shell.dels)), reads characters from the IRQ-safe PS/2 keyboard queue and UART COM1 RX, supports Backspace editing, and performs *zero-copy* parsing via `Span<UInt8>`/`SubSpan` (`SHELL_LINE_MAX = 128` bytes).

| Command | Syntax | Description |
| :--- | :--- | :--- |
| `help` | `help` | Lists all commands supported by the kernel. |
| `mem` | `mem` | Displays free/used/total frames for **PMM (4 KB)**, used/free/blocks/base for **Heap**, and `cr3` + `mapped_pages` for **VMM**. |
| `tasks` | `tasks` | Shows current task ID, active count, cooperative/preemptive switch counters, and state + ticks for every occupied TCB (`RUNNING`, `READY`, `FINISHED`). |
| `uptime` | `uptime` | Displays elapsed time since boot (`s.cs`) and total **100 Hz** PIT ticks. |
| `ls` | `ls` | Lists files mounted in VFS/InitRD along with their sizes in bytes (`motd.txt`, `readme.txt`, `version.txt`, `hello.elf`). |
| `cat` | `cat <file>` | Reads and prints a VFS file to VGA and serial in 64 B chunks (e.g., `cat readme.txt`). |
| `user` | `user` | Runs the embedded Ring 3 demo task (`SyscallSpawnUserDemo`) and reports its exit code and syscall count. |
| `exec` | `exec <elf>` | Loads and runs an ELF64 binary from VFS in Ring 3 via `Elf64SpawnFromVfs` (e.g., `exec hello.elf`). |
| `execbg` | `execbg <elf>` | Spawns an ELF64 binary from VFS in the background without blocking the shell. |
| `write` | `write <file> <text>` | Creates or overwrites a file on persistent DiskFS (`SAFF`, backed by `build/disk.img`). |
| `rm` | `rm <file>` | Removes a writable file from persistent DiskFS (refuses read-only TarFS entries). |
| `lspci` | `lspci` | Lists PCI Bus 0 devices with vendor/device IDs and class/subclass. |
| `netinfo` | `netinfo` | Displays E1000 MAC address, IPv4 (`10.0.2.15`), gateway (`10.0.2.2`), and TX/RX packet counts. |
| `ping` | `ping <ip>` | Sends 3 ICMP Echo requests (defaults to `10.0.2.2`) and reports replies and RTT in ms. |
| `cpuinfo` | `cpuinfo` | Displays ACPI RSDP/RSDT/MADT addresses, Local APIC/IOAPIC info, online SMP cores, and SpinLock sync counter. |
| `fbinfo` | `fbinfo` | Displays Bochs VBE linear framebuffer address, `640x480x32` mode, pitch, and 8x16 font status. |
| `clear` | `clear` | Clears the console (linear framebuffer or VGA `80x25` fallback). |
| `test` | `test` | Runs a live allocate, volatile R/W, and free check against PMM (1x 4 KB frame) and Heap (128 B). |
| `reboot` | `reboot` | Reboots the virtual machine by pulsing `0xFE` to the 8042 keyboard controller (`0x64`). |

### Sample Session
```text
safira> cpuinfo
ACPI      : rsdp=... | rsdt=... | madt=...
APIC      : enabled=yes | lapic=0x00000000FEE00000 | bsp_id=0
IOAPIC    : addr=0x00000000FEC00000 | max_redir=24
SMP       : acpi_cpus=2 | online=2 | spinlock_cnt=2000
safira> fbinfo
FB (BGA)  : base=0x00000000FD000000 | mode=640x480x32
Geometry  : pitch=2560 B | font8x16=1520 B (ASCII 0x20..0x7E)
safira> write note.txt HELLO_DISK
safira> cat note.txt
HELLO_DISK
safira> netinfo
NIC E1000 : MAC=52:54:00:12:34:56
IPv4      : 10.0.2.15 | Gateway=10.0.2.2
Packets   : tx=3 | rx=3
safira> ping 10.0.2.2
PING 10.0.2.2 (3 ICMP echo requests):
  Reply from 10.0.2.2: seq=1 time=0 ms
safira> exec fib.elf
[FIB] DelSafe Ring 3 fib(10)=55 (pid/uptime ok).
safira>
```
