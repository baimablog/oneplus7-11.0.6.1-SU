#!/usr/bin/env bash
# 00 · 宿主环境准备（Ubuntu 22.04/24.04、WSL2 均可）
set -euo pipefail

echo "== 安装宿主依赖 =="
sudo apt-get update
sudo apt-get install -y \
  build-essential bc bison flex libssl-dev libelf-dev \
  python3 python3-pip git curl wget xz-utils pigz unzip rsync

echo "== libtinfo.so.5 兼容（clang 10 是 2019 年构建，依赖 ncurses5）=="
if [ ! -e /lib/x86_64-linux-gnu/libtinfo.so.5 ] && [ -e /lib/x86_64-linux-gnu/libtinfo.so.6 ]; then
  sudo ln -sf /lib/x86_64-linux-gnu/libtinfo.so.6 /lib/x86_64-linux-gnu/libtinfo.so.5
fi

echo "== pyelftools（CRC 校验用）=="
python3 -c "import elftools" 2>/dev/null || pip3 install --user pyelftools

echo
echo "== 检查 =="
for c in make bc bison flex python3 rsync; do
  command -v "$c" >/dev/null || { echo "缺 $c"; exit 1; }
done
[ -f /usr/include/openssl/ssl.h ] || { echo "缺 libssl-dev"; exit 1; }
[ -f /usr/include/libelf.h ] || { echo "缺 libelf-dev"; exit 1; }
echo "环境就绪。下一步: ./scripts/01-download-toolchain.sh"
