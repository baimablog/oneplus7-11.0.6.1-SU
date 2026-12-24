#!/usr/bin/env bash
# 03-su · 在基线上编译 ReSukiSU 内核（内置 root，manual hook）
# 用法: ./build/03-build-su.sh [源码目录] [--verify]
# 前置: 仓库根下有 KernelSU/（ReSukiSU 源码），drivers/kernelsu 已链接到它
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERIFY=0
SRC="$REPO_ROOT"
for a in "$@"; do
  case "$a" in
    --verify) VERIFY=1 ;;
    *) SRC="$a" ;;
  esac
done
SRC="$(cd "$SRC" && pwd)"

OUT="$SRC/out-su"
ORIG_FP="0E:65:E5:55:0A:CC:2D:E5:70:A1:D8:18:05:F0:6F:2C:D4:E3:98:71:28:F1:C4:C2:C3:06:96:8B:F7:9E:6A:E5"

[ -f "$SRC/drivers/kernelsu/Kconfig" ] || {
  echo "缺 ReSukiSU 源码：drivers/kernelsu -> ../KernelSU/kernel 指向的目录不存在。"
  echo "先执行：git clone https://github.com/ReSukiSU/ReSukiSU.git KernelSU && cd KernelSU && git checkout 4ccbfff0"
  exit 1
}

export PATH=/opt/clang-ndk-1007/bin:/opt/b27/bin:/usr/bin:/bin:/usr/sbin:/sbin
[ -x /opt/clang-ndk-1007/bin/clang ] || { echo "缺 clang：先跑 ./build/01-download-toolchain.sh"; exit 1; }
[ -x /opt/b27/bin/aarch64-linux-gnu-ld ] || { echo "缺 binutils 2.27：先跑 ./build/01-download-toolchain.sh"; exit 1; }

LDFAKE="$REPO_ROOT/build/ld-fake"
chmod +x "$LDFAKE" 2>/dev/null || true

mkdir -p "$OUT"
[ -f "$OUT/.config" ] || cp "$REPO_ROOT/config/orig.config" "$OUT/.config"

ARGS=(
  -C "$SRC" "O=$OUT" ARCH=arm64 CC=clang "LD=$LDFAKE"
  CROSS_COMPILE=aarch64-linux-gnu- CLANG_TRIPLE=aarch64-linux-gnu-
  KBUILD_BUILD_USER=jenkins KBUILD_BUILD_HOST=rd-build-73
  KBUILD_BUILD_VERSION=1
  "KBUILD_BUILD_TIMESTAMP=Fri Feb 11 22:47:27 CST 2022"
  "KCFLAGS=-w -Wno-unknown-warning-option -Wno-unused-command-line-argument"
)

echo "== 打开 KSU（保留 MODULE_SIG，只关 FORCE）=="
"$SRC/scripts/config" --file "$OUT/.config" \
  -e KSU -e KSU_MANUAL_HOOK -d KSU_TRACEPOINT_HOOK -d MODULE_SIG_FORCE
echo "-- 校验 --"
grep -E "^CONFIG_(KSU|MODULE_SIG)" "$OUT/.config"

echo "== olddefconfig =="
make "${ARGS[@]}" olddefconfig

need_cert=1
if [ -f "$OUT/certs/signing_key.x509" ]; then
  fp="$(openssl x509 -inform DER -in "$OUT/certs/signing_key.x509" -noout -fingerprint -sha256 2>/dev/null || true)"
  case "$fp" in *"$ORIG_FP"*) need_cert=0 ;; esac
fi

if [ "$need_cert" -eq 1 ]; then
  echo "== 首次编译（生成 certs 骨架，允许中断）=="
  make "${ARGS[@]}" -j"$(nproc)" Image || true
  echo "== 替换为原厂签名公钥 =="
  mkdir -p "$OUT/certs"
  cp "$REPO_ROOT/certs/oneplus_signing.pem" "$OUT/certs/signing_key.pem"
  touch -d "2020-01-01 00:00:00" "$OUT/certs/x509.genkey" 2>/dev/null || true
else
  echo "== 证书已是原厂公钥，跳过替换 =="
fi

echo "== 正式编译 =="
make "${ARGS[@]}" -j"$(nproc)" Image

IMG="$OUT/arch/arm64/boot/Image"
ls -l "$IMG"

echo "== CRC 对账 =="
grep -w module_layout "$OUT/Module.symvers" || true
echo "期望 0xa38533b5（与原厂一致）"

if [ "$VERIFY" -eq 1 ]; then
  echo "== 版本串 =="
  strings "$OUT/vmlinux" | grep -m1 "Linux version 4.14.190" || true
  echo "== 证书指纹 =="
  openssl x509 -inform DER -in "$OUT/certs/signing_key.x509" -noout -fingerprint -sha256 || true
fi

TPL="$REPO_ROOT/backup/boot_orig.img"
if [ ! -f "$TPL" ] && [ -f "$TPL.gz" ]; then
  gzip -dc "$TPL.gz" > "$TPL"
fi
if [ -f "$TPL" ]; then
  OUTIMG="$PWD/boot-su-$(date +%m%d-%H%M).img"
  echo "== 打包 boot.img =="
  python3 "$REPO_ROOT/build/bootimg.py" repack "$TPL" "$IMG" "$OUTIMG"
  ls -l "$OUTIMG"
  echo "下一步: fastboot boot $OUTIMG"
fi
