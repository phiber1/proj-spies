#!/usr/bin/env python3
"""colswap.py: a DECB binary of pictures, its artifact colors swapped:
every data byte's pixels (bit pairs) the other way round (10 orange <->
01 blue; 11 white, 00 black as they are, so whole-pixel masks too).

    colswap.py IN.bin OUT.bin

For HI-RISE SPIES' enemies' art (SPIESART.BIN -> SPIESARX.BIN): the game
reloads that copy when its color check found the colors swapped.  Only for
files of pictures and masks: code or numbers would be changed too.

Public domain (Unlicense)."""
import sys


def swap(b):
    return ((b & 0xAA) >> 1) | ((b & 0x55) << 1)


def main():
    src, dst = sys.argv[1:3]
    b = bytearray(open(src, "rb").read())
    i = 0
    while b[i] == 0:                    # (each segment: 0, length, address, data)
        n = b[i + 1] * 256 + b[i + 2]
        for k in range(i + 5, i + 5 + n):
            b[k] = swap(b[k])
        i += 5 + n
    if b[i] != 0xFF:
        sys.exit(f"{src}: not a DECB binary")
    open(dst, "wb").write(b)


if __name__ == "__main__":
    main()
