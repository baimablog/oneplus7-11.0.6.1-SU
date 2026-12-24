#!/usr/bin/env bash
# 02 · 源码自检（源码随仓库提供，不再 clone 上游、不再打 overlay）
# 用法: ./build/02-check-source.sh [源码目录，默认本仓库根]
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="${1:-$REPO_ROOT}"
SRC="$(cd "$SRC" && pwd)"

echo "== 源码位置: $SRC =="
fail=0
chkf() { [ -f "$SRC/$1" ] || { echo "MISSING $1"; fail=$((fail + 1)); }; }
chkd() { [ -d "$SRC/$1" ] || { echo "MISSING DIR $1"; fail=$((fail + 1)); }; }

# 编译入口
for f in Makefile Kbuild Kconfig scripts/Makefile arch/arm64/Makefile \
         drivers/Kconfig fs/Makefile include/linux/kernel.h; do
  chkf "$f"
done

# 一加未开源私有驱动：官方 OnePlusOSS 里没有，只有本仓库提供
for d in drivers/oneplus drivers/input/fingerprint drivers/input/oneplus_touchscreen \
         drivers/vibrator drivers/tri_state_key drivers/oem_debug drivers/param_read_write \
         drivers/step_motor drivers/vm_fragment_monitor drivers/infrared_proximity \
         coretech opslalib techpack; do
  chkd "$d"
done

# 配料
for f in config/orig.config certs/oneplus_signing.pem certs/oneplus_signing.der build/ld-fake; do
  chkf "$f"
done

echo "== 缺失项: $fail =="
if [ "$fail" -ne 0 ]; then
  echo "源码不完整，请重新 clone 本仓库"
  exit 1
fi

echo "== 版本自检 =="
head -5 "$SRC/Makefile"
echo
echo "源码就绪。下一步: ./build/03-build.sh"
