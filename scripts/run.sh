#!/usr/bin/env bash
# ==============================================================================
# Kernel Safira — run.sh
# Portable Bash script for running and testing Kernel Safira in QEMU (Linux/macOS)
# ==============================================================================

set -euo pipefail

TEST_MODE=0
while [ "$#" -gt 0 ]; do
    case "$1" in
        -t|--test)
            TEST_MODE=1
            shift
            ;;
        -h|--help)
            cat <<'EOF'
Usage: ./scripts/run.sh [--test]

Options:
  -t, --test    Run automated headless 2-boot regression & SafiraFS v2 persistence test
  -h, --help    Show this help message

Environment overrides:
  QEMU_BIN      Path to qemu-system-x86_64
EOF
            exit 0
            ;;
        *)
            echo "[ERROR] Unknown option: $1 (use --help)." >&2
            exit 1
            ;;
    esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_DIR="$PROJECT_DIR/build"
KERNEL_ELF="$BUILD_DIR/kernel.elf"
INITRD_TAR="$BUILD_DIR/initrd.tar"
DISK_IMG="$BUILD_DIR/disk.img"
VIRTIO_IMG="$BUILD_DIR/virtio.img"

QEMU_BIN="${QEMU_BIN:-$(command -v qemu-system-x86_64 || true)}"
if [ -z "$QEMU_BIN" ] || [ ! -x "$QEMU_BIN" ]; then
    echo "[ERROR] 'qemu-system-x86_64' not found in PATH." >&2
    if [ "$(uname -s)" = "Darwin" ]; then
        echo "        macOS: brew install qemu" >&2
    else
        echo "        Linux (Debian/Ubuntu): sudo apt install qemu-system-x86" >&2
    fi
    exit 1
fi

if [ ! -f "$KERNEL_ELF" ]; then
    echo "Binary not found. Starting build..."
    "$SCRIPT_DIR/build.sh"
fi

if [ ! -f "$DISK_IMG" ]; then
    dd if=/dev/zero of="$DISK_IMG" bs=1024 count=1024 >/dev/null 2>&1
fi
if [ ! -f "$VIRTIO_IMG" ]; then
    dd if=/dev/zero of="$VIRTIO_IMG" bs=1024 count=64 >/dev/null 2>&1
fi

normalize_file() {
    local src="$1"
    tr -d '\r' < "$src" | awk '{lines[NR]=$0} END{end=NR; while(end>0 && lines[end]=="") end--; for(i=1;i<=end;i++) print lines[i]}'
}

invoke_headless_boot() {
    local disk_path="$1"
    local virtio_path="$2"
    local log_path="$3"
    rm -f "$log_path"

    local qemu_args=(-kernel "$KERNEL_ELF")
    if [ -f "$INITRD_TAR" ]; then
        qemu_args+=(-initrd "$INITRD_TAR")
    fi
    qemu_args+=(
        -smp 2
        -drive "file=$disk_path,format=raw,if=ide,index=0,media=disk"
        -drive "file=$virtio_path,format=raw,if=none,id=vd0"
        -device "virtio-blk-pci,drive=vd0,disable-modern=on"
        -nic "user,model=e1000e"
        -audiodev "none,id=snd0"
        -device "AC97,audiodev=snd0"
        -display none
        -serial "file:$log_path"
        -no-reboot
    )

    "$QEMU_BIN" "${qemu_args[@]}" >/dev/null 2>&1 &
    local qpid=$!

    local waited=0
    while [ "$waited" -lt 80 ]; do
        sleep 0.1
        waited=$((waited + 1))
        if [ -f "$log_path" ] && grep -q "safira> " "$log_path" 2>/dev/null; then
            sleep 0.15
            break
        fi
        if ! kill -0 "$qpid" 2>/dev/null; then
            break
        fi
    done

    if kill -0 "$qpid" 2>/dev/null; then
        kill "$qpid" 2>/dev/null || true
        sleep 0.1
        kill -9 "$qpid" 2>/dev/null || true
        wait "$qpid" 2>/dev/null || true
    fi

    [ -f "$log_path" ]
}

