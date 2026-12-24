# 原厂与基线备份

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

## 校验

```bash
cd backup && sha256sum -c SHA256SUMS
gzip -dc boot_orig.img.gz | md5sum              # 9673e3b524283d3d115dad9bfbe81cbe
gzip -dc boot-baseline-official.img.gz | md5sum # 21d40032b3a82689133ce04b10517d22
```

## 为什么不放未压缩镜像

未压缩 55–96 MB，接近 GitHub 单文件 100 MB 限制。gzip 后 33 MB，`fastboot` 前解压一步即可。
