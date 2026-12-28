# Syscall ABI Reference (`int 0x80`, Syscalls `1..44`)

This document is the single source of truth for the **User Mode (Ring 3) <-> Kernel (Ring 0)** interface in **Kernel Safira `v6.1.0`**.

---

## 1. Calling Convention

- **IDT vector:** `0x80` (`128`), flags `0xEE` (`Present`, `Interrupt Gate`, **`DPL=3`**) in [`src/arch/idt.dels`](../../src/arch/idt.dels).
- **Registers:**
  - `rax`: syscall number (and **return value** on exit back to Ring 3)
  - `rdi`: argument 0 (`a0`)
  - `rsi`: argument 1 (`a1`)
  - `rdx`: argument 2 (`a2`)
  - `rcx`: argument 3 (`a3`)
- **Generic error value:** `0xFFFFFFFFFFFFFFFF` (`-1` as unsigned 64-bit).
- **Dispatcher:** [`src/sched/syscall.dels`](../../src/sched/syscall.dels) (`SyscallDispatch`).
- **Pointer safety:** every user buffer pointer is validated with `VmmIsUserRange(addr, len)` ([`src/mm/vmm.dels`](../../src/mm/vmm.dels)), guaranteeing every touched page has `VMM_PRESENT` and `VMM_USER`. Passing kernel pointers below `0x40000000` or unmapped addresses immediately returns `0xFFFFFFFFFFFFFFFF`.

---

## 2. Complete Syscall Table (`1..44`)

