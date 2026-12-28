# Hands-On Experiments & Study Guide (14 Labs)

The best way to learn Operating Systems and systems security is to **change the code, run it in QEMU, and inspect what happens**. Below are **14 guided experiments** covering everything from framebuffer MMIO to reverse engineering, cryptography, SOC defense, FHS layout, the **Security Suite (`SecLab`)**, and magic-byte forensics on **Kernel Safira `v6.3.0`**.

> **Tip:** `.\scripts\run.ps1 -Test` (or `./scripts/run.sh --test`) compares COM1 serial output against [`tests/expected_serial.log`](../../tests/expected_serial.log). Use interactive mode while experimenting, and revert test-checked values before running regression tests.

---

## Experiment 1: Customize Framebuffer & VGA Console Colors

**Goal:** practice safe MMIO writes (`VolatileWrite`) against [`src/drivers/fb.dels`](../../src/drivers/fb.dels) and [`src/drivers/console.dels`](../../src/drivers/console.dels).

1. Edit `FB_BG_SAPPHIRE`, `FB_HEADER_BG`, or `FB_ACCENT_CYAN` in `src/drivers/fb.dels` (and optionally `ConsoleInit` in `src/drivers/console.dels`).
2. Rebuild and run:
   ```powershell
   .\scripts\build.ps1
   .\scripts\run.ps1
   ```
3. Repeat with `-Backend c` and verify identical visual output on both backends.

---

## Experiment 2: Add a New Command to the Interactive Shell (`safira>`)

**Goal:** practice zero-copy `Span<UInt8>` parsing inside [`src/shell/shell.dels`](../../src/shell/shell.dels).

1. Add `CMD_HELLO = 61;` in `implementation`.
2. Match it in `ShellMatchCommandId`:
   ```pascal
   else if ShellSpanEqualsCStr(cmdTok, "hello") then
       return CMD_HELLO;
   ```
3. Add `ShellCmdHello`, invoke it in `ShellExecuteLine`, and list `hello` in `ShellCmdHelp`.
4. Rebuild, boot, and run `hello` at `safira>`.

---

## Experiment 3: Add a File to InitRD (TarFS)

**Goal:** see Multiboot `-initrd` and **POSIX USTAR TarFS** end-to-end.

1. Create a short ASCII file `initrd/study_note.txt`.
2. Rebuild (`scripts/build.ps1` or `build.sh` packs `initrd/` automatically into `/bin`, `/etc`, `/media`, and `/src`) and run `ls etc` and `cat study_note.txt` (bare names resolve via the VFS search path!).
3. **Warning:** do not change the `"safira-0.8"` prefix in [`initrd/version.txt`](../../initrd/version.txt); `RunVfsSelfTests` asserts it at boot.

---

## Experiment 4: Modify and Run an ELF64 Program in Ring 3

**Goal:** test privilege isolation and `int 0x80` syscalls with [`user/hello.s`](../../user/hello.s).

1. Edit `msg_hello` or change `SYS_EXIT` (`mov eax, 3; mov edi, 42; int 0x80`).
2. **Bonus:** insert a privileged instruction like `cli` inside `_start` and watch the `#GP` handler catch the Ring 3 violation!
3. Run `exec hello.elf` in QEMU. Restore exit code `77` before running `-Test`.

---

## Experiment 5: Compare Pascal vs. C99 Binaries with `objdump`

**Goal:** inspect how the **exact same `.dels` source** compiles under `ppcx64` and `clang`.

```powershell
.\scripts\build.ps1 -Backend pascal
Get-Item .\build\kernel.elf | Select-Object Name, Length
& "C:\msys64\ucrt64\bin\x86_64-elf-objdump.exe" -h .\build\kernel64.elf

.\scripts\build.ps1 -Backend c
Get-Item .\build\kernel.elf | Select-Object Name, Length
& "C:\msys64\ucrt64\bin\x86_64-elf-objdump.exe" -t .\build\kernel64.elf |
    Select-String "_start|kmain|IsrDispatch|DelSafePanic"
```

Compare `generated/*.pas` and `generated_c/*.{h,c}` side by side.

---

## Experiment 6: Modify a DelSafe Ring 3 App (`user/fib.dels`)

1. Open [`user/fib.dels`](../../user/fib.dels) and [`user/libuser.dels`](../../user/libuser.dels).
2. Change the loop limit from `10` to `12` (`fib(12)=144`) or add `SysSleep(100);`.
3. Rebuild and run `exec fib.elf` (or try `exec shell_user.elf`). Restore `fib(10)` before `-Test`.

---

## Experiment 7: SMP, Persistent `SafiraFS v2` & Live ICMP `ping`

```text
safira> cpuinfo
safira> fbinfo
safira> lspci
safira> write hello.txt SAFIRA_PERSISTS
safira> netinfo
safira> ping 10.0.2.2
safira> reboot
```
After reboot, run `cat hello.txt` — it survived because `SafiraFS v2` flushed to `build/disk.img` via ATA PIO.

