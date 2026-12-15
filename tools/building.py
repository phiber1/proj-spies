#!/usr/bin/env python3
"""building.py: HI-RISE SPIES's building (build/spies_bld.inc): its line
patterns, the elevator car, the enemies' art.

The building as line patterns, as BUMPER JUMPER's road: every line of
the building is one of a few dozen 32-byte lines (RG6 artifact color:
128 pixels a line, 2 bits each), and the building is a table of pattern
numbers, a byte a row.  The game scrolls by drawing only the screen
lines whose pattern changes.

    python3 tools/building.py > build/spies_bld.inc
    python3 tools/building.py art > build/spies_art.inc

Colors (artifact, at color phase 0): K black 00, B blue 01, O orange 10,
W white 11.

Public domain (Unlicense)."""

import random

FLOOR_H = 56            # lines a floor: slab, wall, frame tops, doors
SLAB, WALL, FRAME = 4, 6, 2     # (doors tall: a jump stays in front of them)
DOOR = FLOOR_H - SLAB - WALL - FRAME
NFLOORS = 12
SKY = 116               # rows of sky above the roof (room for the intro:
SKY_V = 92              # ... the roof and the top floor at the view's
                        # ... bottom); the first SKY_V not stored: they
                        # ... fall on the end of the death's art, made sky
                        # ... (0s) by the intro, which borrows that art
HATCH_L, HATCH_R = 24, 36   # the roof's hatch: pixels (its blue panel
                            # ... inside, rows 1-6 of the roof's 8)
ROOF = 8
ST_ROWS = 8             # under the ground floor: the street (the right
GARAGE = 0              # ... shaft shut: the way down, till it opens), the
GARAGE_X = 44           # ... garage (open at the left all the way up: the
BSLAB = 4               # ... van's way out), its floor: a floor's height
SHAFT_L, SHAFT_R = 56, 72   # the elevator shaft: pixels SHAFT_L .. SHAFT_R-1
HALL_DOORS = 6          # (the hall's doors, under the center shaft)
SIDE_F = 8              # the floors from here down: a shaft each side too;
                        # ... the center one ends here (below: a hall of doors)
SIDES = [(0, 16), (112, 128)]   # (at the building's walls: the screen's edges)
DOOR_W, DOOR_STEP = 10, 13
KNOB_ROW = 22           # the door rows' row with the knobs (one below the
                        # ... middle): two pixels in from the border, on the
                        # ... right of a door left of the center shaft, the
                        # ... left of one right of it

K, B, O, W = 0, 1, 2, 3


def margin(f):
    """the building's margin (pixels each side) on floor f (0 = top)"""
    return 16 if f < 4 else 4 if f < 8 else 0     # (a player's width past the
                                                  # ... last doors: room to crouch)


def shafts(f):
    """floor f's elevator shafts: (first pixel, past the last); the center
    one down to SIDE_F (the only floor with three), the sides' from it on"""
    return ([(SHAFT_L, SHAFT_R)] if f <= SIDE_F else []) + (SIDES if f >= SIDE_F else [])


def doors(f):
    """the door columns (left pixels) on floor f: as many as fit between
    the building's sides and the shafts, centered in each stretch"""
    m = margin(f)
    edges = [m] + [e for s in sorted(shafts(f)) for e in s] + [128 - m]
    out = []
    for a, b in zip(edges[0::2], edges[1::2]):
        a, b = a + 3, b - 3
        n = (b - a + 3) // DOOR_STEP
        if f > SIDE_F:                  # (the hall under the center shaft:
            n = min(n, HALL_DOORS)      # ... six doors, room either end)
        if n <= 0:
            continue
        x = a + (b - a - (n * DOOR_STEP - 3)) // 2
        out += [x + i * DOOR_STEP for i in range(n)]
    return out