| `rax` | Constant | Arguments | Behavior | Return (`rax`) |
| :--- | :--- | :--- | :--- | :--- |
| `1` | `SYS_WRITE` | `rdi=buf`, `rsi=len` | Writes `1..256` bytes to console & COM1 (`\n` -> `\r\n` on serial). | `len` or `-1` |
| `2` | `SYS_YIELD` | — | Voluntarily yields CPU (`SchedOnYield`). | `0` |
| `3` | `SYS_EXIT` | `rdi=exitCode` | Calls `TcpCloseByOwner`, marks `TASK_FINISHED`, yields. | Does not return |
| `4` | `SYS_GETPID` | — | Calls `SchedGetCurrentId()`. | Current task ID |
| `5` | `SYS_UPTIME` | — | Reads `PitGetTicks()`. | PIT ticks (100 Hz) |
| `6` | `SYS_READ` | `rdi=buf`, `rsi=maxLen` | Non-blocking drain (`1..256` B) from keyboard/serial. | Bytes read or `-1` |
| `7` | `SYS_SLEEP` | `rdi=ms` | Sleeps in `TASK_SLEEPING` for `(ms + 9) / 10` ticks. | `0` |
| `8` | `SYS_PIPE` | `rdi=requestedFd` | Allocates (`0`) or attaches (`3..10`) a 256 B pipe. | Pipe `fd` or `-1` |
| `9` | `SYS_READ_FD` | `rdi=fd`, `rsi=buf`, `rdx=maxLen` | Reads pipe/file; blocks (`rip -= 2`) on empty open pipe. | Bytes read (`0` EOF) or `-1` |
| `10` | `SYS_WRITE_FD` | `rdi=fd`, `rsi=buf`, `rdx=len` | Writes pipe/file; blocks (`rip -= 2`) on full pipe. | Bytes written or `-1` |
| `11` | `SYS_CLOSE_FD` | `rdi=fd` | Closes FD/pipe and wakes waiting tasks. | `0` or `-1` |
| `12` | `SYS_GET_ARGS` | `rdi=buf`, `rsi=maxLen` | Copies up to `128` B of CLI arguments. | Bytes copied or `-1` |
| `13` | `SYS_FILE_READ` | `rdi=name`, `rsi=nLen`, `rdx=dst`, `rcx=maxLen` | Reads up to `32,768` B from VFS (`TarFS`/`SafiraFS`). | Bytes read or `-1` |
| `14` | `SYS_FILE_WRITE` | `rdi=name`, `rsi=nLen`, `rdx=src`, `rcx=len` | Creates/overwrites up to `32,768` B on `SafiraFS v2`. | Bytes written or `-1` |
| `15` | `SYS_CONSOLE_CTRL` | `rdi=op`, `rsi=a1`, `rdx=a2` | `0=clear`, `1=move(x,y)`, `2=color(fg,bg)`, `3=size`, `4=char`, `5=screen-only`. | Result or `-1` |
| `16` | `SYS_FB_INFO` | `rdi=infoAddr` | Writes 24 B (`width, height, bpp, pitch, flags, 0` as `UInt32`). | `0` or `-1` |
| `17` | `SYS_FB_BLIT` | `rdi=(x<<32)\|y`, `rsi=(w<<32)\|h`, `rdx=pixels`, `rcx=flags` | Blits `1..256` px ARGB rect; `flags & 1` calls `FbPresent`. | `w * h` or `-1` |
| `18` | `SYS_OPEN` | `rdi=path`, `rsi=len`, `rdx=flags` | Opens file (`O_CREAT=4`) into task FD table (`3..15`). | `fd` or `-1` |
| `19` | `SYS_STAT` | `rdi=path`, `rsi=len`, `rdx=statBuf` | Writes 16 B `UserStat` (`nodeType:u32, writable:u32, size:u64`). | `0` or `-1` |
| `20` | `SYS_WAITPID` | `rdi=tid \| WNOHANG`, `rsi=exitOut` | Waits & reaps `tid`. Set bit 31 (`WNOHANG = 0x80000000`) to poll non-blocking. | `tid`, `0` (`WNOHANG`), or `-1` |
| `21` | `SYS_SPAWN` | `rdi=elf`, `rsi=elfLen`, `rdx=args`, `rcx=argsLen` | Spawns ELF64 binary in isolated `CR3`. | `childTid` or `-1` |
| `22` | `SYS_SBRK` | `rdi=inc` | Queries (`0`) or grows process heap (`0x40020000..0x40038000`). | Old break or `-1` |
| `23` | `SYS_SYSINFO` | `rdi=infoAddr` | Writes 64 B telemetry (`uptime, freeFrames, totalFrames, onlineCpus, activeTasks, coopSw, preemptSw, fpuSw`). | `0` or `-1` |
| `24` | `SYS_TIME` | `rdi=dtAddr` | Writes 8 B `RtcDateTime` (`year:u16, month, day, hour, min, sec, weekday:u8`). | `0` or `-1` |
| `25` | `SYS_BEEP` | `rdi=freqHz`, `rsi=ms` | Plays IRQ-driven PC Speaker tone (`0` silences). | `0` or `-1` |
| `26` | `SYS_READDIR` | `rdi=idx`, `rsi=outAddr` | Writes 80 B `UserDirEntry` (`nodeType, writable, size, name[64]`). | `1`, `0` (end), or `-1` |
| `27` | `SYS_UNLINK` | `rdi=path`, `rsi=len` | Removes writable file or empty directory. | `0` or `-1` |
| `28` | `SYS_RENAME` | `rdi=old`, `rsi=oLen`, `rdx=new`, `rcx=nLen` | Renames/moves writable file or directory. | `0` or `-1` |
| `29` | `SYS_MKDIR` | `rdi=path`, `rsi=len` | Creates directory on `SafiraFS v2`. | `0` or `-1` |
| `30` | `SYS_FW_CTL` | `rdi=op`, `rsi=a1`, `rdx=a2` | Controls kernel firewall (`stats`, `enable`, `default_deny`, `add`/`del`/`clear`/`get`, `get_log`). | Op result or `-1` |
| `31` | `SYS_NET_DNS` | `rdi=host`, `rsi=len`, `rdx=outIp` | Resolves domain name via UDP DNS (`10.0.2.3:53`). | `0` or `-1` |
| `32` | `SYS_NET_PING` | `rdi=packedIpBE`, `rsi=timeoutMs` | Sends ICMP Echo through firewall & network stack. | RTT ms or `-1` |
| `33` | `SYS_NET_TCP` | `rdi=req`, `rsi=dst`, `rdx=maxLen`, `rcx=timeout` | HTTP/1.0 GET request over TCP port 80. | Bytes read or `-1` |
| `34` | `SYS_MOUSE_STATE` | `rdi=outAddr` | Writes 16 B `UserMouseState` (`x, y, buttons, present`). | `0` or `-1` |
| `35` | `SYS_FB_DRAW` | `rdi=op`, `rsi=a1`, `rdx=a2`, `rcx=a3` | Framebuffer SDK (`clear`, `rect`, `border`, `text`, `present`, `exit_gfx`). | `0` or `-1` |
| `36` | `SYS_KEY_POLL` | — | Non-blocking poll of keyboard/serial queue. | Key code or `0` |
| `37` | `SYS_AUDIO_PLAY` | `rdi=srcAddr`, `rsi=lenOrZero` | Plays PCM `.wav` (`len=0`: VFS path; `44..32768`: buffer; `src=0`: stop) via AC97 DMA. | `0` or `-1` |
| `38` | `SYS_PROC_LIST` | `rdi=slot`, `rsi=outAddr` | Writes 24 B `UserProcInfo` (`id, state, isUser, lastCpu, ticksRun`) for slot `0..15`. | `1`, `0` (end), or `-1` |
| `39` | `SYS_KILL` | `rdi=taskId` | Calls `TcpCloseByOwner`, marks Ring 3 task terminated (`exitCode = -9`). | `0` or `-1` |
| `40` | `SYS_DEBUG` | `rdi=op`, `rsi=a1`, `rdx=a2`, `rcx=a3` | Ring 3 `#BP`/`#DB` debugger control (details below). | Op-specific or `-1` |
| `41` | `SYS_TCP_LISTEN` | `rdi=port` | Allocates passive listening TCP socket owned by current TID. | `sid` or `-1` |
| `42` | `SYS_TCP_SOCK` | `rdi=op`, `rsi=a1`, `rdx=a2`, `rcx=a3` | TCP socket operations (details below). | Op-specific or `-1` |
| `43` | `SYS_NET_SNIFF` | `rdi=op`, `rsi=idx`, `rdx=out48BPtr` | Reads/clears 32-entry firewall packet capture ring (details below). | Op-specific or `-1` |
| `44` | `SYS_NET_CRAFT` | `rdi=proto`, `rsi=packedIpBE`, `rdx=a2`, `rcx=a3` | Custom-TTL ICMP ping or TCP port probe (details below). | `1`, `0`, or `-1` |

