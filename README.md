# HI-RISE SPIES

An elevator-spy game for the TRS-80 MC-10. Ride the elevators
down a high-rise, recover the stolen secrets from behind the red doors,
and make your getaway through the basement garage. The one-pager
(`release/spies.pdf`) has the story, the controls and the scoring. Built on
[mc10-game-engine](https://github.com/phiber1/mc10-game-engine).

**Needs:** an MC-10 with the 8K internal RAM mod and the MCX32-SD
expansion pack. You can also use the
[VMC10 for Linux](https://github.com/phiber1/vmc10-linux) emulator with
`--mcx32sd --8k`.

Put `SPIES.BIN`, `SPIESBEG.BIN`, `SPIESEND.BIN`, `SPIESOVR.BIN`,
`SPIESINT.BIN`, `SPIESSAD.BIN`, `SPIESTTL.BIN`, `SPIESMUS.BIN`,
`SPIESART.BIN` and `SPIESARX.BIN` (all in `release/`) on the SD card,
then `RUNM"SPIES"`.

First, a color check: a block that should be orange. An NTSC MC-10 can
power up with its artifact colors the other way round; if the block is
blue, press C (it swaps), then SPACE. The whole game follows: its art,
its doors, its words, the title's poster (until the power's off).

The game loads the others itself: the title screen (a dusk poster, its own sine music; any key
begins), a building's start (its red doors placed), the helicopter's
arrival, its end, the game over and the high score and its music, the
fanfare (two-voice sine music), and the enemies' art again after them
(`SPIESARX.BIN`: the same, its colors swapped).
The high score is kept in `SPIES.HI` on the card.

## The game

**Arrival:** the first building begins at night above its roof, to
music in two sine voices. A helicopter is heard, then comes down out of
the dark and hovers; its line drops, and your spy climbs down to the
roof. The helicopter leaves; the spy walks to the hatch in the roof and
drops through it into the top floor's hall, and the view comes down to
the building. Each building after begins with the spy already on its
roof (ENTERING BUILDING 2..., and so on, in the sky), from the walk to
the hatch. SPACE skips straight to the start.

The building, three floors in view at a time, scrolling smoothly to the
next three as you ride; the elevators (one in the middle, from the top
down to the first of the widest floors, the only floor with all three;
one each side from there down, the lowest floors a hall of doors
between them), each with its cable above it and an empty shaft below; the secret doors, placed at random each game; enemy spies
walking, ducking, jumping and shooting; and you.

**Controls** (the joystick, or W A S Z and SPACE):

- In an elevator: W/Z alone ride it up and down (left alone, it carries
  on its way after a pause); A/S face that way and, at a floor, step
  out; W with A/S jumps out that way; SPACE shoots (standing only).
- On a floor: A/S walk, W jumps (with A/S: that way), SPACE shoots.
  Z crouches and you stay down: A/S only turn you, SPACE shoots low; W
  stands you up (W again: a jump). Walk or jump into an elevator
  stopped at your floor to get in (a long jump goes right through it).
- An empty shaft (its elevator above you) can be jumped across, from
  close to its edge; a short jump, or walking off the edge, is a fall.
  With the elevator below you, its cable is in the way: a jump into it
  is a fall too.
- With an elevator stopped at the floor below, its roof is level with
  you: walk onto it and ride it, wherever it goes, on your side of the
  cable. Z crouches, W jumps, SPACE shoots either way; when the roof
  is level with a floor, walk or jump off. Ride it all the way up
  without getting off and you're scrunched.
- The shafts go on down past the ground floor: a fall there is a long
  one.

- The red doors: stand in front of one and press W (no jump): the door
  opens and you go in, out of harm's way; two seconds later (or at once,
  with Z) you come back out and the door is blue, done. All of them are
  needed; then find your way out (the building has its secrets). Blue
  doors can't be entered.
- Enemies shoot, jump and crouch only when you're on their floor; else
  they patrol. Shoot one and, a few moments later, another may come
  out of a blue door there.

Shot, touched by an enemy, scrunched or fallen, you're dead: you double
over and slump while the bass line plays a short phrase of the intro's
music in its place; then the screen's drawn anew with the
enemies placed anew, and you're back on the nearest floor (a fall: the
floor you fell from), beside the middle of the building on your side, and no enemy
comes out on that floor for a few seconds. You start with two lives in
reserve; with none left, the game's over (GAME OVER, to its own sine
tune).

**Sound:** square-wave effects; a plucked bass line under the play
(the effects take over from it, and it comes back on the beat; it
quickens as you go down the building); sine music in two voices at the still moments
(the title, the arrival, a building cleared, GAME OVER).

**Score:** 100 an enemy, 500 a red door, and a bonus for each building
cleared (1,000 times its number, 10,000 at most). A life more at 10,000
points, then every 5,000. The bar at the top shows the score, the
high score (saved to the SD card when a game ends with a new one), the
building's number and the lives. The top floor, where you begin, has
no enemies at first. Enemies fire bursts of one to three shots (three in
flight at most, as yours).
Test keys (debug builds only, not `make DEBUG=0`): 1-8 the scroll's
speed, R the secret doors placed anew, L the next level, E the enemies
placed anew.

## Building

Needs `asl` (the Macroassembler AS), `make`, `cpp` and Python 3.

```
git clone --recurse-submodules https://github.com/phiber1/proj-spies.git
cd proj-spies
make            # build/spies.bin and the files it loads (build/spies*.bin)
make run        # run it in VMC10 (an SD folder in build/sd)
make check      # headless checks (needs VMC10's tests/headless)
make shots      # the one-pager's pictures, from the game (docs/img)
make docs       # the one-pager, docs/spies.pdf (headless Chromium)
make release    # the release (DEBUG=0, no test keys) and the one-pager: release/
make run-release
```

## How it draws

The building is a few dozen 32-byte lines: every row of it is one of
them, so a scroll redraws only the lines where one kind of line meets
another. The elevator cars sit in their shafts, the same on every line;
the scroll's lines leave a car's bytes alone. An enemy stands in its
floor's door lines, all one line: its art is laid over that line's
bytes and written two lines a row. Everything runs at 30 updates a
second; a busy update shows as a slowdown where it happens, never made
up by a spurt after.

## License

Public domain (the Unlicense): see `LICENSE`.
