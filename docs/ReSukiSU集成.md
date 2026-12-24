# ReSukiSU 集成（一加 7 / 4.14.190 / 氢 11.0.6.1）

在「官方等价内核」之上加载 ReSukiSU。做完之后必须同时满足四条：

| 硬指标 | 期望值 |
|---|---|
| `__crc_module_layout` | `0xa38533b5`（与官方 `.ko` 的 `__versions` 一致） |
| `/proc/modules` | 26 |
| `/dev/snd` | 128 |
| 管理器界面 | `✅ 工作中 Built-in` |

任何一条不满足，就不要往下走，先查第 10 节。

前提：已按 [`编译.md`](编译.md) 编出基线内核，CRC 对原厂 `SAME=1048 / DIFF=0`。

下文 `$REPO` 指**本仓库根目录**（`编译.md` 所在仓库）。编译和打点命令在内核源码树里执行，`config/`、`certs/`、`backup/`、`build/` 都从 `$REPO` 取；源码就在 `$REPO` 根，`$SRC` 与 `$REPO` 是同一个目录：

```bash
REPO=<本仓库绝对路径>      # 例：/home/user/oneplus7
SRC=$REPO                  # 源码即仓库根，两者相同
OUT=$SRC/out-su
```

---

## 1. 为什么用 manual hook

- 4.14 内核**不支持 KPROBES 方案**，只能用源码打点（manual hook）。
- ReSukiSU 已选定（`https://github.com/ReSukiSU/ReSukiSU`，即 BakaSU）。
- 本方案实测版本：`v1.0.0-10-g4ccbfff0`。

---

## 2. 取源码

```bash
cd ~/oneplus7                      # 你自己的内核树
git clone https://github.com/ReSukiSU/ReSukiSU.git KernelSU
git -C KernelSU checkout 4ccbfff0
git -C KernelSU describe --tags    # 期望 v1.0.0-10-g4ccbfff0
```

---

## 3. 挂进内核树

**必须用符号链接，不能实拷贝。** ReSukiSU 的 Kbuild 会硬检查 `.git`，实拷贝直接 `$(error)` 失败。

```bash
ln -s ../KernelSU/kernel drivers/kernelsu
ls -l drivers/kernelsu             # 期望 -> ../KernelSU/kernel
```

---

## 4. 六处打点

全部改动包在 `#ifdef CONFIG_KSU_MANUAL_HOOK` 里，不定义该 config 时内核行为完全不变。

### 4.1 `drivers/Kconfig`

文件末尾 `endmenu` 之前加一行：

```kconfig
source "drivers/kernelsu/Kconfig"
```

### 4.2 `drivers/Makefile`

文件末尾加一行：

```make
obj-$(CONFIG_KSU) += kernelsu/
```

### 4.3 `fs/exec.c` —— 唯一有坑的地方

**不要照抄 4.19+ 的写法。** 4.14 的 `do_execveat_common` 是自包含函数，`putname(filename)` 写在函数内部；4.19+ 才把它拆出独立的 `__do_execve_file`。照 4.19 文档包一层外壳，`post_execveat` 读到的是已释放的 `struct filename` → **UAF** → `init` / `crash_dump` 循环 SIGABRT，系统卡 logo。

正确做法：hook 直接塞进原函数，**两个调用点（成功路径 + `out_ret:`）都要放**。

**(a)** 在 `exec_binprm()` 函数结束后、`do_execveat_common()` 之前插入：

```c
#ifdef CONFIG_KSU_MANUAL_HOOK
__attribute__((hot))
extern int ksu_handle_execveat(int *fd, struct filename **filename_ptr,
				void *argv, void *envp, int *flags);
__attribute__((hot))
extern int ksu_handle_post_execveat(int *fd, struct filename **filename_ptr,
				void *argv, void *envp, int *flags, int *retval);
#endif
```

**(b)** `do_execveat_common()` 开头，`if (IS_ERR(filename))` 那两行之后：

```c
#ifdef CONFIG_KSU_MANUAL_HOOK
	ksu_handle_execveat(&fd, &filename, &argv, &envp, &flags);
#endif
```

**(c)** 成功路径：`kfree(pathbuf);` 之后、`putname(filename);` 之前：

```c
#ifdef CONFIG_KSU_MANUAL_HOOK
	ksu_handle_post_execveat(&fd, &filename, &argv, &envp, &flags, &retval);
#endif
```

