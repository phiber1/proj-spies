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
; (loaded out of the screen's way: the color check shows there first;
; then the poster's copied to it, its colors swapped if need be)
TTL_POSTER      equ     $9000
                org     TTL_POSTER
ttl_poster:     binclude "title.bin"

; ---------------------------------------------------------------- the loader
                org     TTL_STUB
ttl_sig:        fcc     "TTL"
ttl_flag:       fcb     0               ; (1: the title's been; the start clears it)
ttl_swap:       fcb     0               ; (the colors: 0 not asked yet (the
                                        ; ... check, at the power-on), 1 as
                                        ; ... they are, 2 swapped: the game's
                                        ; ... start reads it, GAME OVER sets it)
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
                tst     ttl_swap        ; (the colors asked already: on)
                bne     tt_post
                ldaa    #1
                staa    ttl_swap
                jsr     col_draw
tc_b1:          jsr     frame_wait      ; the color check: C swaps the
                jsr     kbd_read        ; ... sample, SPACE goes on
                jsr     key_c
                cmpa    tc_prev
                beq     tc_f1
                staa    tc_prev
                tsta
                beq     tc_f1
                ldaa    ttl_swap
                eora    #3
                staa    ttl_swap
                jsr     col_draw
tc_f1:          ldaa    joy
                bita    #J_FIRE
                beq     tc_b1
tt_post:        ldx     #ttl_poster     ; the poster (swapped: each pixel's
                stx     tc_s            ; ... two bits the other way round)
                ldx     #SCREEN
tp_b1:          stx     tc_d
                ldx     tc_s
                ldaa    0,x
                inx
                stx     tc_s
                ldab    ttl_swap
                cmpb    #2
                bne     tp_f1
                tab
                anda    #$AA
                lsra
                andb    #$55
                aslb
                aba
tp_f1:          ldx     tc_d
                staa    0,x
                inx
                cpx     #SCREEN+6144
                bne     tp_b1
tt_b1:          ldx     #tune_title     ; the music, round and round till a key
                jsr     sdm_play        ; ... (a key held as it begins: no
                bcc     tt_b1           ; ... matter: let go and pressed anew)
                jmp     ttl_go_game

; col_draw: the color check: a block that should be orange, the words
col_draw:       ldx     #SCREEN         ; (the screen clear)
cd_b0:          clr     0,x
                inx
                cpx     #SCREEN+6144
                bne     cd_b0
                ldaa    #TXT_ORANGE     ; (the block: orange's bits, or blue's
                ldab    ttl_swap        ; ... when swapped: orange then on
                cmpb    #2              ; ... this machine)
                bne     cd_f1
                ldaa    #TXT_BLUE
cd_f1:          staa    tc_c
                ldx     #TXT_AT(70,14)
                ldab    #24
cd_b1:          ldaa    tc_c
                staa    0,x
                staa    1,x
                staa    2,x
                staa    3,x
                pshb
                ldab    #ROW_BYTES
                abx
                pulb
                decb
                bne     cd_b1
                ldaa    #TXT_WHITE
                staa    txt_col
                ldx     #TXT_AT(104,2)
                ldd     #s_sample1
                jsr     txt_str
                ldx     #TXT_AT(114,1)
                ldd     #s_sample2
                jsr     txt_str
                ldaa    tc_c            ; (blue: the other)
                eora    #$FF
                staa    txt_col
                ldx     #TXT_AT(142,8)
                ldd     #s_cont
                jmp     txt_str
; key_c: A = 1 while C is held
key_c:          ldaa    #$FF-$08        ; (column 3: C is row 0)
                staa    P1DAT
                ldaa    KBD
                ldab    #$FF
                stab    P1DAT
                anda    #1
                eora    #1
                rts
s_sample1:      fcc     "THIS BLOCK SHOULD BE ORANGE"
                fcb     0
s_sample2:      fcc     "IF IT IS BLUE, PRESS C TO SWAP"
                fcb     0
s_cont:         fcc     "SPACE CONTINUES"
                fcb     0
tc_prev:        fcb     0
tc_c:           fcb     0
tc_s:           fdb     0
tc_d:           fdb     0

#include "frame.asm"
#include "sound.asm"
#include "sdmusic.asm"
#include "input.asm"
#include "text.asm"
#include "title_tun.inc"