def line(f, kind, marked=()):
    """the 128 pixels of a line of floor f (its slab, under it, as wide as
    the floor below where the building steps out: that floor's roof)"""
    m = margin(f)
    if kind == "slab" and f + 1 < NFLOORS:
        m = min(m, margin(f + 1))
    px = [K] * 128
    if kind == "sky":
        return px
    for x in range(m, 128 - m):
        px[x] = W if kind in ("slab", "roof", "hatch", "street", "street_open", "bslab") else K
    if kind in ("street", "street_open"):       # (the side shafts barred, in
        px = [W] * 128                          # ... blue, so it shows when
        for sl, sr in shafts(NFLOORS - 1):      # ... the right one opens: black,
            bar = not (kind == "street_open" and sl == SIDES[1][0])  # ... the
            for x in range(sl + 1, sr - 1):     # ... way down to the garage)
                px[x] = B if bar else K
        return px
    if kind == "bslab":
        return [W] * 128
    if kind in ("garage", "garage_x"):          # (dark; its walls the ground
        px[m] = W if kind == "garage" else K    # ... floor's; the left one
        px[128 - m - 1] = W                     # ... open low down: the way out)
        return px
    if kind == "hatch":                         # (the roof's hatch: a blue
        for x in range(HATCH_L + 1, HATCH_R - 1):   # ... panel, white round it)
            px[x] = B
    if kind not in ("roof", "hatch"):
        px[m] = px[128 - m - 1] = W                 # the building's sides
        sh = shafts(f)                              # (a slab: open where
        if kind == "slab" and f + 1 < NFLOORS:      # ... the shaft goes on
            sh = [x for x in sh if x in shafts(f + 1)]   # ... down)
        for sl, sr in sh:
            for x in range(sl, sr):                 # a shaft: open,
                px[x] = K
            px[sl] = px[sr - 1] = W                 # ... its walls (its
                                                    # ... cable: drawn by the
                                                    # ... game, above its car)
    if kind == "frame":
        for d in doors(f):
            for x in range(d, d + DOOR_W):
                px[x] = W
    if kind in ("door", "knob"):
        for i, d in enumerate(doors(f)):
            px[d] = px[d + DOOR_W - 1] = W
            for x in range(d + 1, d + DOOR_W - 1):
                px[x] = O if i in marked else B
            if kind == "knob":
                px[d + DOOR_W - 3 if d < SHAFT_L else d + 2] = W
    return px


CAR_H = 58              # the elevator car: lines (its floor on the slab, its
                        # ... roof in the slab above: level with the floor above)
SPY = [                 # the rider (our spy: no hat, unlike the enemies, so he
    "........",         # ... stands out): 8 pixels, each row two lines
    "..WWWW..",
    "..WWWW..",
    "..WWWW..",
    "...WW...",
    ".BBBBBB.",
    "BBBBBBBB",
    "BBBBBBBB",
    "WBBBBBBW",
    ".BBBBBB.",
    ".BBBBBB.",
    ".BB..BB.",
    ".BB..BB.",
    ".BB..BB.",
    ".OO..OO.",
    "OOO..OOO",
]


ENEMY = {               # the enemy spies' poses, side on, facing right (the
    # ... left ones mirrored): 8 pixels, rows doubled; a hat, its brim out
    # ... front, a nose; walking: two strides
    "walk1": [
        "..WWWW..", ".WWWWWWW", "..OOOOO.", "..OOOO..", "...OO...",
        "..WWWW..", ".WWWWW..", ".WWWWW..", ".WWWOW..", "..WWWW..",
        "..WWWW..", "..WWWW..", ".WW..WW.", ".W....W.", "WW....WW",
        "WWW...WW"],
    "walk2": [
        "..WWWW..", ".WWWWWWW", "..OOOOO.", "..OOOO..", "...OO...",
        "..WWWW..", "..WWWW..", "..WWWW..", "..WWOW..", "..WWWW..",
        "..WWWW..", "...WW...", "...WW...", "...WW...", "...WW...",
        "...WWWW."],
    "duck": ["........"] * 6 + [
        "..WWWW..", ".WWWWWWW", "..OOOOO.", "..WWWW..", ".WWWWW..",
        ".WWWWO..", "WWWWWW..", ".WW.WW..", ".WW..WW.", "WWW..WWW"],
    # shooting: the arm out at the shot's height (row 5: lines 10-11
    # standing; row 11: lines 22-23 crouching), the hand, the gun
    "shoot": [
        "..WWWW..", ".WWWWWWW", "..OOOOO.", "..OOOO..", "...OO...",
        "..WWWWOB", "..WWWW..", "..WWWW..", "..WWWW..", "..WWWW..",
        "..WWWW..", "..WWWW..", "..WW.W..", "..W..W..", "..W..W..",
        ".WWW.WWW"],
    "dshoot": ["........"] * 6 + [
        "..WWWW..", ".WWWWWWW", "..OOOOO.", "..WWWW..", ".WWWWW..",
        ".WWWWWOB", "WWWWWW..", ".WW.WW..", ".WW..WW.", "WWW..WWW"],
}
for _p in ("walk1", "walk2", "duck", "shoot", "dshoot"):     # (facing left)
    ENEMY[_p + "l"] = [r[::-1] for r in ENEMY[_p]]
