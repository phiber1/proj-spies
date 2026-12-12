; music.asm: SPIESMUS.BIN, the news' fanfare (tunes/fanfare.tun, sine music
; for the engine's sdmusic.asm).  Loaded over the enemies' art (spy_art to
; hb_rows) while the play's held still under the news; SPIESART.BIN puts
; the art back for the next building.  MUS_BASE, MUS_END: from the game's
; listing (build/mus_syms.inc).
                cpu     6801
                page    0
#include "mus_syms.inc"
                org     MUS_BASE
#include "fanfare_tun.inc"
                if      *>MUS_END
                error   "the fanfare's past the art it borrows"
                endif
