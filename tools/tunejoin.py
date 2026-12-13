#!/usr/bin/env python3
"""tunejoin.py: two tunes sharing their notes' data.

    tunejoin.py SDOPT SDMUSIC FIRST.tun SECOND.tun > both.inc

The engine's tools/sdmusic.py makes each note (a pitch or two) a loop of
bits; two tunes made apart each carry their own copies.  This makes them
one tune (the second's lines after the first's), then ends the first
where the second begins and labels it: tune_FIRST, tune_SECOND (from the
file names), the notes' records shared.

Public domain (Unlicense)."""
import os
import re
import subprocess
import sys
import tempfile

sdopt, sdmusic, first, second = sys.argv[1:5]
names = [os.path.splitext(os.path.basename(f))[0] for f in (first, second)]


def lines(path):
    return [l for l in open(path) if l.strip() and not l.lstrip().startswith('#')]


n = sum(1 for l in lines(first) if not l.split()[0] == 'vol')
with tempfile.NamedTemporaryFile('w', suffix='.tun', delete=False) as t:
    t.writelines(lines(first) + lines(second))
out = subprocess.run(['python3', sdmusic, sdopt, t.name, 'tune_' + names[0]],
                     capture_output=True, text=True, check=True).stdout
os.unlink(t.name)
out = out.replace(os.path.basename(t.name), f'{names[0]}.tun + {names[1]}.tun')
rows = out.split('\n')
start = rows.index(f'tune_{names[0]}:') + 1
k = start + 2 * n                       # (each entry: fdb, fcb)
assert all(re.match(r'\s+fdb\s', rows[start + 2 * i]) for i in range(n))
rows[k:k] = ['                fdb     0', f'tune_{names[1]}:']
print('\n'.join(rows))
