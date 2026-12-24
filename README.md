# 一加 7（guacamoleb）氢 OS 11.0.6.1 · 官方等价内核

面向 **OnePlus 7 / GM1900 / guacamoleb（SM8150，氢 OS 11.0.6.1，Android 11，内核 4.14.190）**。

**目标：clone 下来照文档编出与官方等价的内核**——CRC 全表一致（1048 SAME / 0 DIFF）、26 个 vendor 模块全部加载、WiFi/音频/触摸正常、`/proc/version` 与官方逐字符相同。

## 这个仓库就是源码树

clone 下来即是该版本完整内核源码：OnePlusOSS `5c3a4299d` + 211 个官方未开源的私有驱动。**不用再连上游、不用再补文件。**

| 组成 | 位置 |
|---|---|
| 内核源码（4.14.190） | 仓库根（`Makefile`、`arch/arm64`、`drivers/` …） |
| 原厂完整 defconfig | `config/orig.config` |
| 一加签名公钥 | `certs/oneplus_signing.pem` / `.der` |
| 编译、打包、校验脚本 | `build/` |
| 基线备份（Module.symvers、原厂 boot.img.gz） | `backup/` |
| 工具链校验值 | `toolchain/SHA256SUMS` |

## 四步

```bash
git clone https://github.com/baimablog/oneplus7-11.0.6.1-SU.git oneplus7
cd oneplus7
./build/00-setup-env.sh              # 宿主依赖（首次）
./build/01-download-toolchain.sh     # clang 10.0.7 + binutils 2.27 → /opt
./build/02-check-source.sh           # 源码完整性自检
./build/03-build.sh                  # 编译 + 打 boot.img
```

产物：`out/arch/arm64/boot/Image`（37,421,072 B）、`boot-xxxx.img`（58,044,416 B）。

完整说明（环境、命令、参数能改什么、验证、报错）见 **[docs/编译.md](docs/编译.md)**。

基线**不包含** root。要在编好的内核之上集成 ReSukiSU（manual hook），见 **[docs/ReSukiSU集成.md](docs/ReSukiSU集成.md)**——前置条件是本文档的基线已通过验证。

## 目录

```
build/       00-setup-env / 01-download-toolchain / 02-check-source /
             03-build / 04-repack-boot / bootimg.py / crc_check.py / ld-fake
config/      orig.config（原厂 defconfig）
certs/       oneplus_signing.pem / .der（一加签名公钥）
backup/      Module.symvers、System.map、原厂 boot.img.gz
docs/        编译.md、ReSukiSU集成.md
toolchain/   Release 包 sha256
（其余目录为内核源码本体）
```

工具链二进制不入库，在 Release（tag `baseline-v1`）。
