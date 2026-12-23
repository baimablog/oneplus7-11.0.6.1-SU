# 原厂与基线备份

## boot_orig.img.gz — 真原厂 boot

| 项 | 值 |
|---|---|
| 文件大小 | 33105782 B（压缩） / 100663296 B（解压）|
| gz md5 | 见 `SHA256SUMS` |
| 解压后 md5 | `9673e3b524283d3d115dad9bfbe81cbe` |
| 来源 | 救砖包 `.ops` offset `5671980544` |
| kernel | 39518224 B |
| ramdisk | 16351856 B（**原厂系统 ramdisk**）|
| 内核串 | `4.14.190-perf+ (jenkins@rd-build-73) clang 10.0.7 #1 SMP Fri Feb 11 2022` |

**这是唯一可信的回原厂镜像。** 从设备 `dd` 出来的 `boot_a.img` 已被 TWRP 固化污染，禁止当回滚用。

用法：

```bash
gzip -dc boot_orig.img.gz > boot_orig.img
fastboot flash boot_a boot_orig.img
```

## boot-baseline-clang.img.gz — 可启动的纯净基线

| 项 | 值 |
|---|---|
| 文件大小 | 33105782 B 附近（压缩） / 58044416 B（解压）|
| 解压后 md5 | `f9ab3089a7b7e0eed3f07bf56bc69f1f` |
| 内容 | clang 10.0.7 编的纯净内核（KSU=n）+ 原厂 ramdisk |
| 实测 | `fastboot boot` **18 秒进系统**，音频 HAL、摄像头正常 |
| 已知问题 | WiFi 不可用（`qca_cld3_wlan.ko` 未加载）|

**这是集成工作的基线。** 任何集成（KSU、SUSFS、其他补丁）出问题，直接：

```bash
gzip -dc boot-baseline-clang.img.gz > boot-baseline.img
fastboot boot boot-baseline.img        # 先临时引导确认
```

或者刷回 a 槽 `fastboot flash boot_a boot-baseline.img`。

## 校验

```bash
md5sum boot_orig.img.gz boot-baseline-clang.img.gz
gzip -dc boot_orig.img.gz | md5sum            # 应为 9673e3b524283d3d115dad9bfbe81cbe
gzip -dc boot-baseline-clang.img.gz | md5sum  # 应为 f9ab3089a7b7e0eed3f07bf56bc69f1f
```

## 为什么不放未压缩镜像

未压缩各 96 MB / 55 MB，接近 GitHub 单文件 100 MB 硬限制，且 clone 极慢。gzip -9 后仅 32 MB，`fastboot` 前解压一步即可。

（`fastboot flash` 也支持直接读压缩前的镜像，所以解压是必须的。）
