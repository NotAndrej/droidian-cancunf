#!/usr/bin/env bash
# Produce a ready-to-build .config for the Motorola OSS (MediaTek MT6855)
# kernel with the Halium/LXC + Waydroid options enabled.
#
# The vendor does not ship a single defconfig: their build merges a chain of
# fragments. This script reproduces that chain exactly and appends the
# Halium/Waydroid fragment last, then runs olddefconfig.
#
# Chain (validated to reproduce the shipped stock .config):
#   gki_defconfig
#   + arch/$ARCH/configs/mgk_64_k510_defconfig
#   + arch/$ARCH/configs/ext_config/moto-mgk_64_k510.config
#   + arch/$ARCH/configs/ext_config/moto-mgk_64_k510-cancunf.config
#   + $FRAGMENT (Halium + Waydroid)
#
# Usage:
#   KERNEL_DIR=/path/to/kernel-mtk tools/merge-kernel-config.sh
#
# Environment (nothing is assumed about the host layout):
#   KERNEL_DIR   kernel source root                       (required)
#   OUT          build/output tree for the config         (default: $KERNEL_DIR/out-config)
#   ARCH         kernel arch                              (default: arm64)
#   PLATFORM     platform defconfig name in arch/$ARCH/configs (default: mgk_64_k510_defconfig)
#   VENDOR       vendor fragment basename in ext_config   (default: moto-mgk_64_k510)
#   DEVICE       device fragment basename in ext_config   (default: $VENDOR-cancunf)
#   FRAGMENT     extra config fragment to merge last
#                (default: <repo>/kernel/halium-waydroid.config)
set -euo pipefail

: "${KERNEL_DIR:?set KERNEL_DIR to the kernel source root}"

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ARCH=${ARCH:-arm64}
OUT=${OUT:-$KERNEL_DIR/out-config}
PLATFORM=${PLATFORM:-mgk_64_k510_defconfig}
VENDOR=${VENDOR:-moto-mgk_64_k510}
DEVICE=${DEVICE:-$VENDOR-cancunf}
FRAGMENT=${FRAGMENT:-$here/../kernel/halium-waydroid.config}

CFG="$KERNEL_DIR/arch/$ARCH/configs"
EXT="$CFG/ext_config"

for f in "$CFG/gki_defconfig" "$CFG/$PLATFORM" "$EXT/$VENDOR.config" "$EXT/$DEVICE.config" "$FRAGMENT"; do
  [ -f "$f" ] || { echo "missing input: $f" >&2; exit 1; }
done

mkdir -p "$OUT"
cd "$KERNEL_DIR"

echo ">> base defconfig: gki_defconfig"
make -s ARCH="$ARCH" O="$OUT" gki_defconfig

echo ">> merging platform + vendor + device + halium/waydroid fragments"
KCONFIG_CONFIG="$OUT/.config" scripts/kconfig/merge_config.sh -m -O "$OUT" "$OUT/.config" \
  "$CFG/$PLATFORM" "$EXT/$VENDOR.config" "$EXT/$DEVICE.config" "$FRAGMENT"

echo ">> olddefconfig"
make -s ARCH="$ARCH" O="$OUT" olddefconfig

echo ">> verifying required options"
missing=0
for o in NAMESPACES UTS_NS IPC_NS USER_NS PID_NS NET_NS CGROUPS CGROUP_DEVICE CGROUP_PIDS \
         CGROUP_FREEZER CGROUP_CPUACCT CGROUP_SCHED CPUSETS MEMCG MEMCG_SWAP BLK_CGROUP \
         DEVTMPFS SYSVIPC POSIX_MQUEUE KEYS SECCOMP SECCOMP_FILTER CHECKPOINT_RESTORE \
         MEMFD_CREATE TMPFS_POSIX_ACL TMPFS_XATTR OVERLAY_FS BRIDGE VETH BRIDGE_NETFILTER \
         NF_TABLES NF_TABLES_INET NF_TABLES_IPV4 NF_TABLES_IPV6 NFT_NAT NFT_MASQ \
         NETFILTER_XT_TARGET_MASQUERADE NETFILTER_XT_MATCH_COMMENT IP_NF_IPTABLES IP_NF_NAT \
         ASHMEM ANDROID_BINDER_IPC ANDROID_BINDERFS PSI; do
  if ! grep -qE "^CONFIG_${o}=[ym]" "$OUT/.config"; then
    echo "   MISSING/off: CONFIG_${o}" >&2
    missing=$((missing + 1))
  fi
done
if [ "$missing" -ne 0 ]; then
  echo ">> $missing required option(s) not enabled" >&2
  exit 1
fi

echo ">> OK — config at $OUT/.config"
