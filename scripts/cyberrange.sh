#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
KERNEL_ELF="$BUILD_DIR/kernel.elf"
INITRD_TAR="$BUILD_DIR/initrd.tar"
BASE_DISK="$BUILD_DIR/disk.img"
QEMU_BIN="${QEMU_BIN:-qemu-system-x86_64}"

DRY_RUN=0
HOST_FWD=0
for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=1 ;;
        --hostfwd) HOST_FWD=1 ;;
        *) echo "Usage: $0 [--dry-run] [--hostfwd]"; exit 1 ;;
    esac
done

if [ ! -f "$KERNEL_ELF" ]; then
    echo "[ERROR] build/kernel.elf not found. Run ./scripts/build.sh first."
    exit 1
fi

ROUTER_DISK="$BUILD_DIR/disk_router.img"
BLUE_DISK="$BUILD_DIR/disk_blue.img"
RED_DISK="$BUILD_DIR/disk_red.img"

if [ "$DRY_RUN" -eq 0 ] && [ -f "$BASE_DISK" ]; then
    cp -f "$BASE_DISK" "$ROUTER_DISK"
    cp -f "$BASE_DISK" "$BLUE_DISK"
    cp -f "$BASE_DISK" "$RED_DISK"
fi

INITRD_ARGS=()
if [ -f "$INITRD_TAR" ]; then
    INITRD_ARGS=(-initrd "$INITRD_TAR")
fi

ROUTER_ARGS=(
    -smp 2 -kernel "$KERNEL_ELF" "${INITRD_ARGS[@]}"
    -drive "file=$ROUTER_DISK,format=raw,if=ide,index=0,media=disk"
    -nic "socket,model=e1000e,mac=52:54:00:10:01:01,mcast=230.0.0.1:1234"
    -nic "socket,model=e1000e,mac=52:54:00:20:01:01,mcast=230.0.0.2:1235"
    -append "ip=10.10.10.1 mask=255.255.255.0 gw=10.10.10.1 ip1=10.10.20.1 mask1=255.255.255.0 role=router"
    -name "Safira Cyber Range - ROUTER/FW (10.10.10.1 <-> 10.10.20.1)"
)

BLUE_EXTRA=()
if [ "$HOST_FWD" -eq 1 ]; then
    BLUE_EXTRA=(-nic "user,model=e1000e,hostfwd=tcp::8080-:80,hostfwd=tcp::2525-:25,hostfwd=tcp::2323-:23,hostfwd=tcp::2222-:2222")
fi
BLUE_ARGS=(
    -smp 2 -kernel "$KERNEL_ELF" "${INITRD_ARGS[@]}"
    -drive "file=$BLUE_DISK,format=raw,if=ide,index=0,media=disk"
    -nic "socket,model=e1000e,mac=52:54:00:20:01:10,mcast=230.0.0.2:1235"
    "${BLUE_EXTRA[@]}"
    -append "ip=10.10.20.10 mask=255.255.255.0 gw=10.10.20.1 role=blue"
    -name "Safira Cyber Range - BLUE TEAM (10.10.20.10)"
)

RED_ARGS=(
    -smp 2 -kernel "$KERNEL_ELF" "${INITRD_ARGS[@]}"
    -drive "file=$RED_DISK,format=raw,if=ide,index=0,media=disk"
    -nic "socket,model=e1000e,mac=52:54:00:10:01:10,mcast=230.0.0.1:1234"
    -append "ip=10.10.10.10 mask=255.255.255.0 gw=10.10.10.1 role=red"
    -name "Safira Cyber Range - RED TEAM (10.10.10.10)"
)

echo "=== Kernel Safira v6.0 Multi-VM Cyber Range ==="
echo "Topology: RED (10.10.10.10) <-> [mcast:1234] ROUTER/FW [mcast:1235] <-> BLUE (10.10.20.10)"
if [ "$HOST_FWD" -eq 1 ]; then
    echo "HostFwd : localhost:8080->80 | 2525->25 | 2323->23 | 2222->2222"
fi

if [ "$DRY_RUN" -eq 1 ]; then
    echo "[DRY-RUN] ROUTER: $QEMU_BIN ${ROUTER_ARGS[*]}"
    echo "[DRY-RUN] BLUE  : $QEMU_BIN ${BLUE_ARGS[*]}"
    echo "[DRY-RUN] RED   : $QEMU_BIN ${RED_ARGS[*]}"
    exit 0
fi

"$QEMU_BIN" "${ROUTER_ARGS[@]}" &
"$QEMU_BIN" "${BLUE_ARGS[@]}" &
"$QEMU_BIN" "${RED_ARGS[@]}" &
echo "[OK] Launched 3 Cyber Range VMs (Router/FW, Blue Team, Red Team)."
wait
