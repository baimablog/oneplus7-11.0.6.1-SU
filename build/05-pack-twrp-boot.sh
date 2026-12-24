#!/usr/bin/env bash
# 05 · 自编 Image + TWRP ramdisk → 「一包两用」全量 boot.img
#     正常开机          → bootloader 追加 skip_initramfs，内核跳过 ramdisk → 进系统
#     adb reboot recovery → 不追加，内核执行 ramdisk → 进 TWRP
# 用法: ./build/05-pack-twrp-boot.sh [twrp.img|.img.gz] [输出路径]
#   省略 TWRP 参数时用仓库自带 backup/twrp-3.6.2_11-0-guacamole.img.gz（自动解压）
#   TPL   换模板，默认 backup/boot_orig.img
#   IMAGE 换内核，默认 out/arch/arm64/boot/Image
#   OUT   换输出，例：OUT=boot-su-twrp.img ./build/05-pack-twrp-boot.sh
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TWRP_ARG="${1:-}"
OUT="${OUT:-${2:-$PWD/boot-su-twrp-$(date +%m%d-%H%M).img}}"
TPL="${TPL:-$REPO_ROOT/backup/boot_orig.img}"
IMAGE="${IMAGE:-$REPO_ROOT/out/arch/arm64/boot/Image}"

[ -f "$TPL" ] || { [ -f "$TPL.gz" ] && gzip -dc "$TPL.gz" > "$TPL"; }
[ -f "$TPL" ] || { echo "模板不存在: $TPL（也没有 $TPL.gz）"; exit 1; }
[ -f "$IMAGE" ] || { echo "Image 不存在: $IMAGE，先跑 build/03-build.sh"; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# 1) TWRP 镜像：命令行参数优先，否则用仓库自带的
TWRP_IMG="${TWRP_ARG:-$REPO_ROOT/backup/twrp-3.6.2_11-0-guacamole.img.gz}"
[ -f "$TWRP_IMG" ] || { echo "TWRP 镜像不存在: $TWRP_IMG"; exit 1; }
case "$TWRP_IMG" in
  *.gz) gzip -dc "$TWRP_IMG" > "$TMP/twrp.img"; TWRP_IMG="$TMP/twrp.img" ;;
esac

# 2) 取它的 ramdisk，与自编 Image 拼装（除 kernel/ramdisk 外的字段全部保持原厂）
python3 "$REPO_ROOT/build/bootimg.py" unpack "$TWRP_IMG" "$TMP/unpacked"
python3 "$REPO_ROOT/build/bootimg.py" repack "$TPL" "$IMAGE" "$OUT" --ramdisk "$TMP/unpacked/ramdisk.gz"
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