verify_diskfs_image() {
    local disk_path="$1"
    if command -v python3 >/dev/null 2>&1; then
        python3 - "$disk_path" <<'PY'
import sys

with open(sys.argv[1], "rb") as f:
    data = f.read(16384)
if len(data) < 16384:
    print("[FAIL] disk_test.img is smaller than 16 KB", file=sys.stderr)
    sys.exit(1)
magic = int.from_bytes(data[0:4], "little")
if magic != 0x53414646:
    print(f"[FAIL] Invalid DiskFS magic on disk_test.img: 0x{magic:08X} (expected 0x53414646)", file=sys.stderr)
    sys.exit(1)
if b"persist.txt" not in data:
    print("[FAIL] persist.txt entry not found in DiskFS directory sectors!", file=sys.stderr)
    sys.exit(1)
if b"SAFIRA_DISK_OK" not in data:
    print("[FAIL] SAFIRA_DISK_OK payload not found in DiskFS data sectors!", file=sys.stderr)
    sys.exit(1)
PY
    else
        local magic_hex
        magic_hex="$(od -An -tx4 -N4 "$disk_path" | tr -d ' \n' | tr 'a-f' 'A-F')"
        if [ "$magic_hex" != "53414646" ]; then
            echo "[FAIL] Invalid DiskFS magic on disk_test.img: 0x$magic_hex (expected 0x53414646)" >&2
            return 1
        fi
        if ! LC_ALL=C head -c 16384 "$disk_path" | grep -aq "persist.txt"; then
            echo "[FAIL] persist.txt entry not found in DiskFS directory sectors!" >&2
            return 1
        fi
        if ! LC_ALL=C head -c 16384 "$disk_path" | grep -aq "SAFIRA_DISK_OK"; then
            echo "[FAIL] SAFIRA_DISK_OK payload not found in DiskFS data sectors!" >&2
            return 1
        fi
    fi
}

if [ "$TEST_MODE" -eq 1 ]; then
    EXPECTED_PATH="$PROJECT_DIR/tests/expected_serial.log"
    ACTUAL_PATH="$BUILD_DIR/serial_test.log"
    TEST_DISK="$BUILD_DIR/disk_test.img"
    TEST_VIRTIO="$BUILD_DIR/virtio_test.img"

    dd if=/dev/zero of="$TEST_DISK" bs=1024 count=1024 >/dev/null 2>&1
    dd if=/dev/zero of="$TEST_VIRTIO" bs=1024 count=64 >/dev/null 2>&1

    EXPECTED_TMP="$BUILD_DIR/expected_norm.log"
    ACTUAL_TMP="$BUILD_DIR/actual_norm.log"
    normalize_file "$EXPECTED_PATH" > "$EXPECTED_TMP"

    echo "Running headless test Boot #1 in QEMU (fresh 1 MB disk)..."
    if ! invoke_headless_boot "$TEST_DISK" "$TEST_VIRTIO" "$ACTUAL_PATH"; then
        echo "[FAIL] Serial log was not generated by QEMU (Boot #1)." >&2
        exit 1
    fi
    normalize_file "$ACTUAL_PATH" > "$ACTUAL_TMP"
    if ! diff -u "$EXPECTED_TMP" "$ACTUAL_TMP"; then
        echo "[FAIL] Serial output mismatch on Boot #1!" >&2
        exit 1
    fi

    verify_diskfs_image "$TEST_DISK"

    echo "Running headless test Boot #2 in QEMU (reboot persistence check)..."
    if ! invoke_headless_boot "$TEST_DISK" "$TEST_VIRTIO" "$ACTUAL_PATH"; then
        echo "[FAIL] Serial log was not generated by QEMU (Boot #2)." >&2
        exit 1
    fi
    normalize_file "$ACTUAL_PATH" > "$ACTUAL_TMP"
    if ! diff -u "$EXPECTED_TMP" "$ACTUAL_TMP"; then
        echo "[FAIL] Serial output mismatch on Boot #2!" >&2
        exit 1
    fi

    rm -f "$EXPECTED_TMP" "$ACTUAL_TMP"
    echo "[PASS] Serial output matches expected baseline (Boot #1 + DiskFS persistence + Boot #2)."
    exit 0
fi

echo "Starting Kernel Safira in QEMU..."
echo "Serial logs will be printed to this terminal (UART COM1)."
echo "Press Ctrl+C or close the QEMU window to exit."
echo ""

QEMU_ARGS=(
    -smp 2
    -kernel "$KERNEL_ELF"
    -drive "file=$DISK_IMG,format=raw,if=ide,index=0,media=disk"
    -drive "file=$VIRTIO_IMG,format=raw,if=none,id=vd0"
    -device "virtio-blk-pci,drive=vd0,disable-modern=on"
    -nic "user,model=e1000e"
    -serial stdio
    -name "Kernel Safira v5.0 (x86_64 DelSafe -> FPC / C99)"
)
if [ "$(uname -s)" = "Darwin" ]; then
    QEMU_ARGS+=(-audiodev "coreaudio,id=snd0" -device "AC97,audiodev=snd0")
else
    QEMU_ARGS+=(-device "AC97")
fi
if [ -f "$INITRD_TAR" ]; then
    QEMU_ARGS+=(-initrd "$INITRD_TAR")
fi

exec "$QEMU_BIN" "${QEMU_ARGS[@]}"
