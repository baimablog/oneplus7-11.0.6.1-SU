# 一加 7（guacamoleb）氢 OS 11.0.6.1 · 内核

面向 **OnePlus 7 / GM1900 / guacamoleb（SM8150，氢 OS 11.0.6.1，Android 11，内核 4.14.190）**。

## 两个分支

| 分支 | 内容 | 产物 |
|---|---|---|
| `main` | 官方等价基线，无 root | CRC 1048 SAME / 26 模块 / WiFi+音频正常 |
| `su-resukisu` | 基线 + ReSukiSU（manual hook，内置 root）| 同上 + 内置 `/dev/kernelsu`，管理器显示"工作中 Built-in" |

**本页对应 `su-resukisu` 分支。** 只要纯净基线请切 `main`。

## 这个仓库就是源码树

clone 下来即是该版本完整内核源码：OnePlusOSS `5c3a4299d` + 211 个官方未开源的私有驱动。**不用再连上游、不用再补文件。**

本分支相对 `main` 只多 7 处改动：

| 文件 | 改动 |
|---|---|
| `drivers/Kconfig` | `source "drivers/kernelsu/Kconfig"` |
| `drivers/Makefile` | `obj-$(CONFIG_KSU) += kernelsu/` |
| `drivers/kernelsu` | 符号链接 → `../KernelSU/kernel`（软链入库，源码不入库）|
| `fs/exec.c` | `execveat` 前置 + 成功/`out_ret` 两处 post hook |
| `fs/open.c` | `faccessat` hook |
| `fs/stat.c` | `newfstatat`/`newfstat`/`fstat64`/`fstatat64` hook |
| `kernel/reboot.c` | `sys_reboot` hook |

ReSukiSU 源码**不入库**（Kbuild 硬检查 `.git`，且需随上游更新），按下面第 3 步 clone。

## 五步

```bash
git clone -b su-resukisu https://github.com/baimablog/oneplus7-11.0.6.1-SU.git oneplus7
cd oneplus7
./build/00-setup-env.sh              # 宿主依赖（首次）
./build/01-download-toolchain.sh     # clang 10.0.7 + binutils 2.27 → /opt
git clone https://github.com/ReSukiSU/ReSukiSU.git KernelSU
cd KernelSU && git checkout 4ccbfff0 && cd ..   # v1.0.0-10-g4ccbfff0，实测可用
./build/03-build-su.sh               # 编译（自动开 KSU）+ 打 boot.img
```

产物：`out-su/arch/arm64/boot/Image`、`boot-su-xxxx.img`。

关键口径（脚本已代劳，手改时别弄错）：

```
CONFIG_KSU=y  CONFIG_KSU_MANUAL_HOOK=y  CONFIG_KSU_TRACEPOINT_HOOK 关
CONFIG_MODULE_SIG=y（必须保留，否则 struct module 变了、module_layout CRC 变）
CONFIG_MODULE_SIG_FORCE 关（只放行验签，别整个关掉 MODULE_SIG）
```

完整原理、每处打点代码、CRC 三种错值对照、排错表见 **[docs/ReSukiSU集成.md](docs/ReSukiSU集成.md)**；基线本身的编译与验证见 **[docs/编译.md](docs/编译.md)**。

## 目录

```
build/       00-setup-env / 01-download-toolchain / 02-check-source /
             03-build（基线）/ 03-build-su（本分支）/ 04-repack-boot /
             bootimg.py / crc_check.py / ld-fake
config/      orig.config（原厂 defconfig）
certs/       oneplus_signing.pem / .der（一加签名公钥）
backup/      Module.symvers、System.map、原厂 boot.img.gz
docs/        编译.md、ReSukiSU集成.md
toolchain/   Release 包 sha256
（其余目录为内核源码本体）
```

工具链二进制不入库，在 Release（tag `baseline-v1`）。
