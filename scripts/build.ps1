# ==============================================================================
# Kernel Safira — build.ps1
# Script PowerShell para compilacao e linkagem automatizada do Kernel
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

# Ferramentas detectadas no ambiente local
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
Write-Host "  Compilando Kernel Safira (GAS Intel + DelSafe -> $BackendLabel)" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan

# 1. Preparar pastas build e generated/generated_c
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

# 2. Montar Assembly de Boot e ISRs com GNU Assembler (GAS - Sintaxe Intel)
Write-Host "[1/6] Montando boot.s e isr.s com GNU Assembler (GAS - Intel)..." -ForegroundColor Yellow
$bootSource = Join-Path $SrcDir "boot\boot.s"
$bootObj = Join-Path $BuildDir "boot.o"
& $AS_BIN $bootSource -o $bootObj
if ($LASTEXITCODE -ne 0) { throw "Falha ao montar boot.s com GAS" }

$isrSource = Join-Path $SrcDir "arch\isr.s"
$isrObj = Join-Path $BuildDir "isr.o"
& $AS_BIN $isrSource -o $isrObj
if ($LASTEXITCODE -ne 0) { throw "Falha ao montar isr.s com GAS" }

$delsModules = @(
    (Join-Path $SrcDir "arch\ports.dels"),
    (Join-Path $SrcDir "sched\spinlock.dels"),
    (Join-Path $SrcDir "drivers\serial.dels"),
    (Join-Path $SrcDir "drivers\console.dels"),
    (Join-Path $SrcDir "arch\gdt.dels"),
    (Join-Path $SrcDir "arch\pic.dels"),
    (Join-Path $SrcDir "drivers\pit.dels"),
    (Join-Path $SrcDir "drivers\keyboard.dels"),
    (Join-Path $SrcDir "mm\multiboot.dels"),
    (Join-Path $SrcDir "mm\pmm.dels"),
    (Join-Path $SrcDir "mm\heap.dels"),
    (Join-Path $SrcDir "mm\vmm.dels"),
    (Join-Path $SrcDir "fs\vfs.dels"),
    (Join-Path $SrcDir "fs\tarfs.dels"),
    (Join-Path $SrcDir "sched\sched.dels"),
    (Join-Path $SrcDir "fs\elf64.dels"),
    (Join-Path $SrcDir "sched\syscall.dels"),
    (Join-Path $SrcDir "arch\idt.dels"),
    (Join-Path $SrcDir "shell\shell.dels"),
    (Join-Path $SrcDir "kernel.dels")
)

$linkerScript = Join-Path $SrcDir "boot\linker.ld"
$kernel64Elf = Join-Path $BuildDir "kernel64.elf"
$kernelElf = Join-Path $BuildDir "kernel.elf"

