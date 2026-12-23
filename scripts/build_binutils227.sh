#!/bin/bash
# 构建 GNU binutils 2.27 的 aarch64 ld
# 用途：CONFIG_MODVERSIONS=y 时 __crc_* 的 R_AARCH64_ABS32 重定位，
#       ld 2.35+ 当 error 拒绝，ld 2.27 只警告。
set -e

PREFIX="${PREFIX:-/opt/b27}"
WORK="${WORK:-/tmp/binutils227}"

echo "=== 下载 binutils 2.27 ==="
mkdir -p "$WORK" && cd "$WORK"
[ -f binutils-2.27.tar.bz2 ] || curl -L --retry 3 -O https://ftp.gnu.org/gnu/binutils/binutils-2.27.tar.bz2
[ -d binutils-2.27 ] || tar xjf binutils-2.27.tar.bz2

echo "=== 配置 ==="
rm -rf build && mkdir build && cd build
# 现代 GCC 编 2.27 的必要参数：
#  -fcommon       GCC 10+ 默认 -fno-common，老源码大量 tentative definition
#  -std=gnu89    2.27 用了 K&R 风格函数定义
export CFLAGS="-O2 -fcommon -Wno-error -Wno-implicit-function-declaration -std=gnu89"
export CXXFLAGS="$CFLAGS"

../binutils-2.27/configure \
  --target=aarch64-linux-gnu \
  --prefix="$PREFIX" \
  --disable-nls \
  --disable-werror \
  --disable-multilib \
  --disable-gdb \
  --disable-gprof \
  --disable-gas \
  --disable-sim \
  --disable-libdecnumber \
  --disable-readline

echo "=== 编译（只装 ld/nm/objcopy/ar 等） ==="
make -j"$(nproc)"
make install

echo
echo "=== 完成 ==="
"$PREFIX/bin/aarch64-linux-gnu-ld" --version | head -1
echo "记得把 $PREFIX/bin 放到 PATH（在 /usr/bin 之前）"
