#!/usr/bin/env bash
# Fetch Google's official platform-tools and keep only what the installer
# needs: fastboot for Linux and Windows.
#
# Env:
#   OUTDIR   destination (default: ./platform-tools)
set -euo pipefail

OUTDIR=${OUTDIR:-$PWD/platform-tools}
BASE=https://dl.google.com/android/repository
mkdir -p "$OUTDIR"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

for plat in linux windows; do
	echo ">> platform-tools ($plat)"
	curl -fsSL "$BASE/platform-tools-latest-$plat.zip" -o "$work/$plat.zip"
	unzip -q -o "$work/$plat.zip" -d "$work/$plat"
done

install -m 0755 "$work/linux/platform-tools/fastboot" "$OUTDIR/fastboot"
for f in fastboot.exe AdbWinApi.dll AdbWinUsbApi.dll; do
	cp "$work/windows/platform-tools/$f" "$OUTDIR/"
done

echo ">> $OUTDIR"
ls -l "$OUTDIR"