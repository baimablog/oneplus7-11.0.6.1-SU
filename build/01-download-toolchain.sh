#!/usr/bin/env bash
# 01 · 下载并安装工具链（clang 10.0.7 + binutils 2.27 + ld-fake）
# 用法: ./scripts/01-download-toolchain.sh
# 环境变量:
#   RELEASE_URL  Release 下载地址（默认本仓库 baseline-v1）
#   LOCAL_DIR    本地已有压缩包的目录（内网/已下载场景，设了就跳过下载）
set -euo pipefail

RELEASE_URL="${RELEASE_URL:-https://github.com/baimablog/oneplus7-11.0.6.1-SU/releases/download/baseline-v1}"
LOCAL_DIR="${LOCAL_DIR:-}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$PWD/.toolchain-dl"

mkdir -p "$WORK"

fetch() {
  local f="$1"
  if [ -n "$LOCAL_DIR" ] && [ -f "$LOCAL_DIR/$f" ]; then
    echo "-- 使用本地包 $LOCAL_DIR/$f"
    cp "$LOCAL_DIR/$f" "$WORK/$f"
  elif [ -f "$WORK/$f" ]; then
    echo "-- 已存在 $WORK/$f"
  else
    echo "-- 下载 $f"
    curl -fL --retry 3 --retry-delay 5 -o "$WORK/$f" "$RELEASE_URL/$f"
  fi
}

fetch clang-ndk-1007.tar.gz
fetch binutils-2.27-aarch64.tar.gz

if [ -f "$REPO_ROOT/toolchain/SHA256SUMS" ]; then
  echo "== 校验 sha256 =="
  (cd "$WORK" && sha256sum -c "$REPO_ROOT/toolchain/SHA256SUMS")
fi

echo "== 解压到 /opt =="
sudo mkdir -p /opt
sudo tar -xzf "$WORK/clang-ndk-1007.tar.gz" -C /opt
sudo tar -xzf "$WORK/binutils-2.27-aarch64.tar.gz" -C /opt
sudo chown -R "$USER":"$(id -gn)" /opt/clang-ndk-1007 /opt/b27

if [ ! -e /lib/x86_64-linux-gnu/libtinfo.so.5 ] && [ -e /lib/x86_64-linux-gnu/libtinfo.so.6 ]; then
  sudo ln -sf /lib/x86_64-linux-gnu/libtinfo.so.6 /lib/x86_64-linux-gnu/libtinfo.so.5
fi

echo "== 安装 ld-fake =="
sudo install -m755 "$REPO_ROOT/tools/ld-fake" /opt/clang-ndk-1007/bin/ld-fake

echo
echo "== 验证 =="
/opt/clang-ndk-1007/bin/clang --version | head -1
/opt/b27/bin/aarch64-linux-gnu-ld --version | head -1
/opt/clang-ndk-1007/bin/ld-fake -v
echo "工具链就绪。下一步: ./scripts/02-fetch-source.sh ~/oneplus7"
