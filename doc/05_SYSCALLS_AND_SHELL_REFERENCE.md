# Syscalls (`int 0x80`) & Shell (`safira>`) Reference

This guide documents the **User Mode <-> Kernel** interface (`int 0x80` syscall ABI, syscalls `1..23`) and all **33 commands** supported by the **Kernel Safira v2.0** interactive shell.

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
| `12` | `SYS_GET_ARGS` | `rdi = bufAddr`, `rsi = maxLen` | Copies up to `128` bytes of per-task command-line arguments passed via `exec <elf> [args]`. | Bytes copied or `$FFFFFFFFFFFFFFFF` |
| `13` | `SYS_FILE_READ` | `rdi = name`, `rsi = nLen`, `rdx = dst`, `rcx = maxLen` | Reads up to `4096` bytes from a VFS file (`TarFS` or `SafiraFS`) into a validated user buffer. | Bytes read or `$FFFFFFFFFFFFFFFF` |
| `14` | `SYS_FILE_WRITE` | `rdi = name`, `rsi = nLen`, `rdx = src`, `rcx = len` | Creates/overwrites up to `4096` bytes on persistent `SafiraFS` (refuses read-only `TarFS`). | Bytes written or `$FFFFFFFFFFFFFFFF` |
| `15` | `SYS_CONSOLE_CTRL` | `rdi = op`, `rsi = a1`, `rdx = a2` | Screen control: `0=clear`, `1=move(x,y)`, `2=color(fg,bg)`, `3=size(rows<<16\|cols)`, `4=char`, `5=screen-only buf`. | Result or `$FFFFFFFFFFFFFFFF` |
| `16` | `SYS_FB_INFO` | `rdi = infoAddr` | Writes 6 `UInt32`s (`width`, `height`, `bpp`, `pitch`, `flags [bit0=active, bit1=double_buf]`, `0`) into a validated 24-byte user buffer. | `0` or `$FFFFFFFFFFFFFFFF` |
| `17` | `SYS_FB_BLIT` | `rdi = (x<<32)\|y`, `rsi = (w<<32)\|h`, `rdx = pixels`, `rcx = flags` | Validates `1 <= w,h <= 256`, screen bounds, and `VmmIsUserRange(pixels, w*h*4)`, blits `UInt32` ARGB pixels, and calls `FbPresent` if `flags & 1`. | `w * h` or `$FFFFFFFFFFFFFFFF` |
| `18` | `SYS_OPEN` | `rdi = path`, `rsi = len`, `rdx = flags` | Opens a VFS file (or creates on `SafiraFS v2` when `O_CREAT = 4`) into the calling task's FD table (`3..15`). | `fd` or `$FFFFFFFFFFFFFFFF` |
| `19` | `SYS_STAT` | `rdi = path`, `rsi = len`, `rdx = statBuf` | Writes `UserStat` (`nodeType: UInt32`, `writable: UInt32`, `size: UInt64`, 16 B) into a validated user buffer. | `0` or `$FFFFFFFFFFFFFFFF` |
| `20` | `SYS_WAITPID` | `rdi = childTid`, `rsi = exitOut` | Waits (rewinding `rip -= 2` with 1-tick sleep) until `childTid` finishes, writes its exit code, and reaps only that task. | `childTid` or `$FFFFFFFFFFFFFFFF` |
| `21` | `SYS_SPAWN` | `rdi = elf`, `rsi = elfLen`, `rdx = args`, `rcx = argsLen` | Loads and spawns an ELF64 binary from VFS with optional arguments in an isolated `CR3`. | `childTid` or `$FFFFFFFFFFFFFFFF` |
| `22` | `SYS_SBRK` | `rdi = inc` | Queries (`inc = 0`) or expands the process heap (`0x40020000..0x40038000`) by mapping 4 KB pages tracked for cleanup on exit. | Old break or `$FFFFFFFFFFFFFFFF` |
| `23` | `SYS_SYSINFO` | `rdi = infoAddr` | Writes 8 `UInt64` telemetry fields (`uptimeTicks`, `freeFrames`, `totalFrames`, `onlineCpus`, `activeTasks`, `coopSwitches`, `preemptSwitches`, `fpuSwitches`) to a validated 64 B user buffer. | `0` or `$FFFFFFFFFFFFFFFF` |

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

