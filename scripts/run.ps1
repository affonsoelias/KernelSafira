# ==============================================================================
# Kernel Safira — run.ps1
# Script PowerShell para execucao e teste automatizado do Kernel no QEMU
# ==============================================================================

param(
    [switch]$Test
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectDir = Split-Path -Parent $ScriptDir
$BuildDir = Join-Path $ProjectDir "build"
$KernelElf = Join-Path $BuildDir "kernel.elf"
$InitrdTar = Join-Path $BuildDir "initrd.tar"
$QemuBin = "C:\msys64\ucrt64\bin\qemu-system-x86_64.exe"

# Compilar automaticamente se o binario nao existir
if (-not (Test-Path $KernelElf)) {
    Write-Host "Binario nao encontrado. Iniciando compilacao..." -ForegroundColor Yellow
    & (Join-Path $ScriptDir "build.ps1")
}

if ($Test) {
    $ExpectedPath = Join-Path $ProjectDir "tests\expected_serial.log"
    $ActualPath = Join-Path $BuildDir "serial_test.log"
    if (Test-Path $ActualPath) { Remove-Item $ActualPath -Force }

    Write-Host "Executando teste headless no QEMU (UART COM1)..." -ForegroundColor Cyan
    $qemuArgs = @("-kernel", $KernelElf)
    if (Test-Path $InitrdTar) {
        $qemuArgs += @("-initrd", $InitrdTar)
    }
    $qemuArgs += @("-display", "none", "-serial", "file:$ActualPath", "-no-reboot")
    $proc = Start-Process -FilePath $QemuBin `
        -ArgumentList $qemuArgs `
        -PassThru
    Start-Sleep -Seconds 2
    if (-not $proc.HasExited) {
        Stop-Process -Id $proc.Id -Force
        Start-Sleep -Milliseconds 200
    }

    if (-not (Test-Path $ActualPath)) {
        Write-Host "[FAIL] Log serial nao foi gerado pelo QEMU." -ForegroundColor Red
        exit 1
    }

    $expected = ((Get-Content $ExpectedPath -Raw) -replace "`r`n", "`n").TrimEnd()
    $actual = ((Get-Content $ActualPath -Raw) -replace "`r`n", "`n").TrimEnd()

    if ($expected -eq $actual) {
        Write-Host "[PASS] Saida serial identica ao baseline esperado." -ForegroundColor Green
        exit 0
    } else {
        Write-Host "[FAIL] Divergencia na saida serial!" -ForegroundColor Red
        Write-Host "--- Esperado ---" -ForegroundColor Yellow
        Write-Host $expected
        Write-Host "--- Obtido ---" -ForegroundColor Yellow
        Write-Host $actual
        exit 1
    }
}

Write-Host "Iniciando Kernel Safira no QEMU..." -ForegroundColor Cyan
Write-Host "Logs seriais serao exibidos no terminal (UART COM1)." -ForegroundColor Green
Write-Host "Pressione Ctrl+C ou feche a janela do QEMU para sair." -ForegroundColor DarkGray
Write-Host ""

if (Test-Path $InitrdTar) {
    & $QemuBin -kernel $KernelElf -initrd $InitrdTar -serial stdio -name "Kernel Safira (x86_64 DelSafe -> Free Pascal)"
} else {
    & $QemuBin -kernel $KernelElf -serial stdio -name "Kernel Safira (x86_64 DelSafe -> Free Pascal)"
}
