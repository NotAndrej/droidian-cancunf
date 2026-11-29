#!/usr/bin/env bash
# Build the MT6855 vendor kernel for cancunf with the Halium/Waydroid config.
# Does not bake the build user or hostname into the image (KBUILD_BUILD_USER /
# KBUILD_BUILD_HOST), and applies the source patches under kernel/patches/.
#
# Env:
#   KERNEL_DIR         kernel source root                 (required)
#   OUT                build tree                         (default: $KERNEL_DIR/out)
#   ARCH               (default: arm64)
#   CROSS_COMPILE      (default: aarch64-linux-gnu-)
#   TOOLCHAIN_BIN      directory holding the clang/llvm toolchain to prepend
#                      to PATH (default: unset, use the system clang)
#   KBUILD_BUILD_USER  (default: droidian)
#   KBUILD_BUILD_HOST  (default: cancunf)
#   MAKE_TARGETS       (default: "Image.gz dtbs")
#   MODULES_INSTALL_DIR  if set, also run modules_install into this directory
#                        (stripped); needed to build the Halium initramfs
set -euo pipefail

: "${KERNEL_DIR:?set KERNEL_DIR to the kernel source root}"

[ -n "${TOOLCHAIN_BIN:-}" ] && export PATH="$TOOLCHAIN_BIN:$PATH"

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ARCH=${ARCH:-arm64}
OUT=${OUT:-$KERNEL_DIR/out}
CROSS_COMPILE=${CROSS_COMPILE:-aarch64-linux-gnu-}
MAKE_TARGETS=${MAKE_TARGETS:-Image.gz dtbs}
MODULES_INSTALL_DIR=${MODULES_INSTALL_DIR:-}
if [ -n "$MODULES_INSTALL_DIR" ]; then
	export INSTALL_MOD_PATH="$MODULES_INSTALL_DIR" INSTALL_MOD_STRIP=1
	MAKE_TARGETS="$MAKE_TARGETS modules_install"
fi

export KBUILD_BUILD_USER=${KBUILD_BUILD_USER:-droidian}
export KBUILD_BUILD_HOST=${KBUILD_BUILD_HOST:-cancunf}
export OUT ARCH

for p in "$here"/../kernel/patches/*.patch; do
	[ -e "$p" ] || continue
	echo ">> patch $(basename "$p")"
	patch -d "$KERNEL_DIR" -p1 -N -r - < "$p" >/dev/null || echo "   (already applied)"
done

"$here/merge-kernel-config.sh"

cd "$KERNEL_DIR"
echo ">> KBUILD_BUILD_USER=$KBUILD_BUILD_USER KBUILD_BUILD_HOST=$KBUILD_BUILD_HOST"
# The vendor Makefile hardcodes -Werror (Makefile:524), so CONFIG_WERROR=n is
# not enough. CONFIG_FRAME_WARN caps at 8192 and several MTK camera modules
# exceed that, so override the stack-frame limit outright with KCFLAGS
# (Makefile:1078 adds it after the config-derived flag).
KCFLAGS=${KCFLAGS:--Wframe-larger-than=131072}

make -j"$(nproc)" ARCH="$ARCH" O="$OUT" LLVM=1 LLVM_IAS=1 CROSS_COMPILE="$CROSS_COMPILE" \
	KCFLAGS="$KCFLAGS" $MAKE_TARGETS
