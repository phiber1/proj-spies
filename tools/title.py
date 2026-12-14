# title.py: the title screen's poster (HI-RISE SPIES): RG6 artifact pixels (128 x 192, colors 0-3), packed to
# the screen's 6,144 bytes.  A dusk sky (ordered dithers), the stepped building seen from the street (one
# vanishing point above the screen), a helicopter's shadow, the title.  python3 tools/title.py OUT.bin
import random
random.seed(7)
W_, H_ = 128, 192
K, B, O, Wh = 0, 1, 2, 3
img = [[K]*W_ for _ in range(H_)]
BAYER = [[0,8,2,10],[12,4,14,6],[3,11,1,9],[15,7,13,5]]
def mix(x, y, c1, c2, t):
    """c1..c2 dithered: t in 0..1 the share of c2 (ordered 4x4, artifact pixels and lines)"""
    return c2 if (BAYER[y % 4][x % 4] + 0.5) / 16 < t else c1
# the sky: black at the top, dark blue, a dusky blue-orange, orange at the horizon
HOR = 150
for y in range(H_):
    for x in range(W_):
        f = y / HOR
        if f < 0.40:   c = mix(x, y, K, B, f / 0.40 * 0.45)
        elif f < 0.65: c = mix(x, y, K, B, 0.45 + (f - 0.40) / 0.25 * 0.55)
        elif f < 0.86: c = mix(x, y, B, O, (f - 0.65) / 0.21)
        elif f <= 1.0: c = mix(x, y, O, Wh, (f - 0.86) / 0.14 * 0.4)
        else:          c = K
        img[y][x] = c
# one vanishing point above the screen: every wall leans to it (a low angle)
VPX, VPY = 64, -25
def at(xb, y):
    return VPX + (xb - VPX) * (y - VPY) / (192 - VPY)
def row_lines(top):
    out = []; y = 182.0; gap = 11.0
    while y > top + 6:
        out.append(int(y)); y -= gap; gap = max(4.0, gap * 0.90)
    return out
def face(xl, xr, top, body, edge=None, cols=0, lit=0.2, unlit=0.22, spy=None, seed=1):
    rnd = random.Random(seed)
    for y in range(top, H_):
        l, r = int(round(at(xl, y))), int(round(at(xr, y)))
        for x in range(max(0, l), min(W_, r)):
            img[y][x] = body(x, y)
        if edge is not None and 0 <= r - 1 < W_:
            img[y][r - 1] = edge
            if y % 2 == 0 and r - 2 >= l: img[y][r - 2] = edge
    if not cols: return
    for ri, wy in enumerate(row_lines(top)):
        h = max(2, int((wy - VPY) / (192 - VPY) * 7) - 1)
        for ci in range(cols):
            fl = xl + (xr - xl) * (ci + 0.25) / cols; fr = xl + (xr - xl) * (ci + 0.75) / cols
            x0, x1 = int(round(at(fl, wy))), int(round(at(fr, wy)))
            on = rnd.random() < lit or (ri, ci) == spy
            for yy in range(wy - h, wy):
                for xx in range(x0, max(x0 + 1, x1)):
                    if 0 <= xx < W_: img[yy][xx] = (O if on else mix(xx, yy, K, B, unlit))
            if (ri, ci) == spy:
                cx = (x0 + x1) // 2; t = wy - h
                for dy, (a_, b_) in enumerate(((-2, 2), (-1, 1), (-1, 1), (-2, 2), (-2, 2), (-2, 2), (-2, 2))):
                    if t + dy < wy:
                        for xx in range(cx + a_, cx + b_): img[t + dy][xx] = K
dark = lambda x, y: K
# one building, stepped as ours: a narrow top, wider setbacks below, one front plane
SECTIONS = [(30, 98, 58), (6, 122, 112), (-34, 162, 150)]    # (street x left, right, top line)
for xl, xr, top in SECTIONS:
    for y in range(top, H_):
        for x in range(max(0, int(round(at(xl, y)))), min(W_, int(round(at(xr, y))))):
            img[y][x] = K
