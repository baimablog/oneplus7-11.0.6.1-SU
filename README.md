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
| 编译、打包、拼装脚本 | `build/` |
| 复现用料：原厂 boot、vbmeta 原厂备份、TWRP 镜像与 installer、Module.symvers、System.map | `backup/`（校验见 `backup/SHA256SUMS`） |
| 工具链校验值 | `toolchain/SHA256SUMS` |

## 分支

| 分支 | 内容 | 交付物 |
|---|---|---|
| `main` | 官方等价基线，**不含 root** | 纯内核 `boot.img` |
| `su-resukisu` | 集成分支：ReSukiSU + NoMount + TWRP + 后续其他集成 | **一律全量 `boot.img`**（内核含 SU + TWRP ramdisk，一包两用） |

后续所有集成都在 `su-resukisu` 上做，交付同样形态，不再单独给纯 SU 内核包。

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

要让 boot **同时带 TWRP**（一包两用）：

```bash
OUT=boot-su-twrp.img ./build/05-pack-twrp-boot.sh    # 用 backup/ 自带 TWRP，产出 ~62 MB
```

完整说明见 **[docs/编译.md](docs/编译.md)**——第 9 节专门讲 TWRP 固化：怎么拼装、为什么必须关 AVB verity、data 解不开怎么办、验证清单。

基线**不包含** root。要在编好的内核之上集成 ReSukiSU（manual hook），见 **[docs/ReSukiSU集成.md](docs/ReSukiSU集成.md)**——前置条件是本基线已通过验证。

## 目录

```
build/       00-setup-env / 01-download-toolchain / 02-check-source / 03-build /
             04-repack-boot / 05-pack-twrp-boot / bootimg.py / crc_check.py / ld-fake
config/      orig.config（原厂 defconfig）
certs/       oneplus_signing.pem / .der（一加签名公钥）
backup/      原厂 boot.img.gz、boot-baseline-official.img.gz、vbmeta_a/b 原厂备份、
             twrp-3.6.2_11-0-guacamole.img.gz、TWRP installer、Module.symvers、System.map
docs/        编译.md（含 TWRP 固化）、ReSukiSU集成.md
toolchain/   Release 包 sha256
（其余目录为内核源码本体）
```

工具链二进制不入库，在 Release（tag `baseline-v1`）。TWRP 镜像、TWRP installer、vbmeta 备份**都已入库**，不用再去外网找。
