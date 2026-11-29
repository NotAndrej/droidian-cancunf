#!/usr/bin/env bash
# Assemble a flashable Droidian installer for cancunf.
#
# Ships Droidian plus the only Android super partitions Halium mounts:
#   images/boot.img          our kernel + Droidian initramfs
#   images/vbmeta.img        verification disabled, stock rollback index
#   images/vendor.img        stock Android vendor HALs        (optional)
#   images/vendor_dlkm.img   stock vendor_dlkm               (optional)
#   images/rootfs.img        Droidian rootfs, flashed to userdata
#
# system/system_ext/product are not used by Halium (the Android system comes
# from a system.img inside the rootfs), so they are not shipped.
#
# Env:
#   KERNEL            kernel image (Image.gz)
#   HALIUM_INITRD     initrd.img-halium-generic.lz4
#   MODULES_DIR       modules_install tree
#   ROOTFS            Droidian rootfs image
#   VENDOR_IMG        stock vendor.img
#   VENDOR_DLKM_IMG   stock vendor_dlkm.img
#   ROLLBACK_INDEX    stock vbmeta rollback index (default: 35)
#   OUTDIR            output dir (default: ./installer-out)
set -euo pipefail

: "${KERNEL:?set KERNEL to the kernel image}"
: "${HALIUM_INITRD:?set HALIUM_INITRD to the halium generic initrd}"
: "${ROOTFS:?set ROOTFS to the Droidian rootfs image}"
: "${VENDOR_IMG:?set VENDOR_IMG to the stock vendor.img}"
: "${VENDOR_DLKM_IMG:?set VENDOR_DLKM_IMG to the stock vendor_dlkm.img}"

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
OUTDIR=${OUTDIR:-$PWD/installer-out}
BUILD=${BUILD:-$OUTDIR/staging}
ZIP=${ZIP:-$OUTDIR/droidian-cancunf.zip}
ROLLBACK_INDEX=${ROLLBACK_INDEX:-35}

rm -rf "$BUILD"
mkdir -p "$BUILD/images"

echo ">> initramfs"
HALIUM_INITRD="$HALIUM_INITRD" MODULES_DIR="${MODULES_DIR:-}" OUT="$BUILD/initramfs.lz4" \
	"$here/build-initramfs.sh"

echo ">> boot.img"
KERNEL="$KERNEL" RAMDISK="$BUILD/initramfs.lz4" OUT="$BUILD/images/boot.img" "$here/build-bootimg.sh"

echo ">> vbmeta.img"
OUT="$BUILD/images/vbmeta.img" ROLLBACK_INDEX="$ROLLBACK_INDEX" "$here/build-vbmeta.sh"

echo ">> rootfs.img"
cp --reflink=auto "$ROOTFS" "$BUILD/images/rootfs.img"

echo ">> vendor.img"
cp --reflink=auto "$VENDOR_IMG" "$BUILD/images/vendor.img"
echo ">> vendor_dlkm.img"
cp --reflink=auto "$VENDOR_DLKM_IMG" "$BUILD/images/vendor_dlkm.img"

echo ">> platform-tools"
OUTDIR="$BUILD/platform-tools" "$here/fetch-platform-tools.sh"

echo ">> flash front-ends"
install -m 0755 "$here/../installer/flash.sh" "$BUILD/flash.sh"
install -m 0644 "$here/../installer/flash.bat" "$BUILD/flash.bat"

echo ">> zipping"
mkdir -p "$OUTDIR"
rm -f "$ZIP"
( cd "$BUILD" && zip -q -r -9 "$ZIP" . )
echo ">> $ZIP ($(stat -c%s "$ZIP") bytes)"
unzip -l "$ZIP" | tail -20