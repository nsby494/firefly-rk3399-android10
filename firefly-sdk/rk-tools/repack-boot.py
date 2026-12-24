#!/usr/bin/env python3
"""Unpack / repack Rockchip Android 10 boot.img (kernel + ramdisk + RSCE second).

Usage:
  repack-boot.py unpack <boot.img> <outdir>
  repack-boot.py pack <indir> <out_boot.img>
  repack-boot.py replace-dtb <boot.img> <new_rk-kernel.dtb> <out_boot.img>
"""
import sys
import os
import struct
import shutil
import tempfile
from pathlib import Path

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rk_resource_rk3399 as rsce


def align(x, p):
    return (x + p - 1) // p * p


def parse_header(data):
    assert data[:8] == b'ANDROID!', 'not Android boot.img'
    ksize, kaddr, rsize, raddr, ssize, saddr, taddr, page = struct.unpack_from('<8I', data, 8)
    return dict(ksize=ksize, kaddr=kaddr, rsize=rsize, raddr=raddr,
                ssize=ssize, saddr=saddr, taddr=taddr, page=page)


def unpack(src, outdir):
    data = open(src, 'rb').read()
    h = parse_header(data)
    page = h['page']
    Path(outdir).mkdir(parents=True, exist_ok=True)
    open(os.path.join(outdir, 'boot.header'), 'wb').write(data[:page])
    ko = page
    ro = ko + align(h['ksize'], page)
    so = ro + align(h['rsize'], page)
    open(os.path.join(outdir, 'kernel.img'), 'wb').write(data[ko:ko + h['ksize']])
    open(os.path.join(outdir, 'ramdisk.img'), 'wb').write(data[ro:ro + h['rsize']])
    if h['ssize']:
        open(os.path.join(outdir, 'resource.img'), 'wb').write(data[so:so + h['ssize']])
    print('unpack: page=0x%x kernel=0x%x ramdisk=0x%x second=0x%x' % (page, h['ksize'], h['rsize'], h['ssize']))
    return h


def pack(indir, dst):
    hdr = bytearray(open(os.path.join(indir, 'boot.header'), 'rb').read())
    page = parse_header(hdr)['page']
    k = open(os.path.join(indir, 'kernel.img'), 'rb').read()
    r = open(os.path.join(indir, 'ramdisk.img'), 'rb').read()
    rp = os.path.join(indir, 'resource.img')
    s = open(rp, 'rb').read() if os.path.exists(rp) else b''
    h0 = parse_header(hdr)
    struct.pack_into('<IIII', hdr, 8, len(k), h0['kaddr'], len(r), h0['raddr'])
    struct.pack_into('<II', hdr, 24, len(s), parse_header(hdr)['saddr'])
    with open(dst, 'wb') as fp:
        fp.write(hdr[:page])
        fp.write(k)
        fp.write(b'\x00' * (align(len(k), page) - len(k)))
        fp.write(r)
        fp.write(b'\x00' * (align(len(r), page) - len(r)))
        if s:
            fp.write(s)
    print('pack: %s (%d bytes, second=%d)' % (dst, os.path.getsize(dst), len(s)))
    return 0


def replace_dtb(src, new_dtb, dst):
    tmp = tempfile.mkdtemp(prefix='rkboot-')
    try:
        unpack(src, tmp)
        res = os.path.join(tmp, 'resource.img')
        root = os.path.join(tmp, 'rsce')
        rsce.unpack(res, root)
        shutil.copyfile(new_dtb, os.path.join(root, 'rk-kernel.dtb'))
        rsce.pack(root, res)
        # RSCE second must be 512-byte aligned (already by pack)
        return pack(tmp, dst)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == '__main__':
    if len(sys.argv) < 3:
        print(__doc__, file=sys.stderr)
        sys.exit(1)
    cmd = sys.argv[1]
    if cmd == 'unpack' and len(sys.argv) == 4:
        unpack(sys.argv[2], sys.argv[3])
    elif cmd == 'pack' and len(sys.argv) == 4:
        sys.exit(pack(sys.argv[2], sys.argv[3]))
    elif cmd == 'replace-dtb' and len(sys.argv) == 5:
        sys.exit(replace_dtb(sys.argv[2], sys.argv[3], sys.argv[4]))
    else:
        print(__doc__, file=sys.stderr)
        sys.exit(1)
