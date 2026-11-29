#!/usr/bin/env bash
# Produce a vbmeta image with verification and hashtree disabled, so the
# bootloader accepts our unsigned boot image.
#
# The rollback index is kept at the stock firmware value: the bootloader may
# enforce it even when verification is disabled, and a lower value can be
# rejected outright. Read it from the factory vbmeta with:
#   avbtool info_image --image vbmeta.img | grep 'Rollback Index'
#
# Env:
#   OUT              output path        (default: ./vbmeta.img)
#   ROLLBACK_INDEX   stock rollback idx (default: 35)
#   AVBTOOL          avbtool command    (default: avbtool)
set -euo pipefail

OUT=${OUT:-$PWD/vbmeta.img}
ROLLBACK_INDEX=${ROLLBACK_INDEX:-35}
AVBTOOL=${AVBTOOL:-avbtool}

"$AVBTOOL" make_vbmeta_image \
	--flags 2 --set_hashtree_disabled_flag \
	--rollback_index "$ROLLBACK_INDEX" \
	--padding_size 4096 \
	--output "$OUT"

echo ">> $OUT ($(stat -c%s "$OUT") bytes)"
"$AVBTOOL" info_image --image "$OUT" | grep -iE 'Flags|Algorithm|Rollback Index' | sed 's/^/   /'