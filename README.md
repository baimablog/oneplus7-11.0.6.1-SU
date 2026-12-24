# 一加 7（guacamoleb）氢 OS 11.0.6.1 · 官方等价内核基线

面向 **OnePlus 7 / GM1900 / guacamoleb（SM8150，氢 OS 11.0.6.1，Android 11，内核 4.14.190）**。

**目标：clone 下来照文档编出与官方等价的内核**——CRC 全表一致（1048 SAME / 0 DIFF）、26 个 vendor 模块全部加载、WiFi/音频/触摸正常、`/proc/version` 与官方逐字符相同。

## 基线四件套

| # | 内容 | 位置 |
|---|---|---|
| 1 | OnePlusOSS 源码 @ `5c3a4299d`（4.14.190） | 按文档 clone |
| 2 | 官方仓库缺的 211 个私有文件 | `overlay/` |
| 3 | 原厂完整 defconfig | `config/orig.config` |
| 4 | 原厂签名公钥 + clang 10.0.7 + binutils 2.27 + 对齐参数 | `certs/`、`tools/`、脚本 |

## 三步

```bash
./scripts/01-download-toolchain.sh        # clang 10.0.7 + binutils 2.27 → /opt
./scripts/02-fetch-source.sh ~/oneplus7   # 官方源码 + overlay
./scripts/03-build.sh ~/oneplus7          # 编译 + 打 boot.img
```

产物：`out/arch/arm64/boot/Image`（37,421,072 B）、`boot-xxxx.img`（58,044,416 B）。

完整说明（环境、命令、参数能改什么、验证、报错）见 **[docs/编译.md](docs/编译.md)**。

基线**不包含** root。要在编好的内核之上集成 ReSukiSU（manual hook），见 **[docs/ReSukiSU集成.md](docs/ReSukiSU集成.md)**——前置条件是本文档的基线已通过验证。

## 目录

```
docs/编译.md           全部编译说明（一篇）
docs/ReSukiSU集成.md   在基线之上集成 ReSukiSU（manual hook）
overlay/        官方缺的 211 个文件（原路径）+ FILELIST.txt + README
config/         orig.config
certs/          oneplus_signing.der / .pem
tools/          ld-fake
scripts/        01-download-toolchain / 02-fetch-source / 03-build /
                04-repack-boot / crc_check.py / bootimg.py
backup/         boot_orig.img.gz、boot-baseline-official.img.gz
toolchain/      Release 包校验值
```

内核源码（数十 GB）与工具链（2.1 GB）不入库：源码按文档 clone，工具链在 Release（tag `baseline-v1`）。
