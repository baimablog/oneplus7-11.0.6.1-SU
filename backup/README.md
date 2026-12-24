# 原厂与基线备份

本目录是**复现基线 / 固化 TWRP / 出问题回滚**所需的全部原厂材料。大镜像一律 gzip，避免撞 GitHub 单文件 100 MB 限制。

## boot_orig.img.gz — 真原厂 boot

| 项 | 值 |
|---|---|
| 压缩 / 解压大小 | 33,105,782 B / 100,663,296 B |
| 解压后 md5 | `9673e3b524283d3d115dad9bfbe81cbe` |
| 来源 | 救砖包 `.ops` offset `5671980544` |
| kernel / ramdisk | 39,518,224 B / 16,351,856 B（原厂 ramdisk）|

**唯一可信的回原厂镜像。** 设备 `dd` 出来的 `boot_a.img` 可能被 TWRP 污染，禁止当回滚用。

```bash
gzip -dc boot_orig.img.gz > boot_orig.img
fastboot flash boot_a boot_orig.img
```

## boot-baseline-official.img.gz — 官方等价基线（当前基线）

| 项 | 值 |
|---|---|
| 压缩 / 解压大小 | 33,057,629 B / 58,044,416 B |
| 解压后 md5 | `21d40032b3a82689133ce04b10517d22` |
| 内容 | clang 10.0.7 + 原厂公钥 + 原厂 ramdisk，`/proc/version` 与官方逐字符一致 |
| 实测 | `fastboot boot` 进系统；26 个 vendor 模块全部加载；WiFi ping 0% 丢包；音频正常 |
| CRC | 与原厂全表一致（1048 SAME / 0 DIFF）|

```bash
gzip -dc boot-baseline-official.img.gz > boot-baseline.img
fastboot boot boot-baseline.img            # 先临时引导
# 确认后可: fastboot flash boot_a boot-baseline.img
```

## twrp-3.6.2_11-0-guacamole.img.gz — TWRP 镜像（固化用）

| 项 | 值 |
|---|---|
| 压缩 / 解压大小 | 45,836,342 B / 100,663,296 B |
| 解压后 md5 | `e3fdcb9da9c58b6cbf85e12e7ac365ab` |
| 来源 | 官方 `https://dl.twrp.me/guacamole/` |
| 用途 | **只取它的 ramdisk** 打进自编 boot；它自己的 kernel 是 4.14.235，不用 |

```bash
gzip -dc twrp-3.6.2_11-0-guacamole.img.gz > twrp.img
./build/05-pack-twrp-boot.sh twrp.img       # 见 docs/编译.md 第 9 节
```

## twrp-installer-3.6.2_11-0-guacamole.zip — TWRP 官方 installer（备选路线）

| 项 | 值 |
|---|---|
| 大小 | 23,577,953 B |
| 来源 | 同上下载页 |
| 用途 | 在临时启动的 TWRP 里 `twrp install` 直接固化；产物与 05 脚本等价，二者选一 |

```bash
adb push twrp-installer-3.6.2_11-0-guacamole.zip /tmp/
adb shell twrp install /tmp/twrp-installer-3.6.2_11-0-guacamole.zip
```

## vbmeta_a_orig.img / vbmeta_b_orig.img — 关 verity 前的原厂 vbmeta

| 项 | 值 |
|---|---|
| 大小 | 65,536 B × 2 |
| 槽 | `_a` / `_b` |
| 原始 flags | 均 `0x0`（HASHTREE_DISABLED=0、VERIFICATION_DISABLED=0）|
| md5 | a=`1ff7384ca0be8c6689eb824e4b76e4d4`，b=`2efabbb24ddfe13c326124a26c4b3b6f` |

固化 TWRP 前必须把两个槽都备份成这个样子，否则 `/data` 挂不上（原因见 `docs/编译.md` 9.4）。

自己备份：

```bash
adb shell dd if=/dev/block/by-name/vbmeta_a of=/tmp/va.img && adb pull /tmp/va.img vbmeta_a_orig.img
adb shell dd if=/dev/block/by-name/vbmeta_b of=/tmp/vb.img && adb pull /tmp/vb.img vbmeta_b_orig.img
```

回滚：

```bash
fastboot flash vbmeta_a vbmeta_a_orig.img
fastboot flash vbmeta_b vbmeta_b_orig.img
```

关 verity 的刷法（`--disable-verity --disable-verification`）见 `docs/编译.md` 9.4。

> vbmeta 内含签名与 rollback_index。同固件版本一般一致，但**换机、换固件后不要套用**，重新 `dd` 备份自己的。

## Module.symvers / System.map — 基线编译产物索引

生成上面那枚基线 Image 时的同批产物，用于复核 CRC 与符号地址，不必为比对重编一次内核。

| 文件 | 大小 | 用途 |
|---|---|---|
| `Module.symvers` | 656,646 B | CRC 全表比对的"我方"输入：`python3 build/crc_check.py --symvers backup/Module.symvers` |
| `System.map` | 5,230,638 B | 内核符号地址表（`__ksymtab_*`、`__crc_*` 位置） |

## 校验

```bash
cd backup && sha256sum -c SHA256SUMS

gzip -dc boot_orig.img.gz | md5sum                    # 9673e3b524283d3d115dad9bfbe81cbe
gzip -dc boot-baseline-official.img.gz | md5sum       # 21d40032b3a82689133ce04b10517d22
gzip -dc twrp-3.6.2_11-0-guacamole.img.gz | md5sum    # e3fdcb9da9c58b6cbf85e12e7ac365ab
md5sum vbmeta_a_orig.img vbmeta_b_orig.img            # 1ff7384c... / 2efabbb2...
```

## 为什么不放未压缩镜像

未压缩 55–96 MB，接近 GitHub 单文件 100 MB 限制。gzip 后 33–44 MB，`fastboot` / 脚本前解压一步即可（`04` / `05` 脚本遇到只有 `.gz` 会自动解压）。
