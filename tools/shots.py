#!/usr/bin/env python3
"""shots.py: the one-pager's pictures (docs/img/*.png), taken from the
game itself in the VMC10 headless emulator (make shots).

    VMC10=~/vmc10-linux python3 tools/shots.py

It uses the test build (build/*.bin) and tests/check.py's way of loading
it, with SD folders of its own (build/shots/sd-*): the title's (every
file), the arrival's (no title), the play's (no title, no intro), and
the getaway's (no red doors either).

Public domain (Unlicense)."""
import os
import shutil

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
IMG = os.path.join(ROOT, "docs", "img")
TMP = os.path.join(ROOT, "build", "shots")
FRAME = (32, 24, 288, 216)      # (the 256x192 picture in the 320x240 frame)
FILES = ["SPIES", "SPIESEND", "SPIESBEG", "SPIESMUS", "SPIESART", "SPIESOVR", "SPIESINT", "SPIESSAD", "SPIESTTL"]

src = open(os.path.join(ROOT, "tests", "check.py")).read()
src = src[:src.index("\ndef t_screen")] + "\n"
src = src.replace("os.path.join(ROOT, 'build', 'sd')", "SHOTS_SD[0]")
g = {"__name__": "shots", "__file__": os.path.join(ROOT, "tests", "check.py"), "SHOTS_SD": [""]}
exec(src, g)
run, at, stick, nofoes = g["run"], g["at"], g["stick"], g["nofoes"]


def card(name, leave):
    d = os.path.join(TMP, "sd-" + name)
    shutil.rmtree(d, ignore_errors=True)
    os.makedirs(d)
    for f in FILES:
        if f not in leave:
            shutil.copy(os.path.join(ROOT, "build", f.lower() + ".bin"), os.path.join(d, f + ".BIN"))
    g["SHOTS_SD"][0] = d


def shot(name, cmds):
    ppm = os.path.join(TMP, name + ".ppm")
    run(cmds + ["ppm:" + ppm])
    im = Image.open(ppm).crop(FRAME)
    im = im.resize((im.width * 2, im.height * 2), Image.NEAREST)
    im.save(os.path.join(IMG, name + ".png"))


def main():
    os.makedirs(IMG, exist_ok=True)
    os.makedirs(TMP, exist_ok=True)
    card("title", [])
    shot("title", ["frames:300", "type: ", "frames:120"])  # the poster (past the color check)
    card("arrival", ["SPIESTTL"])
    shot("arrival", ["frames:960"])                        # down the helicopter's line
    card("play", ["SPIESTTL", "SPIESINT"])
    shot("ride", ["type:2", "frames:30", "mpjoy:0,02", "frames:560"])   # the center car, down
    # the getaway: no red doors (their file, SPIESBEG, left off the card:
    # none placed, every door blue), across to the right car, down to the
    # garage, into the van
    card("getaway", ["SPIESTTL", "SPIESINT", "SPIESBEG"])
    way = {0: 0x02, 228: 0x00, 232: 0x08, 300: 0x00, 302: 0x02}
    cmds = ["type:2"] + nofoes() + ["poke:%s,00" % at("reds_left"), "until:%s" % at("lp_end")]
    for k in range(420):
        cmds += stick(way, k) + ["until:%s,1" % at("lp_end")]
    shot("getaway", cmds + ["frames:30"])
    print("pictures in docs/img")


if __name__ == "__main__":
    main()
