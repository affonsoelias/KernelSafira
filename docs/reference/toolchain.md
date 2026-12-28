# Native Toolchain, `.svc` Services & `spkg` Reference

One of **Kernel Safira's** defining features is its completely self-hosted **Ring 3 toolchain**: you can write **DelSafe** and **Intel x86_64 Assembly**, compile/assemble to relocatable **`.sobj`** objects, link them into **ELF64** executables, package them with **`spkg`**, and supervise them as background daemons with **`safirad` / `svcctl`** — all inside QEMU without GCC, Clang, or Free Pascal.

---

## 1. `delscc.elf` v3 — Native DelSafe `v0.7.0` Compiler

Source: [`user/delscc.dels`](../../user/delscc.dels) · Shell shortcut: `compile <src.dels> [out.elf|out.sobj]`

### Design & Limits
- **Single-pass compiler** emitting raw x86_64 machine code directly into a 120-byte ELF64 executable (base `0x40000000`) or a relocatable `.sobj` object file.
- **Strict DelSafe `v0.7.0` syntax:** programs must use `module <name>;` ... `program Main; begin ... end <name>.` (no toy dialects).
- **Capacity:** `24 KB` (`24,576 B`) max source buffer (`SRC_MAX_BYTES`) and `32 KB` (`32,768 B`) max emitted output (`OUT_MAX_BYTES`).
- **Interoperability:** supports `extern asm "<sym>"`, `export extern c`, and inline `asm ... end asm;` blocks.

### Key Builtins Available to Ring 3 `delscc` Apps
- **Console / Process:** `Print`, `PrintDec`, `PrintLn`, `Exit`, `GetArgs`, `Spawn`, `WaitPid` (supports `WNOHANG = 0x80000000`).
- **VFS / Files:** `FileRead`, `FileWrite`, `ReadDir`, `MkDir`, `Unlink`, `Rename`.
- **GUI / Input / Audio:** `FbDraw`, `MouseState`, `KeyPoll`, `AudioPlay`, `Beep`, `Time`.
- **Networking / Security / Debug:** `FwCtl`, `NetDns`, `NetPing`, `NetTcp`, `DebugCtl` (`SYS_DEBUG = 40`), `TcpListen` (`41`), `TcpSock` (`42`), `NetSniff` (`43`), `NetCraft` (`44`).

> **Syntax Tip:** When writing `delscc.elf` code in `initrd/*.dels`, note that `else` immediately followed by `if` is parsed as an `else if` chain sharing a single `end if;` (just like full DelSafe).

---

## 2. `sasm.elf`, `slink.elf` & `.sobj` Cross-Language Linking

- **`sasm.elf`** ([`user/sasm.dels`](../../user/sasm.dels)): 2-pass Intel-syntax x86_64 assembler emitting standalone ELF64 binaries or relocatable `.sobj` object files (`global` / `extern` symbols).
- **`slink.elf`** ([`user/slink.dels`](../../user/slink.dels)): links one or more `.sobj` files into a single runnable Ring 3 ELF64, resolving bidirectional calls between DelSafe and Assembly.
- **`.sobj` magic bytes:** `'S', 'O', 'B', 'J'` (detected automatically by `VfsDetectMagic` and displayed with the `[OBJ]` badge in File Manager).

### Verified Bidirectional Example ([`initrd/mix.dels`](../../initrd/mix.dels) + [`initrd/math.s`](../../initrd/math.s))

**`mix.dels` (calls ASM `SomaEChama` and exports `DobroDelSafe`):**
```pascal
module mix;

extern asm "SomaEChama" function SomaEChama(a: Int64; b: Int64) return Int64;

export extern c function DobroDelSafe(x: Int64) return Int64 is
begin
    return x * 2;
end DobroDelSafe;

var
    res: Int64;

program Main;
begin
    res := SomaEChama(10, 11);
    Print("[MIX] SomaEChama(10,11)=");
    PrintDec(res);
    PrintLn("");
    Exit(res);
end mix.
```

