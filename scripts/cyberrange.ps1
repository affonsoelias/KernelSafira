param(
    [switch]$DryRun,
    [switch]$HostFwd,
    [string]$QemuBin
)

$ErrorActionPreference = "Stop"

$RootDir = Split-Path -Parent $PSScriptRoot
$BuildDir = Join-Path $RootDir "build"
$KernelElf = Join-Path $BuildDir "kernel.elf"
$InitrdTar = Join-Path $BuildDir "initrd.tar"
$BaseDisk = Join-Path $BuildDir "disk.img"
$BaseVirtio = Join-Path $BuildDir "virtio.img"

if (-not (Test-Path $KernelElf)) {
    Write-Host "[ERROR] build\kernel.elf not found. Run .\scripts\build.ps1 first." -ForegroundColor Red
    exit 1
}

if ([string]::IsNullOrWhiteSpace($QemuBin)) {
    $Candidates = @(
        "C:\msys64\ucrt64\bin\qemu-system-x86_64.exe",
        "C:\Program Files\qemu\qemu-system-x86_64.exe"
    )
    foreach ($c in $Candidates) {
        if (Test-Path $c) { $QemuBin = $c; break }
    }
    if ([string]::IsNullOrWhiteSpace($QemuBin)) {
        $cmd = Get-Command qemu-system-x86_64 -ErrorAction SilentlyContinue
        if ($cmd) { $QemuBin = $cmd.Source }
    }
}

$RouterDisk = Join-Path $BuildDir "disk_router.img"
$BlueDisk = Join-Path $BuildDir "disk_blue.img"
$RedDisk = Join-Path $BuildDir "disk_red.img"

if (-not $DryRun) {
    if (-not (Test-Path $QemuBin)) {
        Write-Host "[ERROR] qemu-system-x86_64 not found." -ForegroundColor Red
        exit 1
    }
    if (Test-Path $BaseDisk) {
        Copy-Item $BaseDisk $RouterDisk -Force
        Copy-Item $BaseDisk $BlueDisk -Force
        Copy-Item $BaseDisk $RedDisk -Force
    }
}

$InitrdArg = @()
if (Test-Path $InitrdTar) {
    $InitrdArg = @("-initrd", $InitrdTar)
}

$RouterArgs = @(
    "-smp", "2", "-kernel", $KernelElf
) + $InitrdArg + @(
    "-drive", "file=$RouterDisk,format=raw,if=ide,index=0,media=disk",
    "-nic", "socket,model=e1000e,mac=52:54:00:10:01:01,mcast=230.0.0.1:1234",
    "-nic", "socket,model=e1000e,mac=52:54:00:20:01:01,mcast=230.0.0.2:1235",
    "-append", "ip=10.10.10.1 mask=255.255.255.0 gw=10.10.10.1 ip1=10.10.20.1 mask1=255.255.255.0 role=router",
    "-name", "Safira Cyber Range - ROUTER/FW (10.10.10.1 <-> 10.10.20.1)"
)

$BlueNetExtra = @()
if ($HostFwd) {
    $BlueNetExtra = @(
        "-nic", "user,model=e1000e,hostfwd=tcp::8080-:80,hostfwd=tcp::2525-:25,hostfwd=tcp::2323-:23,hostfwd=tcp::2222-:2222"
    )
}
$BlueArgs = @(
    "-smp", "2", "-kernel", $KernelElf
) + $InitrdArg + @(
    "-drive", "file=$BlueDisk,format=raw,if=ide,index=0,media=disk",
    "-nic", "socket,model=e1000e,mac=52:54:00:20:01:10,mcast=230.0.0.2:1235"
) + $BlueNetExtra + @(
    "-append", "ip=10.10.20.10 mask=255.255.255.0 gw=10.10.20.1 role=blue",
    "-name", "Safira Cyber Range - BLUE TEAM (10.10.20.10)"
)

$RedArgs = @(
    "-smp", "2", "-kernel", $KernelElf
) + $InitrdArg + @(
    "-drive", "file=$RedDisk,format=raw,if=ide,index=0,media=disk",
    "-nic", "socket,model=e1000e,mac=52:54:00:10:01:10,mcast=230.0.0.1:1234",
    "-append", "ip=10.10.10.10 mask=255.255.255.0 gw=10.10.10.1 role=red",
    "-name", "Safira Cyber Range - RED TEAM (10.10.10.10)"
)

Write-Host "=== Kernel Safira v6.0 Multi-VM Cyber Range ===" -ForegroundColor Cyan
Write-Host "Topology: RED (10.10.10.10) <-> [mcast:1234] ROUTER/FW [mcast:1235] <-> BLUE (10.10.20.10)" -ForegroundColor Green
if ($HostFwd) {
    Write-Host "HostFwd : localhost:8080->80 | 2525->25 | 2323->23 | 2222->2222" -ForegroundColor Yellow
}

if ($DryRun) {
    Write-Host "[DRY-RUN] ROUTER: $QemuBin $($RouterArgs -join ' ')"
    Write-Host "[DRY-RUN] BLUE  : $QemuBin $($BlueArgs -join ' ')"
    Write-Host "[DRY-RUN] RED   : $QemuBin $($RedArgs -join ' ')"
    exit 0
}

Start-Process -FilePath $QemuBin -ArgumentList $RouterArgs
Start-Process -FilePath $QemuBin -ArgumentList $BlueArgs
Start-Process -FilePath $QemuBin -ArgumentList $RedArgs
Write-Host "[OK] Launched 3 Cyber Range VMs (Router/FW, Blue Team, Red Team)." -ForegroundColor Green
