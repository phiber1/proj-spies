#!/usr/bin/env python3
"""split.py: one ASL object file (.p) -> DECB binaries by address range.

    split.py [--partial] IN.p OUT.bin EXEC LO-HI [LO-HI ...] [-- OUT2.bin EXEC2 LO-HI ...]

Each output gets the bytes that fall in its ranges, a segment per
contiguous block (as the engine's p2decb writes them); every byte of the
object must land in some output's ranges, else the build fails (unless
--partial: a file of just some of it, as SPIESART.BIN, the art again).  HI-RISE
SPIES assembles its overlay (at OVL_BASE) with the game, so it shares
the game's symbols; this splits the two apart.
"""
import sys


def read_p(path):
    b = open(path, "rb").read()
    if b[:2] != b"\x89\x14":
        sys.exit(f"{path}: not an AS P file")
    mem, i = {}, 2
    while i < len(b):
        h = b[i]
        i += 1
        if h == 0x00:
            break
        if h == 0x80:
            i += 4
            continue
        if h == 0x81:
            i += 3                      # (family, segment, granularity)
        start = int.from_bytes(b[i:i + 4], "little")
        n = int.from_bytes(b[i + 4:i + 6], "little")
        i += 6
        for k in range(n):
            mem[start + k] = b[i + k]
        i += n
    return mem


def main():
    args = sys.argv[1:]
    partial = args[0] == '--partial'    # (only some of it: no check)
    if partial:
        args.pop(0)
    mem = read_p(args.pop(0))
    outs = []
    while args:
        cut = args.index("--") if "--" in args else len(args)
        part, args = args[:cut], args[cut + 1:]
        name, exe = part[0], int(part[1], 16)
        ranges = [tuple(int(x, 16) for x in r.split("-")) for r in part[2:]]
        outs.append((name, exe, ranges))
    stray = [a for a in mem if not any(lo <= a <= hi for _, _, rs in outs for lo, hi in rs)]
    if stray and not partial:
        sys.exit(f"bytes outside every range, first at ${min(stray):04X}")
    for name, exe, ranges in outs:
        addrs = sorted(a for a in mem if any(lo <= a <= hi for lo, hi in ranges))
        out, segs, k = bytearray(), [], 0
        while k < len(addrs):
            j = k
            while j + 1 < len(addrs) and addrs[j + 1] == addrs[j] + 1 and j + 1 - k < 0xFFFF:
                j += 1
            data = bytes(mem[a] for a in addrs[k:j + 1])
            out += bytes([0]) + len(data).to_bytes(2, "big") + addrs[k].to_bytes(2, "big") + data
            segs.append(f"{addrs[k]:04X}-{addrs[j]:04X}")
            k = j + 1
        out += bytes([0xFF, 0, 0]) + exe.to_bytes(2, "big")
        open(name, "wb").write(out)
        print(f"{name}: {' '.join(segs)}")


main()