---

## 3. Detailed Specs for Phase 45–46 Syscalls (`40..44`)

### `40` — `SYS_DEBUG(op, a1, a2, a3)`
Enables Ring 3 debuggers (`safira_dbg.elf`) to spawn, stop, inspect, patch software breakpoints (`INT 3` / `0xCC`, max `4` per task), and single-step (`RFLAGS.TF`) another Ring 3 process.

| `op` (`rdi`) | Constant | Arguments (`rsi`, `rdx`, `rcx`) | Return (`rax`) |
| :--- | :--- | :--- | :--- |
| `0` | `DBG_OP_SPAWN_STOPPED` | `a1=elfPathPtr`, `a2=elfLen (1..47)`, `a3=argsCStrPtr (or 0)` | Child `tid` parked in `TASK_STOPPED`, or `-1` |
| `1` | `DBG_OP_GET_REGS` | `a1=tid`, `a2=outRegs128BPtr` | `0` (writes `16 x UInt64`), or `-1` |
| `2` | `DBG_OP_SET_BP` | `a1=tid`, `a2=vaddr` | Breakpoint slot (`0..3`), or `-1` |
| `3` | `DBG_OP_CLEAR_BP` | `a1=tid`, `a2=vaddr` | `0` or `-1` |
| `4` | `DBG_OP_STEP` | `a1=tid` | `0` (resumes with `RFLAGS.TF = 1`), or `-1` |
| `5` | `DBG_OP_CONT` | `a1=tid` | `0` (resumes execution), or `-1` |
| `6` | `DBG_OP_WAIT` | `a1=tid`, `a2=exitCodePtr (Int32, or 0)` | `0` running, `1` `#DB`, `3` `#BP`, `2` exited (writes exit code & reaps), `-1` invalid |
| `7` | `DBG_OP_PEEK_BYTE` | `a1=tid`, `a2=vaddr` | Byte value (`0..255`), or `-1` |

**`outRegs128BPtr` Layout (`16 × UInt64 = 128 B`):**
`[0]=rip`, `[1]=rsp`, `[2]=rbp`, `[3]=rflags`, `[4]=rax`, `[5]=rbx`, `[6]=rcx`, `[7]=rdx`, `[8]=rsi`, `[9]=rdi`, `[10]=r8`, `[11]=r9`, `[12]=r10`, `[13]=r11`, `[14]=r12`, `[15]=stopVec`.

---

### `41` — `SYS_TCP_LISTEN(port)`
Opens a passive listening socket in the 12-slot kernel TCP table (`TCP_MAX_SOCKS = 12`) and binds `ownerTid = SchedGetCurrentId()`. Returns `sid` (`>= 0`) or `0xFFFFFFFFFFFFFFFF`. Closed automatically on `SYS_EXIT`/`SYS_KILL`.

---

### `42` — `SYS_TCP_SOCK(op, a1, a2, a3)`
Manages active and accepted TCP connections (both `127.0.0.1` loopback and real E1000 wire traffic). Uses a 1408-byte stack buffer for `-smp 2` safety.

