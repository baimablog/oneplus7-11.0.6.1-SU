#!/bin/bash
# 一键搭建一加 7 / 4.14 内核编译工具链
# 用法: sudo ./setup_toolchain.sh [clang|binutils|all]
# 默认 all：宿主依赖 + clang 10.0.7 NDK + binutils 2.27
set -e

MODE="${1:-all}"
CLANG_DIR="${CLANG_DIR:-/opt/clang-ndk-1007}"
BINUTILS_PREFIX="${BINUTILS_PREFIX:-/opt/b27}"
CLANG_REPO="https://github.com/sticpaper/Snapdragon-LLVM-ARM-Compiler-10.0.7-for-Android-NDK.git"
PROXY="${PROXY:-}"    # 需要时 export PROXY=https://gh-proxy.com/

step() { echo; echo "===== $* ====="; }

install_host_deps() {
  step "宿主依赖（内核编译必需）"
  apt-get update
  apt-get install -y \
    build-essential bc bison flex libssl-dev libelf-dev \
    python3 git curl wget xz-utils \
    gcc-11-aarch64-linux-gnu || true
  echo "已安装：build-essential bc bison flex libssl-dev libelf-dev"
  echo "可选：gcc-11-aarch64-linux-gnu（仅作对照实验用）"
}

install_clang() {
  step "clang 10.0.7 for Android NDK"
  if [ -x "$CLANG_DIR/bin/clang" ]; then
    echo "已存在，跳过下载: $CLANG_DIR"
  else
    rm -rf "$CLANG_DIR"
    mkdir -p "$(dirname "$CLANG_DIR")"
    git clone --depth=1 "${PROXY}${CLANG_REPO}" "$CLANG_DIR"
  fi

  step "修复 libtinfo.so.5"
  if [ ! -e /lib/x86_64-linux-gnu/libtinfo.so.5 ]; then
    ln -sf /lib/x86_64-linux-gnu/libtinfo.so.6 /lib/x86_64-linux-gnu/libtinfo.so.5
    echo "已创建软链 libtinfo.so.5 -> libtinfo.so.6"
  else
    echo "已存在"
  fi

  "$CLANG_DIR/bin/clang" --version | head -2
}

install_binutils() {
  step "GNU binutils 2.27（只装 ld 等）"
  if [ -x "$BINUTILS_PREFIX/bin/aarch64-linux-gnu-ld" ]; then
    echo "已存在，跳过: $BINUTILS_PREFIX"
    "$BINUTILS_PREFIX/bin/aarch64-linux-gnu-ld" --version | head -1
    return
  fi

  WORK=/tmp/binutils227
  mkdir -p "$WORK" && cd "$WORK"
  [ -f binutils-2.27.tar.bz2 ] || curl -L --retry 3 -O https://ftp.gnu.org/gnu/binutils/binutils-2.27.tar.bz2
  [ -d binutils-2.27 ] || tar xjf binutils-2.27.tar.bz2

  rm -rf build && mkdir build && cd build
  export CFLAGS="-O2 -fcommon -Wno-error -Wno-implicit-function-declaration -std=gnu89"
  export CXXFLAGS="$CFLAGS"
  ../binutils-2.27/configure \
    --target=aarch64-linux-gnu \
    --prefix="$BINUTILS_PREFIX" \
    --disable-nls --disable-werror --disable-multilib \
    --disable-gdb --disable-gprof --disable-gas --disable-sim \
    --disable-libdecnumber --disable-readline
  make -j"$(nproc)"
  make install

  "$BINUTILS_PREFIX/bin/aarch64-linux-gnu-ld" --version | head -1
}

case "$MODE" in
  clang)    install_clang ;;
  binutils) install_binutils ;;
  all)      install_host_deps; install_clang; install_binutils ;;
  *) echo "用法: $0 [clang|binutils|all]"; exit 1 ;;
esac

step "验证清单"
export PATH="$CLANG_DIR/bin:$BINUTILS_PREFIX/bin:/usr/bin:/bin"
echo "clang : $(command -v clang)  ->  $(clang --version | head -1)"
echo "ld    : $(command -v aarch64-linux-gnu-ld)  ->  $(aarch64-linux-gnu-ld --version | head -1)"
echo "as    : $(command -v aarch64-linux-gnu-as)  ->  $(aarch64-linux-gnu-as --version | head -1)"
echo "objcopy: $(command -v aarch64-linux-gnu-objcopy)"
echo
echo "把下面这行加进 ~/.bashrc："
echo "  export PATH=$CLANG_DIR/bin:$BINUTILS_PREFIX/bin:\$PATH"
