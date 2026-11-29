#!/usr/bin/env bash
# Build a header-v4 boot.img + vendor_boot.img pair and regenerate the
# self-contained AVB hash footers (for devices that have no vbmeta partition).
#
# Everything caller/device specific is supplied via the environment; this
# script assumes nothing about the host layout.
#
# Required:
#   KERNEL             path to the kernel image (e.g. Image.gz)
#   RAMDISK            path to the initramfs (cpio.gz)
#   DTB                path to the device tree blob
#   STOCK_BOOT         a stock boot.img       (for AVB salt + partition size)
#   STOCK_VENDOR_BOOT  a stock vendor_boot.img
#
# Optional:
#   OUTDIR         output directory            (default: ./out)
#   MBOOTIMG       mkbootimg command or path   (default: mkbootimg)
#   AVBTOOL        avbtool command or path     (default: avbtool)
#   PAGE BASE KERNEL_OFF RAMDISK_OFF TAGS_OFF DTB_OFF
#   BOOT_CMDLINE VENDOR_CMDLINE
#   OS_VERSION OS_PATCH_LEVEL                  (omit to leave unset)
set -euo pipefail

: "${KERNEL:?set KERNEL to the kernel image}"
: "${RAMDISK:?set RAMDISK to the initramfs}"
: "${DTB:?set DTB to the device tree blob}"
: "${STOCK_BOOT:?set STOCK_BOOT to a stock boot.img}"
: "${STOCK_VENDOR_BOOT:?set STOCK_VENDOR_BOOT to a stock vendor_boot.img}"

OUTDIR=${OUTDIR:-$PWD/out}
MBOOTIMG=${MBOOTIMG:-mkbootimg}
AVBTOOL=${AVBTOOL:-avbtool}

PAGE=${PAGE:-4096}
BASE=${BASE:-0x40000000}
KERNEL_OFF=${KERNEL_OFF:-0x00000000}
RAMDISK_OFF=${RAMDISK_OFF:-0x26f00000}
TAGS_OFF=${TAGS_OFF:-0x07c80000}
DTB_OFF=${DTB_OFF:-0x07c80000}

BOOT_CMDLINE=${BOOT_CMDLINE:-"panic=10 loglevel=8"}
VENDOR_CMDLINE=${VENDOR_CMDLINE:-"bootopt=64S3,32N2,64N2"}

OS_ARGS=()
[ -n "${OS_VERSION:-}" ]     && OS_ARGS+=(--os_version "$OS_VERSION")
[ -n "${OS_PATCH_LEVEL:-}" ] && OS_ARGS+=(--os_patch_level "$OS_PATCH_LEVEL")

mkdir -p "$OUTDIR"
for f in "$KERNEL" "$RAMDISK" "$DTB" "$STOCK_BOOT" "$STOCK_VENDOR_BOOT"; do
  [ -f "$f" ] || { echo "missing input: $f" >&2; exit 1; }
done

echo "kernel  : $KERNEL"
echo "dtb     : $DTB"
echo "ramdisk : $RAMDISK"

# boot.img (v4): kernel + generic ramdisk
"$MBOOTIMG" \
  --header_version 4 --pagesize "$PAGE" \
  --kernel "$KERNEL" --ramdisk "$RAMDISK" \
  --cmdline "$BOOT_CMDLINE" "${OS_ARGS[@]}" \
  --output "$OUTDIR/boot.img"

# vendor_boot.img (v4): dtb + vendor ramdisk.
# The same initramfs is placed in both the boot and vendor ramdisks because a
# bootloader may use the vendor ramdisk as the initramfs instead of the boot
# one; duplicating it means /init exists either way.
"$MBOOTIMG" \
  --header_version 4 --pagesize "$PAGE" \
  --base "$BASE" \
  --kernel_offset "$KERNEL_OFF" \
  --ramdisk_offset "$RAMDISK_OFF" \
  --tags_offset "$TAGS_OFF" \
  --dtb_offset "$DTB_OFF" \
  --dtb "$DTB" \
  --vendor_ramdisk "$RAMDISK" \
  --vendor_cmdline "$VENDOR_CMDLINE" \
  --vendor_boot "$OUTDIR/vendor_boot.img"

# Regenerate AVB hash footers so the digest matches the freshly built images.
# Stock footers are typically Algorithm:NONE (plain sha256); carrying a stale
# footer makes the bootloader reject the image. There is no vbmeta partition on
# this device, so each image's footer must be self-consistent.
fix_avb() {
  local img="$1" stock="$2" name="$3" salt psize
  salt=$("$AVBTOOL" info_image --image "$stock" 2>/dev/null | awk '/Salt:/{print $2; exit}' || true)
  psize=$(stat -c%s "$stock")
  echo "AVB: $img  partition_size=$psize  name=$name  salt=${salt:-(none)}"
  "$AVBTOOL" add_hash_footer --image "$img" \
    --partition_name "$name" --partition_size "$psize" \
    --hash_algorithm sha256 --algorithm NONE ${salt:+--salt "$salt"}
}

fix_avb "$OUTDIR/boot.img" "$STOCK_BOOT" boot
fix_avb "$OUTDIR/vendor_boot.img" "$STOCK_VENDOR_BOOT" vendor_boot

echo "== verify =="
"$AVBTOOL" verify_image --image "$OUTDIR/boot.img"
"$AVBTOOL" verify_image --image "$OUTDIR/vendor_boot.img"
echo "done: $OUTDIR/boot.img $OUTDIR/vendor_boot.img"