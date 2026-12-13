#!/usr/bin/env python3
"""syms.py: the enemies' art's place, from the game's listing (ASL's
symbol table), for the fanfare (SPIESMUS.BIN, assembled over it) and the
art again (SPIESART.BIN).

    syms.py build/spies.lst inc      MUS_BASE / MUS_END equates
    syms.py build/spies.lst range    LO-HI (hex), for tools/split.py
"""
import re
import sys


def symbols(path):
    text = open(path).read()
    table = text[text.index('Symbol Table'):]
    return {m.group(1): int(m.group(2), 16)
            for m in re.finditer(r'(\w+)\s*:\s+([0-9A-F]+)\s+C\b', table)}


def main():
    path, what = sys.argv[1], sys.argv[2]
    s = symbols(path)
    lo, hi = s['spy_art'], s['art_end'] - 1     # (spy_art, die_art: up to the rows)
    if what == 'intro':                         # (SPIESINT: at INT_ORG, run at spy_art)
        org = 0xC200
        print(f'{org:04X}-{org + hi - lo:04X}@{lo:04X}')
        return
    if what == 'inc':
        print(f'MUS_BASE        equ     ${lo:04X}')
        print(f'MUS_END         equ     ${hi:04X}')
        for name in ('snd_stop', 'frame_init'):     # (for a sine player of its own)
            print(f'{name:16s}equ     ${s[name]:04X}')
    else:
        print(f'{lo:04X}-{hi:04X}')


main()
