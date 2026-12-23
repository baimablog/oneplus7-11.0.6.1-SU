# 补丁说明

## kernel-ksu-hooks.patch

内核侧 manual hook，对应 `CONFIG_KSU_MANUAL_HOOK`。基于源码提交 `5c3a4299d`（4.14.190）。

| 文件 | 钩子函数 | 插入位置 |
|---|---|---|
| `fs/exec.c` | `ksu_handle_execveat` | `do_execveat_common()` 开头 |
| `fs/open.c` | `ksu_handle_faccessat` | `SYSCALL_DEFINE3(faccessat)` 开头 |
| `fs/read_write.c` | `ksu_vfs_read_hook` + `ksu_handle_sys_read` | `SYSCALL_DEFINE3(read)` 函数体 |
| `fs/stat.c` | `ksu_handle_stat` / `ksu_handle_newfstat_ret` / `ksu_handle_fstat64_ret` | 三个 stat 系 syscall |
| `kernel/reboot.c` | `ksu_handle_sys_reboot` | `SYSCALL_DEFINE4(reboot)` 开头 |

全部包在 `#ifdef CONFIG_KSU_MANUAL_HOOK` 里，关掉配置即完全消失。

应用：

```bash
cd oneplus7-kernel
git apply patches/kernel-ksu-hooks.patch
```

## kernelsu-next-compat.patch

KernelSU Next 侧的 4.14 兼容补丁，改 `kernel/compat/kernel_compat.h`。

`strscpy_pad()` 是 Linux 4.19 才引入的，4.14 只有 `strscpy()` 且返回 `ssize_t`。不补这个，链接会报：

```text
allowlist.o: undefined reference to `strscpy_pad'
```

补丁内容：在 `LINUX_VERSION_CODE < 4.19` 时提供内联实现并 `#define strscpy_pad ksu_strscpy_pad`。

应用（在 KernelSU-Next 仓库里）：

```bash
cd KernelSU-Next
git apply ../patches/kernelsu-next-compat.patch
```

## 配置

`config/sm8150-perf_defconfig.baseline` —— **纯净基线**（KSU 关闭，已验证能启动）
`config/sm8150-perf_defconfig` —— **集成版**（KSU 打开）

两份只差两行：

```diff
-CONFIG_KSU=y                          + # CONFIG_KSU is not set
-CONFIG_KSU_MANUAL_HOOK=y              + # CONFIG_KSU_MANUAL_HOOK is not set
```

与原厂相比，两份都保持这些关键项：

```text
CONFIG_MODVERSIONS=y          # 必须，否则 vendor 模块全部加载失败
CONFIG_FORTIFY_SOURCE=y       # 对齐原厂
# CONFIG_KPROBES is not set   # 对齐原厂，manual hook 不需要
# CONFIG_PAGE_OWNER is not set
```
