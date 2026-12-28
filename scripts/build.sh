#!/usr/bin/env bash
# ==============================================================================
# Kernel Safira — build.sh
# Portable Bash script for Linux and macOS (Intel & Apple Silicon)
# Pipeline: GAS (Intel) + DelSafe -> Free Pascal or C99 (Clang/GCC ELF) + GNU LD
# ==============================================================================

set -euo pipefail

BACKEND="pascal"
while [ "$#" -gt 0 ]; do
    case "$1" in
        --backend=*)
            BACKEND="${1#--backend=}"
            shift
            ;;
        -b|--backend)
            if [ "$#" -lt 2 ]; then
                echo "[ERROR] Missing argument for $1 (expected: pascal or c)." >&2
                exit 1
            fi
            BACKEND="$2"
            shift 2
            ;;
        -h|--help)
            cat <<'EOF'
Usage: ./scripts/build.sh [--backend=pascal|c]

Options:
  --backend=pascal|c, -b pascal|c   Select freestanding backend (default: pascal)
  -h, --help                        Show this help message

Environment overrides:
  DELSAFEC_BIN, FPC_BIN, AS_BIN, LD_BIN, OBJCOPY_BIN, CC_BIN
EOF
            exit 0
            ;;
        *)
            echo "[ERROR] Unknown option: $1 (use --help)." >&2
            exit 1
            ;;
    esac
done

if [ "$BACKEND" != "pascal" ] && [ "$BACKEND" != "c" ]; then
    echo "[ERROR] Invalid backend '$BACKEND' (expected 'pascal' or 'c')." >&2
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
SRC_DIR="$PROJECT_DIR/src"
GEN_DIR="$PROJECT_DIR/generated"
GEN_C_DIR="$PROJECT_DIR/generated_c"
BUILD_DIR="$PROJECT_DIR/build"
USER_DIR="$PROJECT_DIR/user"
INITRD_DIR="$PROJECT_DIR/initrd"

OS_NAME="$(uname -s)"
ARCH_NAME="$(uname -m)"

# Locate DelSafe compiler
DELSAFEC_BIN="${DELSAFEC_BIN:-$(command -v delsafec || true)}"
if [ -z "$DELSAFEC_BIN" ] || [ ! -x "$DELSAFEC_BIN" ]; then
    echo "[ERROR] 'delsafec' not found in PATH." >&2
    echo "        Build/install DelSafe and ensure 'delsafec' is in PATH, or export DELSAFEC_BIN=/path/to/delsafec." >&2
    exit 1
fi

# Locate GNU cross-binutils (prefer x86_64-elf-*; fall back to native on x86_64 Linux)
USING_CROSS_BINUTILS=1
AS_BIN="${AS_BIN:-$(command -v x86_64-elf-as || true)}"
LD_BIN="${LD_BIN:-$(command -v x86_64-elf-ld || true)}"
OBJCOPY_BIN="${OBJCOPY_BIN:-$(command -v x86_64-elf-objcopy || true)}"

if [ -z "$AS_BIN" ] || [ -z "$LD_BIN" ] || [ -z "$OBJCOPY_BIN" ]; then
    if [ "$OS_NAME" = "Linux" ] && [ "$ARCH_NAME" = "x86_64" ]; then
        AS_BIN="${AS_BIN:-$(command -v as || true)}"
        LD_BIN="${LD_BIN:-$(command -v ld || true)}"
        OBJCOPY_BIN="${OBJCOPY_BIN:-$(command -v objcopy || true)}"
        USING_CROSS_BINUTILS=0
    fi
fi

if [ -z "$AS_BIN" ] || [ -z "$LD_BIN" ] || [ -z "$OBJCOPY_BIN" ]; then
    echo "[ERROR] Missing x86_64-elf binutils (x86_64-elf-as, x86_64-elf-ld, x86_64-elf-objcopy)." >&2
    if [ "$OS_NAME" = "Darwin" ]; then
        echo "        macOS: brew install x86_64-elf-binutils qemu llvm" >&2
    else
        echo "        Linux (Debian/Ubuntu): sudo apt install binutils gcc clang qemu-system-x86 python3" >&2
    fi
    exit 1
fi

if [ "$USING_CROSS_BINUTILS" -eq 1 ]; then
    AS_ARGS=()
    LD_ARGS=()
    BINUTILS_DIR="$(dirname "$AS_BIN")"
    FPC_CROSS_ARGS=(-FD"$BINUTILS_DIR" -XPx86_64-elf-)
