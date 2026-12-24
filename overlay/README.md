# overlay：官方仓库缺失的 211 个文件

OnePlusOSS 仓库的 `.gitignore` 掉了一加自研驱动，直接编译会报头文件/目录缺失。本目录按**源码树原路径**存放这些文件，`scripts/02-fetch-source.sh` 会用 rsync 打进去。

| 目录 | 文件数 | 说明 |
|---|---|---|
| `drivers/input/oneplus_touchscreen/` | 61 | 触摸屏（S6SY761/S3320/S3508/S3706/S4322/Syna_tcm/TD4310）|
| `drivers/input/fingerprint/` | 13 | 指纹（goodix/qbt1000）|
| `fs/exfat/` | 24 | exFAT 文件系统 |
| `drivers/oneplus/` | 16 | 一加平台驱动（healthinfo/freezer/boot_mode/coretech）|
| `drivers/tri_state_key/` | 15 | 三段式静音键 |
| `drivers/step_motor/` | 15 | 马达/对焦驱动 |
| `coretech/` | 30 | aigov/uxcore/houston/defrag/fsc/im/memplus/pccore/smartboost/uxchain/control_center |
| `include/linux/oem/` + `iolimit_cgroup.h` | 13 | 头文件 |
| `drivers/vibrator/`、`fs/proc/`、`vm_fragment_monitor/`、`param_read_write/`、`oem_debug/`、`infrared_proximity/` | 21 | 振动、proc 节点、其他 |
| `mm/memory_monitor.c`、`kernel/panic_flush.c`、`opslalib/slalib/` | 3 | 零散单文件 |

完整清单：`FILELIST.txt`（211 行）。

**不需要手动处理**，也不要单独改这里的文件——它们是基线的一部分，改了 CRC 就对不上原厂。
