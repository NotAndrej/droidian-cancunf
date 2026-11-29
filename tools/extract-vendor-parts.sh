#!/usr/bin/env bash
# Extract the super partitions Halium actually mounts (vendor, vendor_dlkm)
# from a factory firmware zip.
#
# Halium's initramfs mounts /vendor and /vendor_dlkm from the dynpart mappings;
# everything else in super (system/system_ext/product) is unused because the
# Android system comes from a system.img inside the Droidian rootfs.
#
# Note on the chunks: super.img_sparsechunk.N are each a COMPLETE sparse image
# of the same nominal size, holding only their own slice of data. Concatenating
# them and running simg2img only decodes the first slice; simg2img must be
# given all slices as separate input files.
#
# Env:
#   FIRMWARE_ZIP  factory firmware zip  (required)
#   DEST          output directory      (default: ./vendor-parts)
#   SLOT          slot to extract       (default: 0 -> _a)
#   KEEP_ZIP      1 to keep the zip     (default: 0)
#   WORKDIR       scratch parent        (default: /var/tmp)
set -euo pipefail

FIRMWARE_ZIP=${FIRMWARE_ZIP:-}
[ -n "$FIRMWARE_ZIP" ] || { echo "set FIRMWARE_ZIP to the factory firmware zip" >&2; exit 1; }
DEST=${DEST:-$PWD/vendor-parts}
SLOT=${SLOT:-0}
KEEP_ZIP=${KEEP_ZIP:-0}

# Work on disk, never in /tmp: the intermediates are multi-gigabyte.
tmp=$(mktemp -d "${WORKDIR:-/var/tmp}/cancunf-vendor.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$DEST"

mapfile -t names < <(unzip -Z1 "$FIRMWARE_ZIP" \
	| grep -E '^super\.img_sparsechunk\.[0-9]+$' | sort -V)
[ "${#names[@]}" -gt 0 ] || { echo "no super chunks in $FIRMWARE_ZIP" >&2; exit 1; }
echo ">> ${#names[@]} super chunks"

echo ">> extracting chunks -> $tmp"
files=()
for n in "${names[@]}"; do
	out="$tmp/${n##*.}"
	unzip -p "$FIRMWARE_ZIP" "$n" > "$out"
	files+=("$out")
done

if [ "$KEEP_ZIP" != "1" ]; then
	echo ">> removing $FIRMWARE_ZIP (frees $(du -h "$FIRMWARE_ZIP" | cut -f1))"
	rm -f "$FIRMWARE_ZIP"
fi

# Multi-file form: input slices, raw image last.
echo ">> unsparse ${#files[@]} slices -> raw"
simg2img "${files[@]}" "$tmp/super.raw"
rm -f "${files[@]}"

echo ">> extracting vendor + vendor_dlkm (slot $SLOT)"
suffix=$( [ "$SLOT" = 0 ] && echo _a || echo _b )
lpunpack -p "vendor${suffix}" -p "vendor_dlkm${suffix}" "$tmp/super.raw" "$DEST" \
	|| lpunpack -p vendor -p vendor_dlkm "$tmp/super.raw" "$DEST"

# lpunpack names the output after the metadata entry (vendor_a.img), so drop
# the slot suffix to get the plain names the installer expects.
for base in vendor vendor_dlkm; do
	[ -f "$DEST/${base}${suffix}.img" ] && mv -f "$DEST/${base}${suffix}.img" "$DEST/${base}.img"
done

rm -f "$tmp/super.raw"

for img in vendor.img vendor_dlkm.img; do
	[ -s "$DEST/$img" ] || { echo "missing or empty: $DEST/$img" >&2; exit 1; }
done
ls -lh "$DEST"