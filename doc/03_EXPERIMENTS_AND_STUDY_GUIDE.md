# Hands-On Experiments & Study Guide

The best way to learn Operating Systems is to **change the code, watch what happens in QEMU, and inspect the generated binary**.

Below are **10 hands-on experiments** updated for **Kernel Safira v2.0** (DelSafe `.dels` + GAS Intel + dual-backend Pascal/C99 + SMP + GUI + self-hosted compiler + VirtIO).

> **Tip:** `.\scripts\run.ps1 -Test` compares COM1 serial boot output against [`tests/expected_serial.log`](../tests/expected_serial.log). Use `.\scripts\run.ps1` (interactive mode) while experimenting, and revert or update the baseline when you are done.

---

## Experiment 1: Customize Framebuffer & VGA Console Colors and Banner

**Goal:** practice safe MMIO writes (`VolatileWrite`) against both the `640x480x32` Bochs VBE linear framebuffer ([`src/drivers/fb.dels`](../src/drivers/fb.dels)) and the fallback `0xB8000` VGA text buffer ([`src/drivers/console.dels`](../src/drivers/console.dels)).

### Steps
1. Open [`src/drivers/fb.dels`](../src/drivers/fb.dels) and tweak `FB_BG_SAPPHIRE`, `FB_HEADER_BG`, `FB_ACCENT_CYAN`, or `FbPaletteRgb`.
2. Also check `ConsoleInit` in [`src/drivers/console.dels`](../src/drivers/console.dels) (used as VGA fallback).
3. Optionally customize the boot banner `ConsoleWriteLn` calls in [`src/kernel.dels`](../src/kernel.dels).
4. Build and run in QEMU:
   ```powershell
   .\scripts\build.ps1
   .\scripts\run.ps1
   ```
5. Repeat with `.\scripts\build.ps1 -Backend c` and verify identical visual output on both backends.

---

## Experiment 2: Add a New Command to the Interactive Shell (`safira>`)

**Goal:** practice *zero-copy* `Span<UInt8>` parsing and command dispatch inside the kernel.

### Steps
Open [`src/shell/shell.dels`](../src/shell/shell.dels) and follow the existing command pattern:

1. Add a constant in `implementation`:
   ```pascal
   CMD_HELLO = 34;
   ```
2. Match the token inside `ShellMatchCommandId`:
   ```pascal
   else if ShellSpanEqualsCStr(cmdTok, "hello") then
       return CMD_HELLO;
   ```
3. Add a `ShellCmdHello` procedure:
   ```pascal
   procedure ShellCmdHello is
   begin
       ShellWriteBothLn("Hello from my custom Kernel Safira command!");
   end ShellCmdHello;
   ```
4. Call `ShellCmdHello()` inside `ShellExecuteLine` and list `hello` in `ShellCmdHelp`.
5. Build (`.\scripts\build.ps1`), run `.\scripts\run.ps1`, and type `hello` at the `safira>` prompt.

---

## Experiment 3: Add a File to InitRD (TarFS) and Read It from the Shell

**Goal:** see how Multiboot modules and the **POSIX USTAR TarFS** driver work end-to-end.

### Steps
1. Create a new short ASCII text file, e.g. `initrd/notes.txt`.
2. Rebuild — [`scripts/build.ps1`](../scripts/build.ps1) automatically packs every file in `initrd/` (plus `build/hello.elf`) into `build/initrd.tar`:
   ```powershell
   .\scripts\build.ps1
   .\scripts\run.ps1
   ```
3. At the `safira>` prompt, run:
   ```text
   safira> ls
   safira> cat notes.txt
   ```
4. **Warning:** do not change the `"safira-0.8"` prefix in [`initrd/version.txt`](../initrd/version.txt); `RunVfsSelfTests` in [`src/kernel.dels`](../src/kernel.dels) asserts that prefix during boot.

---

## Experiment 4: Modify and Run an ELF64 Program in Ring 3

**Goal:** experiment with real User Mode, privilege isolation, and `int 0x80` syscalls.

### Steps
1. Open [`user/hello.s`](../user/hello.s) and [`user/user.ld`](../user/user.ld).
2. Edit `msg_hello` or change the `SYS_EXIT` return code:
   ```gas
   mov eax, 3       /* SYS_EXIT */
   mov edi, 42      /* new exit code */
   int 0x80
   ```
3. **Bonus challenge:** insert a privileged instruction (such as `cli`) inside `_start` in `user/hello.s` and watch the kernel's `#GP` exception handler catch the Ring 3 violation.
4. Build and run:
   ```powershell
   .\scripts\build.ps1
   .\scripts\run.ps1
   ```
   Then run `exec hello.elf` at the prompt.
5. Restore exit code `77` before running `.\scripts\run.ps1 -Test`, since the boot self-tests assert `exit=77` for `hello.elf`.

