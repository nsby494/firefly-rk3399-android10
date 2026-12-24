#!/usr/bin/env python3
"""Inspect Android sparse super.img and its LP (logical partition) table.

Usage:
  inspect-super.py info <super.img>
  inspect-super.py to-raw <super.img> <raw.img>
  inspect-super.py extract <super.img> <partition_name> <out.img>
"""
import sys
import os
import struct

SPARSE_MAGIC = 0xED26FF3A
CHUNK_RAW = 0xCAC1
CHUNK_FILL = 0xCAC2
CHUNK_DONT_CARE = 0xCAC3
CHUNK_CRC32 = 0xCAC4

LP_GEOMETRY_MAGIC = 0x616C4467
LP_METADATA_MAGIC = 0x414C5030  # "0PLA"


def sparse_chunks(fp):
    hdr = fp.read(28)
    if len(hdr) < 28:
        raise ValueError("short sparse header")
    magic, major, minor, file_hdr_sz, chunk_hdr_sz, blk_sz, total_blks, total_chunks, checksum = struct.unpack('<IHHHHIIII', hdr)
    if magic != SPARSE_MAGIC:
        raise ValueError("not an Android sparse image (magic=0x%08x)" % magic)
    fp.seek(file_hdr_sz)
    pos = 0  # offset in logical raw image
    for _ in range(total_chunks):
        ch = fp.read(chunk_hdr_sz)
        if len(ch) < chunk_hdr_sz:
            raise ValueError("short chunk header")
        ctype, reserved, chunk_sz, total_sz = struct.unpack('<HHII', ch)
        data_sz = total_sz - chunk_hdr_sz
        out_blocks = chunk_sz
        out_bytes = out_blocks * blk_sz
        data = fp.read(data_sz)
        if ctype == CHUNK_RAW:
            yield pos, data
        elif ctype == CHUNK_FILL:
            yield pos, data[:4] * (out_bytes // 4)
        elif ctype == CHUNK_DONT_CARE:
            yield pos, b'\x00' * out_bytes
        elif ctype == CHUNK_CRC32:
            pass
        else:
            raise ValueError("unknown chunk type 0x%x" % ctype)
        pos += out_bytes
    return pos


def sparse_header(fp):
    hdr = fp.read(28)
    magic, major, minor, file_hdr_sz, chunk_hdr_sz, blk_sz, total_blks, total_chunks, checksum = struct.unpack('<IHHHHIIII', hdr)
    return dict(magic=hex(magic), version=(major, minor), file_hdr_sz=file_hdr_sz,
                chunk_hdr_sz=chunk_hdr_sz, block_size=blk_sz, total_blocks=total_blks,
                raw_size=total_blks * blk_sz, total_chunks=total_chunks)


def read_raw_range(fp, start, length):
    out = bytearray()
    fp.seek(0)
    for pos, data in sparse_chunks(fp):
        if pos + len(data) <= start:
            continue
        if pos >= start + length:
            break
        s = max(0, start - pos)
        e = min(len(data), start + length - pos)
        out.extend(data[s:e])
    return bytes(out)


def to_raw(src, dst, limit=None):
    total = 0
    with open(src, 'rb') as fi, open(dst, 'wb') as fo:
        h = sparse_header(fi)
        fi.seek(0)
        print("sparse raw size: %.2f GiB, chunks: %d" % (h['raw_size'] / 1024**3, h['total_chunks']))
        for pos, data in sparse_chunks(fi):
            fo.seek(pos)
            fo.write(data)
            total = pos + len(data)
            if limit and total >= limit:
                break
    return total


def parse_lp(raw):
    """Parse liblp geometry + metadata from raw super image."""
    out = {}
    geom = raw[4096:4096 + 64]
    if len(geom) >= 16:
        gmagic, gstruct_size, gchecksum = struct.unpack_from('<III', geom, 0)
        out['geometry_magic'] = hex(gmagic)
        out['geometry_ok'] = (gmagic == LP_GEOMETRY_MAGIC)
        if out['geometry_ok']:
            block_size, num_blocks, metadata_max_size, metadata_slot_count, attributes = struct.unpack_from('<IIIII', geom, 12)
            out['geometry'] = dict(block_size=block_size, num_blocks=num_blocks,
                                   size=block_size * num_blocks,
                                   metadata_max_size=metadata_max_size,
                                   metadata_slot_count=metadata_slot_count)
    meta = raw[8192:8192 + 4096]
    mmagic, mmajor, mminor, mhdr_size, mchecksum = struct.unpack_from('<IHHII', meta, 0)
    out['metadata_magic'] = hex(mmagic)
    out['metadata_ok'] = (mmagic == LP_METADATA_MAGIC)
    if mmagic == LP_METADATA_MAGIC:
        (partitions_offset, num_partitions, partition_entry_size,
         extents_offset, num_extents, extent_entry_size,
         groups_offset, num_groups, group_entry_size,
         flags, reserved) = struct.unpack_from('<12I', meta, 20)
        out['counts'] = dict(partitions=num_partitions, extents=num_extents, groups=num_groups)
        parts = []
        for i in range(min(num_partitions, 64)):
            o = partitions_offset + i * partition_entry_size
            if o + 64 > len(meta):
                break
            name = meta[o:o + 36].split(b'\x00', 1)[0].decode('utf-8', errors='ignore')
            first_extent, num_extents_p, flags_p, hash = struct.unpack_from('<III16s', meta, o + 36)
            parts.append(dict(name=name, first_extent=first_extent, num_extents=num_extents_p, flags=flags_p))
        out['partitions'] = parts
        exts = []
        for i in range(min(num_extents, 128)):
            o = extents_offset + i * extent_entry_size
            if o + 16 > len(meta):
                break
            exts.append(struct.unpack_from('<II', meta, o))
        out['extents'] = exts
        groups = []
        for i in range(min(num_groups, 16)):
            o = groups_offset + i * group_entry_size
            if o + 64 > len(meta):
                break
            groups.append((meta[o:o + 40].split(b'\x00', 1)[0].decode('utf-8', errors='ignore'),
                           struct.unpack_from('<I', meta, o + 40)[0]))
        out['groups'] = groups
    return out


def main():
    if len(sys.argv) < 3:
        print(__doc__, file=sys.stderr)
        return 1
    cmd, src = sys.argv[1], sys.argv[2]
    with open(src, 'rb') as fp:
        h = sparse_header(fp)
        print("sparse:", h)
        if cmd == 'info':
            head = read_raw_range(fp, 0, 65536)
            lp = parse_lp(head)
            print("LP:", {k: v for k, v in lp.items() if k not in ('extents', 'partitions', 'groups')})
            if 'geometry' in lp:
                bs = lp['geometry']['block_size']
                for p in lp.get('partitions', []):
                    total = 0
                    for e in lp['extents'][p['first_extent']:p['first_extent'] + p['num_extents']]:
                        total += e[1] * bs
                    print("  partition %-16s size=%10d (%.1f MiB) flags=0x%x" % (p['name'], total, total / 1024**2, p['flags']))
            return 0
        if cmd == 'to-raw':
            total = to_raw(src, sys.argv[3])
            print("wrote %.2f GiB to %s" % (total / 1024**3, sys.argv[3]))
            return 0
        if cmd == 'extract':
            name = sys.argv[3]
            out = sys.argv[4]
            head = read_raw_range(fp, 0, 65536)
            lp = parse_lp(head)
            if not lp.get('metadata_ok'):
                print("LP metadata not found", file=sys.stderr)
                return 1
            bs = lp['geometry']['block_size']
            part = next((p for p in lp['partitions'] if p['name'] == name), None)
            if not part:
                print("partition not found:", name, file=sys.stderr)
                return 1
            total = 0
            with open(out, 'wb') as fo:
                for e in lp['extents'][part['first_extent']:part['first_extent'] + part['num_extents']]:
                    start = e[0] * bs
                    length = e[1] * bs
                    chunk = read_raw_range(fp, start, length)
                    fo.write(chunk)
                    total += len(chunk)
            print("extracted %s: %.1f MiB -> %s" % (name, total / 1024**2, out))
            return 0
    print("unknown command", file=sys.stderr)
    return 1


if __name__ == '__main__':
    sys.exit(main())