# (the poses' numbers: 0-6 as they were, facing left 7-9 after them)
POSES = ("walk1", "walk2", "duck", "shoot", "shootl", "dshoot", "dshootl",
         "walk1l", "walk2l", "duckl")
SPY_ROW = 20            # an enemy's top, rows below its floor's top
SPY_H = 32


def us(rows, crouched, left):
    """our spy from an enemy's pose: a bare head (no hat), a blue coat,
    orange shoes; the hands and the gun as they are"""
    top = 6 if crouched else 0
    head = ["........", "..WWWW..", "..WWWWW.", "..WWWW..", "...WW..."]
    if crouched:
        head = ["..WWWW..", "..WWWWW.", "..WWWW.."]
    if left:
        head = [r[::-1] for r in head]
    out = list(rows)
    out[top:top + len(head)] = head
    for r in range(top + len(head), 16):
        out[r] = out[r].replace("W", "B")
    out[15] = out[15].replace("B", "O")
    return out


US = {p: us(ENEMY[p], p.startswith(("duck", "dshoot")), p.endswith("l")) for p in POSES}


def spy_art(art=ENEMY, poses=None, outline=False):
    """each pose (POSES: 0 walk1, 1 walk2, 2 duck, 3 shoot right, 4 left,
    5 crouching right, 6 left; facing left: 7 walk1, 8 walk2, 9 duck), shift 0-3, row 0-15: over 12 pixels,
    each byte's mask (11: the background stays) then its art.  outline: a
    black rim round the figure (each empty pixel beside one of it, left,
    right, above or below, in the 12): it shows on the blue doors, not on
    the dark hall"""
    col = {"B": B, "O": O, "W": W}
    out = []
    for pose in poses or POSES:
        for sh in range(4):
            g = [[None] * 12 for _ in art[pose]]
            for r, row in enumerate(art[pose]):
                for i, ch in enumerate(row):
                    if ch != ".":
                        g[r][sh + i] = col[ch]
            if outline:
                n = len(g)
                rim = [(r, x) for r in range(n) for x in range(12) if g[r][x] is None and any(
                    0 <= r + dr < n and 0 <= x + dx < 12 and g[r + dr][x + dx] is not None
                    for dr, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)))]
                for r, x in rim:
                    g[r][x] = K
            for r in range(len(g)):
                m = [3 if g[r][x] is None else 0 for x in range(12)]
                a = [0 if g[r][x] is None else g[r][x] for x in range(12)]
                pk = lambda v: [int("".join(f"{c:02b}" for c in v[b * 4:b * 4 + 4]), 2) for b in range(3)]
                pm, pa = pk(m), pk(a)
                out.append([pm[0], pa[0], pm[1], pa[1], pm[2], pa[2]])
    return out


def car(rider=True, pose="walk1"):
    """the car's lines: 16 pixels (4 bytes) each, the rider inside (our
    spy in a pose: standing, shooting) or none: an empty car"""
    col = {".": K, "B": B, "O": O, "W": W}
    out = []
    for y in range(CAR_H):
        if y < 2 or y >= CAR_H - 2:
            px = [W] * 16
        else:
            px = [W] + [K] * 14 + [W]
            r = (y - (CAR_H - 2 - 2 * len(SPY))) // 2
            if rider and 0 <= r < len(SPY):
                for i, ch in enumerate(US[pose][r]):
                    px[4 + i] = col[ch]
        v = 0
        out.append(bytes(int("".join(f"{c:02b}" for c in px[b * 4:b * 4 + 4]), 2)
                         for b in range(4)))
    return out


def pack(px):
    out = []
    for b in range(32):
        v = 0
        for k in range(4):
            v = (v << 2) | px[b * 4 + k]
        out.append(v)
    return bytes(out)