---

## Experiment 5: Inspect and Compare Pascal vs C99 Binaries with `objdump`

**Goal:** observe how the **same DelSafe source** is lowered and optimized by `ppcx64` and `clang --target=x86_64-none-elf`.

### 1. Build and measure the Pascal backend
```powershell
.\scripts\build.ps1 -Backend pascal
Get-Item .\build\kernel.elf | Select-Object Name, Length
& "C:\msys64\ucrt64\bin\x86_64-elf-objdump.exe" -h .\build\kernel64.elf
```

### 2. Build and measure the C99 backend
```powershell
.\scripts\build.ps1 -Backend c
Get-Item .\build\kernel.elf | Select-Object Name, Length
& "C:\msys64\ucrt64\bin\x86_64-elf-objdump.exe" -h .\build\kernel64.elf
```

### 3. Locate key symbols (`_start`, `kmain`, `IsrDispatch`, `DelSafePanic`)
```powershell
& "C:\msys64\ucrt64\bin\x86_64-elf-objdump.exe" -t .\build\kernel64.elf |
    Select-String "_start|kmain|IsrDispatch|DelSafePanic"
```

### 4. Disassemble the kernel entry code
```powershell
& "C:\msys64\ucrt64\bin\x86_64-elf-objdump.exe" -d .\build\kernel64.elf |
    Select-Object -First 60
```

You can also inspect the transpiled files under `generated/*.pas` and `generated_c/*.{h,c}` to see the exact low-level source emitted by `delsafec`.

---

## Experiment 6: Write or Modify a DelSafe Ring 3 Program (`user/fib.dels`)

**Goal:** see how freestanding user-mode apps are written in DelSafe instead of assembly, linked at `0x40000000`, and isolated with per-process `CR3` page tables.

### Steps
1. Open [`user/fib.dels`](../user/fib.dels) and [`user/libuser.dels`](../user/libuser.dels).
2. Change the loop limit from `10` to `12` (so `fib(12) = 144`), or add a `SysSleep(100);` call before printing.
3. Rebuild (`.\scripts\build.ps1`), run `.\scripts\run.ps1`, and execute `exec fib.elf` (or try the interactive Ring 3 shell with `exec shell_user.elf`).
4. Restore `fib(10)` before running `.\scripts\run.ps1 -Test`, since `RunPhase11SelfTests` checks for `fib(10)=55`.

---

## Experiment 7: Explore SMP, Persistent DiskFS & Live ICMP `ping`

**Goal:** test real OS subsystems interactively from the `safira>` prompt.

### Steps
1. Run `.\scripts\run.ps1` and try:
   ```text
   safira> cpuinfo
   safira> fbinfo
   safira> lspci
   safira> write hello.txt SAFIRA_PERSISTS
   safira> cat hello.txt
   safira> netinfo
   safira> ping 10.0.2.2
   ```
2. Run `reboot` inside the shell (or restart `.\scripts\run.ps1`), then type `cat hello.txt` — your file is still there because **SafiraFS v2** flushed it to `build/disk.img` via ATA PIO!

---

## Experiment 8: Edit & Compile Native x86_64 Code Inside Safira

**Goal:** experience self-hosted development using `edit.elf` and `delscc.elf` without leaving QEMU.

### Steps
1. Run `.\scripts\run.ps1` and execute:
   ```text
   safira> cat demo.dels
   safira> compile demo.dels demo.elf
   safira> exec demo.elf
   ```
2. Open `demo.dels` in the full-screen Ring 3 visual editor (`edit demo.dels`), tweak the message or loop limit, press `Ctrl+S` to save, `Ctrl+Q` to exit, and recompile!

---

## Experiment 9: GUI Window Compositor, `SafiraFS v2` Pipelines & `top.elf`

**Goal:** test double-buffered graphics, hierarchical directories, shell `|`/`>`, and system monitoring.

### Steps
1. Run `.\scripts\run.ps1` and try:
   ```text
   safira> mkdir notes
   safira> cat version.txt > notes/ver.txt
   safira> cat notes/ver.txt | wc
   safira> virtio
   safira> exec top.elf
   safira> mouse
   safira> gui
   ```
2. Inside `gui`, drag a window titlebar with the mouse, press `Tab` to switch focus, type into the terminal window, and press `Esc` or `Ctrl+Q` to return to the shell.

---

## Experiment 10: Real Internet (`nslookup` / `httpget`), SMP `stress` & ACPI S5 `shutdown`

**Goal:** query DNS, open a TCP connection, exercise AP #1, and power off cleanly via ACPI S5.

### Steps
```text
safira> netinfo
safira> nslookup example.com
safira> httpget example.com /
safira> stress
safira> cpuinfo
safira> shutdown
```