**(d)** 失败路径：`out_ret:` 标签之后、`putname(filename);` 之前，同样一段。

### 4.4 `fs/open.c` —— faccessat

**(a)** `SYSCALL_DEFINE3(faccessat, ...)` 的注释块之后加：

```c
#ifdef CONFIG_KSU_MANUAL_HOOK
__attribute__((hot))
extern int ksu_handle_faccessat(int *dfd, const char __user **filename_user,
				int *mode, int *flags);
#endif
```

**(b)** 函数内 `unsigned int lookup_flags = LOOKUP_FOLLOW;` 之后：

```c
#ifdef CONFIG_KSU_MANUAL_HOOK
	ksu_handle_faccessat(&dfd, &filename, &mode, NULL);
#endif
```

### 4.5 `fs/stat.c` —— 四处

**(a)** `SYSCALL_DEFINE2(newlstat, ...)` 之后插入声明块：

```c
#ifdef CONFIG_KSU_MANUAL_HOOK
__attribute__((hot))
extern int ksu_handle_stat(int *dfd, const char __user **filename_user,
				int *flags);

extern void ksu_handle_newfstat_ret(unsigned int *fd, struct stat __user **statbuf_ptr);
#if defined(__ARCH_WANT_STAT64) || defined(__ARCH_WANT_COMPAT_STAT64)
extern void ksu_handle_fstat64_ret(unsigned long *fd, struct stat64 __user **statbuf_ptr);
#endif
#endif
```

**(b)** `newfstatat()` 和 `fstatat64()` 两个函数里，`vfs_fstatat(...)` 调用**之前**各加一次：

```c
#ifdef CONFIG_KSU_MANUAL_HOOK
	ksu_handle_stat(&dfd, &filename, &flag);
#endif
```

**(c)** `newfstat()` 里 `return error;` 之前：

```c
#ifdef CONFIG_KSU_MANUAL_HOOK
	ksu_handle_newfstat_ret(&fd, &statbuf);
#endif
```

**(d)** `fstat64()` 里 `return error;` 之前：

```c
#ifdef CONFIG_KSU_MANUAL_HOOK
	ksu_handle_fstat64_ret(&fd, &statbuf);
#endif
```

### 4.6 `kernel/reboot.c`

**(a)** `SYSCALL_DEFINE4(reboot, ...)` 之前加：

```c
#ifdef CONFIG_KSU_MANUAL_HOOK
extern int ksu_handle_sys_reboot(int magic1, int magic2, unsigned int cmd,
				void __user **arg);
#endif
```

**(b)** 函数内 `int ret = 0;` 之后、`if (!ns_capable(...))` 之前：

```c
#ifdef CONFIG_KSU_MANUAL_HOOK
	ksu_handle_sys_reboot(magic1, magic2, cmd, &arg);
#endif
```

---

### 4.7 打完点先自查

```bash
git diff --stat          # 必须恰好 6 个文件
grep -c 'ksu_handle_post_execveat(&fd' fs/exec.c    # 必须是 2（成功路径 + out_ret）
```

`git diff --stat` 期望：

```
 drivers/Kconfig   | 1 +
 drivers/Makefile  | 2 ++
 fs/exec.c         | 19 +++++++++++++++++++
 fs/open.c         |  9 +++++++++
 fs/stat.c         | 23 +++++++++++++++++++++++
 kernel/reboot.c   |  9 +++++++++
```

多出别的文件说明改了不该改的地方（尤其 `include/` 下任何文件都不该出现在这里）。

---

## 5. config —— 全文最关键的一节

```bash
export PATH=/opt/clang-ndk-1007/bin:/opt/b27/bin:/usr/bin:/bin

mkdir -p $OUT
cp $REPO/config/orig.config $OUT/.config          # 官方原厂配置打底

$SRC/scripts/config --file $OUT/.config \
  -e KSU \
  -e KSU_MANUAL_HOOK \
  -d KSU_TRACEPOINT_HOOK \
  -e NOMOUNT \
  -d MODULE_SIG_FORCE

make -C $SRC O=$OUT ARCH=arm64 olddefconfig
```

### 为什么 `MODULE_SIG` 必须保留 y

`module_layout` 不是 `struct module_layout` 的 CRC，而是 `kernel/module.c` 里

```c
void module_layout(struct module *mod, ...);
EXPORT_SYMBOL(module_layout);
```

