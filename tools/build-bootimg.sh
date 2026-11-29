#!/usr/bin/env bash
# Build the header-v4 boot.img (kernel + Droidian initramfs).
#
# The vendor_boot (DTB + first-stage ramdisk) and dtbo stay stock, so this
# script produces boot.img only. The result is unsigned; flash it together
# with a vbmeta image whose verification flags are disabled.
#
# Required:
#   KERNEL    kernel image (e.g. Image.gz)
#   RAMDISK   initramfs (lz4)
#
# Optional:
#   OUT             output path        (default: ./boot.img)
#   MBOOTIMG        mkbootimg command  (default: mkbootimg)
#   PAGE            page size          (default: 4096)
#   CMDLINE         boot cmdline       (default: console=tty0, for fbcon/Tux)
#   OS_VERSION      (default: 12.0.0)
#   OS_PATCH_LEVEL  (default: 2099-12)
set -euo pipefail

: "${KERNEL:?set KERNEL to the kernel image}"
: "${RAMDISK:?set RAMDISK to the initramfs}"

OUT=${OUT:-$PWD/boot.img}
MBOOTIMG=${MBOOTIMG:-mkbootimg}
PAGE=${PAGE:-4096}
CMDLINE=${CMDLINE:-console=tty0}
OS_VERSION=${OS_VERSION:-12.0.0}
OS_PATCH_LEVEL=${OS_PATCH_LEVEL:-2099-12}

for f in "$KERNEL" "$RAMDISK"; do
	[ -f "$f" ] || { echo "missing: $f" >&2; exit 1; }
done

"$MBOOTIMG" \
	--header_version 4 --pagesize "$PAGE" \
	--kernel "$KERNEL" --ramdisk "$RAMDISK" \
	--cmdline "$CMDLINE" \
	--os_version "$OS_VERSION" --os_patch_level "$OS_PATCH_LEVEL" \
	--output "$OUT"

echo ">> $OUT ($(stat -c%s "$OUT") bytes)"
unpack_bootimg --boot_img "$OUT" --out "$(mktemp -d)" 2>/dev/null | head -8 || true