- **DelSafe userland programs (11 total ELF64 binaries packed into `build/initrd.tar`):**
  - `user/crt0.s` + `user/libuser.dels`: startup stub (`_start` -> `user_main` -> `SYS_EXIT`), wrappers for syscalls `1..23`, SSE/Float64 helpers, and user-mode `DelSafePanic`.
  - `fib.elf` (`user/fib.dels`): computes `fib(10) = 55`, checks `SysGetPid()` and `SysUptime()`, yields, prints `[FIB] DelSafe Ring 3 fib(10)=55 (pid/uptime ok).`, and returns `55`.
  - `shell_user.elf` (`user/shell_user.dels`): interactive Ring 3 shell written in DelSafe using `SysRead`/`SysWrite` (`help`, `pid`, `uptime`, `fib`, `exit`).
  - `pipe_prod.elf` / `pipe_cons.elf` (`user/pipe_prod.dels`, `user/pipe_cons.dels`): concurrent Ring 3 producer/consumer pair exercising `TASK_SLEEPING`, `TASK_BLOCKED`, and shared pipe `fd=3`.
  - `edit.elf` (`user/edit.dels`): full-screen Ring 3 visual editor (`Ctrl+S` save to `SafiraFS v2`, `Ctrl+Q`/`Esc` quit).
  - `delscc.elf` (`user/delscc.dels`): single-pass native Mini-DelSafe → x86_64 ELF64 compiler emitting machine code + 120 B header directly to `SafiraFS v2` (`compile demo.dels demo.elf`).
  - `gfx_demo.elf` (`user/gfx_demo.dels`): queries `SYS_FB_INFO` and blits a `32×32` tile via `SYS_FB_BLIT`.
  - `posix_demo.elf` (`user/posix_demo.dels`): exercises `SysSbrk`, `SysOpen`/`WriteFd`/`Stat`/`ReadFd`/`CloseFd`, and `SysSpawn`/`WaitPid` on `fib.elf`.
  - `fpu_demo.elf` (`user/fpu_demo.dels`): verifies IEEE 754 `3.25 + 1.50 = 4.75` and `xmm0` register isolation across concurrent yields (`FXSAVE`/`FXRSTOR`).
  - `top.elf` (`user/top.dels`): live Ring 3 system monitor displaying CPUs, tasks, RAM, uptime, and FPU switch count via `SYS_SYSINFO`.

---

## 3. Interactive Shell Commands (`safira>`)

The shell runs as a dedicated kernel task (`ShellTaskMain` in [`src/shell/shell.dels`](../src/shell/shell.dels)), reads characters from the IRQ-safe PS/2 keyboard queue and UART COM1 RX, supports Backspace editing, **16-entry command history (`Up`/`Down`)**, **200-line console scrollback (`PageUp`/`PageDown` or `Shift+Up`/`Shift+Down`)**, and performs *zero-copy* parsing via `Span<UInt8>`/`SubSpan` (`SHELL_LINE_MAX = 128` bytes).

