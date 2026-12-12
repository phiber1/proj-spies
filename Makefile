# proj-spies: HI-RISE SPIES, an elevator-spy game for the MC-10 with the
# 8K internal mod and the MCX32-SD, built on mc10-game-engine (the
# engine/ git submodule: `git submodule update --init` after cloning).
#
#   make                 build/spies.bin (LOADM"SPIES", EXEC on the
#                        MCX32-SD) and build/spiesend.bin, the overlay
#                        the game loads itself (SPIESEND.BIN on the card)
#   make run             run it in the emulator (an SD folder: build/sd)
#   make check           headless checks (needs the VMC10 for Linux emulator)
#   make DEBUG=0         release build: no debug-port writes, no test keys

ENGINE  ?= engine
VMC10   ?= $(HOME)/vmc10-linux
EMU     ?= $(VMC10)/vmc10
DEBUG   ?= 1
CPPDEFS ?=
CC      ?= cc
CFLAGS  ?= -O2 -Wall -Wextra -std=c11

LOAD     := 6000
SEGMENTS := 0400-1FFF 6000-ADFF
OVL      := 5800-5BFF
CPPFLAGS := -E -P -w -x assembler-with-cpp -I$(ENGINE)/engine -Ibuild -Isrc \
            -DDEBUG=$(DEBUG)
ENGSRC   := $(wildcard $(ENGINE)/engine/*.asm $(ENGINE)/engine/*.inc)
SD       := build/sd

all: build/spies.bin build/spiesend.bin

build:
	mkdir -p build

# the building, the elevator car, the enemies' art: made by the tool
build/spies_bld.inc: tools/building.py | build
	python3 tools/building.py > $@

build/spies_art.inc: tools/building.py | build
	python3 tools/building.py art > $@

# cpp handles #include/#define, then ASL assembles and tools/split.py
# makes the DECB binaries, every byte checked to lie in their segments
# (build/flags-DEBUG: a build with other flags assembles again)
FLAGS := build/flags-$(DEBUG)
$(FLAGS): | build
	rm -f build/flags-*
	touch $@
build/spies.s: src/spies.asm $(wildcard src/*.inc) build/spies_bld.inc build/spies_art.inc $(ENGSRC) $(FLAGS) | build
	$(CC) $(CPPFLAGS) $(CPPDEFS) $< -o $@
build/spies.p: build/spies.s
	cd build && asl -q -L -U spies.s
# one assembly, two files: the game (its segments) and the overlay (in
# the screen's gutter), every byte in one or the other
build/spies.bin build/spiesend.bin &: build/spies.p tools/split.py
	python3 tools/split.py $< build/spies.bin $(LOAD) $(SEGMENTS) -- build/spiesend.bin 5800 $(OVL)

# Run in the emulator: the SD folder holds SPIES.BIN and SPIESEND.BIN
run: build/spies.bin build/spiesend.bin
	mkdir -p $(SD)
	cp build/spies.bin $(SD)/SPIES.BIN
	cp build/spiesend.bin $(SD)/SPIESEND.BIN
	$(EMU) --mcx32sd --8k --sd $(SD) --type 'LOADM"SPIES"\nEXEC\n'

check: build/spies.bin build/spiesend.bin
	mkdir -p $(SD)
	cp build/spiesend.bin $(SD)/SPIESEND.BIN
	nice -n 19 python3 tests/check.py

clean:
	rm -rf build

.PHONY: all run check clean
.PRECIOUS: build/spies.s build/spies.p