这个**导出函数的签名 CRC**。签名参数带 `struct module *`，而 `include/linux/module.h` 里

```c
#ifdef CONFIG_MODULE_SIG
	bool sig_ok;
#endif
```

所以**把 `CONFIG_MODULE_SIG` 整个关掉 → `sig_ok` 字段消失 → `struct module` 布局变 → CRC 变 → 官方 26 个 `.ko` 全部拒载**（`disagrees about version of symbol module_layout`），系统起得来但无声音、无 WiFi。

关掉 FORCE 就够：验签失败只 warn，模块照样加载。

配置核对：

```bash
grep -E 'CONFIG_MODULE_SIG|CONFIG_MODVERSIONS|^CONFIG_KSU' $OUT/.config
```

期望：

```
CONFIG_MODULE_SIG=y
# CONFIG_MODULE_SIG_FORCE is not set
CONFIG_MODULE_SIG_ALL=y
CONFIG_MODULE_SIG_SHA512=y
CONFIG_MODVERSIONS=y
CONFIG_KSU=y
CONFIG_KSU_MANUAL_HOOK=y
CONFIG_KSU_MULTI_MANAGER_SUPPORT=y
CONFIG_KSU_MANUAL_HOOK_AUTO_SETUID_HOOK=y
CONFIG_KSU_MANUAL_HOOK_AUTO_INITRC_HOOK=y
CONFIG_KSU_MANUAL_HOOK_AUTO_INPUT_HOOK=y
# CONFIG_KSU_TRACEPOINT_HOOK is not set
```

---

## 6. 编译

与基线完全相同的命令，只把 `O=` 换成 `out-su`：

```bash
ARGS=(
  -C $SRC O=$OUT ARCH=arm64 CC=clang LD=$REPO/build/ld-fake
  CROSS_COMPILE=aarch64-linux-gnu- CLANG_TRIPLE=aarch64-linux-gnu-
  KBUILD_BUILD_USER=jenkins KBUILD_BUILD_HOST=rd-build-73 KBUILD_BUILD_VERSION=1
  "KBUILD_BUILD_TIMESTAMP=Fri Feb 11 22:47:27 CST 2022"
  "KCFLAGS=-w -Wno-unknown-warning-option -Wno-unused-command-line-argument"
)

make "${ARGS[@]}" -j"$(nproc)" Image
```

### 签名公钥

`MODULE_SIG_FORCE=n` 时验签失败**只 warn 不拒载**，所以不换一加公钥也能正常加载，只是 `logcat -b kernel` 里每个模块多一条 `not signed with a trusted key` 警告。

要消掉警告、与官方完全一致，就照 `编译.md` 第 4 节做两遍编译并换公钥：

```bash
make "${ARGS[@]}" -j"$(nproc)" Image || true      # 第一遍生成 certs 骨架
cp $REPO/certs/oneplus_signing.pem $OUT/certs/signing_key.pem
touch -d "2020-01-01 00:00:00" $OUT/certs/x509.genkey
make "${ARGS[@]}" -j"$(nproc)" Image              # 第二遍用一加公钥正式编
```

### 编完先对 CRC，别急着打包

```bash
nm $OUT/vmlinux | grep __crc_module_layout
grep -w module_layout $REPO/backup/Module.symvers | cut -f1
```

两行都必须是 `a38533b5`。不同就别上机。

**别拿 Image 的 md5 判断对错。** 同源码、同工具链连编两次，Image 的 md5 也不同：差异集中在 `.rodata` 后段到内置签名证书那一段（签名证书每次重新生成，长度差几个字节会把后面整体挪位），前面 20 MB 代码逐字节相同。判据只看这四项：

| 判据 | 期望 |
|---|---|
| Image 大小 | `37423120` |
| `__crc_module_layout` | `a38533b5` |
| 版本串 | `4.14.190-perf+ #1 SMP PREEMPT Fri Feb 11 22:47:27 CST 2022` |
| 原厂模块 | 26 个 .ko 全部加载，无 `disagrees about version` |

---

## 7. 打包 boot.img（全量：SU + TWRP）

**本分支的交付物一律是全量 boot.img**：自编内核（含 ReSukiSU）+ TWRP 的 ramdisk，一个包两种用途。今后再加别的集成也只在本分支做，交付同样形态，**不再单独提供纯 SU 内核版**。

