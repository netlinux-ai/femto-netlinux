#!/bin/bash
# Build Femto NetLinux x86_64 ISO
# Requires: genisoimage isolinux syslinux-utils
# Requires: pre-built bzImage and static busybox

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BZIMAGE="${1:-$HOME/linux/arch/x86/boot/bzImage}"
BUSYBOX="${2:-$HOME/busybox-x86/busybox}"
DATETIME="$(date +%y%m%d%H%M%S)"

echo "Femto NetLinux x86_64 ISO builder"
echo "bzImage: $BZIMAGE"
echo "busybox: $BUSYBOX"
echo "ISO name: $DATETIME.iso"

if [ ! -f "$BZIMAGE" ]; then
    echo "Error: bzImage not found at $BZIMAGE"
    exit 1
fi

if [ ! -f "$BUSYBOX" ]; then
    echo "Error: busybox not found at $BUSYBOX"
    exit 1
fi

WORKDIR="$(mktemp -d)"
trap "rm -rf $WORKDIR" EXIT

# Build init.cpio
echo "Building initramfs..."
CPIODIR="$WORKDIR/cpio"
mkdir -p "$CPIODIR"/{dev,proc,sys,tmp,var/www/cgi-bin,etc,usr/share/udhcpc}
cp "$BUSYBOX" "$CPIODIR/busybox"
cp "$SCRIPT_DIR/cpio/init" "$CPIODIR/init"
cp "$SCRIPT_DIR/cpio/usr/share/udhcpc/default.script" "$CPIODIR/usr/share/udhcpc/default.script"
chmod +x "$CPIODIR/busybox" "$CPIODIR/init" "$CPIODIR/usr/share/udhcpc/default.script"
(cd "$CPIODIR" && find . | cpio -o -H newc > "$WORKDIR/init.cpio" 2>/dev/null)

# Build ISO
echo "Building ISO..."
ISODIR="$WORKDIR/isoroot"
mkdir -p "$ISODIR"

# Find isolinux files
for dir in /usr/lib/ISOLINUX /usr/lib/syslinux /usr/share/syslinux; do
    if [ -f "$dir/isolinux.bin" ]; then
        cp "$dir/isolinux.bin" "$ISODIR/"
        break
    fi
done

for dir in /usr/lib/syslinux/modules/bios /usr/lib/syslinux /usr/share/syslinux; do
    if [ -f "$dir/ldlinux.c32" ]; then
        cp "$dir/ldlinux.c32" "$ISODIR/"
        break
    fi
done

cp "$BZIMAGE" "$ISODIR/bzImage"
cp "$WORKDIR/init.cpio" "$ISODIR/initrd"

cat > "$ISODIR/isolinux.cfg" << EOF
DEFAULT linux
LABEL linux
    KERNEL bzImage
    APPEND initrd=initrd console=tty0 console=ttyS0,115200
EOF

genisoimage -J -r -o "$DATETIME.iso" \
    -b isolinux.bin -c boot.cat \
    -no-emul-boot -boot-load-size 4 -boot-info-table \
    "$ISODIR" 2>/dev/null

isohybrid "$DATETIME.iso"

echo ""
echo "Built: $DATETIME.iso ($(du -h "$DATETIME.iso" | cut -f1))"
echo ""
echo "Test with:"
echo "  qemu-system-x86_64 -cdrom $DATETIME.iso -m 512 -nographic -serial mon:stdio \\"
echo "      -netdev user,id=net0 -device virtio-net-pci,netdev=net0"
