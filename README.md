# HI-RISE SPIES

An elevator-spy game for the TRS-80 MC-10, in progress. Ride the elevator
down a high-rise, get the secrets from behind the red doors, and make it
out at the ground floor. Built on
[mc10-game-engine](https://github.com/phiber1/mc10-game-engine).

**Needs:** an MC-10 with the 8K internal RAM mod and the MCX32-SD card
interface, on an NTSC TV (artifact colors). You can also use the
[VMC10 for Linux](https://github.com/phiber1/vmc10-linux) emulator with
`--mcx32sd --8k`.

## So far

The building, three floors in view at a time, scrolling smoothly to the
next three as the elevator leaves the view; the elevators (one in the
middle, one each side on the lower floors); the secret doors, placed at
random each game; enemy spies walking, ducking, jumping and shooting.
Test keys: 1-8 the scroll's speed, R the secret doors placed anew, L the
next level, S enemies a floor (none, one, two).

## Building

Needs `asl` and `p2bin` (the Macroassembler AS), `make`, a C compiler,
`cpp` and Python 3.

```
git clone --recurse-submodules https://github.com/phiber1/proj-spies.git
cd proj-spies
make            # build/spies.bin
make run        # run it in VMC10 (an SD folder in build/sd)
make check      # headless checks (needs VMC10's tests/headless)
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
