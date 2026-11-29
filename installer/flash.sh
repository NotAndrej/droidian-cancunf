#!/usr/bin/env sh
# Flash a Droidian cancunf release into slot B.
#
# The moto bootloader refuses these images in bootloader mode ("Preflash
# validation failed"), so flashing happens in fastbootd. fastbootd is provided
# by the Android slot, so slot A keeps its Android boot + recovery and must be
# active when entering fastbootd. Droidian goes to slot B, which is then made
# active; booting slot A again is the way back to Android.
#
# Layout expected next to this script:
#   platform-tools/fastboot     (Linux)
#   images/boot.img             our kernel + Droidian initramfs   (required)
#   images/userdata.img         Droidian LVM userdata             (required)
#   images/vbmeta.img           verification disabled             (required)
#   images/vendor.img           stock Android vendor HALs         (required)
#   images/vendor_dlkm.img      stock vendor_dlkm                 (required)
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
need userdata.img
need vendor.img
need vendor_dlkm.img

is_fastbootd() { "$ft" getvar is-userspace 2>&1 | grep -q 'is-userspace: yes'; }
current_slot() { "$ft" getvar current-slot 2>&1 | sed -n 's/^current-slot: *//p' | tr -d '\r' | head -1; }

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
	echo "This flashes slot B (boot, vbmeta, vendor, vendor_dlkm) and userdata."
	echo "Slot A keeps its Android boot and stays recoverable."
	printf 'Continue? [y/N] '
	read -r answer
	case "$answer" in y|Y|yes|YES) : ;; *) echo "aborted"; exit 1 ;; esac
fi

# fastbootd lives in the Android slot, so slot A has to be active when we enter.
if ! is_fastbootd; then
	echo ">> activating slot A (Android, provides fastbootd)"
	"$ft" --set-active=a 2>/dev/null || "$ft" set_active a
	echo ">> rebooting into fastbootd"
	"$ft" reboot fastboot
	count=0
	while ! is_fastbootd; do
		count=$((count + 1))
		[ "$count" -gt 45 ] && { echo "device did not enter fastbootd" >&2; exit 1; }
		sleep 2
	done
elif [ "$(current_slot)" != "a" ]; then
	echo "warning: fastbootd is running from slot $(current_slot), not A" >&2
fi
echo ">> in fastbootd (slot $(current_slot))"

flash() {
	echo ">> flashing $1"
	"$ft" flash "$1" "$2"
}

# Target slot B explicitly; plain names would land on the active (Android) slot.
flash boot_b "$img/boot.img"
flash vbmeta_b "$img/vbmeta.img"
flash vendor_b "$img/vendor.img"
flash vendor_dlkm_b "$img/vendor_dlkm.img"

echo ">> flashing userdata"
"$ft" flash userdata "$img/userdata.img"

echo ">> activating slot B"
if ! "$ft" --set-active=b 2>/dev/null; then
	# Some fastbootd builds only accept set_active in the bootloader.
	"$ft" reboot bootloader
	sleep 5
	"$ft" --set-active=b
fi

echo ">> rebooting into slot B"
"$ft" reboot
echo ">> done"