```bash
# 默认用仓库自带的 backup/twrp-3.6.2_11-0-guacamole.img.gz，不用另外下载
OUT=boot-su-twrp.img $REPO/build/05-pack-twrp-boot.sh
```

模板默认 `backup/boot_orig.img`（真原厂 boot），产物 ~62 MB（Image 37.4 MB + TWRP ramdisk 23.5 MB + dtb）。原理、刷入前提（必须关 AVB verity）见 [`编译.md`](编译.md) 第 9 节。

纯内核包只在临时排障时需要：`$REPO/build/04-repack-boot.sh $OUT/arch/arm64/boot/Image boot-su-plain.img`。

---

## 8. 上机

```bash
fastboot boot boot-su-twrp.img      # 先临时引导，不写分区
```

起来后验四条：

```bash
adb shell "echo -n 'modules='; cat /proc/modules | wc -l"
adb shell "echo -n 'snd='; ls /dev/snd | wc -l"
adb shell getprop sys.boot_completed
adb shell pidof audioserver
```

| 项 | 期望 |
|---|---|
| modules | 26 |
| snd | 128 |
| boot_completed | 1 |
| audioserver | 单实例、pid 不变 |

再看模块有没有被拒：

```bash
adb shell logcat -b kernel -d | grep -i disagrees    # 期望无输出
adb shell logcat -b kernel -d | grep -i kernelsu     # 期望有 Built-in / allow root 等
```

`logcat -b kernel -d` 在**非 root 下可读**，这是排障主通道（`dmesg` 要 root）。

### 换内核要不要格式化 data

**不需要。** data 的密钥由 TEE/keymaster 与 `/metadata` 里的 metadata_encryption 保存，与 boot 分区内容无关。同一 ROM 下反复换内核（基线 → SU → SU+TWRP）都不影响 data 解密。

2026-12-24 实测：用本仓库从零编出的全量 boot 先 `fastboot boot` 临时引导，起来就能直接读 `/sdcard`；再 `fastboot flash boot_a` 固化重启，data 用量 953 MB、`/sdcard` 全部内容、291 个应用一个没少，解密正常。

只有这几种情况才需要 Wipe → Format Data（**清空全部数据**）：

- 重刷了别的 ROM / 跨系统大版本
- 改过 verity、换过 vbmeta 后 TWRP 报 `Can't probe device /dev/block/sda19`
- data 是旧加密残留，密钥与当前 TEE 状态对不上

判定与操作见 [`编译.md`](编译.md) 第 9.5 节。

---

## 9. 管理器

```bash
adb push BakaSU_v1.0.0_35341-arm64-v8a-release.apk /data/local/tmp/
adb shell pm install -r -d /data/local/tmp/BakaSU_v1.0.0_35341-arm64-v8a-release.apk
```

**不要用 `adb install`**，流式安装会把 system_server 打崩（`Failure calling service package: Broken pipe`）。

打开后应显示：

```
✅ 工作中  Built-in
内核版本 4.14.190-perf+
内核驱动版本 v1.0.0-4ccbfff0 (35351/7)
管理器版本   v1.0.0 (35341/7)
```

版本错一档是正常的：releases 只有 35341，35351 是测试版（走 APP 内更新通道），实测能正常管理。

root 验证：APP 内任意授权测试，内核日志会出现

```
KernelSU: allow root for: <uid>
com.resukisu.resukisu:root:0
```

`adb shell su` 报 `not found` 是正常策略：`shell`(uid 2000) 未授权，KSU 不做 `su` 重定向。需要在管理器 **超级用户 → 添加 → Shell** 授权后才可用。

---

## 10. 排错

