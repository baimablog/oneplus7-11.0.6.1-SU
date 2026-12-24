# TWRP 固化到 boot 分区

一加 7（guacamoleb）是 A/B 机型，**没有独立 recovery 分区**。把 TWRP 的 ramdisk 打包进 boot 分区，就能做到：平时正常开机进系统，需要时进 TWRP 刷机。

## 原理

bootloader 对同一个 boot 分区有两种启动路径：

| 启动方式 | 内核行为 | 结果 |
|---|---|---|
| 正常开机 | cmdline 追加 `skip_initramfs`，内核跳过 ramdisk | 进系统 |
| `adb reboot recovery` / 按键 | **不**追加，内核执行 ramdisk | 进 TWRP |

所以 boot 里同时放「自编内核 + TWRP ramdisk」就能两用。判断当前处于哪种状态：`cat /proc/cmdline` 里有没有 `skip_initramfs`。

## 前提：关闭 AVB verity

AVB 开启时 bootloader 会在 cmdline 注入 `dm="1 vroot none ro ..."`、`root=/dev/dm-0`、`androidboot.veritymode=enforcing`。TWRP 的 init 不会建立这个 dm 映射，于是 /system 挂不上 → keymaster 库拿不到 → metadata 解密失败 → /data 挂不上：

```
prepdecrypt.system_mounted: 0
I:Unable to decrypt metadata encryption
I:Can't probe device /dev/block/sda19
```

### 备份 vbmeta（两个槽都备）

```bash
adb shell dd if=/dev/block/by-name/vbmeta_a of=/tmp/vbmeta_a.img
adb pull /tmp/vbmeta_a.img vbmeta_a_dump.img
adb shell dd if=/dev/block/by-name/vbmeta_b of=/tmp/vbmeta_b.img
adb pull /tmp/vbmeta_b.img vbmeta_b_dump.img
```

### 关闭 verity（两个槽都刷）

```bash
fastboot --disable-verity --disable-verification flash vbmeta_a vbmeta_a_dump.img
fastboot --disable-verity --disable-verification flash vbmeta_b vbmeta_b_dump.img
```

成功标志：`Rewriting vbmeta struct at offset: 0` + `OKAY`。

刷完重启，`cat /proc/cmdline` 中 `dm="..."`、`root=/dev/dm-0`、`androidboot.veritymode`、`androidboot.vbmeta.*` 应全部消失，`root=` 变为 `PARTUUID`。

### 回滚

```bash
fastboot flash vbmeta_a vbmeta_a_dump.img
fastboot flash vbmeta_b vbmeta_b_dump.img
```

### 副作用

- 官方 OTA 会以 "dm-verity is disabled" 拒绝升级
- Play Integrity 降级；有 root 时可用 `resetprop ro.boot.veritymode enforcing` 骗过软件层（bootloader 层校验已实际关闭，只是属性伪装）

## 把 TWRP ramdisk 打进 boot

用 TWRP 官方 installer，在临时启动的 TWRP 里刷：

```bash
adb push twrp-installer-3.6.2_11-0-guacamole.zip /tmp/
adb shell twrp install /tmp/twrp-installer-3.6.2_11-0-guacamole.zip
```

它对 boot_a / boot_b 只做一件事：**kernel 不动、ramdisk 换成 TWRP 的、cmdline 与 dtb 不动**。

> 实测用 guacamole（7 Pro）的 TWRP 包在 guacamoleb（一加 7）上功能正常，属性里显示 GM1917 可忽略。

## data 解不开时

data 处于旧加密状态（换内核/刷机后 keymaster 对不上）时，TWRP 报 `Can't probe device /dev/block/sda19`，`/data` 前 1KB 是随机密文而非 ext4 超级块。

只能格式化 data（**会清空全部用户数据**）：

TWRP → Wipe → Format Data → 输入 `yes`

格式化后系统首次启动会重建 FBE 加密，之后再进 TWRP 即可正常解密挂载。

## 验证清单

| 检查 | 期望 |
|---|---|
| 正常开机 | 进系统，`getprop sys.boot_completed` = 1 |
| `adb reboot recovery` | 进 TWRP |
| TWRP 中 `getprop ro.boot.slot_suffix` | 当前活动槽（如 `_a`） |
| TWRP 中 `df -h /data` | `/dev/block/dm-0` 已挂载，容量正常 |
| TWRP 中 `mount \| grep sdcard` | `/sdcard` 已挂载 |

## 进 TWRP 后 adb 连不上

仅滑动 `Allow Modifications` 不够：要在 TWRP 里**打开一次 adb sideload 再取消**，adbd 才会真正启动。

## 什么方式能进 TWRP

只有 `adb reboot recovery` 和关机后按键进 recovery 可靠。本机实测以下方式**都不生效**（最终进系统）：系统内写 misc 的 `boot-recovery` BCB、TWRP 内 `reboot recovery`、`fastboot reboot recovery`、`fastboot oem reboot-recovery`。
