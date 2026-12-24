#!/usr/bin/env bash
# 02 · 拉取官方源码 + 打 overlay 补全 + 放原厂 config/公钥
# 用法: ./scripts/02-fetch-source.sh [目标目录，默认 ~/oneplus7]
set -euo pipefail

DEST="${1:-$HOME/oneplus7}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMMIT=5c3a4299de5522b86304ae2daaeb1eedd63c6c24
UPSTREAM=https://github.com/OnePlusOSS/android_kernel_oneplus_sm8150.git

if [ ! -d "$DEST/.git" ]; then
  echo "== clone 官方源码（约 1 GB）=="
  git clone "$UPSTREAM" "$DEST"
fi

cd "$DEST"
echo "== 锁定提交 $COMMIT =="
git checkout -f "$COMMIT"

echo "== 打 overlay（211 个官方缺失文件）=="
rsync -a --exclude FILELIST.txt "$REPO_ROOT/overlay/" "$DEST/"

echo "== 放入原厂 config 与签名公钥 =="
cp "$REPO_ROOT/config/orig.config" "$DEST/.config.stock"
cp "$REPO_ROOT/certs/oneplus_signing.der" "$DEST/oneplus_signing.der"
cp "$REPO_ROOT/certs/oneplus_signing.pem" "$DEST/oneplus_signing.pem"

echo "== 校验 overlay =="
miss=0
while IFS= read -r f; do
  [ -f "$DEST/$f" ] || { echo "MISSING $f"; miss=$((miss + 1)); }
done < "$REPO_ROOT/overlay/FILELIST.txt"
echo "缺失数=$miss"
if [ "$miss" -ne 0 ]; then
  echo "overlay 不完整，检查 rsync 是否被中断"
  exit 1
fi

echo "== 源码自检 =="
head -5 Makefile
echo "源码就绪: $DEST"
echo "下一步: ./scripts/03-build.sh $DEST"
