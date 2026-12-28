# ==============================================================================
# Kernel Safira — build.ps1
# PowerShell script for automated kernel build and linking
# Pipeline: GAS (Intel) + DelSafe -> Free Pascal ou C99 (Clang/GCC ELF) + GNU LD
# ==============================================================================

param(
    [ValidateSet("pascal", "c")]
    [string]$Backend = "pascal"
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectDir = Split-Path -Parent $ScriptDir
$SrcDir = Join-Path $ProjectDir "src"
$GenDir = Join-Path $ProjectDir "generated"
$GenCDir = Join-Path $ProjectDir "generated_c"
$BuildDir = Join-Path $ProjectDir "build"

# Tools detected in the local environment
$DELSAFEC_BIN = (Get-Command "delsafec" -ErrorAction SilentlyContinue).Source
if (-not $DELSAFEC_BIN) {
    $DELSAFEC_BIN = "C:\Users\Pichau\Documents\DelSafe\bin\delsafec.exe"
}
$FPC_BIN = "C:\lazarus\fpc\3.2.2\bin\x86_64-win64\ppcx64.exe"
$AS_BIN = "C:\msys64\ucrt64\bin\x86_64-elf-as.exe"
$LD_BIN = "C:\msys64\ucrt64\bin\x86_64-elf-ld.exe"
$OBJCOPY_BIN = "C:\msys64\ucrt64\bin\x86_64-elf-objcopy.exe"
$BINUTILS_DIR = "C:\msys64\ucrt64\bin"

if ($Backend -eq "pascal") {
    $BackendLabel = "FPC x64"
} else {
    $BackendLabel = "C99 Bare-Metal"
}

Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "  Building Kernel Safira (GAS Intel + DelSafe -> $BackendLabel)" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan

# 1. Prepare build and generated/generated_c directories
if (-not (Test-Path $BuildDir)) {
    New-Item -ItemType Directory -Path $BuildDir | Out-Null
} else {
    Remove-Item (Join-Path $BuildDir "*") -Recurse -Force -ErrorAction SilentlyContinue
}
if ($Backend -eq "pascal") {
    if (-not (Test-Path $GenDir)) { New-Item -ItemType Directory -Path $GenDir | Out-Null }
} else {
    if (-not (Test-Path $GenCDir)) { New-Item -ItemType Directory -Path $GenCDir | Out-Null }
}

# 2. Assemble boot, ISR, AP trampoline, and 8x16 font routines with GNU Assembler (GAS - Intel syntax)
Write-Host "[1/6] Assembling boot.s, isr.s, ap_trampoline.s, and font8x16.s with GNU Assembler (GAS - Intel)..." -ForegroundColor Yellow
$bootSource = Join-Path $SrcDir "boot\boot.s"
$bootObj = Join-Path $BuildDir "boot.o"
& $AS_BIN $bootSource -o $bootObj
if ($LASTEXITCODE -ne 0) { throw "Failed to assemble boot.s with GAS" }

$isrSource = Join-Path $SrcDir "arch\isr.s"
$isrObj = Join-Path $BuildDir "isr.o"
& $AS_BIN $isrSource -o $isrObj
if ($LASTEXITCODE -ne 0) { throw "Failed to assemble isr.s with GAS" }

$apTrampSource = Join-Path $SrcDir "arch\ap_trampoline.s"
$apTrampObj = Join-Path $BuildDir "ap_trampoline.o"
& $AS_BIN $apTrampSource -o $apTrampObj
if ($LASTEXITCODE -ne 0) { throw "Failed to assemble ap_trampoline.s with GAS" }

$fontSource = Join-Path $SrcDir "drivers\font8x16.s"
$fontObj = Join-Path $BuildDir "font8x16.o"
& $AS_BIN $fontSource -o $fontObj
if ($LASTEXITCODE -ne 0) { throw "Failed to assemble font8x16.s with GAS" }

$delsModules = @(
    (Join-Path $SrcDir "arch\ports.dels"),
    (Join-Path $SrcDir "sched\spinlock.dels"),
    (Join-Path $SrcDir "drivers\serial.dels"),
    (Join-Path $SrcDir "arch\gdt.dels"),
    (Join-Path $SrcDir "arch\pic.dels"),
    (Join-Path $SrcDir "drivers\pit.dels"),
    (Join-Path $SrcDir "drivers\speaker.dels"),
    (Join-Path $SrcDir "drivers\rtc.dels"),
    (Join-Path $SrcDir "drivers\keyboard.dels"),
    (Join-Path $SrcDir "drivers\mouse.dels"),
    (Join-Path $SrcDir "drivers\pci.dels"),
    (Join-Path $SrcDir "drivers\ata.dels"),
    (Join-Path $SrcDir "mm\multiboot.dels"),
    (Join-Path $SrcDir "mm\pmm.dels"),
    (Join-Path $SrcDir "mm\heap.dels"),
    (Join-Path $SrcDir "mm\vmm.dels"),
    (Join-Path $SrcDir "drivers\virtio.dels"),
    (Join-Path $SrcDir "drivers\ac97.dels"),
    (Join-Path $SrcDir "arch\acpi.dels"),
    (Join-Path $SrcDir "arch\apic.dels"),
    (Join-Path $SrcDir "drivers\fb.dels"),
    (Join-Path $SrcDir "drivers\console.dels"),
    (Join-Path $SrcDir "drivers\e1000.dels"),
    (Join-Path $SrcDir "net\firewall.dels"),
    (Join-Path $SrcDir "net\net.dels"),
    (Join-Path $SrcDir "net\dns.dels"),
    (Join-Path $SrcDir "net\tcp.dels"),
    (Join-Path $SrcDir "fs\vfs.dels"),
    (Join-Path $SrcDir "fs\tarfs.dels"),
    (Join-Path $SrcDir "fs\diskfs.dels"),
    (Join-Path $SrcDir "sched\sched.dels"),
    (Join-Path $SrcDir "ipc\pipe.dels"),
    (Join-Path $SrcDir "fs\elf64.dels"),
    (Join-Path $SrcDir "sched\syscall.dels"),
    (Join-Path $SrcDir "arch\idt.dels"),
    (Join-Path $SrcDir "gui\clipboard.dels"),
    (Join-Path $SrcDir "gui\files.dels"),
    (Join-Path $SrcDir "gui\ide.dels"),
    (Join-Path $SrcDir "gui\settings.dels"),
    (Join-Path $SrcDir "gui\calendar.dels"),
    (Join-Path $SrcDir "gui\calc.dels"),
    (Join-Path $SrcDir "gui\taskmgr.dels"),
    (Join-Path $SrcDir "gui\notes.dels"),
    (Join-Path $SrcDir "gui\browser.dels"),
    (Join-Path $SrcDir "gui\imgview.dels"),
    (Join-Path $SrcDir "gui\player.dels"),
    (Join-Path $SrcDir "gui\secsuite.dels"),
    (Join-Path $SrcDir "gui\wm.dels"),
    (Join-Path $SrcDir "shell\shell.dels"),
    (Join-Path $SrcDir "kernel.dels")
)

$linkerScript = Join-Path $SrcDir "boot\linker.ld"
$kernel64Elf = Join-Path $BuildDir "kernel64.elf"
$kernelElf = Join-Path $BuildDir "kernel.elf"

if ($Backend -eq "pascal") {
    # 3. Transpile DelSafe modules -> bare-metal Object Pascal (--freestanding)
    Write-Host "[2/6] Transpiling DelSafe modules -> Pascal (--freestanding)..." -ForegroundColor Yellow
    Push-Location $ProjectDir
    try {
        foreach ($mod in $delsModules) {
            & $DELSAFEC_BIN emit pascal $mod --unit --freestanding --silent --out-dir="$GenDir"
            if ($LASTEXITCODE -ne 0) { throw "Failed to transpile $mod with DelSafe" }
        }
    } finally {
        Pop-Location
    }

    # 4. Compile bare-metal System unit (-Us)
    Write-Host "[3/6] Compiling bare-metal RTL (system.pas)..." -ForegroundColor Yellow
    $systemPas = Join-Path $SrcDir "rtl\system.pas"
    & $FPC_BIN -n -Tlinux -Us -Cn -FD"$BINUTILS_DIR" -XPx86_64-elf- -Fu"$BuildDir" -FE"$BuildDir" -FU"$BuildDir" $systemPas
    if ($LASTEXITCODE -ne 0) { throw "Failed to compile system.pas" }

    # 5. Compile DelSafe-generated Pascal units in dependency order
    Write-Host "[4/6] Compiling generated Pascal units (ports, spinlock, serial, gdt, pic, pit, speaker, rtc, keyboard, mouse, pci, ata, multiboot, pmm, heap, vmm, virtio, ac97, acpi, apic, fb, console, e1000, firewall, net, dns, tcp, vfs, tarfs, diskfs, sched, pipe, elf64, syscall, idt, clipboard, files, ide, settings, calendar, calc, taskmgr, notes, browser, imgview, player, secsuite, wm, shell, kernel)..." -ForegroundColor Yellow
    $genUnits = @(
        (Join-Path $GenDir "ports.pas"),
        (Join-Path $GenDir "spinlock.pas"),
        (Join-Path $GenDir "serial.pas"),
        (Join-Path $GenDir "gdt.pas"),
        (Join-Path $GenDir "pic.pas"),
        (Join-Path $GenDir "pit.pas"),
        (Join-Path $GenDir "speaker.pas"),
        (Join-Path $GenDir "rtc.pas"),
        (Join-Path $GenDir "keyboard.pas"),
        (Join-Path $GenDir "mouse.pas"),
        (Join-Path $GenDir "pci.pas"),
        (Join-Path $GenDir "ata.pas"),
        (Join-Path $GenDir "multiboot.pas"),
        (Join-Path $GenDir "pmm.pas"),
        (Join-Path $GenDir "heap.pas"),
        (Join-Path $GenDir "vmm.pas"),
        (Join-Path $GenDir "virtio.pas"),
        (Join-Path $GenDir "ac97.pas"),
        (Join-Path $GenDir "acpi.pas"),
        (Join-Path $GenDir "apic.pas"),
        (Join-Path $GenDir "fb.pas"),
        (Join-Path $GenDir "console.pas"),
        (Join-Path $GenDir "e1000.pas"),
        (Join-Path $GenDir "firewall.pas"),
        (Join-Path $GenDir "net.pas"),
        (Join-Path $GenDir "dns.pas"),
        (Join-Path $GenDir "tcp.pas"),
        (Join-Path $GenDir "vfs.pas"),
        (Join-Path $GenDir "tarfs.pas"),
        (Join-Path $GenDir "diskfs.pas"),
        (Join-Path $GenDir "sched.pas"),
        (Join-Path $GenDir "pipe.pas"),
        (Join-Path $GenDir "elf64.pas"),
        (Join-Path $GenDir "syscall.pas"),
        (Join-Path $GenDir "idt.pas"),
        (Join-Path $GenDir "clipboard.pas"),
        (Join-Path $GenDir "files.pas"),
        (Join-Path $GenDir "ide.pas"),
        (Join-Path $GenDir "settings.pas"),
        (Join-Path $GenDir "calendar.pas"),
        (Join-Path $GenDir "calc.pas"),
        (Join-Path $GenDir "taskmgr.pas"),
        (Join-Path $GenDir "notes.pas"),
        (Join-Path $GenDir "browser.pas"),
        (Join-Path $GenDir "imgview.pas"),
        (Join-Path $GenDir "player.pas"),
        (Join-Path $GenDir "secsuite.pas"),
        (Join-Path $GenDir "wm.pas"),
        (Join-Path $GenDir "shell.pas"),
        (Join-Path $GenDir "kernel.pas")
    )
    foreach ($unitPas in $genUnits) {
        & $FPC_BIN -n -Tlinux -Cn -O1 -FD"$BINUTILS_DIR" -XPx86_64-elf- -Fu"$BuildDir" -FE"$BuildDir" -FU"$BuildDir" $unitPas
        if ($LASTEXITCODE -ne 0) { throw "Failed to compile $unitPas with FPC" }
    }

    $objects = @(
        $bootObj,
        $isrObj,
        $apTrampObj,
        $fontObj,
        (Join-Path $BuildDir "kernel.o"),
        (Join-Path $BuildDir "shell.o"),
        (Join-Path $BuildDir "wm.o"),
        (Join-Path $BuildDir "player.o"),
        (Join-Path $BuildDir "secsuite.o"),
        (Join-Path $BuildDir "imgview.o"),
        (Join-Path $BuildDir "browser.o"),
        (Join-Path $BuildDir "notes.o"),
        (Join-Path $BuildDir "taskmgr.o"),
        (Join-Path $BuildDir "calc.o"),
        (Join-Path $BuildDir "calendar.o"),
        (Join-Path $BuildDir "settings.o"),
        (Join-Path $BuildDir "ide.o"),
        (Join-Path $BuildDir "files.o"),
        (Join-Path $BuildDir "clipboard.o"),
        (Join-Path $BuildDir "idt.o"),
        (Join-Path $BuildDir "syscall.o"),
        (Join-Path $BuildDir "elf64.o"),
        (Join-Path $BuildDir "pipe.o"),
        (Join-Path $BuildDir "sched.o"),
        (Join-Path $BuildDir "diskfs.o"),
        (Join-Path $BuildDir "tarfs.o"),
        (Join-Path $BuildDir "vfs.o"),
        (Join-Path $BuildDir "tcp.o"),
        (Join-Path $BuildDir "dns.o"),
        (Join-Path $BuildDir "net.o"),
        (Join-Path $BuildDir "firewall.o"),
        (Join-Path $BuildDir "e1000.o"),
        (Join-Path $BuildDir "console.o"),
        (Join-Path $BuildDir "fb.o"),
        (Join-Path $BuildDir "apic.o"),
        (Join-Path $BuildDir "acpi.o"),
        (Join-Path $BuildDir "ac97.o"),
        (Join-Path $BuildDir "virtio.o"),
        (Join-Path $BuildDir "vmm.o"),
        (Join-Path $BuildDir "heap.o"),
        (Join-Path $BuildDir "pmm.o"),
        (Join-Path $BuildDir "multiboot.o"),
        (Join-Path $BuildDir "ata.o"),
        (Join-Path $BuildDir "pci.o"),
        (Join-Path $BuildDir "mouse.o"),
        (Join-Path $BuildDir "keyboard.o"),
        (Join-Path $BuildDir "rtc.o"),
        (Join-Path $BuildDir "speaker.o"),
        (Join-Path $BuildDir "pit.o"),
        (Join-Path $BuildDir "pic.o"),
        (Join-Path $BuildDir "gdt.o"),
        (Join-Path $BuildDir "serial.o"),
        (Join-Path $BuildDir "spinlock.o"),
        (Join-Path $BuildDir "ports.o"),
        (Join-Path $BuildDir "system.o")
    )
} else {
    # 3. Transpile DelSafe modules -> bare-metal C99 (--unit --freestanding)
    Write-Host "[2/6] Transpiling DelSafe modules -> C99 (.h/.c --freestanding)..." -ForegroundColor Yellow
    Push-Location $ProjectDir
    try {
        foreach ($mod in $delsModules) {
            & $DELSAFEC_BIN emit c $mod --unit --freestanding --silent --out-dir="$GenCDir"
            if ($LASTEXITCODE -ne 0) { throw "Failed to transpile $mod to C99 with DelSafe" }
        }
    } finally {
        Pop-Location
    }

    # 4. Locate C99 cross-compiler (Clang default + optional x86_64-elf-gcc fallback)
    Write-Host "[3/6] Locating freestanding C99 compiler..." -ForegroundColor Yellow
    $CLANG_BIN = "C:\msys64\ucrt64\bin\clang.exe"
    if (-not (Test-Path $CLANG_BIN)) {
        $clangCmd = Get-Command "clang" -ErrorAction SilentlyContinue
        if ($clangCmd) { $CLANG_BIN = $clangCmd.Source } else { $CLANG_BIN = $null }
    }
    $XGCC_BIN = "C:\msys64\ucrt64\bin\x86_64-elf-gcc.exe"
    if (-not (Test-Path $XGCC_BIN)) {
        $xgccCmd = Get-Command "x86_64-elf-gcc" -ErrorAction SilentlyContinue
        if ($xgccCmd) { $XGCC_BIN = $xgccCmd.Source } else { $XGCC_BIN = $null }
    }

    $ccArgsBase = @(
        "-std=c99", "-ffreestanding", "-masm=intel", "-mcmodel=small",
        "-mno-red-zone", "-mno-sse", "-mno-sse2", "-mno-mmx",
        "-fno-stack-protector", "-fno-pic", "-fno-pie", "-O1",
        "-I$GenCDir", "-c"
    )
    if ($CLANG_BIN) {
        $CC_BIN = $CLANG_BIN
        $ccArgsBase = @("--target=x86_64-none-elf", "-Wno-parentheses-equality") + $ccArgsBase
    } elseif ($XGCC_BIN) {
        $CC_BIN = $XGCC_BIN
    } else {
        throw "No cross-ELF C99 compiler found (clang.exe or x86_64-elf-gcc.exe)."
    }

    # 5. Compile generated C units into ELF64 objects
    Write-Host "[4/6] Compiling generated C99 units (ports, spinlock, serial, gdt, pic, pit, speaker, rtc, keyboard, mouse, pci, ata, multiboot, pmm, heap, vmm, virtio, ac97, acpi, apic, fb, console, e1000, firewall, net, dns, tcp, vfs, tarfs, diskfs, sched, pipe, elf64, syscall, idt, clipboard, files, ide, settings, calendar, calc, taskmgr, notes, browser, imgview, player, secsuite, wm, shell, kernel)..." -ForegroundColor Yellow
    $cModules = @("ports", "spinlock", "serial", "gdt", "pic", "pit", "speaker", "rtc", "keyboard", "mouse", "pci", "ata", "multiboot", "pmm", "heap", "vmm", "virtio", "ac97", "acpi", "apic", "fb", "console", "e1000", "firewall", "net", "dns", "tcp", "vfs", "tarfs", "diskfs", "sched", "pipe", "elf64", "syscall", "idt", "clipboard", "files", "ide", "settings", "calendar", "calc", "taskmgr", "notes", "browser", "imgview", "player", "secsuite", "wm", "shell", "kernel")
    foreach ($m in $cModules) {
        $srcC = Join-Path $GenCDir "$m.c"
        $outObj = Join-Path $BuildDir "$m.o"
        & $CC_BIN @ccArgsBase $srcC -o $outObj
        if ($LASTEXITCODE -ne 0) { throw "Failed to compile $srcC with $CC_BIN" }
    }

    $objects = @(
        $bootObj,
        $isrObj,
        $apTrampObj,
        $fontObj,
        (Join-Path $BuildDir "kernel.o"),
        (Join-Path $BuildDir "shell.o"),
        (Join-Path $BuildDir "wm.o"),
        (Join-Path $BuildDir "player.o"),
        (Join-Path $BuildDir "secsuite.o"),
        (Join-Path $BuildDir "imgview.o"),
        (Join-Path $BuildDir "browser.o"),
        (Join-Path $BuildDir "notes.o"),
        (Join-Path $BuildDir "taskmgr.o"),
        (Join-Path $BuildDir "calc.o"),
        (Join-Path $BuildDir "calendar.o"),
        (Join-Path $BuildDir "settings.o"),
        (Join-Path $BuildDir "ide.o"),
        (Join-Path $BuildDir "files.o"),
        (Join-Path $BuildDir "clipboard.o"),
        (Join-Path $BuildDir "idt.o"),
        (Join-Path $BuildDir "syscall.o"),
        (Join-Path $BuildDir "elf64.o"),
        (Join-Path $BuildDir "pipe.o"),
        (Join-Path $BuildDir "sched.o"),
        (Join-Path $BuildDir "diskfs.o"),
        (Join-Path $BuildDir "tarfs.o"),
        (Join-Path $BuildDir "vfs.o"),
        (Join-Path $BuildDir "tcp.o"),
        (Join-Path $BuildDir "dns.o"),
        (Join-Path $BuildDir "net.o"),
        (Join-Path $BuildDir "firewall.o"),
        (Join-Path $BuildDir "e1000.o"),
        (Join-Path $BuildDir "console.o"),
        (Join-Path $BuildDir "fb.o"),
        (Join-Path $BuildDir "apic.o"),
        (Join-Path $BuildDir "acpi.o"),
        (Join-Path $BuildDir "ac97.o"),
        (Join-Path $BuildDir "virtio.o"),
        (Join-Path $BuildDir "vmm.o"),
        (Join-Path $BuildDir "heap.o"),
        (Join-Path $BuildDir "pmm.o"),
        (Join-Path $BuildDir "multiboot.o"),
        (Join-Path $BuildDir "ata.o"),
        (Join-Path $BuildDir "pci.o"),
        (Join-Path $BuildDir "mouse.o"),
        (Join-Path $BuildDir "keyboard.o"),
        (Join-Path $BuildDir "rtc.o"),
        (Join-Path $BuildDir "speaker.o"),
        (Join-Path $BuildDir "pit.o"),
        (Join-Path $BuildDir "pic.o"),
        (Join-Path $BuildDir "gdt.o"),
        (Join-Path $BuildDir "serial.o"),
        (Join-Path $BuildDir "spinlock.o"),
        (Join-Path $BuildDir "ports.o")
    )
}

# 6. Final link with linker.ld
Write-Host "[5/6] Linking kernel64.elf..." -ForegroundColor Yellow
& $LD_BIN -T $linkerScript $objects -o $kernel64Elf
if ($LASTEXITCODE -ne 0) { throw "Linking failed with x86_64-elf-ld" }

# 7. Convert to ELF32 container compatible with QEMU Multiboot 1
Write-Host "[6/6] Generating Multiboot 1 kernel.elf..." -ForegroundColor Yellow
& $OBJCOPY_BIN -O elf32-i386 $kernel64Elf $kernelElf
if ($LASTEXITCODE -ne 0) { throw "objcopy failed while wrapping Multiboot container" }

$size = (Get-Item $kernelElf).Length

# 8. Build Ring 3 user programs (hello.elf + DelSafe fib.elf/shell_user.elf) and pack initrd.tar (POSIX USTAR)
$UserDir = Join-Path $ProjectDir "user"
$UserHelloS = Join-Path $UserDir "hello.s"
$UserCrt0S = Join-Path $UserDir "crt0.s"
$UserLd = Join-Path $UserDir "user.ld"
$UserGenDir = Join-Path $BuildDir "user_gen"
$UserObjDir = Join-Path $BuildDir "user_obj"
$UserHelloObj = Join-Path $BuildDir "hello_user.o"
$UserHelloElf = Join-Path $BuildDir "hello.elf"
$UserCrt0Obj = Join-Path $BuildDir "crt0.o"
$UserElfs = @()

if ((Test-Path $UserHelloS) -and (Test-Path $UserLd)) {
    & $AS_BIN $UserHelloS -o $UserHelloObj
    if ($LASTEXITCODE -ne 0) { throw "Failed to assemble user\hello.s with GAS" }
    & $LD_BIN -T $UserLd -z "max-page-size=0x1000" -static $UserHelloObj -o $UserHelloElf
    if ($LASTEXITCODE -ne 0) { throw "Failed to link user\hello.elf with ld" }
    $UserElfs += Get-Item $UserHelloElf
}

if ((Test-Path $UserCrt0S) -and (Test-Path $UserLd)) {
    & $AS_BIN $UserCrt0S -o $UserCrt0Obj
    if ($LASTEXITCODE -ne 0) { throw "Failed to assemble user\crt0.s with GAS" }

    New-Item -ItemType Directory -Path $UserGenDir -Force | Out-Null
    New-Item -ItemType Directory -Path $UserObjDir -Force | Out-Null

    $userDelsModules = @(
        (Join-Path $UserDir "libuser.dels"),
        (Join-Path $UserDir "fib.dels"),
        (Join-Path $UserDir "shell_user.dels"),
        (Join-Path $UserDir "pipe_prod.dels"),
        (Join-Path $UserDir "pipe_cons.dels"),
        (Join-Path $UserDir "edit.dels"),
        (Join-Path $UserDir "delscc.dels"),
        (Join-Path $UserDir "sasm.dels"),
        (Join-Path $UserDir "slink.dels"),
        (Join-Path $UserDir "gfx_demo.dels"),
        (Join-Path $UserDir "posix_demo.dels"),
        (Join-Path $UserDir "fpu_demo.dels"),
        (Join-Path $UserDir "top.dels"),
        (Join-Path $UserDir "snake.dels")
    )

    if ($Backend -eq "pascal") {
        Push-Location $ProjectDir
        try {
            foreach ($umod in $userDelsModules) {
                & $DELSAFEC_BIN emit pascal $umod --unit --freestanding --silent --out-dir="$UserGenDir"
                if ($LASTEXITCODE -ne 0) { throw "Failed to transpile user module $umod with DelSafe" }
            }
        } finally {
            Pop-Location
        }

        Copy-Item (Join-Path $BuildDir "system.ppu") (Join-Path $UserObjDir "system.ppu") -Force
        Copy-Item (Join-Path $BuildDir "system.o") (Join-Path $UserObjDir "system.o") -Force

        foreach ($uname in @("libuser", "fib", "shell_user", "pipe_prod", "pipe_cons", "edit", "delscc", "sasm", "slink", "gfx_demo", "posix_demo", "fpu_demo", "top", "snake")) {
            $uPas = Join-Path $UserGenDir "$uname.pas"
            & $FPC_BIN -n -Tlinux -Cn -O1 -FD"$BINUTILS_DIR" -XPx86_64-elf- -Fu"$UserObjDir" -FE"$UserObjDir" -FU"$UserObjDir" $uPas
            if ($LASTEXITCODE -ne 0) { throw "Failed to compile user unit $uPas with FPC" }
        }

        foreach ($uapp in @("fib", "shell_user", "pipe_prod", "pipe_cons", "edit", "delscc", "sasm", "slink", "gfx_demo", "posix_demo", "fpu_demo", "top", "snake")) {
            $uElf = Join-Path $BuildDir "$uapp.elf"
            $uObjs = @(
                $UserCrt0Obj,
                (Join-Path $UserObjDir "$uapp.o"),
                (Join-Path $UserObjDir "libuser.o"),
                (Join-Path $UserObjDir "system.o")
            )
            & $LD_BIN -T $UserLd -z "max-page-size=0x1000" -static $uObjs -o $uElf
            if ($LASTEXITCODE -ne 0) { throw "Failed to link user/$uapp.elf with ld" }
            $UserElfs += Get-Item $uElf
        }
    } else {
        Push-Location $ProjectDir
        try {
            foreach ($umod in $userDelsModules) {
                & $DELSAFEC_BIN emit c $umod --unit --freestanding --silent --out-dir="$UserGenDir"
                if ($LASTEXITCODE -ne 0) { throw "Failed to transpile user module $umod to C99 with DelSafe" }
            }
        } finally {
            Pop-Location
        }

        $uCcArgsBase = @(
            "-std=c99", "-ffreestanding", "-masm=intel", "-mcmodel=small",
            "-mno-red-zone", "-mno-sse", "-mno-sse2", "-mno-mmx",
            "-fno-stack-protector", "-fno-pic", "-fno-pie", "-O1",
            "-I$UserGenDir", "-c"
        )
        if ($CLANG_BIN) {
            $uCcArgsBase = @("--target=x86_64-none-elf", "-Wno-parentheses-equality") + $uCcArgsBase
        }

        foreach ($uname in @("libuser", "fib", "shell_user", "pipe_prod", "pipe_cons", "edit", "delscc", "sasm", "slink", "gfx_demo", "posix_demo", "fpu_demo", "top", "snake")) {
            $uSrcC = Join-Path $UserGenDir "$uname.c"
            $uOutObj = Join-Path $UserObjDir "$uname.o"
            & $CC_BIN @uCcArgsBase $uSrcC -o $uOutObj
            if ($LASTEXITCODE -ne 0) { throw "Failed to compile user unit $uSrcC with $CC_BIN" }
        }

        foreach ($uapp in @("fib", "shell_user", "pipe_prod", "pipe_cons", "edit", "delscc", "sasm", "slink", "gfx_demo", "posix_demo", "fpu_demo", "top", "snake")) {
            $uElf = Join-Path $BuildDir "$uapp.elf"
            $uObjs = @(
                $UserCrt0Obj,
                (Join-Path $UserObjDir "$uapp.o"),
                (Join-Path $UserObjDir "libuser.o")
            )
            & $LD_BIN -T $UserLd -z "max-page-size=0x1000" -static $uObjs -o $uElf
            if ($LASTEXITCODE -ne 0) { throw "Failed to link user/$uapp.elf with ld" }
            $UserElfs += Get-Item $uElf
        }
    }
}

$InitrdDir = Join-Path $ProjectDir "initrd"
$InitrdTar = Join-Path $BuildDir "initrd.tar"
if (Test-Path $InitrdDir) {
    $tarStream = New-Object System.IO.MemoryStream
    $initrdEntries = @()
    foreach ($f in (Get-ChildItem -Path $InitrdDir -File | Sort-Object Name)) {
        $ext = $f.Extension.ToLowerInvariant()
        if ($ext -eq ".dels" -or $ext -eq ".s") {
            $arcName = "src/$($f.Name)"
        } elseif ($ext -eq ".bmp" -or $ext -eq ".ppm" -or $ext -eq ".wav" -or $ext -eq ".mel") {
            $arcName = "media/$($f.Name)"
        } else {
            $arcName = "etc/$($f.Name)"
        }
        $initrdEntries += [PSCustomObject]@{ ArcName = $arcName; FullName = $f.FullName }
    }
    foreach ($ue in $UserElfs) {
        $initrdEntries += [PSCustomObject]@{ ArcName = "bin/$($ue.Name)"; FullName = $ue.FullName }
    }
    $initrdEntries = $initrdEntries | Sort-Object ArcName
    foreach ($ent in $initrdEntries) {
        $data = [System.IO.File]::ReadAllBytes($ent.FullName)
        $hdr = New-Object byte[] 512
        $nameBytes = [System.Text.Encoding]::ASCII.GetBytes($ent.ArcName)
        $nameLen = [Math]::Min($nameBytes.Length, 99)
        [Array]::Copy($nameBytes, 0, $hdr, 0, $nameLen)

        $fields = @(
            @{ off = 100; val = "0000644`0" },
            @{ off = 108; val = "0000000`0" },
            @{ off = 116; val = "0000000`0" },
            @{ off = 124; val = ([Convert]::ToString($data.Length, 8).PadLeft(11, '0') + "`0") },
            @{ off = 136; val = "00000000000`0" },
            @{ off = 148; val = "        " },
            @{ off = 156; val = "0" },
            @{ off = 257; val = "ustar`0" },
            @{ off = 263; val = "00" }
        )
        foreach ($fld in $fields) {
            $fb = [System.Text.Encoding]::ASCII.GetBytes($fld.val)
            [Array]::Copy($fb, 0, $hdr, $fld.off, $fb.Length)
        }
        $sum = 0
        for ($bi = 0; $bi -lt 512; $bi++) { $sum += $hdr[$bi] }
        $chkStr = [Convert]::ToString($sum, 8).PadLeft(6, '0') + "`0 "
        $chkBytes = [System.Text.Encoding]::ASCII.GetBytes($chkStr)
        [Array]::Copy($chkBytes, 0, $hdr, 148, 8)

        $tarStream.Write($hdr, 0, 512)
        if ($data.Length -gt 0) {
            $tarStream.Write($data, 0, $data.Length)
            $rem = $data.Length % 512
            if ($rem -ne 0) {
                $pad = New-Object byte[] (512 - $rem)
                $tarStream.Write($pad, 0, $pad.Length)
            }
        }
    }
    $eofPad = New-Object byte[] 1024
    $tarStream.Write($eofPad, 0, 1024)
    [System.IO.File]::WriteAllBytes($InitrdTar, $tarStream.ToArray())
    $tarStream.Dispose()
    $tarSize = (Get-Item $InitrdTar).Length
    Write-Host "[INITRD] USTAR archive generated at: $InitrdTar ($tarSize bytes)" -ForegroundColor Cyan
}

# 9. Ensure persistent 1 MB raw ATA disk image exists for interactive QEMU sessions
$DiskImg = Join-Path $BuildDir "disk.img"
if (-not (Test-Path $DiskImg)) {
    [System.IO.File]::WriteAllBytes($DiskImg, (New-Object byte[] (1024 * 1024)))
    Write-Host "[DISK] Created 1 MB raw IDE disk image at: $DiskImg" -ForegroundColor Cyan
}
$VirtioImg = Join-Path $BuildDir "virtio.img"
if (-not (Test-Path $VirtioImg)) {
    [System.IO.File]::WriteAllBytes($VirtioImg, (New-Object byte[] (64 * 1024)))
    Write-Host "[VIRTIO] Created 64 KB raw VirtIO-Blk image at: $VirtioImg" -ForegroundColor Cyan
}

Write-Host ""
Write-Host "[SUCCESS] Binary ($Backend) generated at: $kernelElf ($size bytes)" -ForegroundColor Green
Write-Host "============================================================" -ForegroundColor Green