else
    AS_ARGS=(--64)
    LD_ARGS=(-m elf_x86_64)
    FPC_CROSS_ARGS=()
fi

if [ "$BACKEND" = "pascal" ]; then
    BACKEND_LABEL="FPC x64"
    FPC_BIN="${FPC_BIN:-$(command -v ppcx64 || true)}"
    if [ -z "$FPC_BIN" ] || [ ! -x "$FPC_BIN" ]; then
        echo "[ERROR] 'ppcx64' (Free Pascal x86_64 compiler) not found." >&2
        echo "        Install FPC (x86_64) or try the C99 backend: ./scripts/build.sh --backend=c" >&2
        exit 1
    fi
else
    BACKEND_LABEL="C99 Bare-Metal"
    CC_BIN="${CC_BIN:-}"
    CLANG_EXTRA_ARGS=()
    if [ -z "$CC_BIN" ]; then
        if command -v clang >/dev/null 2>&1; then
            CC_BIN="$(command -v clang)"
        elif command -v x86_64-elf-gcc >/dev/null 2>&1; then
            CC_BIN="$(command -v x86_64-elf-gcc)"
        elif [ "$OS_NAME" = "Linux" ] && [ "$ARCH_NAME" = "x86_64" ] && command -v gcc >/dev/null 2>&1; then
            CC_BIN="$(command -v gcc)"
        fi
    fi
    if [ -z "$CC_BIN" ]; then
        echo "[ERROR] No freestanding x86_64 C99 compiler found (clang, x86_64-elf-gcc, or gcc on x86_64 Linux)." >&2
        exit 1
    fi
    case "$(basename "$CC_BIN")" in
        *clang*)
            CLANG_EXTRA_ARGS=(--target=x86_64-none-elf -Wno-parentheses-equality)
            ;;
        gcc*)
            CLANG_EXTRA_ARGS=(-m64)
            ;;
    esac
fi

echo "============================================================"
echo "  Building Kernel Safira (GAS Intel + DelSafe -> $BACKEND_LABEL)"
echo "  Host: $OS_NAME ($ARCH_NAME)"
echo "============================================================"