def span(y):
    """the building's x range (street coordinates) at line y: the widest section there"""
    best = None
    for xl, xr, top in SECTIONS:
        if y >= top: best = (xl, xr)
    return best
rnd = random.Random(7)
SPY_AT = {(1, 1)}                                            # a spy at a lit window (just one: Mark)
                                                             # ... higher up (there just a dark dot)
PITCH = 68 / 5                                               # one grid of window columns
for ri, wy in enumerate(row_lines(58)):
    h = max(2, int((wy - VPY) / (192 - VPY) * 7) - 1)
    sp = span(wy - h - 1)
    if not sp: continue
    xl, xr = sp
    k0 = int((xl - 30) // PITCH) - 1
    for k in range(k0, k0 + 30):
        fl = 30 + PITCH * (k + 0.25); fr = 30 + PITCH * (k + 0.75)
        if fl < xl + 1 or fr > xr - 1: continue
        x0, x1 = int(round(at(fl, wy))), int(round(at(fr, wy)))
        if x1 < 0 or x0 >= W_: continue
        spy = (ri, k) in SPY_AT
        on = rnd.random() < 0.2 or spy
        for yy in range(wy - h, wy):
            for xx in range(max(0, x0), min(W_, max(x0 + 1, x1))):
                img[yy][xx] = (O if on else mix(xx, yy, K, B, 0.2))
        if spy and (ri, k) != (1, 1):                        # (up high: just a dark dot)
            cx = (x0 + x1) // 2
            for yy in range(wy - h, wy - 1):
                img[yy][cx] = K
        elif spy:
            cx = (x0 + x1) // 2; t = wy - h
            for dy, (a_, b_) in enumerate(((-2, 2), (-1, 1), (-1, 1), (-2, 2), (-2, 2), (-2, 2), (-2, 2))):
                if t + dy < wy:
                    for xx in range(cx + a_, cx + b_): img[t + dy][xx] = K
# the street
for y in range(186, H_):
    for x in range(W_): img[y][x] = K
# a helicopter's shadow high in the sky, right of the title: from below,
# squashed (receding), black against the dark blue
HELI_SIL = [
    "...XXXXXXXXXXXXXXXXX..",
    "...........X..........",
    "X.......XXXXXX........",
    "XX....XXXXXXXXX.......",
    "XXXXXXXXXXXXXXXX......",
    ".........X...X........",
    "........XXXXXXXX......",
]
HX, HY = 21, 82                             # (where the sky's nearly solid blue: it
for dy, row in enumerate(HELI_SIL):         # ... stands out on a CRT too, no outline)
    for dx, ch in enumerate(row):
        if ch == 'X' and 0 <= HX + dx < W_: img[HY + dy][HX + dx] = K
# the title: HI-RISE over SPIES, white with an orange drop shadow
FONT = {
 'H': ["X...X","X...X","X...X","XXXXX","X...X","X...X","X...X"],
 'I': ["XXX",".X.",".X.",".X.",".X.",".X.","XXX"],
 '-': ["....","....","....","XXXX","....","....","...."],
 'R': ["XXXX.","X...X","X...X","XXXX.","X.X..","X..X.","X...X"],
 'S': [".XXXX","X....","X....",".XXX.","....X","....X","XXXX."],
 'E': ["XXXXX","X....","X....","XXXX.","X....","X....","XXXXX"],
 'P': ["XXXX.","X...X","X...X","XXXX.","X....","X....","X...."],
}
import math
FACE_NUDGE = {4: (14, 1)}                  # RISE's I: its face from line 14 (its bar's second block)
                                           # ... down one pixel right (Mark's touch; sides as they were)
GLYPHS = []                                # each letter: (its pixels, its center x)
def text(s, y0, sx, sy, gap):
    w = sum(len(FONT[c][0]) * sx + gap for c in s) - gap
    x = (W_ - w) // 2
    for c in s:
        g = FONT[c]; pix = []
        for gy, row in enumerate(g):
            for gx, ch in enumerate(row):
                if ch == 'X':
                    for dy in range(sy):
                        for dx in range(sx): pix.append((x + gx * sx + dx, y0 + gy * sy + dy))
        GLYPHS.append((pix, x + len(g[0]) * sx / 2, c))
        x += len(g[0]) * sx + gap
def draw_title(y_top, y_bot, s_top=0.85, s_bot=1.15, head_on=12):
    """the title in the building's perspective: each line scaled about the vanishing line (narrower
    at the top); a letter at the center (within head_on of it) moved whole, unslanted; each pixel
    filling the span it maps to (no holes); then the sides (down and in toward the vanishing point),
    then the faces"""
    def sc(y): return s_top + (s_bot - s_top) * (y - y_top) / max(1, y_bot - y_top)
    warped = set(); faces = []
    for gi, (pix, cx, ch) in enumerate(GLYPHS):
        mine = set()
        rigid = abs(cx - VPX) <= head_on
        ymid = (min(p[1] for p in pix) + max(p[1] for p in pix)) / 2
        shift = round((cx - VPX) * (sc(ymid) - 1))     # (one shift for the whole letter)
        for x, y in pix:
            if rigid:
                mine.add((x + shift, y))
            else:
                x0 = VPX + (x - VPX) * sc(y); x1 = VPX + (x + 1 - VPX) * sc(y)
                for xx in range(math.floor(x0 + 0.5), max(math.floor(x0 + 0.5) + 1, math.floor(x1 + 0.5))):
                    mine.add((xx, y))
        warped |= mine
        nudge = FACE_NUDGE.get(gi)                     # (a hand touch: part of a face moved)
        faces += [(x + (nudge[1] if nudge and y >= nudge[0] else 0), y) for x, y in mine]
    warped = [(x, y) for x, y in warped if 0 <= x < W_]
    for k in range(8, 0, -1):              # (in half-line steps: no gaps where the lean jumps)
        d = k / 2
        for px, py in warped:
            ox = round((VPX - px) * d / 40.0); oy = math.ceil(d)
            for xx in range(min(0, ox), max(0, ox) + 1) if abs(ox) > 1 else (ox,):
                if 0 <= px + xx < W_ and 0 <= py + oy < H_ and (xx == ox or True):
                    img[py + oy][px + xx] = O if img[py + oy][px + xx] != Wh else Wh
    for px, py in faces:
        if 0 <= px < W_: img[py][px] = Wh
text("HI-RISE", 8, 2, 3, 3)
text("SPIES", 34, 3, 3, 4)
draw_title(8, 54)
# the maker's mark, tiny and unassuming: AN ABENE GAME, the engine's 3x5 font, in blue, flush right in
# the black band at the very bottom (lines 186-190: a line clear of the screen's edge)
SMALL = {'A': ".#. #.# ### #.# #.#", 'N': "##. #.# #.# #.# #.#", 'B': "### #.# ##. #.# ###",
         'E': "### #.. ##. #.. ###", 'G': ".## #.. #.# #.# .##", 'M': "#.# ### ### #.# #.#", ' ': "... ... ... ... ..."}
MARK = "AN ABENE GAME"
mx = W_ - 4 * len(MARK) - 1                  # (4 pixels a character, 3 and a gap; 2 in from the edge: a
                                             # ... monitor's rounded corners)
for i, ch in enumerate(MARK):
    for gy, row in enumerate(SMALL[ch].split()):
        for gx, c in enumerate(row):
            if c == '#': img[186 + gy][mx + 4 * i + gx] = B
# pack: 4 artifact pixels a byte (2 bits each), 32 bytes a line
scr = bytearray()
for y in range(H_):
    for b in range(32):
        v = 0
        for k in range(4): v = (v << 2) | img[y][b * 4 + k]
        scr.append(v)
# the bottom text, in the engine's 3x5 font would go here (drawn by the game): leave a black band
open(__import__('sys').argv[1] if len(__import__('sys').argv) > 1 else 'build/title.bin', 'wb').write(bytes(scr))
