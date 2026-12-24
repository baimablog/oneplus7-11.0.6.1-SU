#!/usr/bin/env bash
# 04 · 把自编 Image 打包成 boot.img
# 用法: ./scripts/04-repack-boot.sh <Image> [输出路径]
#   TPL 环境变量可换模板，默认 backup/boot_orig.img（真原厂）
set -euo pipefail

IMG="${1:-}"
[ -n "$IMG" ] || { echo "用法: $0 <Image> [输出路径]"; exit 1; }
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TPL="${TPL:-$REPO_ROOT/backup/boot_orig.img}"
OUT="${2:-$PWD/boot-$(date +%m%d-%H%M).img}"

[ -f "$TPL" ] || { [ -f "$TPL.gz" ] && gzip -dc "$TPL.gz" > "$TPL"; }
[ -f "$TPL" ] || { echo "模板不存在: $TPL（也没有 $TPL.gz）"; exit 1; }
[ -f "$IMG" ] || { echo "Image 不存在: $IMG"; exit 1; }

python3 "$REPO_ROOT/scripts/bootimg.py" repack "$TPL" "$IMG" "$OUT"
python3 "$REPO_ROOT/scripts/bootimg.py" info "$OUT"
ls -l "$OUT"
echo "下一步: adb reboot bootloader && fastboot boot $OUT"
