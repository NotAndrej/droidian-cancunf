#!/usr/bin/env bash
# Build the Droidian/Halium initramfs for this device, embedding the kernel
# modules built alongside the kernel.
#
# Nothing about the host layout is assumed; every path comes from the
# environment.
#
# Required:
#   HALIUM_INITRD   initrd.img-halium-generic.lz4
#
# Optional:
#   MODULES_DIR     modules_install tree (must contain lib/modules/<ver>/)
#   MODULES_LOAD    space separated modules to load at boot, in order.
#                   modprobe -a pulls dependencies. When unset every shipped
#                   module is listed.
#   OVERLAY_DIR     extra tree copied over the initramfs root
#   OUT             output path                (default: ./initramfs.lz4)
#   MODULES_SKIP    space separated globs of module basenames to leave out
set -euo pipefail

: "${HALIUM_INITRD:?set HALIUM_INITRD to the halium generic initrd (.lz4)}"
[ -f "$HALIUM_INITRD" ] || { echo "missing: $HALIUM_INITRD" >&2; exit 1; }

OUT=${OUT:-$PWD/initramfs.lz4}
MODULES_SKIP=${MODULES_SKIP:-}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

echo ">> unpacking halium initramfs"
lz4 -dc "$HALIUM_INITRD" | ( cd "$work" && cpio -idm --quiet )

if [ -n "${OVERLAY_DIR:-}" ] && [ -d "$OVERLAY_DIR" ]; then
	echo ">> overlay $OVERLAY_DIR"
	cp -a "$OVERLAY_DIR"/. "$work"/
fi

if [ -n "${MODULES_DIR:-}" ]; then
	modroot=$(find "$MODULES_DIR/lib/modules" -mindepth 1 -maxdepth 1 -type d | head -1)
	[ -n "$modroot" ] || { echo "no lib/modules/<ver> under $MODULES_DIR" >&2; exit 1; }
	echo ">> modules from $modroot"

	dest="$work/lib/modules"
	mkdir -p "$dest"
	# halium/modprobe resolve /lib/modules/$(uname -r) to the flat directory
	ln -sfn /lib/modules "$dest/$(basename "$modroot")"

	for ko in $(find "$modroot" -name '*.ko'); do
		base=$(basename "$ko")
		skip=0
		for pat in $MODULES_SKIP; do
			case "$base" in $pat) skip=1 ;; esac
		done
		[ "$skip" -eq 0 ] && cp "$ko" "$dest/"
	done

	for meta in modules.alias modules.softdep modules.builtin modules.builtin.modinfo; do
		[ -f "$modroot/$meta" ] && cp "$modroot/$meta" "$dest/"
	done

	# modules.dep must reference the flat layout that modprobe will see.
	if [ -f "$modroot/modules.dep" ]; then
		awk -F'[ \t]+' '{
			for (i = 1; i <= NF; i++) {
				if ($i == "") continue
				split($i, a, ":")
				split(a[1], p, "/")
				if (i == 1 && $i ~ /:$/)
					printf "/lib/modules/%s: ", p[length(p)]
				else
					printf "/lib/modules/%s ", p[length(p)]
			}
			print ""
		}' "$modroot/modules.dep" > "$dest/modules.dep"

		if [ -n "${MODULES_LOAD:-}" ]; then
			printf '%s\n' $MODULES_LOAD > "$dest/modules.load"
		else
			# Load every shipped module; modprobe -a resolves dependencies.
			: > "$dest/modules.load"
			for ko in "$dest"/*.ko; do
				[ -e "$ko" ] || continue
				echo "$(basename "$ko" .ko)" >> "$dest/modules.load"
			done
		fi
		echo ">> $(wc -l < "$dest/modules.load") modules listed in modules.load"
	fi
fi

echo ">> repacking $OUT"
( cd "$work" && find . | cpio -o -R 0:0 -H newc --quiet ) | lz4 -9 -l > "$OUT"
echo ">> done: $OUT ($(stat -c%s "$OUT") bytes)"