if ($Backend -eq "pascal") {
    # 3. Transpilar modulos DelSafe -> Object Pascal Bare-Metal (--freestanding)
    Write-Host "[2/6] Transpilando modulos DelSafe -> Pascal (--freestanding)..." -ForegroundColor Yellow
    Push-Location $ProjectDir
    try {
        foreach ($mod in $delsModules) {
            & $DELSAFEC_BIN emit pascal $mod --unit --freestanding --silent --out-dir="$GenDir"
            if ($LASTEXITCODE -ne 0) { throw "Falha ao transpilar $mod com DelSafe" }
        }
    } finally {
        Pop-Location
    }

    # 4. Compilar unidade System bare-metal (-Us)
    Write-Host "[3/6] Compilando RTL bare-metal (system.pas)..." -ForegroundColor Yellow
    $systemPas = Join-Path $SrcDir "rtl\system.pas"
    & $FPC_BIN -n -Tlinux -Us -Cn -FD"$BINUTILS_DIR" -XPx86_64-elf- -Fu"$BuildDir" -FE"$BuildDir" -FU"$BuildDir" $systemPas
    if ($LASTEXITCODE -ne 0) { throw "Falha ao compilar system.pas" }

    # 5. Compilar Units Pascal geradas pelo DelSafe na ordem de dependencias
    Write-Host "[4/6] Compilando units Pascal geradas (ports, spinlock, serial, console, gdt, pic, pit, keyboard, multiboot, pmm, heap, vmm, vfs, tarfs, sched, elf64, syscall, idt, shell, kernel)..." -ForegroundColor Yellow
    $genUnits = @(
        (Join-Path $GenDir "ports.pas"),
        (Join-Path $GenDir "spinlock.pas"),
        (Join-Path $GenDir "serial.pas"),
        (Join-Path $GenDir "console.pas"),
        (Join-Path $GenDir "gdt.pas"),
        (Join-Path $GenDir "pic.pas"),
        (Join-Path $GenDir "pit.pas"),
        (Join-Path $GenDir "keyboard.pas"),
        (Join-Path $GenDir "multiboot.pas"),
        (Join-Path $GenDir "pmm.pas"),
        (Join-Path $GenDir "heap.pas"),
        (Join-Path $GenDir "vmm.pas"),
        (Join-Path $GenDir "vfs.pas"),
        (Join-Path $GenDir "tarfs.pas"),
        (Join-Path $GenDir "sched.pas"),
        (Join-Path $GenDir "elf64.pas"),
        (Join-Path $GenDir "syscall.pas"),
        (Join-Path $GenDir "idt.pas"),
        (Join-Path $GenDir "shell.pas"),
        (Join-Path $GenDir "kernel.pas")
    )
    foreach ($unitPas in $genUnits) {
        & $FPC_BIN -n -Tlinux -Cn -O1 -FD"$BINUTILS_DIR" -XPx86_64-elf- -Fu"$BuildDir" -FE"$BuildDir" -FU"$BuildDir" $unitPas
        if ($LASTEXITCODE -ne 0) { throw "Falha ao compilar $unitPas com FPC" }
    }

    $objects = @(
        $bootObj,
        $isrObj,
        (Join-Path $BuildDir "kernel.o"),
        (Join-Path $BuildDir "shell.o"),
        (Join-Path $BuildDir "idt.o"),
        (Join-Path $BuildDir "syscall.o"),
        (Join-Path $BuildDir "elf64.o"),
        (Join-Path $BuildDir "sched.o"),
        (Join-Path $BuildDir "tarfs.o"),
        (Join-Path $BuildDir "vfs.o"),
        (Join-Path $BuildDir "vmm.o"),
        (Join-Path $BuildDir "heap.o"),
        (Join-Path $BuildDir "pmm.o"),
        (Join-Path $BuildDir "multiboot.o"),
        (Join-Path $BuildDir "keyboard.o"),
        (Join-Path $BuildDir "pit.o"),
        (Join-Path $BuildDir "pic.o"),
        (Join-Path $BuildDir "gdt.o"),
        (Join-Path $BuildDir "console.o"),
        (Join-Path $BuildDir "serial.o"),
        (Join-Path $BuildDir "spinlock.o"),
        (Join-Path $BuildDir "ports.o"),
        (Join-Path $BuildDir "system.o")
    )
} else {
    # 3. Transpilar modulos DelSafe -> C99 Bare-Metal (--unit --freestanding)
    Write-Host "[2/6] Transpilando modulos DelSafe -> C99 (.h/.c --freestanding)..." -ForegroundColor Yellow
    Push-Location $ProjectDir
    try {
        foreach ($mod in $delsModules) {
            & $DELSAFEC_BIN emit c $mod --unit --freestanding --silent --out-dir="$GenCDir"
            if ($LASTEXITCODE -ne 0) { throw "Falha ao transpilar $mod para C99 com DelSafe" }
        }
    } finally {
        Pop-Location
    }

    # 4. Localizar Cross-Compiler C99 (Clang padrão + deteccao opcional de x86_64-elf-gcc)
    Write-Host "[3/6] Localizando compilador C99 freestanding..." -ForegroundColor Yellow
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
        throw "Nenhum compilador C99 cross-ELF encontrado (clang.exe ou x86_64-elf-gcc.exe)."
    }

    # 5. Compilar unidades C geradas para objetos ELF64
    Write-Host "[4/6] Compilando unidades C99 geradas (ports, spinlock, serial, console, gdt, pic, pit, keyboard, multiboot, pmm, heap, vmm, vfs, tarfs, sched, elf64, syscall, idt, shell, kernel)..." -ForegroundColor Yellow
    $cModules = @("ports", "spinlock", "serial", "console", "gdt", "pic", "pit", "keyboard", "multiboot", "pmm", "heap", "vmm", "vfs", "tarfs", "sched", "elf64", "syscall", "idt", "shell", "kernel")
    foreach ($m in $cModules) {
        $srcC = Join-Path $GenCDir "$m.c"
        $outObj = Join-Path $BuildDir "$m.o"
        & $CC_BIN @ccArgsBase $srcC -o $outObj
        if ($LASTEXITCODE -ne 0) { throw "Falha ao compilar $srcC com $CC_BIN" }
    }

    $objects = @(
        $bootObj,
        $isrObj,
        (Join-Path $BuildDir "kernel.o"),
        (Join-Path $BuildDir "shell.o"),
        (Join-Path $BuildDir "idt.o"),
        (Join-Path $BuildDir "syscall.o"),
        (Join-Path $BuildDir "elf64.o"),
        (Join-Path $BuildDir "sched.o"),
        (Join-Path $BuildDir "tarfs.o"),
        (Join-Path $BuildDir "vfs.o"),
        (Join-Path $BuildDir "vmm.o"),
        (Join-Path $BuildDir "heap.o"),
        (Join-Path $BuildDir "pmm.o"),
        (Join-Path $BuildDir "multiboot.o"),
        (Join-Path $BuildDir "keyboard.o"),
        (Join-Path $BuildDir "pit.o"),
        (Join-Path $BuildDir "pic.o"),
        (Join-Path $BuildDir "gdt.o"),
        (Join-Path $BuildDir "console.o"),
        (Join-Path $BuildDir "serial.o"),
        (Join-Path $BuildDir "spinlock.o"),
        (Join-Path $BuildDir "ports.o")
    )
}