---

## Experiment 8: Self-Hosted Compilation (`edit` -> `compile` -> `exec`) & `.sobj` Linking

```text
safira> edit demo.dels
safira> compile demo.dels demo.elf
safira> exec demo.elf

safira> compile mix.dels mix.sobj
safira> sasm math.s math.sobj
safira> slink mix.sobj math.sobj mix.elf
safira> exec mix.elf
```
See [Native Toolchain & Services](../reference/toolchain.md) for the bidirectional DelSafe <-> ASM code walkthrough.

---

## Experiment 9: Double-Buffered GUI, Pipelines & `top.elf`

```text
safira> mkdir notes
safira> cat version.txt > notes/ver.txt
safira> cat notes/ver.txt | wc
safira> virtio
safira> exec top.elf
safira> mouse
safira> gui
```
Inside `gui`, drag windows, press `Tab` to focus, open Terminal, IDE, or Files, and press `Esc`/`Ctrl+Q` to exit.

---

## Experiment 10: Real Internet (`nslookup` / `httpget`), SMP `stress` & ACPI S5

```text
safira> nslookup example.com
safira> httpget example.com /
safira> stress
safira> cpuinfo
safira> shutdown
```

---

## Experiment 11: Reverse Engineering `crackme1` & `crackme2` with `cutter` & `dbg`

**Goal:** practice static and dynamic binary analysis directly inside Kernel Safira.

```text
safira> compile crackme1.dels crackme1.elf
safira> cutter info crackme1.elf
safira> cutter strings crackme1.elf
safira> cutter entropy crackme1.elf
safira> cutter disasm crackme1.elf
```
1. Locate the plaintext key (`"SAFIRA_KEY_44"`) in `strings` output.
2. Repeat with `crackme2.dels` (which hides `"REX44"` via XOR `0x5A` so `strings` won't reveal it directly).
3. Attach the dynamic debugger (`INT 3` / single-step):
   ```text
   safira> dbg --demo
   safira> dbg crackme1.elf
   dbg> regs
   dbg> bp 0x40000010
   dbg> step
   dbg> peek 0x40000000
   dbg> cont
   ```

---

## Experiment 12: Applied Cryptography (`shash`) & `plain` vs. `sha256` Database (`safira_db`)

**Goal:** compare plaintext vs. salted SHA-256 credential storage and test stream ciphers.

```text
safira> shash sha256 safira
safira> shash salt safira r4nd0m
safira> shash chacha20 hello
safira> db init
safira> db mode sha256
safira> db useradd alice s3cr3t
safira> db auth alice s3cr3t
safira> db auth alice wrong
safira> db users
```
Switch `db mode plain` and inspect `sys/db/users.db` with `cat` to see why plaintext storage fails under breach.

---

## Experiment 13: Target Services (`httpd`, `maild`, `honeypot`), `sniffer`, `ids` & `audit`

**Goal:** run real attack/defense services, observe packets, and trigger Fail2Ban.

```text
safira> httpd --lab
safira> maild
safira> honeypot
safira> snc 127.0.0.1 80 GET /../version.txt HTTP/1.0
safira> snc 127.0.0.1 25 SEND eve bob Alert Check_Logs
safira> snc 127.0.0.1 23 admin:1234
safira> sniffer dump
safira> ids --scan --ban
safira> fw status
safira> audit summary
safira> audit report
```
Check `sys/audit_report.txt` and `sys/ids.log` with `cat`. For full 3-VM network isolation, see [Cyber Range Lab Guide](cyber-range.md).

---

## Experiment 14: File Associations (`assoc` / `open`), FHS Layout & Spoofing Forensics (`file`)

**Goal:** explore the clean 6-folder FHS root (`/bin`, `/etc`, `/media`, `/src`, `/sys`, `/users`), customize `sys/assoc.db`, and detect a disguised ELF64 executable using magic bytes.

```text
safira> ls
safira> assoc list
safira> file src/demo.dels
safira> open etc/readme.txt
safira> compile demo.dels users/fake.txt
safira> file users/fake.txt
```
Observe the **`ELF64` magic vs. `.txt` extension mismatch warning**! You can also launch `gui`, inspect folders in **Files** (with 5-char color badges like `[ELF]`, `[DEL]`, `[OBJ]`, `[IMG]`, `[AUD]`, `[WEB]`, `[SVC]`, `[DB ]`, `[LOG]`, `[TXT]`), right-click any entry (`Open`, `IDE`, `Cutter`, `Inspect`, `Copy Path`, `Trash`), or open **`SecLab` / `Security Suite`** to run **Cutter**, **Firewall**, **Sniffer**, **Port Scanner**, and **IDS/SOC** from one tabbed window.
