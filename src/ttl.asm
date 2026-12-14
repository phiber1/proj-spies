; ttl.asm: SPIESTTL.BIN, the title screen (HI-RISE SPIES): the poster (by
; tools/title.py) loaded straight to the screen, its music (tunes/title.tun,
; two sine voices) looping till a key; then the game loaded anew from the
; SD card and begun, the title not again.  Its own assembly, with its own
; copies of the engine's frame tick, sound and sine player: it loads over
; the game's main segment (the game reloads after: SPIES.BIN), its loader
; in the variables' space (TTL_STUB: SPIES.BIN loads nothing there).  The
; game's start loads it (at the power-on: its signature not there) and
; GAME OVER does (SPIESOVR).  Its marker (TTL_SIG: "TTL", a flag) tells
; the start the title's been: once, then cleared.
                cpu     6801
                page    0
#define GFX_MODE GFX_ARTIFACT
#include "layout.inc"
TTL_STUB        equ     $5C00           ; (the variables' space: see spies.asm)
TTL_ENTRY       equ     CODE            ; (where the start jumps)
GUT_RUN         equ     $5800           ; (the game's start)

; ---------------------------------------------------------------- the poster
                org     SCREEN
                binclude "title.bin"

; ---------------------------------------------------------------- the loader
                org     TTL_STUB
ttl_sig:        fcc     "TTL"
ttl_flag:       fcb     0               ; (1: the title's been; the start clears it)
; ttl_go_game: a key: the game loaded anew (its every segment, to its own
; addresses) and begun at its start, the title marked as been.  Our frame
; tick off first: its handler (in our code) is about to be loaded over
ttl_go_game:    sei
                ldaa    TCSR            ; (the output-compare interrupt off)
                anda    #~TCSR_EOCI&$FF
                staa    TCSR
                ldaa    #1
                staa    ttl_flag
                ldx     #ttl_pb         ; (the parameter block: all 0 but the
                ldab    #PB_SIZE        ; ... name, its length, the mode)
tg_b1:          clr     0,x
                inx
                decb
                bne     tg_b1
                ldd     #ttl_name
                std     ttl_pb+PB_NAME
                ldaa    #5
                staa    ttl_pb+PB_NLEN
                ldaa    #PB_LOADM
                staa    ttl_pb+PB_MODE
                clra                    ; (the SD card)
                ldab    #BIOS_LOAD
                ldx     #ttl_pb
                jsr     MCX_BIOS
                lds     #STACK_TOP
                jmp     GUT_RUN         ; (loaded or not: the game's start;
                                        ; ... not loaded, it fails there)
ttl_name:       fcc     "SPIES"
ttl_pb:         rmb     PB_SIZE

; ---------------------------------------------------------------- the title
                org     TTL_ENTRY
ttl_go:         sei
                lds     #STACK_TOP
                ldaa    #GFX_VDG        ; (the game's mode: RG6, artifact color)
                staa    vdg_shadow
                staa    VDG
                jsr     frame_init
tt_b1:          ldx     #tune_title     ; the music, round and round till a key
                jsr     sdm_play        ; ... (a key held as it begins: no
                bcc     tt_b1           ; ... matter: let go and pressed anew)
                jmp     ttl_go_game

#include "frame.asm"
#include "sound.asm"
#include "sdmusic.asm"
#include "title_tun.inc"
