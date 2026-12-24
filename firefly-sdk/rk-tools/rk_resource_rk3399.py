#!/usr/bin/env python3
"""Unpack / repack Rockchip RK3399 RSCE resource.img (header + ENTR index).

Usage:
  rk_resource_rk3399.py unpack <resource.img> <outdir>
  rk_resource_rk3399.py pack <indir> <resource.img>   # uses rk-kernel.dtb + logo files
"""
import sys
import os
import struct
import hashlib
from pathlib import Path

BLOCK = 512
MAGIC = b'RSCE'
ENTRY_TAG = b'ENTR'


def unpack(src, outdir):
    data = open(src, 'rb').read()
    if data[:4] != MAGIC:
        raise ValueError('not RSCE resource image')
    num, = struct.unpack_from('<I', data, 12)
    Path(outdir).mkdir(parents=True, exist_ok=True)
    for i in range(min(num, 16)):
        o = BLOCK + i * BLOCK
        e = data[o:o + BLOCK]
        if e[:4] != ENTRY_TAG:
            continue
        path = e[4:224].split(b'\x00', 1)[0].decode('utf-8', errors='ignore').strip()
        hash_size, off_blk, size = struct.unpack_from('<III', e, 256)
        content = data[off_blk * BLOCK: off_blk * BLOCK + size]
        assert len(content) == size, (path, len(content), size)
        if hash_size:
            digest = hashlib.sha1(content).digest()
            assert digest == e[224:224 + hash_size], 'SHA1 mismatch for ' + path
        dest = os.path.join(outdir, path)
        Path(dest).parent.mkdir(parents=True, exist_ok=True)
        open(dest, 'wb').write(content)
        print('unpack %-20s offset=0x%x size=%d sha1=OK' % (path, off_blk * BLOCK, size))
    return 0


def pack(indir, dst):
    files = []
    for root, _, names in os.walk(indir):
        for n in sorted(names):
            p = os.path.join(root, n)
            files.append((os.path.relpath(p, indir), p))
    files.sort()
    num = len(files)
    # header: RSCE, version fields, entry count @12
    hdr = bytearray(BLOCK)
    struct.pack_into('<4s', hdr, 0, MAGIC)
    hdr[8:12] = b'\x01\x01\x01\x00'
    struct.pack_into('<I', hdr, 12, num)
    entries = bytearray(num * BLOCK)
    blobs = bytearray()
    off_blk = BLOCK + num * BLOCK
    off_blk = (off_blk + BLOCK - 1) // BLOCK
    for i, (rel, path) in enumerate(files):
        content = open(path, 'rb').read()
        e = bytearray(BLOCK)
        struct.pack_into('<4s', e, 0, ENTRY_TAG)
        e[4:4 + len(rel.encode())] = rel.encode()
        digest = hashlib.sha1(content).digest()
        e[224:224 + 20] = digest
        struct.pack_into('<III', e, 256, 20, off_blk, len(content))
        entries[i * BLOCK:(i + 1) * BLOCK] = e
        blobs.extend(content)
        blobs.extend(b'\x00' * ((-len(content)) % BLOCK))
        print('pack   %-20s offset=0x%x size=%d' % (rel, off_blk * BLOCK, len(content)))
        off_blk += (len(content) + BLOCK - 1) // BLOCK
    with open(dst, 'wb') as fp:
        fp.write(hdr)
        fp.write(entries)
        fp.write(blobs)
    print('wrote %s (%d bytes)' % (dst, os.path.getsize(dst)))
    return 0


if __name__ == '__main__':
    if len(sys.argv) != 4 or sys.argv[1] not in ('unpack', 'pack'):
        print(__doc__, file=sys.stderr)
        sys.exit(1)
    sys.exit(unpack(sys.argv[2], sys.argv[3]) if sys.argv[1] == 'unpack'
             else pack(sys.argv[2], sys.argv[3]))