| `op` (`rdi`) | Operation | Arguments (`rsi`, `rdx`, `rcx`) | Return (`rax`) |
| :--- | :--- | :--- | :--- |
| `0` | `Accept` | `a1=listenSid` | `clientSid` (`> 0`), `0` if none pending, `-1` error |
| `1` | `Connect` | `a1=packedIpBE`, `a2=port (UInt16)`, `a3=timeoutTicks` | `sid` (`> 0`), or `-1` |
| `2` | `Send` | `a1=sid`, `a2=bufPtr`, `a3=len (0..1400)` | Bytes sent, or `-1` |
| `3` | `Recv` | `a1=sid`, `a2=bufPtr`, `a3=maxLen (1..1400)` | Bytes read (`0` none), `0xFFFFFFFFFFFFFFFE` (`-2`) EOF/closed, `-1` error |
| `4` | `Close` | `a1=sid` | `0` or `-1` |

---

### `43` — `SYS_NET_SNIFF(op, idx, out48BPtr)`
Exposes the firewall's 32-entry packet capture ring (`FW_CAP_MAX = 32`, including loopback SYN probes for IDS visibility).

| `op` (`rdi`) | Operation | Arguments (`rsi`, `rdx`) | Return (`rax`) |
| :--- | :--- | :--- | :--- |
| `0` | `Count` | — | Number of captured packets (`0..32`) |
| `1` | `Get` | `idx`, `out48BPtr` | `1` if copied, `0` if out of range, `-1` invalid pointer |
| `2` | `Clear` | — | `0` |

**`FwPktCapture` Packed Layout (`48 B`, [`src/net/firewall.dels`](../../src/net/firewall.dels)):**

| Offset | Size | Field | Type | Description |
| :--- | :--- | :--- | :--- | :--- |
| `0` | `1` | `dir` | `UInt8` | `1=IN`, `2=OUT`, `3=FWD` |
| `1` | `1` | `proto` | `UInt8` | `1=ICMP`, `6=TCP`, `17=UDP` |
| `2` | `1` | `flags` | `UInt8` | TCP flags / metadata |
| `3` | `1` | `ttl` | `UInt8` | IPv4 TTL |
| `4` | `4` | `srcIp0..3` | `UInt8[4]` | Source IPv4 bytes |
| `8` | `4` | `dstIp0..3` | `UInt8[4]` | Destination IPv4 bytes |
| `12` | `2` | `srcPort` | `UInt16` | Source L4 port |
| `14` | `2` | `dstPort` | `UInt16` | Destination L4 port |
| `16` | `2` | `payloadLen` | `UInt16` | Full payload length |
| `18` | `2` | `capLen` | `UInt16` | Captured preview length |
| `20` | `4` | `tick` | `UInt32` | PIT tick timestamp |
| `24` | `24` | `preview` | `UInt8[24]` | First 24 bytes of payload |

---

### `44` — `SYS_NET_CRAFT(proto, packedIpBE, a2, a3)`
Dispatches crafted L3/L4 probes with safe IRQ polling.

| `proto` (`rdi`) | Probe | Arguments (`rsi`, `rdx`, `rcx`) | Return (`rax`) |
| :--- | :--- | :--- | :--- |
| `1` | ICMP Echo (custom TTL) | `packedIpBE`, `a2=ttl (UInt8)`, `a3=seq (UInt16)` | `1` reply received, `0` timeout |
| `6` | TCP Port Probe | `packedIpBE`, `a2=dstPort (UInt16)` | `1` open, `0` closed/timeout |
| other | Unsupported | — | `0xFFFFFFFFFFFFFFFF` |

---

## 4. Built-in `user/hello.s` Lifecycle Example

[`user/hello.s`](../../user/hello.s) (linked at `0x40000000` by [`user/user.ld`](../../user/user.ld)) illustrates a minimal Ring 3 ELF64 program:
1. Verifies `user_bss_var == 0` (guaranteed `.bss` zeroing by `elf64.dels`).
2. Calls `SYS_GETPID` (`rax = 4`), `SYS_WRITE` (`rax = 1`), `SYS_YIELD` (`rax = 2`), `SYS_WRITE` again.
3. Calls `SYS_EXIT(77)` (`rax = 3`, `rdi = 77`).

```text
[ELF64] Hello from hello.elf loaded from TarFS in Ring 3!
[ELF64] Resumed after sys_yield and exiting with code 77.
```

---

**See also:** [Shell, Apps & Packages Reference](shell-and-apps.md) · [Native Toolchain & Services](toolchain.md) · [Architecture Overview](../architecture/overview.md)
