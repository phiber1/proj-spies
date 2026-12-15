# proj-spies: HI-RISE SPIES, an elevator-spy game for the MC-10 with the
# 8K internal mod and the MCX32-SD, built on mc10-game-engine (the
# engine/ git submodule: `git submodule update --init` after cloning).
#
#   make                 build/spies.bin (LOADM"SPIES", EXEC on the
#                        MCX32-SD) and the files the game loads itself
#                        from the card: SPIESEND.BIN (the overlay),
#                        SPIESMUS.BIN (the fanfare), SPIESART.BIN (the
#                        enemies' art, back after the fanfare)
#   make run             run it in the emulator (an SD folder: build/sd)
#   make check           headless checks (needs the VMC10 for Linux emulator)
#   make DEBUG=0         release build: no debug-port writes, no test keys
#   make docs            the one-pager, docs/spies.pdf (make shots: its pictures)
#   make release         the DEBUG=0 files for the card and the one-pager, in release/
#   make run-release     run those in the emulator

ENGINE  ?= engine
VMC10   ?= $(HOME)/vmc10-linux
EMU     ?= $(VMC10)/vmc10
DEBUG   ?= 1
CPPDEFS ?=
CC      ?= cc
CFLAGS  ?= -O2 -Wall -Wextra -std=c11

LOAD     := 5800
SEGMENTS := 0400-1FFF 5C00-5EFF 6000-ADFF D400-D6FF@5800
OVL      := 5800-5BFF
CPPFLAGS := -E -P -w -x assembler-with-cpp -I$(ENGINE)/engine -Ibuild -Isrc \
            -DDEBUG=$(DEBUG)
