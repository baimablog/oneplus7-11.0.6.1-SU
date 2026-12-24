#!/usr/bin/env python3
"""CRC 全表比对：原厂 .ko 的 __versions 段 vs 自编 Module.symvers

用法:
  python3 crc_check.py --ko-dir <原厂 .ko 目录> --symvers <out/Module.symvers>

判定:
  DIFF=0  → 与原厂 ABI 完全一致
  DIFF>0  → config/源码被改过
"""
import argparse
import glob
import sys

try:
    from elftools.elf.elffile import ELFFile
except ImportError:
    sys.exit("需要 pyelftools: pip3 install --user pyelftools")


def read_orig(ko_dir):
    orig, conflict = {}, []
    files = sorted(glob.glob(ko_dir + "/*.ko"))
    if not files:
        sys.exit("目录下没有 .ko: %s" % ko_dir)
    for f in files:
        try:
            with open(f, "rb") as fh:
                elf = ELFFile(fh)
                sec = elf.get_section_by_name("__versions")
                if not sec:
                    continue
                data = sec.data()
                for i in range(0, len(data) - 63, 64):
                    crc = int.from_bytes(data[i:i + 8], "little")
                    name = data[i + 8:i + 64].split(b"\0")[0].decode("utf-8", "replace")
                    if not name:
                        continue
                    if name in orig and orig[name] != crc:
                        conflict.append((name, hex(orig[name]), hex(crc)))
                    orig[name] = crc
        except Exception as e:  # noqa: BLE001
            print("SKIP %s (%s)" % (f, e))
    print("原厂模块 %d 个，CRC 条目 %d，跨模块冲突 %d" % (len(files), len(orig), len(conflict)))
    return orig


def read_mine(symvers):
    mine = {}
    with open(symvers) as fh:
        for line in fh:
            p = line.rstrip("\n").split("\t")
            if len(p) < 2:
                continue
            try:
                mine[p[1].strip()] = int(p[0], 16)
            except ValueError:
                pass
    print("我方 Module.symvers 条目 %d" % len(mine))
    return mine


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--ko-dir", required=True, help="原厂 .ko 目录（adb pull /vendor/lib/modules）")
    ap.add_argument("--symvers", required=True, help="自编 out/Module.symvers")
    args = ap.parse_args()

    orig = read_orig(args.ko_dir)
    mine = read_mine(args.symvers)

    same = diff = miss = 0
    details = []
    for s, c in orig.items():
        if s not in mine:
            miss += 1
            if len(details) < 10:
                details.append(("MISS", s, hex(c), "-"))
        elif mine[s] == c:
            same += 1
        else:
            diff += 1
            if len(details) < 25:
                details.append(("DIFF", s, hex(c), hex(mine[s])))

    print("=== SAME=%d  DIFF=%d  我方缺失=%d ===" % (same, diff, miss))
    for d in details:
        print("  %-5s %-50s 官方=%s 我方=%s" % d)
    # 缺失项若全是 audio techpack 互引符号属正常，见 docs/05-验证.md
    sys.exit(0 if diff == 0 else 1)


if __name__ == "__main__":
    main()