# 1. Prepare output directories
mkdir -p "$BUILD_DIR"
rm -rf "$BUILD_DIR"/*
if [ "$BACKEND" = "pascal" ]; then
    mkdir -p "$GEN_DIR"
else
    mkdir -p "$GEN_C_DIR"
fi

# 2. Assemble boot, ISR, AP trampoline, and 8x16 font routines
echo "[1/6] Assembling boot.s, isr.s, ap_trampoline.s, and font8x16.s with GAS..."
BOOT_OBJ="$BUILD_DIR/boot.o"
ISR_OBJ="$BUILD_DIR/isr.o"
AP_TRAMP_OBJ="$BUILD_DIR/ap_trampoline.o"
FONT_OBJ="$BUILD_DIR/font8x16.o"

"$AS_BIN" "${AS_ARGS[@]}" "$SRC_DIR/boot/boot.s" -o "$BOOT_OBJ"
"$AS_BIN" "${AS_ARGS[@]}" "$SRC_DIR/arch/isr.s" -o "$ISR_OBJ"
"$AS_BIN" "${AS_ARGS[@]}" "$SRC_DIR/arch/ap_trampoline.s" -o "$AP_TRAMP_OBJ"
"$AS_BIN" "${AS_ARGS[@]}" "$SRC_DIR/drivers/font8x16.s" -o "$FONT_OBJ"

MODULES=(
    "arch/ports.dels"
    "sched/spinlock.dels"
    "drivers/serial.dels"
    "arch/gdt.dels"
    "arch/pic.dels"
    "drivers/pit.dels"
    "drivers/speaker.dels"
    "drivers/rtc.dels"
    "drivers/keyboard.dels"
    "drivers/mouse.dels"
    "drivers/pci.dels"
    "drivers/ata.dels"
    "mm/multiboot.dels"
    "mm/pmm.dels"
    "mm/heap.dels"
    "mm/vmm.dels"
    "drivers/virtio.dels"
    "drivers/ac97.dels"
    "arch/acpi.dels"
    "arch/apic.dels"
    "drivers/fb.dels"
    "drivers/console.dels"
    "drivers/e1000.dels"
    "net/firewall.dels"
    "net/net.dels"
    "net/dns.dels"
    "net/tcp.dels"
    "fs/vfs.dels"
    "fs/tarfs.dels"
    "fs/diskfs.dels"
    "sched/sched.dels"
    "ipc/pipe.dels"
    "fs/elf64.dels"
    "sched/syscall.dels"
    "arch/idt.dels"
    "gui/clipboard.dels"
    "gui/files.dels"
    "gui/ide.dels"
    "gui/settings.dels"
    "gui/calendar.dels"
    "gui/calc.dels"
    "gui/taskmgr.dels"
    "gui/notes.dels"
    "gui/browser.dels"
    "gui/imgview.dels"
    "gui/player.dels"
    "gui/secsuite.dels"
    "gui/wm.dels"
    "shell/shell.dels"
    "kernel.dels"
)

UNIT_NAMES=(
    ports spinlock serial gdt pic pit speaker rtc keyboard mouse pci ata
    multiboot pmm heap vmm virtio ac97 acpi apic fb console e1000 firewall
    net dns tcp vfs tarfs diskfs sched pipe elf64 syscall
    idt clipboard files ide settings calendar calc taskmgr notes browser imgview player secsuite wm shell kernel
)

LINKER_SCRIPT="$SRC_DIR/boot/linker.ld"
KERNEL64_ELF="$BUILD_DIR/kernel64.elf"
KERNEL_ELF="$BUILD_DIR/kernel.elf"

OBJECTS=("$BOOT_OBJ" "$ISR_OBJ" "$AP_TRAMP_OBJ" "$FONT_OBJ")

if [ "$BACKEND" = "pascal" ]; then
    echo "[2/6] Transpiling DelSafe modules -> Pascal (--freestanding)..."
    (
        cd "$PROJECT_DIR"
        for mod in "${MODULES[@]}"; do
            "$DELSAFEC_BIN" emit pascal "$SRC_DIR/$mod" --unit --freestanding --silent --out-dir="$GEN_DIR"
        done
    )

    echo "[3/6] Compiling bare-metal RTL (system.pas)..."
    "$FPC_BIN" -n -Tlinux -Us -Cn "${FPC_CROSS_ARGS[@]}" -Fu"$BUILD_DIR" -FE"$BUILD_DIR" -FU"$BUILD_DIR" "$SRC_DIR/rtl/system.pas"

    echo "[4/6] Compiling generated Pascal units (49 modules)..."
    for uname in "${UNIT_NAMES[@]}"; do
        "$FPC_BIN" -n -Tlinux -Cn -O1 "${FPC_CROSS_ARGS[@]}" -Fu"$BUILD_DIR" -FE"$BUILD_DIR" -FU"$BUILD_DIR" "$GEN_DIR/$uname.pas"
    done

    for (( idx=${#UNIT_NAMES[@]}-1; idx>=0; idx-- )); do
        OBJECTS+=("$BUILD_DIR/${UNIT_NAMES[$idx]}.o")
    done
    OBJECTS+=("$BUILD_DIR/system.o")
else
    echo "[2/6] Transpiling DelSafe modules -> C99 (.h/.c --freestanding)..."
    (
        cd "$PROJECT_DIR"
        for mod in "${MODULES[@]}"; do
            "$DELSAFEC_BIN" emit c "$SRC_DIR/$mod" --unit --freestanding --silent --out-dir="$GEN_C_DIR"
        done
    )

    echo "[3/6] Using freestanding C99 compiler: $CC_BIN"
    CC_BASE_ARGS=(
        "${CLANG_EXTRA_ARGS[@]}"
        -std=c99 -ffreestanding -masm=intel -mcmodel=small
        -mno-red-zone -mno-sse -mno-sse2 -mno-mmx
        -fno-stack-protector -fno-pic -fno-pie -O1
        -I"$GEN_C_DIR" -c
    )

    echo "[4/6] Compiling generated C99 units (49 modules)..."
    for uname in "${UNIT_NAMES[@]}"; do
        "$CC_BIN" "${CC_BASE_ARGS[@]}" "$GEN_C_DIR/$uname.c" -o "$BUILD_DIR/$uname.o"
    done

    for (( idx=${#UNIT_NAMES[@]}-1; idx>=0; idx-- )); do
        OBJECTS+=("$BUILD_DIR/${UNIT_NAMES[$idx]}.o")
    done
fi

echo "[5/6] Linking kernel64.elf..."
"$LD_BIN" "${LD_ARGS[@]}" -T "$LINKER_SCRIPT" "${OBJECTS[@]}" -o "$KERNEL64_ELF"

echo "[6/6] Generating Multiboot 1 kernel.elf..."
"$OBJCOPY_BIN" -O elf32-i386 "$KERNEL64_ELF" "$KERNEL_ELF"

# 7. Build Ring 3 userland ELF64 binaries
USER_LD="$USER_DIR/user.ld"
USER_GEN_DIR="$BUILD_DIR/user_gen"
USER_OBJ_DIR="$BUILD_DIR/user_obj"
USER_ELFS=()

if [ -f "$USER_DIR/hello.s" ] && [ -f "$USER_LD" ]; then
    "$AS_BIN" "${AS_ARGS[@]}" "$USER_DIR/hello.s" -o "$BUILD_DIR/hello_user.o"
    "$LD_BIN" "${LD_ARGS[@]}" -T "$USER_LD" -z "max-page-size=0x1000" -static "$BUILD_DIR/hello_user.o" -o "$BUILD_DIR/hello.elf"
    USER_ELFS+=("$BUILD_DIR/hello.elf")
fi

USER_APPS=(fib shell_user pipe_prod pipe_cons edit delscc sasm slink gfx_demo posix_demo fpu_demo top snake)
USER_MODS=(libuser "${USER_APPS[@]}")

if [ -f "$USER_DIR/crt0.s" ] && [ -f "$USER_LD" ]; then
    "$AS_BIN" "${AS_ARGS[@]}" "$USER_DIR/crt0.s" -o "$BUILD_DIR/crt0.o"
    mkdir -p "$USER_GEN_DIR" "$USER_OBJ_DIR"

    if [ "$BACKEND" = "pascal" ]; then
        (
            cd "$PROJECT_DIR"
            for umod in "${USER_MODS[@]}"; do
                "$DELSAFEC_BIN" emit pascal "$USER_DIR/$umod.dels" --unit --freestanding --silent --out-dir="$USER_GEN_DIR"
            done
        )
        cp "$BUILD_DIR/system.ppu" "$USER_OBJ_DIR/system.ppu"
        cp "$BUILD_DIR/system.o" "$USER_OBJ_DIR/system.o"
        for umod in "${USER_MODS[@]}"; do
            "$FPC_BIN" -n -Tlinux -Cn -O1 "${FPC_CROSS_ARGS[@]}" -Fu"$USER_OBJ_DIR" -FE"$USER_OBJ_DIR" -FU"$USER_OBJ_DIR" "$USER_GEN_DIR/$umod.pas"
        done
        for uapp in "${USER_APPS[@]}"; do
            "$LD_BIN" "${LD_ARGS[@]}" -T "$USER_LD" -z "max-page-size=0x1000" -static \
                "$BUILD_DIR/crt0.o" "$USER_OBJ_DIR/$uapp.o" "$USER_OBJ_DIR/libuser.o" "$USER_OBJ_DIR/system.o" \
                -o "$BUILD_DIR/$uapp.elf"
            USER_ELFS+=("$BUILD_DIR/$uapp.elf")
        done
    else
        (
            cd "$PROJECT_DIR"
            for umod in "${USER_MODS[@]}"; do
                "$DELSAFEC_BIN" emit c "$USER_DIR/$umod.dels" --unit --freestanding --silent --out-dir="$USER_GEN_DIR"
            done
        )
        U_CC_BASE_ARGS=(
            "${CLANG_EXTRA_ARGS[@]}"
            -std=c99 -ffreestanding -masm=intel -mcmodel=small
            -mno-red-zone -mno-sse -mno-sse2 -mno-mmx
            -fno-stack-protector -fno-pic -fno-pie -O1
            -I"$USER_GEN_DIR" -c
        )
        for umod in "${USER_MODS[@]}"; do
            "$CC_BIN" "${U_CC_BASE_ARGS[@]}" "$USER_GEN_DIR/$umod.c" -o "$USER_OBJ_DIR/$umod.o"
        done
        for uapp in "${USER_APPS[@]}"; do
            "$LD_BIN" "${LD_ARGS[@]}" -T "$USER_LD" -z "max-page-size=0x1000" -static \
                "$BUILD_DIR/crt0.o" "$USER_OBJ_DIR/$uapp.o" "$USER_OBJ_DIR/libuser.o" \
                -o "$BUILD_DIR/$uapp.elf"
            USER_ELFS+=("$BUILD_DIR/$uapp.elf")
        done
    fi
fi

# 8. Pack initrd.tar in deterministic 512-byte POSIX USTAR format
INITRD_TAR="$BUILD_DIR/initrd.tar"
if [ -d "$INITRD_DIR" ]; then
    if command -v python3 >/dev/null 2>&1; then
        python3 - "$INITRD_DIR" "$INITRD_TAR" "${USER_ELFS[@]}" <<'PY'
import os, sys

initrd_dir = sys.argv[1]
out_tar = sys.argv[2]
user_elfs = sys.argv[3:]

files = []
for name in sorted(os.listdir(initrd_dir)):
    full = os.path.join(initrd_dir, name)
    if os.path.isfile(full):
        ext = os.path.splitext(name)[1].lower()
        if ext in (".dels", ".s"):
            arc_name = f"src/{name}"
        elif ext in (".bmp", ".ppm", ".wav", ".mel"):
            arc_name = f"media/{name}"
        else:
            arc_name = f"etc/{name}"
        files.append((arc_name, full))
for elf_path in user_elfs:
    files.append((f"bin/{os.path.basename(elf_path)}", elf_path))
files.sort(key=lambda item: item[0])

with open(out_tar, "wb") as out:
    for name, path in files:
        with open(path, "rb") as f:
            data = f.read()
        hdr = bytearray(512)
        nb = name.encode("ascii")[:99]
        hdr[0:len(nb)] = nb
        fields = [
            (100, b"0000644\x00"),
            (108, b"0000000\x00"),
            (116, b"0000000\x00"),
            (124, f"{len(data):011o}\x00".encode("ascii")),
            (136, b"00000000000\x00"),
            (148, b"        "),
            (156, b"0"),
            (257, b"ustar\x00"),
            (263, b"00"),
        ]
        for off, val in fields:
            hdr[off:off+len(val)] = val
        chk = sum(hdr)
        hdr[148:156] = f"{chk:06o}\x00 ".encode("ascii")
        out.write(hdr)
        if data:
            out.write(data)
            rem = len(data) % 512
            if rem:
                out.write(b"\x00" * (512 - rem))
    out.write(b"\x00" * 1024)
PY
    else
        STAGE_DIR="$BUILD_DIR/initrd_stage"
        mkdir -p "$STAGE_DIR/bin" "$STAGE_DIR/etc" "$STAGE_DIR/media" "$STAGE_DIR/src"
        for f in "$INITRD_DIR"/*; do
            [ -f "$f" ] || continue
            bn="$(basename "$f")"
            case "$bn" in
                *.dels|*.s) cp "$f" "$STAGE_DIR/src/$bn" ;;
                *.bmp|*.ppm|*.wav|*.mel) cp "$f" "$STAGE_DIR/media/$bn" ;;
                *) cp "$f" "$STAGE_DIR/etc/$bn" ;;
            esac
        done
        for elf_path in "${USER_ELFS[@]}"; do
            cp "$elf_path" "$STAGE_DIR/bin/"
        done
        (
            cd "$STAGE_DIR"
            COPYFILE_DISABLE=1 tar --format=ustar -cf "$INITRD_TAR" bin etc media src
        )
        rm -rf "$STAGE_DIR"
    fi
    TAR_SIZE="$(wc -c < "$INITRD_TAR" | tr -d ' ')"
    echo "[INITRD] USTAR archive generated at: $INITRD_TAR ($TAR_SIZE bytes)"
fi

# 9. Ensure persistent raw disk images exist
DISK_IMG="$BUILD_DIR/disk.img"
if [ ! -f "$DISK_IMG" ]; then
    dd if=/dev/zero of="$DISK_IMG" bs=1024 count=1024 >/dev/null 2>&1
    echo "[DISK] Created 1 MB raw IDE disk image at: $DISK_IMG"
fi
VIRTIO_IMG="$BUILD_DIR/virtio.img"
if [ ! -f "$VIRTIO_IMG" ]; then
    dd if=/dev/zero of="$VIRTIO_IMG" bs=1024 count=64 >/dev/null 2>&1
    echo "[VIRTIO] Created 64 KB raw VirtIO-Blk image at: $VIRTIO_IMG"
fi

KERNEL_SIZE="$(wc -c < "$KERNEL_ELF" | tr -d ' ')"
echo ""
echo "[SUCCESS] Binary ($BACKEND) generated at: $KERNEL_ELF ($KERNEL_SIZE bytes)"
echo "============================================================"