**`math.s` (receives stack arguments, calls back into DelSafe):**
```gas
global SomaEChama
extern DobroDelSafe

SomaEChama:
    push rbp
    mov rbp, rsp
    mov rax, [rbp + 16]   ; second arg (b)
    add rax, [rbp + 24]   ; first arg (a)
    push rax
    call DobroDelSafe     ; call exported DelSafe function!
    add rsp, 8
    pop rbp
    ret
```

**Build & run inside Safira:**
```text
safira> compile mix.dels mix.sobj
safira> sasm math.s math.sobj
safira> slink mix.sobj math.sobj mix.elf
safira> exec mix.elf
[MIX] SomaEChama(10,11)=42
```

---

## 3. Service Manager: `safirad.elf`, `svcctl.elf` & `.svc` Units

Sources: [`initrd/safirad.dels`](../../initrd/safirad.dels) · [`initrd/svcctl.dels`](../../initrd/svcctl.dels)

A lightweight `systemd`-inspired supervisor that reads declarative `.svc` unit files, launches them in dependency order, monitors them via **non-blocking `SYS_WAITPID(WNOHANG)`**, persists state to `sys/services/state.db`, and logs lifecycle events to `sys/service.log`.

### `.svc` Unit File Schema
| Key | Values | Purpose |
| :--- | :--- | :--- |
| `name=` | string | Logical service name |
| `exec=` | VFS path | Executable path (e.g., `bin/safira_httpd.elf`) |
| `args=` | string | Optional CLI arguments passed via `SYS_GET_ARGS` |
| `autostart=` | `1` \| `0` | Whether `--boot` starts this service automatically |
| `restart=` | `always` \| `on-failure` | Restart policy when `--tick` detects exit |
| `depends=` | unit name or empty | Dependency started before this service |

**Example ([`initrd/httpd.svc`](../../initrd/httpd.svc)):**
```ini
name=httpd
exec=bin/safira_httpd.elf
args=--lab
autostart=1
restart=on-failure
depends=
```

### Built-In `.svc` Units (`initrd/`)
| Unit File | Binary | Args | Restart | Depends |
| :--- | :--- | :--- | :--- | :--- |
| `heartbeat.svc` | `bin/heartbeat.elf` | — | `always` | — |
| `crash_svc.svc` | `bin/heartbeat.elf` | `crash` | `on-failure` | `heartbeat` |
| `httpd.svc` | `bin/safira_httpd.elf` | `--lab` | `on-failure` | — |
| `maild.svc` | `bin/safira_maild.elf` | — | `on-failure` | — |
| `honeypot.svc` | `bin/honeypot.elf` | — | `always` | — |
| `ids.svc` | `bin/safira_ids.elf` | `--daemon --ban` | `always` | — |

### Common Commands
```text
safira> svcctl boot
safira> svcctl list
safira> svcctl status httpd
safira> svcctl tick
safira> svcctl restart ids
safira> svcctl logs
safira> svcctl stop-all
```

---

## 4. `spkg.elf` — `pacman`-Style Package Manager

Source: [`initrd/spkg.dels`](../../initrd/spkg.dels) · Catalog: [`initrd/repo.db`](../../initrd/repo.db) (`23` packages, `1,925 B` / `DB_CAP = 2048`)

### Flags & Usage
| Flag | Action |
| :--- | :--- |
| `spkg -Sy [host]` | Syncs package catalog locally or over HTTP |
| `spkg -Ss <query>` | Searches packages by name or description |
| `spkg -S <pkg>` | Resolves `depends=` (2-step), invokes `delscc.elf`, installs to `bin/` |
| `spkg -Q` / `-Qi <pkg>` | Lists installed packages or inspects metadata |
| `spkg -V` | Streaming 1 KB-chunk **FNV-1a 32-bit** integrity check |
| `spkg -R <pkg>` | Removes package (blocked if another installed package depends on it) |

### `repo.db` Pipe-Delimited Record Format
```text
<name>|<version>|<source.dels>|<bin/output.elf>|<depends or ->|<description>
```
Example: `demo|1.0.0|vfs_demo.dels|bin/demo.elf|calc|VFS demo package (depends on calc)`

See the complete 23-package catalog in [Shell, Apps & Packages Reference](shell-and-apps.md#4-spkg-package-catalog-initrdrepodb--23-packages).