DIE = {                 # our death: doubled over (head bowed, arms in at
    "buckle": [         # ... the middle, knees going), then slumped (knees
        "........", "........", "...WW...", "..WWWW..", "...WW...",   # ... gone,
        "..BBBB..", ".BBBBBB.", ".BBBBBB.", "..BBBB..", "..BBBB..",   # ... head
        "..BBBB..", "..B..B..", ".B....B.", "..B..B..", "..B..B..",   # ... down):
        ".OO..OO."],    # ... symmetric, either way
    "slump": ["........"] * 8 + [
        "...WW...", "..WWWW..", ".BBWWBB.", "BBBBBBBB", "OBBBBBBO",
        ".BB..BB.", "BB....BB", "B......B"],
}
DIE_POSES = ("buckle", "slump")
EDIE = {                # an enemy shot, dying: thrown back, arms flung up by
    "flat": ["........"] * 3 + [".....WW.", "....WWWW"] + ["........"] * 3 + [
        ".W....W.", ".W.OO.W.", ".WOOOOW.", "..WOOW..",    # ... its round head,
        "..WWWW..", ".WWWWWW.", ".WW..WW.", "WW....WW"],   # ... knees going, its
}                       # ... hat knocked loose above it
VAN = [                 # the getaway van, facing left (it drives off that
    "........WWWWWWWWWWWWWWWWWWWWWWWWWWWWWW..",   # ... way): 40 pixels, rows
    "......WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW.",   # ... doubled (36 lines:
    ".....WWBBBBBBWWBBBBBWWBBBBBWWWWWWWWWWWW.",   # ... taller than us)
    "....WWBBBBBBBWWBBBBBWWBBBBBWWWWWWWWWWWW.",
    "...WWBBBBBBBBWWBBBBBWWBBBBBWWWWWWWWWWWWW",
    "..WWBBBBBBBBBWWBBBBBWWBBBBBWWWWWWWWWWWWW",
    ".WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW",
    "WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW",
    "WWWWWWWOOOOOOOOOOOOOOOOOOOOOOOOOOWWWWWWW",
    "WWWWWWWOOOOOOOOOOOOOOOOOOOOOOOOOOWWWWWWW",
    "WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW",
    "OWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW",
    "WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW",
    "WWWW......WWWWWWWWWWWWWWWWWWWW......WWWW",
    "WWW..BBBB..WWWWWWWWWWWWWWWWWW..BBBB..WWW",
    "....BBBBBB....................BBBBBB....",
    "....BBBBBB....................BBBBBB....",
    ".....BBBB......................BBBB.....",
]
assert all(len(r) == 40 for r in VAN)


def van_art():
    """the van at a pixel shift of 0 and 2: each row 11 bytes (44 pixels;
    the background black, so no mask)"""
    col = {".": K, "B": B, "O": O, "W": W}
    out = []
    for sh in (0, 2):
        for row in VAN:
            px = [K] * 44
            for i, ch in enumerate(row):
                px[sh + i] = col[ch]
            out.append(bytes(int("".join(f"{c:02b}" for c in px[b * 4:b * 4 + 4]), 2) for b in range(11)))
    return out
assert all(len(r) == 16 and all(len(x) == 8 for x in r)       # (16 rows of 8 pixels each)
           for a in (ENEMY, DIE, EDIE) for r in a.values())


def art():
    """the enemies' art (build/spies_art.inc: in the low segment; ours is
    with the rest)"""
    print("; spies_art.inc: made by tools/building.py art (the enemies' art, our")
    print("; death's, the building's rows: in the low segment)")
    print("spy_art:                         ; pose, shift, row: mask, art x 3")
    for r in spy_art(outline=True):     # (a black rim: as ours)
        print("                fcb     " + ",".join(f"${v:02X}" for v in r))
    print("die_art:                         ; our death: doubled over, slumped (as spy_art)")
    for r in spy_art(DIE, DIE_POSES, outline=True):
        print("                fcb     " + ",".join(f"${v:02X}" for v in r))
    rows = building()[2]
    assert not any(rows[:SKY])
    print("art_end:                         ; (the art's end; the rows from here)")
    print(f"hb_rows         equ     *-{SKY_V}   ; (rows 0-{SKY_V - 1}: the art's last bytes)")
    for i in range(SKY_V, len(rows), 16):
        print("                fcb     " + ",".join(str(v) for v in rows[i:i + 16]))


