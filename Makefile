# proj-spies: HI-RISE SPIES, an elevator-spy game for the MC-10 with the
# 8K internal mod and the MCX32-SD, built on mc10-game-engine (the
# engine/ git submodule: `git submodule update --init` after cloning).
#
#   make                 build/spies.bin (LOADM"SPIES", EXEC on the
#                        MCX32-SD)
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
CPPFLAGS := -E -P -w -x assembler-with-cpp -I$(ENGINE)/engine -Ibuild -Isrc \
            -DDEBUG=$(DEBUG)
ENGSRC   := $(wildcard $(ENGINE)/engine/*.asm $(ENGINE)/engine/*.inc)
SD       := build/sd

all: build/spies.bin

build:
	mkdir -p build

# the engine's DECB tool, built from the submodule
build/p2decb: $(ENGINE)/tools/p2decb.c | build
	$(CC) $(CFLAGS) -o $@ $<

# the building, the elevator car, the enemies' art: made by the tool
build/spies_bld.inc: tools/building.py | build
	python3 tools/building.py > $@

build/spies_art.inc: tools/building.py | build
	python3 tools/building.py art > $@

# cpp handles #include/#define, then ASL assembles and p2decb makes the
# DECB binary, every byte checked to lie in the low or main segment
# (build/flags-DEBUG: a build with other flags assembles again)
FLAGS := build/flags-$(DEBUG)
$(FLAGS): | build
	rm -f build/flags-*
	touch $@
build/spies.s: src/spies.asm $(wildcard src/*.inc) build/spies_bld.inc build/spies_art.inc $(ENGSRC) $(FLAGS) | build
	$(CC) $(CPPFLAGS) $(CPPDEFS) $< -o $@
build/spies.p: build/spies.s
	cd build && asl -q -L -U spies.s
build/spies.bin: build/spies.p build/p2decb
	build/p2decb $< $@ $(LOAD) $(SEGMENTS)

# Run in the emulator: the SD folder holds SPIES.BIN
run: build/spies.bin
	mkdir -p $(SD)
	cp $< $(SD)/SPIES.BIN
	$(EMU) --mcx32sd --8k --sd $(SD) --type 'LOADM"SPIES"\nEXEC\n'

check: build/spies.bin
	nice -n 19 python3 tests/check.py

clean:
	rm -rf build

.PHONY: all run check clean
.PRECIOUS: build/spies.s build/spies.p
