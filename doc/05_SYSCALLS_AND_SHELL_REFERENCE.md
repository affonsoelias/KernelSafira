# Syscalls (`int 0x80`) & Shell (`safira>`) Reference

This guide documents the **User Mode <-> Kernel** interface (`int 0x80` syscall ABI) and all **11 commands** supported by the **Kernel Safira v1.0** interactive shell.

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
| `clear` | `clear` | Clears the `80x25` VGA console. |
| `test` | `test` | Runs a live allocate, volatile R/W, and free check against PMM (1x 4 KB frame) and Heap (128 B). |
| `reboot` | `reboot` | Reboots the virtual machine by pulsing `0xFE` to the 8042 keyboard controller (`0x64`). |

### Sample Session
```text
safira> ls
VFS InitRD (4 files):
  motd.txt  (99 bytes)
  readme.txt  (225 bytes)
  version.txt  (20 bytes)
  hello.elf  (...)
safira> cat version.txt
safira-0.8.0-x86_64
safira> exec hello.elf
[ELF64] Hello from hello.elf loaded from TarFS in Ring 3!
[ELF64] Resumed after sys_yield and exiting with code 77.
safira>
```