def building():
    """the building: its patterns, its rows' pattern numbers, each floor's
    door rows (first row, door pattern, knob pattern)"""
    pats, index, rows = [], {}, []

    def use(px, n):
        p = pack(px)
        if p not in index:
            index[p] = len(pats)
            pats.append(p)
        rows.extend([index[p]] * n)

    use(line(0, "sky"), SKY)
    use(line(0, "roof"), 1)
    use(line(0, "hatch"), ROOF - 2)
    use(line(0, "roof"), 1)
    floors = []         # each floor: its door rows' first row, door pattern
    for f in range(NFLOORS):
        use(line(f, "wall"), WALL)
        use(line(f, "frame"), FRAME)
        r0 = len(rows)
        use(line(f, "door"), KNOB_ROW)
        use(line(f, "knob"), 1)
        use(line(f, "door"), DOOR - KNOB_ROW - 1)
        floors.append((r0, index[pack(line(f, "door"))], index[pack(line(f, "knob"))]))
        use(line(f, "slab"), SLAB)
    use(line(NFLOORS - 1, "street"), ST_ROWS)
    use(line(NFLOORS - 1, "garage"), GARAGE)
    use(line(NFLOORS - 1, "garage_x"), GARAGE_X)
    use(line(NFLOORS - 1, "bslab"), BSLAB)
    use(line(NFLOORS - 1, "street_open"), 0)    # (a pattern, no rows: the way
    return pats, index, rows, floors            # ... down open)