| Command | Syntax | Description |
| :--- | :--- | :--- |
| `help` | `help` | Lists all commands supported by the kernel. |
| `mem` | `mem` | Displays free/used/total frames for **PMM (4 KB)**, used/free/blocks/base for **Heap**, and `cr3` + `mapped_pages` for **VMM**. |
| `tasks` | `tasks` | Shows current task ID, active count, switch counters, and state + ticks + `cpu` for every occupied TCB (`RUNNING`, `READY`, `SLEEPING`, `BLOCKED`, `FINISHED`). |
| `uptime` | `uptime` | Displays elapsed time since boot (`s.cs`) and total **100 Hz** PIT ticks. |
| `ls` | `ls` | Lists direct children of the current working directory (`[DIR]` prefix for directories). |
| `cat` | `cat <file>` | Reads and prints a VFS file (or stdin when piped) in 64 B chunks. Supports `\|` and `>`. |
| `pwd` | `pwd` | Prints the current working directory. |
| `cd` | `cd <dir>` | Changes the current working directory (supports `/`, `.`, `..`, relative paths). |
| `mkdir` | `mkdir <dir>` | Creates a subdirectory on persistent `SafiraFS v2`. |
| `mv` | `mv <old> <new>` | Renames or moves a file or directory on persistent `SafiraFS v2`. |
| `wc` | `wc [file]` | Counts lines, words, and bytes from a file or piped stdin (`cmd \| wc` or `cmd \| wc > out.txt`). |
| `user` | `user` | Runs the embedded Ring 3 demo task (`SyscallSpawnUserDemo`) and reports its exit code and syscall count. |
| `exec` | `exec <elf> [args]` | Loads and runs an ELF64 binary from VFS in Ring 3, optionally passing arguments (`SYS_GET_ARGS`). |
| `execbg` | `execbg <elf> [args]` | Spawns an ELF64 binary from VFS in the background without blocking the shell. |
| `edit` | `edit <file>` | Opens a file in the full-screen Ring 3 editor (`user/edit.dels` -> `edit.elf`, `Ctrl+S` save, `Ctrl+Q` quit). |
| `compile` | `compile <src.dels> [out.elf]` | Compiles Mini-DelSafe source directly to native x86_64 ELF64 via `delscc.elf` (default output: `out.elf`; try `compile demo.dels demo.elf`). |
| `write` | `write <file> <text>` | Creates or overwrites a file on persistent DiskFS (`SAFF`, backed by `build/disk.img`). |
| `rm` | `rm <file>` | Removes a writable file from persistent DiskFS (refuses read-only TarFS entries). |
| `lspci` | `lspci` | Lists PCI Bus 0 devices with vendor/device IDs and class/subclass. |
| `virtio` | `virtio` | Displays VirtIO-Blk DMA status/stats, VirtIO-Net & AHCI/SATA probe results, and FPU/SSE `FXSAVE`/`FXRSTOR` switch count. |
| `netinfo` | `netinfo` | Displays E1000 MAC address, IPv4 (`10.0.2.15`), gateway (`10.0.2.2`), and TX/RX packet counts. |
| `ping` | `ping <ip>` | Sends 3 ICMP Echo requests (defaults to `10.0.2.2`) and reports replies and RTT in ms. |
| `nslookup` | `nslookup <host>` | Resolves a domain name to IPv4 via DNS (`10.0.2.3:53`) over UDP. |
| `httpget` | `httpget <host> [path]` | Sends an HTTP/1.0 GET request over TCP port 80 (default path: `/`) and prints the first 512 bytes. |
| `cpuinfo` | `cpuinfo` | Displays ACPI RSDP/RSDT/MADT addresses, Local APIC/IOAPIC routing info, online SMP cores, and per-CPU LAPIC ticks, IPIs, and scheduler runs. |
| `stress` | `stress` | Spawns 2 SMP worker tasks (`TaskSpawnSmp`) across online CPU cores and reports execution CPU and scheduler counts. |
| `fbinfo` | `fbinfo` | Displays Bochs VBE linear framebuffer address, `640x480x32` mode, pitch, 8x16 font status, back buffer address, and double-buffering state. |
| `gui` | `gui` | Launches Safira v3.0 Desktop (Terminal, DelSafe IDE, File Manager, Trash `/trash`, Control Panel with live themes & `800x600x32`, Monitor, About, Start Menu power controls, `_`/`[]`/`X`). |
| `mouse` | `mouse` | Displays PS/2 mouse presence, X/Y cursor coordinates, button mask, and decoded packet count. |
| `clear` | `clear` | Clears the console (linear framebuffer or VGA `80x25` fallback). |
| `test` | `test` | Runs a live allocate, volatile R/W, and free check against PMM (1x 4 KB frame) and Heap (128 B). |
| `reboot` | `reboot` | Reboots the virtual machine by pulsing `0xFE` to the 8042 keyboard controller (`0x64`). |
| `shutdown` | `shutdown` / `poweroff` | Powers off the virtual machine via ACPI S5 (FADT `PM1a_CNT_BLK`, QEMU `0x0604`, Bochs `0xB004`, VirtualBox `0x4004`). |

### Sample Session
```text
safira> cpuinfo
ACPI      : rsdp=... | rsdt=... | madt=...
APIC      : enabled=yes | lapic=0x00000000FEE00000 | bsp_id=0
IOAPIC    : addr=0x00000000FEC00000 | max_redir=24 | routed=yes
SMP       : acpi_cpus=2 | online=2 | spinlock_cnt=2000
CPU0      : apic_id=0 | lapic_ticks=... | ipis=0 | sched=...
CPU1      : apic_id=1 | lapic_ticks=... | ipis=1 | sched=...
safira> virtio
VirtIO-Blk: present=yes | io=0x000000000000C000 | qsize=128 | sectors=128 | dma_ops=2
VirtIO-Net: present=no | AHCI=no
FPU / SSE : ready=yes | fxsave_switches=...
safira> mkdir notes
safira> cat version.txt > notes/ver.txt
safira> cat notes/ver.txt | wc
1 1 20
safira> compile demo.dels demo.elf
safira> exec top.elf
[TOP] Safira v2.0 | CPUs=2 | Tasks=2 | RAM=.../... KB | Uptime=...s | FPU_sw=...
safira> gui
safira> shutdown
Shutting down system via ACPI S5...
```
