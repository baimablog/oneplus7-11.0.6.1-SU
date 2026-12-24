#!/usr/bin/env bash
# 05 · 把自编 Image 与 TWRP 的 ramdisk 拼装成「一包两用」boot.img
#     正常开机 → bootloader 追加 skip_initramfs，内核跳过 ramdisk → 进系统
#     adb reboot recovery → 不追加 → 内核执行 ramdisk → 进 TWRP
# 用法: ./build/05-pack-twrp-boot.sh <twrp-*.img> [输出路径]
#   TPL   环境变量可换模板，默认 backup/boot_orig.img（真原厂）
#   IMAGE 环境变量可换内核，默认 out/arch/arm64/boot/Image
set -euo pipefail

TWRP_IMG="${1:-}"
[ -n "$TWRP_IMG" ] || { echo "用法: $0 <twrp-*.img> [输出路径]"; exit 1; }
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TPL="${TPL:-$REPO_ROOT/backup/boot_orig.img}"
IMAGE="${IMAGE:-$REPO_ROOT/out/arch/arm64/boot/Image}"
OUT="${2:-$PWD/boot-su-twrp-$(date +%m%d-%H%M).img}"

[ -f "$TPL" ] || { [ -f "$TPL.gz" ] && gzip -dc "$TPL.gz" > "$TPL"; }
[ -f "$TPL" ] || { echo "模板不存在: $TPL（也没有 $TPL.gz）"; exit 1; }
[ -f "$IMAGE" ] || { echo "Image 不存在: $IMAGE，先跑 build/03-build.sh"; exit 1; }
[ -f "$TWRP_IMG" ] || { echo "TWRP 镜像不存在: $TWRP_IMG（https://dl.twrp.me/guacamole/）"; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
python3 "$REPO_ROOT/build/bootimg.py" unpack "$TWRP_IMG" "$TMP"
python3 "$REPO_ROOT/build/bootimg.py" repack "$TPL" "$IMAGE" "$OUT" --ramdisk "$TMP/ramdisk.gz"
python3 "$REPO_ROOT/build/bootimg.py" info "$OUT"
ls -l "$OUT"
cat <<'EOF'

下一步（别直接写分区）：
  1) adb reboot bootloader
  2) fastboot boot <上面的 img>      # 正常模式，应进系统
  3) adb reboot recovery             # 应进 TWRP
  4) 两条都通再落盘，两个槽都刷：fastboot flash boot_a|boot_b <img>
  5) 两个 vbmeta 槽必须先用 --disable-verity --disable-verification 刷，否则 TWRP 挂不上 /data
     详见 docs/编译.md 第 9 节
EOF
