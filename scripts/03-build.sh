#!/usr/bin/env bash
# 03 · 编译官方等价内核
# 用法: ./scripts/03-build.sh <源码目录> [--verify]
#   --verify  编译后打印 /proc/version 预期串与证书指纹
set -euo pipefail

SRC="${1:-}"
[ -n "$SRC" ] || { echo "用法: $0 <源码目录> [--verify]"; exit 1; }
SRC="$(cd "$SRC" && pwd)"
VERIFY=0
[ "${2:-}" = "--verify" ] && VERIFY=1

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$SRC/out"
ORIG_FP="0E:65:E5:55:0A:CC:2D:E5:70:A1:D8:18:05:F0:6F:2C:D4:E3:98:71:28:F1:C4:C2:C3:06:96:8B:F7:9E:6A:E5"

export PATH=/opt/clang-ndk-1007/bin:/opt/b27/bin:/usr/bin:/bin:/usr/sbin:/sbin
[ -x /opt/clang-ndk-1007/bin/clang ] || { echo "缺 clang：先跑 01-download-toolchain.sh"; exit 1; }
[ -x /opt/b27/bin/aarch64-linux-gnu-ld ] || { echo "缺 binutils 2.27：先跑 01-download-toolchain.sh"; exit 1; }
LDFAKE=/opt/clang-ndk-1007/bin/ld-fake
if [ ! -x "$LDFAKE" ]; then
  if install -m755 "$REPO_ROOT/tools/ld-fake" "$LDFAKE" 2>/dev/null; then
    :
  else
    LDFAKE="$HOME/bin/ld-fake"
    mkdir -p "$HOME/bin"
    install -m755 "$REPO_ROOT/tools/ld-fake" "$LDFAKE"
    echo "提示: /opt 不可写（需 sudo），ld-fake 装到 $LDFAKE，本次 LD 指向它"
  fi
fi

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
echo "== 产物 =="
ls -l "$IMG"

if [ "$VERIFY" -eq 1 ]; then
  echo "== /proc/version 预期串 =="
  strings "$OUT/vmlinux" | grep -m1 "Linux version 4.14.190" || true
  echo "== 内置证书指纹 =="
  openssl x509 -inform DER -in "$OUT/certs/signing_key.x509" -noout -fingerprint -sha256 || true
fi

TPL="$REPO_ROOT/backup/boot_orig.img"
if [ ! -f "$TPL" ] && [ -f "$TPL.gz" ]; then
  gzip -dc "$TPL.gz" > "$TPL"
fi
if [ -f "$TPL" ]; then
  OUTIMG="$PWD/boot-$(date +%m%d-%H%M).img"
  echo "== 打包 boot.img（模板: 原厂 boot）=="
  python3 "$REPO_ROOT/scripts/bootimg.py" repack "$TPL" "$IMG" "$OUTIMG"
  ls -l "$OUTIMG"
  echo "下一步: fastboot boot $OUTIMG"
fi