# 6. Linkagem final com script linker.ld
Write-Host "[5/6] Linkando kernel64.elf..." -ForegroundColor Yellow
& $LD_BIN -T $linkerScript $objects -o $kernel64Elf
if ($LASTEXITCODE -ne 0) { throw "Falha na linkagem com x86_64-elf-ld" }

# 7. Converter para container ELF32 compativel com o Multiboot 1 do QEMU
Write-Host "[6/6] Gerando kernel.elf Multiboot 1..." -ForegroundColor Yellow
& $OBJCOPY_BIN -O elf32-i386 $kernel64Elf $kernelElf
if ($LASTEXITCODE -ne 0) { throw "Falha no objcopy para container Multiboot" }

$size = (Get-Item $kernelElf).Length

# 8. Compilar binario de usuario Ring 3 (hello.elf) e empacotar initrd.tar (USTAR POSIX)
$UserDir = Join-Path $ProjectDir "user"
$UserHelloS = Join-Path $UserDir "hello.s"
$UserLd = Join-Path $UserDir "user.ld"
$UserHelloObj = Join-Path $BuildDir "hello_user.o"
$UserHelloElf = Join-Path $BuildDir "hello.elf"
if ((Test-Path $UserHelloS) -and (Test-Path $UserLd)) {
    & $AS_BIN $UserHelloS -o $UserHelloObj
    if ($LASTEXITCODE -ne 0) { throw "Falha ao montar user\hello.s com GAS" }
    & $LD_BIN -T $UserLd -z "max-page-size=0x1000" -static $UserHelloObj -o $UserHelloElf
    if ($LASTEXITCODE -ne 0) { throw "Falha ao linkar user\hello.elf com ld" }
}

$InitrdDir = Join-Path $ProjectDir "initrd"
$InitrdTar = Join-Path $BuildDir "initrd.tar"
if (Test-Path $InitrdDir) {
    $tarStream = New-Object System.IO.MemoryStream
    $initrdFiles = @()
    $initrdFiles += Get-ChildItem -Path $InitrdDir -File | Sort-Object Name
    if (Test-Path $UserHelloElf) {
        $initrdFiles += Get-Item $UserHelloElf
    }
    foreach ($f in $initrdFiles) {
        $data = [System.IO.File]::ReadAllBytes($f.FullName)
        $hdr = New-Object byte[] 512
        $nameBytes = [System.Text.Encoding]::ASCII.GetBytes($f.Name)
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
    Write-Host "[INITRD] Arquivo USTAR gerado em: $InitrdTar ($tarSize bytes)" -ForegroundColor Cyan
}

Write-Host ""
Write-Host "[SUCESSO] Binario ($Backend) gerado em: $kernelElf ($size bytes)" -ForegroundColor Green
Write-Host "============================================================" -ForegroundColor Green
