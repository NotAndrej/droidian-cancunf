#!/usr/bin/env sh
# Flash a Droidian cancunf release.
#
# The moto bootloader refuses these images in bootloader mode ("Preflash
# validation failed"), so everything happens in fastbootd, which also routes
# logical partitions to the active slot. cancunf is virtual A/B, so the
# inactive slot's super partitions are empty stubs: never flash them.
#
# Layout expected next to this script:
#   platform-tools/fastboot     (Linux)
#   images/boot.img             our kernel + Droidian initramfs   (required)
#   images/rootfs.img           Droidian rootfs -> userdata      (required)
#   images/vbmeta.img           verification disabled            (required)
#   images/vendor.img           stock Android vendor HALs        (required)
#   images/vendor_dlkm.img      stock vendor_dlkm                (required)
set -eu

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
img="$here/images"
ft="$here/platform-tools/fastboot"
[ -x "$ft" ] || ft=fastboot

assume_yes=0
[ "${1:-}" = "-y" ] && assume_yes=1

need() { [ -f "$img/$1" ] || { echo "missing $img/$1" >&2; exit 1; }; }
need boot.img
need vbmeta.img
need rootfs.img
need vendor.img
need vendor_dlkm.img

echo ">> waiting for a fastboot device"
count=0
while [ -z "$("$ft" devices | awk 'NR==1{print $1}')" ]; do
	count=$((count + 1))
	[ "$count" -gt 30 ] && { echo "no device in fastboot mode" >&2; exit 1; }
	sleep 2
done

product=$("$ft" getvar product 2>&1 | sed -n 's/^product: *//p' | tr -d '\r' | head -1)
[ -n "$product" ] || product=$("$ft" getvar all 2>&1 | sed -n 's/^.*product: *//p' | tr -d '\r' | head -1)
case "$product" in
	*cancunf*) : ;;
	*) echo "refusing to flash: device reports product='$product', not cancunf" >&2; exit 1 ;;
esac
echo ">> device: $product"

if [ "$assume_yes" -ne 1 ]; then
	echo "This replaces boot, vbmeta, vendor, vendor_dlkm and userdata."
	printf 'Continue? [y/N] '
	read -r answer
	case "$answer" in y|Y|yes|YES) : ;; *) echo "aborted"; exit 1 ;; esac
fi

# fastbootd is mandatory: the bootloader refuses these images.
if ! "$ft" getvar is-userspace 2>&1 | grep -q 'is-userspace: yes'; then
	echo ">> switching to fastbootd"
	"$ft" reboot fastboot
	count=0
	while ! "$ft" getvar is-userspace 2>&1 | grep -q 'is-userspace: yes'; do
		count=$((count + 1))
		[ "$count" -gt 30 ] && { echo "device did not enter fastbootd" >&2; exit 1; }
		sleep 2
	done
fi
echo ">> in fastbootd (slot $("$ft" getvar current-slot 2>&1 | sed -n 's/^current-slot: *//p' | tr -d '\r' | head -1))"

flash() {
	echo ">> flashing $1"
	"$ft" flash "$1" "$2"
}

# Plain names: fastbootd maps them onto the active slot, which is what a
# virtual A/B device needs.
flash boot "$img/boot.img"
flash vbmeta "$img/vbmeta.img"
flash vendor "$img/vendor.img"
flash vendor_dlkm "$img/vendor_dlkm.img"

echo ">> flashing rootfs to userdata"
"$ft" flash userdata "$img/rootfs.img"

echo ">> rebooting"
"$ft" reboot
echo ">> done"
