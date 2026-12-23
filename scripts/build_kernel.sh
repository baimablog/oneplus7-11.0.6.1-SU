#!/bin/bash
# 一加 7（guacamoleb）内核编译脚本
# 用法: ./build_kernel.sh [baseline|ksu]
#   baseline = 纯净内核（KSU 关闭，已验证可启动）
#   ksu      = 含 KernelSU Next（默认）
set -e

MODE="${1:-ksu}"
K="${KERNEL_SRC:-$HOME/oneplus7-11.0.6.1}"
CLANG_DIR="${CLANG_DIR:-/opt/clang-ndk-1007}"
BINUTILS_DIR="${BINUTILS_DIR:-/opt/b27}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# ---- 前置检查 ----
[ -d "$K" ] || { echo "!! 内核源码目录不存在: $K"; exit 1; }
[ -x "$CLANG_DIR/bin/clang" ] || { echo "!! clang 不存在: $CLANG_DIR/bin/clang"; exit 1; }
[ -x "$BINUTILS_DIR/bin/aarch64-linux-gnu-ld" ] || { echo "!! ld 不存在: $BINUTILS_DIR/bin/aarch64-linux-gnu-ld"; exit 1; }

export PATH="$CLANG_DIR/bin:$BINUTILS_DIR/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export ARCH=arm64
export CROSS_COMPILE=aarch64-linux-gnu-

echo "CC : $(clang --version | head -1)"
echo "LD : $(aarch64-linux-gnu-ld --version | head -1)"
echo "MODE: $MODE"
echo "SRC : $K"

# ---- 选配置 ----
cd "$K"
case "$MODE" in
  baseline) CFG="$REPO_DIR/config/sm8150-perf_defconfig.baseline" ;;
  ksu)      CFG="$REPO_DIR/config/sm8150-perf_defconfig" ;;
  *) echo "!! 未知模式: $MODE（只支持 baseline / ksu）"; exit 1 ;;
esac
[ -f "$CFG" ] || { echo "!! 配置文件不存在: $CFG"; exit 1; }
cp "$CFG" arch/arm64/configs/vendor/sm8150-perf_defconfig

# ---- 清场（换编译器必须全清） ----
rm -rf out

make O=out ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
     CC=clang CLANG_TRIPLE=aarch64-linux-gnu- \
     vendor/sm8150-perf_defconfig > /tmp/cfg.log 2>&1 || { echo "!! defconfig 失败"; tail -20 /tmp/cfg.log; exit 1; }

echo "--- 生效的关键配置 ---"
grep -E 'CONFIG_KSU=|CONFIG_KSU_MANUAL_HOOK|CONFIG_MODVERSIONS|CONFIG_FORTIFY_SOURCE|CONFIG_KPROBES' out/.config

# ---- 编译 ----
echo "=== 编 Image ==="
make -j"$(nproc)" O=out ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
     CC=clang CLANG_TRIPLE=aarch64-linux-gnu- \
     KCFLAGS="-Wno-error -Wno-unknown-warning-option -Wno-unused-command-line-argument" \
     Image > /tmp/make.log 2>&1
RC=$?
if [ $RC -ne 0 ]; then
  echo "!! 编译失败 RC=$RC"
  grep -nE "error:|Error [0-9]|undefined reference" /tmp/make.log | head -20
  exit $RC
fi

IMG=out/arch/arm64/boot/Image
echo "=== 成功 ==="
ls -l "$IMG"
echo "md5: $(md5sum $IMG | cut -d' ' -f1)"
[ "$MODE" = "ksu" ] && echo "ksu 符号数: $(grep -c ' ksu_' out/System.map)"

echo
echo "下一步："
echo "  python3 $REPO_DIR/scripts/bootimg.py repack <原厂boot.img> $IMG boot-$MODE.img"
echo "  fastboot boot boot-$MODE.img    # 先临时引导，别直接 flash"
