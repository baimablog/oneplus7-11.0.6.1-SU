# boot 镜像布局（实测）

对象：一加 7 guacamoleb 原厂 `boot_orig.img`，Android boot image header **v2**，page size **4096**。

## 分区

| 分区 | 块设备 | 大小 |
|---|---|---|
| `boot`（无后缀） | — | 100663296 B (96 MB) |
| `boot_a` | `sde11` | 100663296 B |
| `boot_b` | `sde39` | 100663296 B |

- A/B 机型，**没有独立 recovery 分区**，recovery 在 boot 里。
- `fastboot flash boot`（无后缀）实际仍写入 `boot_a`。

## 镜像内部布局

| 段 | 偏移 | 大小 | 说明 |
|---|---|---|---|
| header | `0x0` | `0x1000` (4096) | v2 头 |
| kernel | `0x1000` | `0x25B0010` (39,518,224) | 未压缩 raw `Image` |
| ramdisk | `0x25B2000` | `0xF98270` (16,351,856) | gzip |
| dtb | `0x354B000` | `0x40F04E` (4,255,822) | 加载地址 `0x1F00000` |

镜像实际结尾 `0x395B04E`，对齐后文件约 **57.4 MB**。

> 换内核后各段偏移会随 kernel 大小重新对齐，`scripts/bootimg.py` 会自动处理。

## arm64 Image 头（kernel 段前 64 字节）

原厂与自编**完全一致**，仅 `image_size` 不同：

```text
00000000: 0000 7e14 0000 0000 0000 0800 0000 0000   code0 / code1 / text_offset
00000010: 0040 b402 0000 0000 0a00 0000 0000 0000   image_size / flags
00000020: 0000 0000 0000 0000 0000 0000 0000 0000
00000030: 0000 0000 0000 0000 4152 4d64 0000 0000   magic "ARMd"
```

| 字段 | 值 | 含义 |
|---|---|---|
| `code0` | `0x147e0000` | PE 头跳转（`b` 指令）|
| `text_offset` | `0x80000` | 内核加载偏移 |
| `flags` | `0xa` | bit1=可任意放置、bit3=支持 4KB 对齐 |
| `magic` | `ARMd` | arm64 Image 标识 |

**这两个头一致是很强的证据**：说明镜像封装没问题，启动失败只能来自内核代码本身。

## cmdline（原厂）

```text
androidboot.hardware=qcom androidboot.console=ttyMSM0 androidboot.memcg=1
lpm_levels.sleep_disabled=1 video=vfb:640x400,bpp=32,memsize=3072000
msm_rtb.filter=0x237 service_locator.enable=1 swiotlb=2048 loop.max_part=7
androidboot.usbcontroller=a600000.dwc3 buildvariant=user
```

重新打包时原样保留，不要改。

## 用 `scripts/bootimg.py` 操作

```bash
# 看结构
python3 scripts/bootimg.py info boot_orig.img

# 解包
python3 scripts/bootimg.py unpack boot_orig.img /tmp/out
# → /tmp/out/header.bin, kernel, ramdisk.gz, dtb1

# 换内核重新打包
python3 scripts/bootimg.py repack boot_orig.img Image-new boot-new.img
```

`repack` 做的事：

1. 读模板 header，只改 `kernel_size`
2. 按 page size 重新对齐各段偏移
3. 重算 `id[8] = SHA1(kernel ‖ ramdisk ‖ second)`（header 偏移 `0x240`）
4. 其余字段（cmdline、dtb addr、os_version）原样保留

## 原厂 ramdisk 与 TWRP ramdisk 的区别

识别一个 boot 镜像是不是「真原厂」，看 ramdisk 大小和内容：

| 类型 | ramdisk 大小 | 特征文件 |
|---|---|---|
| 真原厂系统 | **16351856** | `init`、`system/bin/init` |
| TWRP | **23465168** | `init.recovery.*.rc`、`sbin/bash`、`system/bin/twrp`、`me.twrp.twrpapp.apk` |

`raw/boot_a.img` 就是「原厂内核 + TWRP ramdisk」的混合体，**不是原厂镜像**，别拿它回滚。
