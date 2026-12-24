#!/usr/bin/env python3
"""Minimal Flattened Device Tree (FDT/DTB) reader for cross-checking Rockchip DTS.

Usage:
  fdt_dump.py <file.dtb> [keyword ...]
"""
import sys
import struct

FDT_MAGIC = 0xD00DFEED
BEGIN_NODE, END_NODE, PROP, NOP, END = 1, 2, 3, 4, 9


def parse(data):
    magic, totalsize, off_struct, off_strings, off_rsv, ver, lastver, cpuid, size_strings, size_struct = struct.unpack_from('>10I', data, 0)
    assert magic == FDT_MAGIC, 'not a DTB'
    strings = data[off_strings:off_strings + size_strings]
    nodes = []
    stack = []
    off = off_struct
    while off < off_struct + size_struct:
        tok, = struct.unpack_from('>I', data, off)
        off += 4
        if tok == BEGIN_NODE:
            end = data.index(b'\x00', off)
            name = data[off:end].decode('utf-8', errors='ignore')
            off = (end + 1 + 3) & ~3
            stack.append(name)
            nodes.append(('/'.join(stack) or '/', {}))
        elif tok == END_NODE:
            stack.pop()
        elif tok == PROP:
            plen, nameoff = struct.unpack_from('>II', data, off)
            off += 8
            val = data[off:off + plen]
            off = (off + plen + 3) & ~3
            pend = strings.index(b'\x00', nameoff)
            pname = strings[nameoff:pend].decode('utf-8', errors='ignore')
            if nodes:
                nodes[-1][1][pname] = val
        elif tok == NOP:
            pass
        elif tok == END:
            break
        else:
            raise ValueError('bad token 0x%x @0x%x' % (tok, off - 4))
    return nodes


def fmt(val):
    if len(val) == 0:
        return '<empty>'
    if len(val) % 4 == 0 and all(b < 32 or b > 126 for b in val):
        return ' '.join('0x%08x' % x for x in struct.unpack('>%dI' % (len(val) // 4), val))
    return val.split(b'\x00', 1)[0].decode('utf-8', errors='replace').strip()


def main():
    data = open(sys.argv[1], 'rb').read()
    nodes = parse(data)
    kws = [k.lower() for k in sys.argv[2:]]
    print('nodes:', len(nodes))
    for path, props in nodes:
        interesting = (not kws) or any(k in path.lower() or any(k in p.lower() for p in props) for k in kws)
        if not interesting:
            continue
        if not props:
            continue
        print('=== %s' % path)
        for p, v in props.items():
            if kws and not any(k in path.lower() or k in p.lower() or k in fmt(v).lower() for k in kws):
                continue
            print('  %-36s = %s' % (p, fmt(v)))


if __name__ == '__main__':
    main()
