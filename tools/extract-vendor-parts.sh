#!/usr/bin/env bash
# Extract the super partitions Halium actually mounts (vendor, vendor_dlkm)
# from a factory firmware zip, without ever keeping the zip and the expanded
# image on disk at the same time.
#
# Halium's initramfs mounts /vendor and /vendor_dlkm from the dynpart mappings;
# everything else in super (system/system_ext/product) is unused because the
# Android system comes from a system.img inside the Droidian rootfs.
#
# Env:
#   FIRMWARE_ZIP  factory firmware zip  (default below)
#   DEST          output directory      (default: ./vendor-parts)
#   SLOT          slot to extract       (default: 0)
#   KEEP_ZIP      1 to keep the zip     (default: 0)
set -euo pipefail

FIRMWARE_ZIP=${FIRMWARE_ZIP:-}
[ -n "$FIRMWARE_ZIP" ] || { echo "set FIRMWARE_ZIP to the factory firmware zip" >&2; exit 1; }
DEST=${DEST:-$PWD/vendor-parts}
SLOT=${SLOT:-0}
KEEP_ZIP=${KEEP_ZIP:-0}

# Work on disk, never in /tmp: the intermediate images are multi-gigabyte.
tmp=$(mktemp -d "${WORKDIR:-/var/tmp}/cancunf-vendor.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$DEST"

mapfile -t names < <(unzip -Z1 "$FIRMWARE_ZIP" \
	| grep -E '^super\.img_sparsechunk\.[0-9]+$' | sort -V)
[ "${#names[@]}" -gt 0 ] || { echo "no super chunks in $FIRMWARE_ZIP" >&2; exit 1; }

echo ">> streaming ${#names[@]} chunks -> $tmp/super.sparse.img"
: > "$tmp/super.sparse.img"
for n in "${names[@]}"; do
	unzip -p "$FIRMWARE_ZIP" "$n" >> "$tmp/super.sparse.img"
done

if [ "$KEEP_ZIP" != "1" ]; then
	echo ">> removing $FIRMWARE_ZIP (frees $(du -h "$FIRMWARE_ZIP" | cut -f1))"
	rm -f "$FIRMWARE_ZIP"
fi

echo ">> expanding to raw"
simg2img "$tmp/super.sparse.img" "$tmp/super.raw"
rm -f "$tmp/super.sparse.img"

echo ">> extracting vendor + vendor_dlkm (slot $SLOT)"
suffix=$( [ "$SLOT" = 0 ] && echo _a || echo _b )
lpunpack -p "vendor${suffix}" -p "vendor_dlkm${suffix}" "$tmp/super.raw" "$DEST" \
	|| lpunpack -p vendor -p vendor_dlkm "$tmp/super.raw" "$DEST"

rm -f "$tmp/super.raw"
ls -lh "$DEST"