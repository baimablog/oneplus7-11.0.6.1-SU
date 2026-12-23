# TWRP 与自编内核：为什么不能同槽

## 结论

**一加 7（guacamoleb）上 TWRP 和系统内核不能存在同一个 boot 槽。** 想要两者都要，唯一方案是 A/B 分槽：

| 槽位 | 内容 | 用途 |
|---|---|---|
| `boot_a` | 系统内核（原厂或自编）+ 原厂 ramdisk | 正常开机 |
| `boot_b` | 内核 + TWRP ramdisk | 需要时切过去进 TWRP |

## 原因

TWRP 的 installer（`twrp-installer-*.zip`）做的事很直接：

```text
cp -f ramdisk-twrp.cpio ramdisk.cpio      # 整个 ramdisk 换成 TWRP 的
hexpatch kernel want_initramfs→skip_initramfs   # 让内核跳过原 ramdisk
repack
```

理论上是「内核 + TWRP ramdisk」共存于一个镜像。但实测：

- 原厂内核里 `want_initramfs` 字符串 **0 处**
- `skip_initramfs` **1 处**（本来就有）

也就是 hexpatch 在这颗内核上是**空操作**。真正决定行为的是 **aboot 传什么**：

- A/B 机型正常启动时，aboot 传 `skip_initramfs`，内核跳过 ramdisk 直接用 system
- 一加 7 的 aboot **正常启动不传 `skip_initramfs`**（实测 cmdline 里没有这个参数）
- 于是 boot 槽一旦放了 TWRP ramdisk，内核启动时必然执行它 → **永远进 TWRP**

固化 TWRP 后的实测现象：

- `adb sideload twrp-installer.zip` 成功，日志 `Done installing TWRP!`，`boot_a` 和 `boot_b` 都被 patch
- 之后无论 `Reboot → System` 还是普通重启，**一律进 TWRP**
- cmdline 显示 `androidboot.mode=recovery`、`slot_suffix=_a`、`bootcount=14`
- misc 分区 BCB（偏移 1024，96 字节）**全零**，排除卡在 `boot-recovery`

## A/B 分槽操作

### 刷系统内核到 a 槽

```bash
fastboot flash boot_a boot-baseline-clang.img
# 或原厂
fastboot flash boot_a boot_orig.img
```

注意：`fastboot flash boot`（无后缀）实际写的是 `boot_a`，但为清晰起见显式写 `boot_a`。

### 装 TWRP 到 b 槽

TWRP 镜像本身（`twrp-3.6.2_11-0-guacamole.img`）就是「Android 12 内核 + TWRP ramdisk」，直接写 b 槽：

```bash
fastboot flash boot_b twrp-3.6.2_11-0-guacamole.img
```

### 切换

```bash
fastboot --set-active=b    # 进 TWRP
fastboot --set-active=a    # 回系统
```

或在 TWRP 里 `Reboot → Slot A`。

## 已知限制

1. **`boot`（无后缀）分区计划外**：这个分区也存在于分区表中（96 MB），但 `fastboot` 无法直接写它。当前它仍是「原厂内核 + TWRP ramdisk」的污染状态。要清成纯原厂需要在 TWRP 里 `dd`：

   ```bash
   dd if=/sdcard/boot_orig.img of=/dev/block/bootdevice/by-name/boot
   ```

2. **刷入失败后的救援入口**：如果 a 槽 boot 写坏，虽然理论上可以 `fastboot --set-active=b` 切到 b 槽，但 b 槽装的是 TWRP——能进 TWRP 就有救（TWRP 里可以 dd 回原厂镜像）。所以**保留 b 槽 TWRP 是有价值的**，不是纯累赘。

3. **TWRP 镜像自带 Android 12 内核**，与氢 11（Android 11）不同，但只用于 recovery 环境，不影响正常系统。

## 实战教训

昨天把自编内核直接 `fastboot flash boot` 写进 `boot_a`，重启进 crashdump → EDL 9008，只能上 `MsmDownloadTool V4.0.exe` + `.ops` 全量救援，代价是 bootloader 重锁 + userdata 清空。

**固化的铁律**：

```bash
fastboot boot xxx.img      # 先临时引导验证
# 能开机、功能正常，再讨论 flash
```
