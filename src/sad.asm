; sad.asm: SPIESSAD.BIN, the sine music of a life lost: our return (the
; respawn's motif) and GAME OVER (tunes/respawn.tun, over.tun, their notes
; shared), with its own copy of the engine's sine player.  Loaded over the
; enemies' art (spy_art to art_end), put back after (SPIESART.BIN).
; MUS_BASE and the game's routines the player calls: from the game's
; listing (build/mus_syms.inc).  Entries: MUS_BASE our return, +6 GAME
; OVER
                cpu     6801
                page    0
#define GFX_MODE GFX_ARTIFACT
#define SDM_NOSKIP 1                    /* a life lost: its music whole */
#include "layout.inc"
#include "mus_syms.inc"
                org     MUS_BASE
                ldx     #tune_respawn
                jmp     sdm_play
                ldx     #tune_over
                jmp     sdm_play
#include "sdmusic.asm"
#include "respawn_tun.inc"              ; (and GAME OVER's: their notes shared)
                if      *>MUS_END
                error   "the music's past the art it borrows"
                endif
