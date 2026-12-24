# 一加 7（guacamoleb）氢 OS 11.0.6.1 · 官方等价内核基线

面向 **OnePlus 7 / GM1900 / guacamoleb（SM8150，氢 OS 11.0.6.1，Android 11，内核 4.14.190-perf+）** 的可复现内核编译工程。

**目标：clone 下来，照文档三条命令，编出与官方等价的内核。**
已验证等价：`Image` 与原厂 **CRC 全表一致（1048 SAME / 0 DIFF）**，26 个 vendor 模块全部加载，WiFi/音频/触摸正常，`/proc/version` 与官方逐字符相同。

## 基线 = 四件套（缺一不可）

| # | 内容 | 位置 |
|---|---|---|
| 1 | OnePlusOSS 官方源码 @ `5c3a4299d`（4.14.190） | 按文档 clone |
| 2 | **211 个官方仓库缺失的私有文件**（3.0 MB） | `overlay/` |
| 3 | 原厂完整 defconfig（6162 行） | `config/orig.config` |
| 4 | 原厂模块签名公钥 + 工具链 + 对齐参数 | `certs/`、`tools/`、`scripts/` |

> **官方仓库编不出能用的内核**——它 `.gitignore` 掉了一批自研驱动（触摸屏 61 个文件、exfat、coretech 等）。`overlay/` 就是补齐件。

## 三步编译

```bash
sudo ./scripts/00-setup-env.sh            # 宿主依赖
./scripts/01-download-toolchain.sh        # 从 Release 装 clang 10.0.7 + binutils 2.27
./scripts/02-fetch-source.sh ~/oneplus7   # clone 官方源码 + 打 overlay
./scripts/03-build.sh ~/oneplus7          # 编译 + 自动打包 boot.img
```

产物：`~/oneplus7/out/arch/arm64/boot/Image`（37,421,072 B）、当前目录 `boot-xxxx.img`。

## 验证

```bash
./scripts/03-build.sh ~/oneplus7 --verify                 # 版本串 + 证书指纹
python3 scripts/crc_check.py --ko-dir <原厂ko目录> --symvers ~/oneplus7/out/Module.symvers
```

| 指标 | 基线 |
|---|---|
| CRC | SAME=1048 / DIFF=0 |
| `/proc/modules` | 26 |
| `ping -I wlan0` | 0% 丢包 |

## 参数：哪些能改

**只有 clang 版本可以换**（功能不受影响，版本串会变）。其它碰 CRC / 签名的项一律不动：源码提交、defconfig、`CONFIG_MODVERSIONS`、签名公钥、ld 版本（必须 2.27 系）、编译器族（只能 clang）。完整对照见 [`docs/04-参数对照.md`](docs/04-参数对照.md)。

## 文档

| 文档 | 内容 |
|---|---|
| [00-快速开始](docs/00-快速开始.md) | 基线定义 + 三步走 |
| [01-环境与工具链](docs/01-环境与工具链.md) | 宿主依赖、工具链、ld-fake |
| [02-源码与补全](docs/02-源码与补全.md) | 官方仓库缺了什么、overlay 用法 |
| [03-编译](docs/03-编译.md) | 完整命令与每个参数的作用 |
| [04-参数对照](docs/04-参数对照.md) | **能改 / 一改就废** |
| [05-验证](docs/05-验证.md) | CRC 全表、模块、WiFi 自检 |
| [06-打包与刷机](docs/06-打包与刷机.md) | boot.img 布局、fastboot、TWRP |
| [07-排错](docs/07-排错.md) | 报错对照表 |
| [08-原理](docs/08-原理.md) | CRC / 签名链 / 版本串机制 |

## 仓库结构

```
docs/           10 篇文档（00–08）
overlay/        211 个官方缺失文件（保持原路径）+ FILELIST.txt
config/         orig.config（原厂完整配置）
certs/          oneplus_signing.der / .pem（原厂签名公钥）
tools/          ld-fake（ld 2.27 包装 + 版本串伪造）
scripts/        00-setup-env / 01-download-toolchain / 02-fetch-source /
                03-build / 04-repack-boot / crc_check.py / bootimg.py
backup/         boot_orig.img.gz（真原厂 boot）、boot-baseline-clang.img.gz
```

内核源码（数十 GB）与工具链（2.1 GB）不入库，按文档获取或从 Release 下载。

## 警告

- **永远先 `fastboot boot` 临时引导**，确认能进系统再 `flash`。直接 flash 起不来的内核 = EDL 救砖 + 数据清空。
- **`boot_a.img`（设备 dd 出来的）不是原厂镜像**，可能被 TWRP 污染。真原厂用 `backup/boot_orig.img.gz`。
- **换编译器必须 `rm -rf out`**，不同编译器的 `.o` 混用会出诡异问题。