| 现象 | 原因 | 解法 |
|---|---|---|
| CRC = `0x48aade79` | 旧 KSU 补丁给 `seccomp.h` 加了 `atomic_t filter_count`，污染 `task_struct` | 换干净树，别用旧补丁 |
| CRC = `0xdc580eda` | 把 `CONFIG_MODULE_SIG` 整个关了 | 恢复 `=y`，只关 `MODULE_SIG_FORCE` |
| 系统能起但 UI 卡 logo，`audioserver` 反复 SIGABRT（`TimeCheck timeout for IAudioFlinger`） | 模块 0 个加载，audio HAL 找不到声卡 | 查 CRC，回第 5 节 |
| `init` SIGABRT + `crash_dump helper failed to exec` | `fs/exec.c` 用了 4.19 的包装层 → `post_execveat` 访问已释放 `filename`（UAF） | 按 4.3 的 4 个位置塞进原函数 |
| 编译报 Kbuild `$(error)` / 找不到 `.git` | `drivers/kernelsu` 是实拷贝 | 删掉改符号链接 |
| 编过但 `Image` 里没有 ksu 符号 | `CONFIG_KSU` 没生效 | `grep CONFIG_KSU out-su/.config`，重跑 `olddefconfig` |
| `adb install` 后桌面崩、`Broken pipe` | 流式安装打崩 system_server | 用 `adb push` + `pm install` |
| APP 显示未工作 / 无 Built-in | 驱动没编进去或管理器包名不匹配 | 查 `logcat -b kernel -d | grep -i kernelsu` |

### 关键值对照（别混淆）

| 值 | 含义 |
|---|---|
| `0xa38533b5` | **正确**，官方 ABI |
| `0x48aade79` | 旧 KSU 补丁污染 `seccomp.h` |
| `0xdc580eda` | 关掉 `MODULE_SIG` 导致 |

---

## 11. 提交清单

集成改动共 6 个文件 + 2 个目录/链接：

```
M drivers/Kconfig
M drivers/Makefile
M fs/exec.c
M fs/open.c
M fs/stat.c
M kernel/reboot.c
?? KernelSU/              （git clone，建议作为 submodule 或写进 .gitignore + 文档说明）
?? drivers/kernelsu       （符号链接）
```

`KernelSU/` 建议在 `.gitignore` 里排除，文档写清 clone 地址和 commit，避免把别人整个仓库塞进来。

## 12. NoMount 内置（路径隐藏）

给指定 App 定向隐藏/替换路径（`--whiteout`、重定向、`/proc/version` 伪装），不 patch `fs/namei.c`，比 SuSFS 轻。

**来源**：`https://github.com/maxsteeel/nomount`，固定 commit `6849f00a`（driver 23），只取 `kernel/src/` 四个文件。源码自带 4.11~6.19 条件编译，**4.14 直接编译通过，无需适配**。

**改动**：

| 位置 | 内容 |
|---|---|
| `fs/nomount/` | 新增 `nomount.c`、`nomount.h`、`Kconfig`、`Makefile`（2978 行） |
| `fs/Kconfig` | 最后一个 `endmenu` 前插 `source "fs/nomount/Kconfig"` |
| `fs/Makefile` | 末尾追加 `obj-$(CONFIG_NOMOUNT) += nomount/` |
| 配置 | 第 5 节开关里加 `-e NOMOUNT`（内置 `y`，不做模块） |

**编完自查**：

```bash
nm $OUT/vmlinux | grep -i nomount            # 必须有 nomount_init / nomount_exit
nm $OUT/vmlinux | grep __crc_module_layout   # 仍是 a38533b5，模块兼容不受影响
```

实测（4.14.190 + clang 10.0.7）：`.text` +35.8 KB、`data` +2.6 KB、`bss` +8 KB。

**内置后的效果**：`/proc/modules` 不再有 `nomount` 行，taint 无 `O` 位；规则由元模块（v2.3.1，要求 driver ≥ 22）的 `nm` 命令下发，装完即用，不再 insmod。

**回退**：删 `fs/nomount/`、删两行挂接、去掉 `CONFIG_NOMOUNT`，重编重刷。

**元模块（用户态 `nm`）**：内核只提供能力，下发规则要装官方元模块（driver 23 ↔ 元模块 v2.3.1）。

```bash
curl -LO https://github.com/maxsteeel/nomount/releases/download/v2.3.1/NoMount-v2.3.1-release-785.zip
adb push NoMount-v2.3.1-release-785.zip /sdcard/Download/
```

在 KSU 管理器「模块 → 安装」选中该 zip。它会检测到 `/proc/modules` 里没有 nomount，走 `BUILTIN` 分支，自动删掉无用的 `lkm/*.ko`，只留 `bin/nm` 与 WebUI。

实测（2026-12-24，一加7 + 本分支内核）：装完 `nm` 可正常下发规则，`nm rule add --whiteout` 生效，`nm rule del` 后恢复。

它的角色是 **metamodule**：装完后接管所有模块的挂载（用 VFS 重定向替代 OverlayFS）。规则只在内存，重启由元模块在开机时重新注入。
