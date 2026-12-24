#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
bootimg.py —— 一加 7 (guacamole/guacamoleb) Android boot image v2 拆包/打包工具
纯标准库，Windows(PowerShell) 与 WSL/Linux 均可直接跑。

布局（本机原厂 HydrogenOS 11.0.6.1 / GM1900_14_220211 实测，page_size=4096）：
    偏移 0x00000000  header      4096 B
    偏移 0x00001000  kernel      kernel_size（未压缩 ARM64 Image，原厂 0x25b0010 = 39.5 MB）
    偏移 0x25b2000   ramdisk     ramdisk_size（gzip，0x1660cd0 = 22.4 MB）
    偏移 0x3c13000   dtb1        dtb1_size（0x40f04e = 4.1 MB，dtb0/2/3 为空）
    header 里 dtb 的 addr 是内存地址，与文件偏移无关；文件顺序按 dtb0..dtb3 依次页对齐。

用法：
    python3 bootimg.py info   boot.img
    python3 bootimg.py unpack boot.img  outdir
    python3 bootimg.py repack template.img  new_kernel  out.img
    python3 bootimg.py repack template.img  new_kernel  out.img  --ramdisk new_ramdisk.gz

repack 替换 kernel；加 --ramdisk 时同时替换 ramdisk（用于把 TWRP 的 ramdisk 打进
自编内核的 boot，见 docs/编译.md 第 9 节）。header 其余字段（cmdline、addr、
page_size、全部 dtb）原样保留，并重算 kernel_size / ramdisk_size 与 id[8]
（SHA1(kernel|ramdisk|second)）。
"""
import hashlib
import os
import struct
import sys

PAGE_DEFAULT = 4096


def _parse(d):
    if d[:8] != b"ANDROID!":
        raise SystemExit("不是 Android boot image（magic 不是 ANDROID!）")
    (ks, ka, rs, ra, ss, sa, ta, ps, hv, osv) = struct.unpack_from("<10I", d, 8)
    dtbs = []
    if hv >= 1:
        for i in range(4):
            sz, addr = struct.unpack_from("<II", d, 0x660 + i * 16)
            dtbs.append((i, sz, addr))
    return dict(kernel_size=ks, kernel_addr=ka, ramdisk_size=rs, ramdisk_addr=ra,
                second_size=ss, second_addr=sa, tags_addr=ta, page_size=ps,
                header_version=hv, os_version=osv, dtbs=dtbs)


def _layout(d):
    """返回 (header, kernel, ramdisk, [(idx, data, addr)]) 以及各部分文件偏移。"""
    h = _parse(d)
    ps = h["page_size"] or PAGE_DEFAULT
    align = lambda n: ((n + ps - 1) // ps) * ps

    koff = ps
    kern = d[koff:koff + h["kernel_size"]]
    roff = koff + align(h["kernel_size"])
    ramdisk = d[roff:roff + h["ramdisk_size"]]
    off = roff + align(h["ramdisk_size"])
    dtbs = []
    for i, sz, addr in h["dtbs"]:
        if sz:
            dtbs.append((i, d[off:off + sz], addr, off))
            off += align(sz)
    return h, kern, ramdisk, dtbs, dict(kernel=koff, ramdisk=roff)


def cmd_info(path):
    d = open(path, "rb").read()
    h, kern, ramdisk, dtbs, offs = _layout(d)
    ps = h["page_size"]
    print("文件      : %s  (%d B / %.1f MB)" % (path, len(d), len(d) / 1048576))
    print("header    : version=%d page_size=%d os_version=%#x" % (h["header_version"], ps, h["os_version"]))
    print("cmdline   : %s" % d[0x40:0x40 + 512].split(b"\0")[0].decode("utf8", "replace"))
    print("kernel    : off=%#x size=%#x (%d)" % (offs["kernel"], h["kernel_size"], h["kernel_size"]))
    print("ramdisk   : off=%#x size=%#x (%d) magic=%s" % (offs["ramdisk"], h["ramdisk_size"], h["ramdisk_size"], ramdisk[:4].hex()))
    for i, data, addr, off in dtbs:
        print("dtb%d      : off=%#x size=%#x (%d) addr=%#x magic=%s" % (i, off, len(data), len(data), addr, data[:4].hex()))
    print("内核版本串: ", end="")
    import re
    m = re.search(rb"Linux version [^\x00]{0,120}", kern)
    print(m.group(0).decode("utf8", "replace") if m else "(未找到，可能已压缩)")


def cmd_unpack(path, outdir):
    d = open(path, "rb").read()
    h, kern, ramdisk, dtbs, offs = _layout(d)
    os.makedirs(outdir, exist_ok=True)
    open(os.path.join(outdir, "header.bin"), "wb").write(d[:h["page_size"]])
    open(os.path.join(outdir, "kernel"), "wb").write(kern)
    open(os.path.join(outdir, "ramdisk.gz"), "wb").write(ramdisk)
    for i, data, addr, off in dtbs:
        open(os.path.join(outdir, "dtb%d" % i), "wb").write(data)
    print("已解出到 %s: header.bin, kernel(%d), ramdisk.gz(%d), dtb=%s"
          % (outdir, len(kern), len(ramdisk), [i for i, _, _, _ in dtbs]))


def cmd_repack(template, kernel_path, out_path, ramdisk_path=None):
    d = open(template, "rb").read()
    h, _oldkern, ramdisk, dtbs, offs = _layout(d)
    ps = h["page_size"] or PAGE_DEFAULT
    align = lambda n: ((n + ps - 1) // ps) * ps
    kern = open(kernel_path, "rb").read()
    if ramdisk_path:
        ramdisk = open(ramdisk_path, "rb").read()

    hdr = bytearray(d[:ps])
    struct.pack_into("<I", hdr, 8, len(kern))                 # kernel_size
    struct.pack_into("<I", hdr, 16, len(ramdisk))             # ramdisk_size（12 是 kernel_addr）
    sha = hashlib.sha1(kern + ramdisk).digest()               # id[8]，second_size=0
    hdr[0x240:0x240 + 20] = sha

    out = bytearray()
    out += hdr
    out += kern + b"\0" * (align(len(kern)) - len(kern))
    out += ramdisk + b"\0" * (align(len(ramdisk)) - len(ramdisk))
    for i, data, addr, _off in dtbs:
        out += data + b"\0" * (align(len(data)) - len(data))
    open(out_path, "wb").write(bytes(out))
    print("repack 完成: %s" % out_path)
    print("  kernel %d B -> %d B，ramdisk %d B -> %d B%s，dtb=%s，总 %d B (%.1f MB)"
          % (h["kernel_size"], len(kern), h["ramdisk_size"], len(ramdisk),
             "（已替换）" if ramdisk_path else "（沿用模板）",
             [i for i, _, _, _ in dtbs], len(out), len(out) / 1048576))
    print("  id=%s" % sha.hex())


def main(argv):
    args = list(argv[1:])
    ramdisk_path = None
    if "--ramdisk" in args:
        i = args.index("--ramdisk")
        if i + 1 >= len(args):
            print("--ramdisk 后面要跟 ramdisk 文件")
            return 1
        ramdisk_path = args[i + 1]
        del args[i:i + 2]
    if len(args) < 2:
        print(__doc__)
        return 1
    cmd = args[0]
    if cmd == "info":
        cmd_info(args[1])
    elif cmd == "unpack":
        cmd_unpack(args[1], args[2] if len(args) > 2 else "bootimg_unpacked")
    elif cmd == "repack":
        if len(args) < 4:
            print(__doc__)
            return 1
        cmd_repack(args[1], args[2], args[3], ramdisk_path)
    else:
        print(__doc__)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
