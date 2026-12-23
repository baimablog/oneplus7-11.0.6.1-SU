# 一加 7（guacamoleb）氢 OS 11.0.6.1 自编内核 + KernelSU

面向 **OnePlus 7 / GM1900 / guacamoleb（SM8150，氢 OS 11.0.6.1，Android 11，内核 4.14.190-perf+）** 的自编内核工程记录。

本仓库只放**可复用的东西**：最终配置、内核侧补丁、编译脚本、原厂与基线备份、以及全部关键实验结论。内核源码（数十 GB）和工具链（2.1 GB）不入库，按文档说明自行获取。

## 基线与回退（先读这个）

工程约定：**先把「能启动」锁成基线，集成都是增量，出问题立刻退回。**

| 名称 | 内容 | 状态 |
|---|---|---|
| **基线** | `backup/boot-baseline-clang.img.gz`<br>clang 10.0.7 纯净内核（KSU=n）+ 原厂 ramdisk | ✅ 实测 18 秒进系统 |
| 原厂 | `backup/boot_orig.img.gz`<br>从救砖 `.ops` 提取的真原厂 boot | ✅ 官方镜像 |
| 集成 | `boot-ksu-clang.img`（自己编，不入库） | ⚠️ 待验证 |

回退就两条命令：

```bash
gzip -dc backup/boot-baseline-clang.img.gz > boot-baseline.img
fastboot boot boot-baseline.img          # 临时引导，验证用
# 或
fastboot flash boot_a boot-baseline.img  # 固化到 a 槽
```

对应的配置也有两份，只差 KSU 开关两行：

- `config/sm8150-perf_defconfig.baseline` — 纯净基线（KSU=n）
- `config/sm8150-perf_defconfig` — 集成版（KSU=y）

编译时用 `scripts/build_kernel.sh baseline` 或 `scripts/build_kernel.sh ksu` 一键切换。

## 当前状态

| 项目 | 状态 | 说明 |
|---|---|---|
| 工具链选型 | ✅ 已定 | **clang 10.0.7 for Android NDK + GNU ld 2.27**，与原厂二进制同源 |
| 纯净内核启动 | ✅ 通过 | 18 秒进系统，音频 HAL / 摄像头正常 |
| 基线镜像 | ✅ 已固化 | `backup/boot-baseline-clang.img.gz`，md5 可校验 |
| KernelSU 集成编译 | ✅ 通过 | KernelSU Next `v3.4.0-legacy`，manual hook，208 个 `ksu_` 符号 |
| KernelSU 版启动 | ⚠️ 待验证 | 一次引导后卡死、bootloader 协议无响应，未复测 |
| WiFi（`qca_cld3_wlan.ko`） | ❌ 未解决 | 模块未加载，`wlan0` 不存在，需 root 后看 `insmod` 报错 |
| TWRP 与内核共存 | ❌ 平台不支持 | 同槽冲突，只能 A/B 分槽 |

## 三条最有价值的结论

1. **编译器就是命门。** GCC 11.5 / GCC 13.3 编出来的 4.14 内核，纯净无 root 也必然 crashdump（Qualcomm 900E）；换成原厂同款 `clang 10.0.7 for Android NDK` 立刻能启动。配置、链接器、镜像头都对齐了也不行，差的就是编译器。

2. **`CONFIG_MODVERSIONS` 不能关。** 关掉后内核没有 `__crc_*` 符号，`/vendor/lib/modules/` 下所有 `.ko` 校验失败，系统跑到开机动画阶段就崩。当初关它是因为 `ld 2.35` 把 `__crc_*` 的 ABS32 溢出从警告升级成 error——正确解法是配 `binutils 2.27` 的老 `ld`。

3. **TWRP 和内核在一加 7 上不能同槽。** aboot 正常启动不传 `skip_initramfs`，boot 槽里放 TWRP ramdisk 后内核必然执行它，永远进 TWRP。只能 a 槽系统内核、b 槽 TWRP。

## 快速上手

**版本锁定**：内核源码 `5c3a4299`、clang `10.0.7 NDK`、ld `2.27`、KernelSU Next `v3.4.0-legacy`。完整清单与下载地址见 [`docs/00-版本与来源.md`](docs/00-版本与来源.md)。

```bash
# 0. 搭环境（新机器只要这一步，约 15 分钟 + 2.1 GB 下载）
#    脚本失败就照 docs/01 第 1–3 步手动做，两者等价
sudo ./scripts/setup_toolchain.sh

# 1. 编译（详见 docs/02）
./scripts/build_kernel.sh baseline    # 或 ksu

# 2. 打包（用真原厂 boot 做模板）
gzip -dc backup/boot_orig.img.gz > boot_orig.img
python3 scripts/bootimg.py repack boot_orig.img \
        oneplus7-11.0.6.1/out/arch/arm64/boot/Image boot-new.img

# 3. 先临时引导验证，不要直接 flash
fastboot boot boot-new.img
```

## 目录

```
docs/
  00-版本与来源.md        所有组件的精确版本、下载地址、校验值（先看这个）
  01-工具链与环境.md      clang 10.0.7 NDK / binutils 2.27 / GCC 11 全套配置
  02-编译流程.md          从源码到可启动 boot.img 的完整步骤
  03-boot镜像布局.md      header / kernel / ramdisk / dtb 实测布局
  04-实验结论.md          7 次引导实验矩阵与逐项排除
  05-TWRP与A-B分区.md     同槽冲突原因、分槽方案
  06-救砖与回原厂.md      EDL 9008 救砖、从 ops 提取真原厂 boot
config/
  sm8150-perf_defconfig.baseline   纯净基线配置（KSU=n）
  sm8150-perf_defconfig            集成版配置（KSU=y）
patches/
  kernel-ksu-hooks.patch           内核侧 5 个文件的 manual hook
  kernelsu-next-compat.patch       KernelSU Next 的 4.14 strscpy_pad 兼容
scripts/
  setup_toolchain.sh      一键搭环境（宿主依赖 + clang + binutils）
  build_kernel.sh         参数化编译（baseline / ksu）
  build_binutils227.sh    单独构建老版本 ld
  bootimg.py              boot 镜像 info / unpack / repack
backup/
  boot_orig.img.gz                真原厂 boot（32 MB）
  boot-baseline-clang.img.gz      可启动纯净基线（32 MB）
  SHA256SUMS                      校验值
```

## 警告

- **`boot_a.img`（从设备 dd 的）不是原厂镜像。** 它已被 TWRP 固化污染（原厂内核 + TWRP ramdisk），拿它回滚会一直进 TWRP。真原厂在 `backup/boot_orig.img.gz`。
- **永远先 `fastboot boot` 临时引导**，确认能开机再考虑 `flash`。直接 flash 的代价是 EDL 救砖 + 数据清空。
- **换编译器必须 `rm -rf out`**，不同编译器产出的 `.o` 混用会出更诡异的问题。
