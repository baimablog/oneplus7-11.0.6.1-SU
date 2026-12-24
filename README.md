# 一加 7（guacamoleb）氢 OS 11.0.6.1 · 官方等价内核基线

面向 **OnePlus 7 / GM1900 / guacamoleb（SM8150，氢 OS 11.0.6.1，Android 11，内核 4.14.190）** 的可复现内核编译工程。

**目标：clone 下来照文档编出与官方等价的内核**——CRC 全表一致（1048 SAME / 0 DIFF）、26 个 vendor 模块全部加载、WiFi/音频/触摸正常、`/proc/version` 与官方逐字符相同。

## 基线需要什么

| # | 内容 | 位置 |
|---|---|---|
| 1 | OnePlusOSS 官方源码 @ `5c3a4299d`（4.14.190） | 按文档 clone |
| 2 | 官方仓库缺失的 211 个私有文件 | `overlay/` |
| 3 | 原厂完整 defconfig | `config/orig.config` |
| 4 | 原厂模块签名公钥 + clang 10.0.7 + binutils 2.27 + 对齐参数 | `certs/`、`tools/`、`scripts/` |

为什么是这些：见 [`docs/05-官方内核构成.md`](docs/05-官方内核构成.md)。

## 三步编译

```bash
sudo ./scripts/00-setup-env.sh            # 宿主依赖
./scripts/01-download-toolchain.sh        # clang 10.0.7 + binutils 2.27
./scripts/02-fetch-source.sh ~/oneplus7   # 官方源码 + overlay
./scripts/03-build.sh ~/oneplus7          # 编译，产出 Image 与 boot.img
```

| 产物 | 期望 |
|---|---|
| `~/oneplus7/out/arch/arm64/boot/Image` | 37,421,072 B |
| `./boot-xxxx.img` | 58,044,416 B |

## 文档

| 文档 | 内容 |
|---|---|
| [00-快速开始](docs/00-快速开始.md) | 基线四件套 + 三步 |
| [01-环境与工具链](docs/01-环境与工具链.md) | 宿主依赖、工具链、ld-fake |
| [02-编译](docs/02-编译.md) | 源码准备、完整命令、两次编译、常见错误 |
| [03-参数对照](docs/03-参数对照.md) | 哪些能改、哪些一改就废 |
| [04-验证](docs/04-验证.md) | CRC 全表、版本串、模块与 WiFi |
| [05-官方内核构成](docs/05-官方内核构成.md) | 官方内核怎么构成 → 基线为什么是四件套 |

## 目录

```
docs/           6 篇文档
overlay/        官方缺失的 211 个文件（原路径）+ FILELIST.txt + README
config/         orig.config（原厂完整 defconfig）
certs/          oneplus_signing.der / .pem（原厂模块签名公钥）
tools/          ld-fake（ld 2.27 包装 + 版本串伪造）
scripts/        00-setup-env / 01-download-toolchain / 02-fetch-source /
                03-build / 04-repack-boot / crc_check.py / bootimg.py
backup/         boot_orig.img.gz（真原厂 boot）、boot-baseline-official.img.gz（基线镜像）
```

内核源码（数十 GB）与工具链（2.1 GB）不入库：源码按文档 clone，工具链在 Release。

## 注意

- 只换 clang 版本不影响功能，但版本串会变；其它碰 CRC / 签名的项不要动，见 [03-参数对照](docs/03-参数对照.md)。
- 生成的 boot.img **先用 `fastboot boot` 临时引导验证**，确认能进系统再考虑写分区。