ENGSRC   := $(wildcard $(ENGINE)/engine/*.asm $(ENGINE)/engine/*.inc)
SD       := build/sd

GAMEFILES := build/spies.bin build/spiesend.bin build/spiesbeg.bin build/spiesmus.bin build/spiesart.bin build/spiesarx.bin build/spiesovr.bin build/spiesint.bin build/spiessad.bin build/spiesttl.bin
all: $(GAMEFILES)

build:
	mkdir -p build

# the building, the elevator car, the enemies' art: made by the tool
build/spies_bld.inc: tools/building.py | build
	python3 tools/building.py > $@

build/spies_art.inc: tools/building.py | build
	python3 tools/building.py art > $@

build/intro_art.inc: tools/building.py | build
	python3 tools/building.py intro > $@

# cpp handles #include/#define, then ASL assembles and tools/split.py
# makes the DECB binaries, every byte checked to lie in their segments
# (build/flags-DEBUG: a build with other flags assembles again)
FLAGS := build/flags-$(DEBUG)
$(FLAGS): | build
	rm -f build/flags-*
	touch $@
build/spies.s: src/spies.asm $(wildcard src/*.inc) build/spies_bld.inc build/spies_art.inc build/intro_art.inc build/intro_tun.inc $(ENGSRC) $(FLAGS) | build
	$(CC) $(CPPFLAGS) $(CPPDEFS) $< -o $@
build/spies.p: build/spies.s
	cd build && asl -q -L -U spies.s
# one assembly, two files: the game (its segments) and the overlay (in
# the screen's gutter), every byte in one or the other
build/spies.bin build/spiesend.bin build/spiesbeg.bin build/spiesovr.bin build/spiesint.bin &: build/spies.p tools/split.py tools/syms.py
	python3 tools/split.py $< build/spies.bin $(LOAD) $(SEGMENTS) -- build/spiesend.bin 5800 $(OVL) -- build/spiesbeg.bin AE00 AE00-AFFF -- build/spiesovr.bin AE00 C000-C1FF@AE00 -- build/spiesint.bin 0 `python3 tools/syms.py build/spies.lst intro`

# the fanfare: sine music (the engine's sdmusic.asm and tools), its data
# assembled over the enemies' art (spy_art to hb_rows, read from the
# listing by tools/syms.py); the art itself again, for after it
build/sdopt: $(ENGINE)/tools/sdopt.c | build
	$(CC) $(CFLAGS) -D_DEFAULT_SOURCE -o $@ $< -lm
# the intro's music and its sting: one data, their notes shared
build/intro_tun.inc: tunes/intro.tun tunes/sting.tun tools/tunejoin.py $(ENGINE)/tools/sdmusic.py $(ENGINE)/engine/sdmusic.asm build/sdopt
	python3 tools/tunejoin.py build/sdopt $(ENGINE)/tools/sdmusic.py tunes/intro.tun tunes/sting.tun > $@
build/%_tun.inc: tunes/%.tun $(ENGINE)/tools/sdmusic.py $(ENGINE)/engine/sdmusic.asm build/sdopt
	python3 $(ENGINE)/tools/sdmusic.py build/sdopt $< tune_$* > $@
build/mus_syms.inc: build/spies.p tools/syms.py
	python3 tools/syms.py build/spies.lst inc > $@
build/spiesmus.s: src/music.asm build/fanfare_tun.inc build/blip_tun.inc build/ding_tun.inc build/mus_syms.inc
	$(CC) $(CPPFLAGS) $< -o $@
build/spiesmus.p: build/spiesmus.s
	cd build && asl -q -L -U spiesmus.s
build/spiesmus.bin: build/spiesmus.p build/mus_syms.inc tools/split.py
	python3 tools/split.py $< $@ 0 `python3 tools/syms.py build/spies.lst range`
# a life lost: the respawn's motif, GAME OVER's tune (and a sine player)
build/respawn_tun.inc: tunes/respawn.tun tunes/over.tun tools/tunejoin.py $(ENGINE)/tools/sdmusic.py $(ENGINE)/engine/sdmusic.asm build/sdopt
	python3 tools/tunejoin.py build/sdopt $(ENGINE)/tools/sdmusic.py tunes/respawn.tun tunes/over.tun > $@
build/spiessad.s: src/sad.asm build/respawn_tun.inc build/mus_syms.inc $(ENGINE)/engine/sdmusic.asm
	$(CC) $(CPPFLAGS) $< -o $@
build/spiessad.p: build/spiessad.s
	cd build && asl -q -L -U spiessad.s
build/spiessad.bin: build/spiessad.p build/mus_syms.inc tools/split.py
	python3 tools/split.py $< $@ 0 `python3 tools/syms.py build/spies.lst range`
# the title screen: its poster (tools/title.py), its music, its own program
build/title.bin: tools/title.py | build
	python3 tools/title.py $@
build/spiesttl.s: src/ttl.asm build/title.bin build/title_tun.inc $(ENGSRC) | build
	$(CC) $(CPPFLAGS) $< -o $@
build/spiesttl.p: build/spiesttl.s
	cd build && asl -q -L -U spiesttl.s
build/spiesttl.bin: build/spiesttl.p tools/split.py
	python3 tools/split.py $< $@ 6000 4000-57FF 5C00-5CFF 6000-ADFF
# the art's swapped copy (the colors the other way round: the title's
# color check), reloaded instead when they are
build/spiesarx.bin: build/spiesart.bin tools/colswap.py
	python3 tools/colswap.py $< $@
build/spiesart.bin: build/spies.p build/mus_syms.inc tools/split.py
	python3 tools/split.py --partial $< $@ 0 `python3 tools/syms.py build/spies.lst range`

# Run in the emulator: the SD folder holds the game and its files
run: $(GAMEFILES)
	mkdir -p $(SD)
	cp build/spies.bin $(SD)/SPIES.BIN
	cp build/spiesend.bin $(SD)/SPIESEND.BIN
	cp build/spiesbeg.bin $(SD)/SPIESBEG.BIN
	cp build/spiesmus.bin $(SD)/SPIESMUS.BIN
	cp build/spiesart.bin $(SD)/SPIESART.BIN
	cp build/spiesarx.bin $(SD)/SPIESARX.BIN
	cp build/spiesovr.bin $(SD)/SPIESOVR.BIN
	cp build/spiesint.bin $(SD)/SPIESINT.BIN
	cp build/spiessad.bin $(SD)/SPIESSAD.BIN
	cp build/spiesttl.bin $(SD)/SPIESTTL.BIN
	$(EMU) --mcx32sd --8k --sd $(SD) --type 'LOADM"SPIES"\nEXEC\n'

check: $(GAMEFILES)
	mkdir -p $(SD)
	cp build/spiesend.bin $(SD)/SPIESEND.BIN
	cp build/spiesbeg.bin $(SD)/SPIESBEG.BIN
	cp build/spiesmus.bin $(SD)/SPIESMUS.BIN
	cp build/spiesart.bin $(SD)/SPIESART.BIN
	cp build/spiesarx.bin $(SD)/SPIESARX.BIN
	cp build/spiesovr.bin $(SD)/SPIESOVR.BIN
	rm -f $(SD)/SPIES.HI $(SD)/SPIESINT.BIN $(SD)/SPIESSAD.BIN $(SD)/SPIESTTL.BIN
	nice -n 19 python3 tests/check.py

# The one-pager: docs/onepager.html -> docs/spies.pdf (headless Chromium;
# the pictures in docs/img come from tools/shots.py: make shots)
CHROME  ?= chromium
docs: docs/spies.pdf
docs/spies.pdf: docs/onepager.html $(wildcard docs/img/*.png) | build
	$(CHROME) --headless --disable-gpu --no-pdf-header-footer \
	    --user-data-dir=$(abspath build/chrome) --print-to-pdf=$@ $<
shots: $(GAMEFILES)
	VMC10=$(VMC10) nice -n 19 python3 tools/shots.py

# The release: a DEBUG=0 build of every file the card needs, and the
# one-pager, in release/ (kept in the repository); then the debug build
# back in build/
RELFILES := SPIES SPIESEND SPIESBEG SPIESMUS SPIESART SPIESARX SPIESOVR SPIESINT SPIESSAD SPIESTTL
release: docs/spies.pdf
	$(MAKE) --no-print-directory DEBUG=0 all
	mkdir -p release
	for f in $(RELFILES); do cp build/`echo $$f | tr A-Z a-z`.bin release/$$f.BIN; done
	cp docs/spies.pdf release/spies.pdf
	$(MAKE) --no-print-directory all
run-release:
	mkdir -p build/sd-release
	cp release/*.BIN build/sd-release/
	$(EMU) --mcx32sd --8k --sd build/sd-release --type 'LOADM"SPIES"\nEXEC\n'

clean:
	rm -rf build

.PHONY: all run check docs shots release run-release clean
.PRECIOUS: build/spies.s build/spies.p build/%_tun.inc