def main():
    pats, index, rows, floors = building()
    print("; spies_bld.inc: made by tools/building.py (the building, the car, the art)")
    print(f"HB_ROWS         equ     {len(rows)}")
    print(f"HB_NPAT         equ     {len(pats)}")
    print(f"HB_FLOOR_H      equ     {FLOOR_H}")
    print(f"HB_TOP          equ     {SKY + ROOF}  ; (the top floor's first row)")
    print(f"HATCH_X         equ     {HATCH_L}  ; (the roof's hatch: its left pixel)")
    print(f"HB_STREET       equ     {SKY + ROOF + NFLOORS * FLOOR_H}  ; (the street's first row, under the ground floor)")
    print(f"ST_ROWS         equ     {ST_ROWS}  ; (its rows)")
    print(f"PAT_ST_SHUT     equ     {index[pack(line(NFLOORS - 1, 'street'))]}  ; (its pattern: the way down shut,")
    print(f"PAT_ST_OPEN     equ     {index[pack(line(NFLOORS - 1, 'street_open'))]}  ; ... open)")
    print("hb_pats:")
    for p in pats:
        print("                fcb     " + ",".join(f"${v:02X}" for v in p))
    print(f"NFLOORS         equ     {NFLOORS}")
    print(f"DOOR_LINES      equ     {DOOR}")
    print(f"NSLOT           equ     {NFLOORS}  ; (a slot a floor: its door lines made at")
    print(f"                                ; ... run time: secret, open, done doors)")
    print(f"HB_SLOT0        equ     {len(pats)}  ; (the first's pattern number)")
    print(f"KNOB_ROW        equ     {KNOB_ROW}  ; (the door rows' row with the knobs)")
    print(f"KNOB_DY         equ     {WALL + FRAME + KNOB_ROW - SPY_ROW}  ; (it, rows below a figure's top)")
    print("hb_floor:                        ; each floor (8 bytes): its door rows'")
    print("                                 ; ... first, its doors' pattern, its doors,")
    print("                                 ; ... their list, the right group's first,")
    print("                                 ; ... its knobs' pattern")
    for f, (r, p, k) in enumerate(floors):
        ds = doors(f)
        split = sum(1 for d in ds if d < SHAFT_L)
        print(f"                fdb     {r}")
        print(f"                fcb     {p}, {len(ds)}")
        print(f"                fdb     hb_doors{f}")
        print(f"                fcb     {split}, {k}")
    for f in range(NFLOORS):
        print(f"hb_doors{f}:                     ; a door's first byte, its fill's masks")
        for d in doors(f):
            b0 = (d + 1) // 4
            m = [0, 0, 0]
            for x in range(d + 1, d + DOOR_W - 1):
                m[x // 4 - b0] |= 3 << (2 * (3 - x % 4))
            print(f"                fcb     {b0}, ${m[0]:02X}, ${m[1]:02X}, ${m[2]:02X}")
    print("hb_dx:                           ; each floor (8 a floor): its doors' left pixels")
    for f in range(NFLOORS):
        ds = doors(f)
        print("                fcb     " + ", ".join(str(v) for v in ds + [0] * (8 - len(ds))))
    print(f"SPY_ROW         equ     {SPY_ROW}")
    print(f"SPY_H           equ     {SPY_H}")
    print("hb_walk:                         ; each floor: an enemy's x range on the")
    print("                                 ; ... left (min, max), on the right")
    for f in range(NFLOORS):
        m = margin(f)
        # (up to the walls, the shafts' and the building's: a figure 8
        # pixels wide fits the room past the last doors, to crouch in; left
        # of a shaft a pixel short of it: a figure's third byte, drawn on
        # the building's pattern, would wipe a car going by there)
        lo = SIDES[0][1] if f >= SIDE_F else m + 1
        rhi = SIDES[1][0] - 9 if f >= SIDE_F else 128 - m - 1 - 8
        if f > SIDE_F:                  # (no center shaft: the whole hall)
            print(f"                fcb     {lo}, {rhi}, {lo}, {rhi}")
        else:
            print(f"                fcb     {lo}, {SHAFT_L - 9}, {SHAFT_R}, {rhi}")
    print("hb_span:                         ; each floor: a shot's x range (its 4")
    print("                                 ; ... pixels inside the building's sides)")
    for f in range(NFLOORS):
        m = margin(f)
        print(f"                fcb     {m + 1}, {128 - m - 5}")
    print("us_art:                          ; ours: poses 0-6 (7-9: 0-2 mirrored, at the start)")
    for r in spy_art(US, POSES[:7], outline=True):  # (7-9, facing left: the game mirrors 0-2; a black rim)
        print("                fcb     " + ",".join(f"${v:02X}" for v in r))
    print("edie_art:                        ; an enemy shot, dying (as spy_art, pose 10, shift 0")
    for r in spy_art(EDIE, ("flat",), outline=True)[:16]:     # ... only: its x made a multiple of 4)
        print("                fcb     " + ",".join(f"${v:02X}" for v in r))
    print(f"CAR_H           equ     {CAR_H}")
    print(f"SHAFT_B         equ     {SHAFT_L // 4}  ; (the shaft's first byte,")
    print(f"SHAFT_PX        equ     {SHAFT_L}  ; ... pixel)")
    print(f"SIDE_L_B        equ     {SIDES[0][0] // 4}  ; (the side shafts')")
    print(f"SIDE_R_B        equ     {SIDES[1][0] // 4}")
    print(f"SIDE_F          equ     {SIDE_F}  ; (their first floor)")
    print("car_int:                         ; an empty car's inside (its walls), 4 bytes:")
    print("                fcb     " + ",".join(f"${v:02X}" for v in car(False)[20]) + "  ; ... the same down its middle")
    print("car_white:                       ; its roof's and floor's rows (white)")
    print("                fcb     $FF,$FF,$FF,$FF")
    r0 = CAR_H - 2 - 2 * len(SPY)
    print(f"CAR_RR0         equ     {r0}  ; (the rider's rows: from here, two lines a row,")
    print(f"CAR_RRN         equ     {len(SPY)}  ; ... this many; above them the inside,")
    print( "                                 ; ... the roof's and floor's 2 rows white)")
    print("car_tab:                         ; the riders (an empty car: none): us facing")
    print("                fdb     0, car_art, car_shr, car_shl, car_artl")
    print("                                 ; ... right, shooting right, left; facing left")
    for name, pose in (("car_art", "walk2"), ("car_shr", "shoot"), ("car_shl", "shootl"), ("car_artl", "walk2l")):
        print(f"{name}:")
        for r in car(True, pose)[r0:r0 + 2 * len(SPY):2]:
            print("                fcb     " + ",".join(f"${v:02X}" for v in r))
    print(f"VAN_H           equ     {len(VAN)}  ; (the van: its rows (two lines each), its")
    print(f"VAN_PX          equ     {len(VAN[0])}  ; ... pixels across, bytes a row,")
    print(f"VAN_B           equ     11")
    print("van_art:                         ; ... at a shift of 0 (2: made at the start)")
    for r in van_art()[:len(VAN)]:
        print("                fcb     " + ",".join(f"${v:02X}" for v in r))
    print("hb_pp:                           ; each pattern's place (then the slots')")
    for i in range(len(pats)):
        print(f"                fdb     hb_pats+{i * 32}")
    for i in range(2 * NFLOORS):        # (the slots, then their knob lines)
        print(f"                fdb     hb_slots+{i * 32}")
    print("hb_bnd:                          ; rows where the pattern changes")
    bnd = [r for r in range(1, len(rows)) if rows[r] != rows[r - 1]]
    for i in range(0, len(bnd), 12):
        print("                fdb     " + ",".join(str(v) for v in bnd[i:i + 12]))
    print("                fdb     $FFFF")


# the intro (SPIESINT.BIN): the helicopter (48 pixels across, nose right;
# two rotor frames: the blade long, then short, the tail rotor turning),
# our spy hanging on its line and walking left on the roof, the moon
HELI = [
    "....WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW..",
    "........................WW......................",
    ".......................WWWW.....................",
    "W..................BBBBBBBBBBBB.................",
    "W................BBBBBBBBBBBBBBBB...............",
    "W...............BBBBBBBBBBBBBBOOOOB.............",
    "WB..............BBBBBBBBBBBBBBOOOOOB............",
    "WBBBBBBBBBBBBBBBBBBBBBBBBBBBBBOOOOOOB...........",
    "WB..............BBBBBBBBBBBBBBBBBBBBBB..........",
    "W................BBBBBBBBBBBBBBBBBBBBB..........",
    "...................BBBBBBBBBBBBBBBBBB...........",
    "......................W........W................",
    "................WWWWWWWWWWWWWWWWWWWWWWW.........",
    "......................................W.........",
]
HELI_B0 = "................WWWWWWWWWWWWWWWWWW.............."      # (the short blade)
HELI_BT = [".", ".", "W", "WW", "WW", "W", "."]   # (rows 3-9's first pixels: the tail rotor)
HANG = ["...WW...", "..BWWB..", ".B.WW.B.", ".BWWWWB.", ".BWWWWB.", ".BWWWWB.", ".B.WW.B.", ".BBBBBB.",
        ".BBBBBB.", ".BBBBBB.", ".BBBBBB.", ".BB..BB.", ".BB..BB.", ".BB..BB.", ".OO..OO.", "OOO..OOO"]
MOON = ["..WWW...", ".WWW....", "WWW.....", "WWW.....", "WWW.....", ".WWW....", "..WWW..."]
CODE = {".": K, "K": K, "B": B, "O": O, "W": W}


def bytes_of(row, shift=0, width=None):
    """a row of pixels as bytes (shifted right by pixels; width in bytes)"""
    px = [K] * shift + [CODE[c] for c in row]
    n = width or (len(px) + 3) // 4
    px += [K] * (4 * n - len(px))
    return [sum(px[b * 4 + k] << (2 * (3 - k)) for k in range(4)) for b in range(n)]


def intro():
    """the intro's art (build/intro_art.inc)"""
    def out(label, rows, comment):
        print(f"{label + ':':33s}; {comment}")
        for r in rows:
            print("                fcb     " + ",".join(f"${v:02X}" for v in r))
    print("; intro_art.inc: made by tools/building.py intro (the intro's art)")
    assert all(len(r) == 48 for r in HELI + [HELI_B0])
    b = [bytes_of((t + HELI[3 + i][len(t):])[:4]) for i, t in enumerate(HELI_BT)]
    out("int_heli", [bytes_of(r) for r in HELI], f"the helicopter: {len(HELI)} rows of 12 bytes (each two lines)")
    out("int_heli_b0", [bytes_of(HELI_B0)], "its other frame: the blade short,")
    out("int_heli_bt", [[v[0] for v in b]], "... the tail rotor (rows 3-9's first bytes)")
    out("int_hang", [bytes_of(r) for r in HANG], "our spy on the line: 16 rows of 2 bytes (x 60)")
    walk = []
    for pose in ("walk1l", "walk2l"):
        for sh in (0, 2):
            walk += [bytes_of(r, sh, 3) for r in US[pose]]
    out("int_walk", walk, "walking left: 2 poses, shifts 0 and 2: 16 rows of 3 bytes each")
    out("int_moon", [bytes_of(r) for r in MOON], f"the moon: {len(MOON)} rows of 2 bytes")
    print(f"INT_HELI_H      equ     {len(HELI)}")
    print(f"INT_MOON_H      equ     {len(MOON)}")


if __name__ == "__main__":
    import sys
    {"art": art, "intro": intro}.get(sys.argv[1] if sys.argv[1:] else "", main)()
