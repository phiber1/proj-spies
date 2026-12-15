; spies.asm: HI-RISE SPIES, an elevator-spy game for the MC-10 (8K mod +
; MCX32-SD), built on mc10-game-engine (the engine/ submodule).
;
; So far (the benchmarks it grew from): the building and its scroll; the
; elevator cars; the enemy spies and their shots.
;
; RG6 in artifact color (as StarFall).  A building of line patterns
; (build/spies_bld.inc, made by tools/building.py): every row of the
; building is one of a few dozen 32-byte lines.  Under a 16-line bar the
; screen shows 176 lines: three floors (56 lines each) and a little more.
; The view holds a while, then scrolls smoothly to the next three floors
; (down to the street, then back up), drawing only the lines whose
; pattern changes (as BUMPER JUMPER's road).
;
; 30 updates a second (each two frame ticks after the last began).  Each
; update's cycles go to the debug port: $FE, then the 16-bit count.
;
;   1-8   scroll speed (lines an update: 1, 2, 3, 4, 6, 8, 12, 16)
;   R     the secret doors placed anew
;   L     the next level (1-6: 5 to 10 secret doors), placed anew
;   E     the enemies placed anew (1 to 3 in each view's three floors)
;
; Us: in the elevator W, Z move it (let go between floors: on to the
; next), A or S at a floor steps out, SPACE fires (standing only).  On
; a floor A, S walk, Z crouches, W jumps (with A or S: that way), SPACE
; fires (standing or crouching; three shots at most); walking into the
; shaft with the car at our floor: in again.  Our shots stop at an enemy
; (gone); theirs at us (counted, for now).
;
; Enemy spies walk their floor's stretch of doors (a pixel every second
; update), now and then duck or jump, and fire: at most three shots each
; in flight, none till one's gone.  A spy stands in its floor's door
; lines, all one pattern: its 16 art rows made over that line's bytes
; once a move (mask and art at its pixel shift, spy_art), each written
; to its two lines; its old and new places in one pass, line by line.
;
; The doors are blue; the secret doors are orange-red: 4 + the level of
; them (10 at most), placed at random each time (place_secrets), spread
; over the building: at most one in a group of doors (the doors between
; a side of the building and a shaft, or two shafts), each group chosen
; among those farthest from the ones already chosen.  A floor with a
; secret door has its door line copied to a slot (a pattern made at run
; time), the door recolored there, its door rows pointed at it.
;
; The elevator car (a spy riding in it) goes down a floor at a time,
; CAR_SPD lines an update, pausing at each; at the bottom it turns back
; up.  When it leaves the view, the view scrolls (spd lines an update)
; to the next three floors, the car going on meanwhile.  The car's
; background is the shaft, the same on every line (its bytes from the
; line's pattern): drawn as 4 bytes a line, the lines it leaves given
; the shaft back; after a scroll (whose lines cross the shaft) drawn
; whole.
;
;   make run

#define GFX_MODE GFX_ARTIFACT
#define SND_PW 1                        /* pulse-width tones: the bass */
#define SND_CLOCK 2                     /* effects stepped by the clock: an update, 2 frames */
#define SDM_HOLD 1                      /* the sting: no key stops it */
#include "layout.inc"

BAR             equ     16              ; the bar's lines at the top
OVL_BASE        equ     $5800           ; the overlay (SPIESEND.BIN): in the
OVL_END         equ     $5BFF           ; ... screen's gutter (see ovl_ld),
OVL_NEWS        equ     OVL_BASE        ; ... its entries: the news,
OVL_STEP        equ     OVL_BASE+3      ; ... an update of it
OVL2_BASE       equ     $AE00           ; the level's start (SPIESBEG.BIN):
OVL2_END        equ     $AFFF           ; ... above the program (see secrets)
OVL3_ORG        equ     $C000           ; GAME OVER and the best score
OVL3_HI         equ     OVL2_BASE       ; ... (SPIESOVR.BIN): assembled out
OVL3_STEP       equ     OVL2_BASE+3     ; ... of the way, run where
OVL3_OVER       equ     OVL2_BASE+6     ; ... SPIESBEG does (see go_ld)
TTL_SIG         equ     $5C00           ; the title (SPIESTTL.BIN): its loader's
TTL_ENTRY       equ     CODE            ; ... signature, its flag; its start
GUT_ORG         equ     $D400           ; the start (run once, in the gutter):
GUT_RUN         equ     OVL_BASE        ; ... assembled out of the way
INT_ORG         equ     $C200           ; the intro (SPIESINT.BIN): assembled
                                        ; ... here, run over the enemies' art
                                        ; ... (from LOW_USED: see intro)
HI_SIZE         equ     6               ; SPIES.HI: its bytes, the SD file
HI_FILE         equ     1               ; ... number it's opened as
VIEW            equ     192-BAR         ; the building's lines shown
STEP_VIEW       equ     3*HB_FLOOR_H    ; a scroll: three floors
MAX_TOP         equ     HB_ROWS-VIEW    ; (the garage in view: the way down
                                        ; ... open; else MAX_PLAY, no lower
                                        ; ... than the bottom floors' view)
VT0             equ     HB_TOP-4        ; the first view (the roof's edge)
MAX_PLAY        equ     VT0+3*STEP_VIEW
CAR_SPD         equ     2               ; the car: lines an update,
CAR_PAUSE       equ     75              ; ... updates at a floor (2.5 s)
NFL             equ     12              ; floors
NSPY            equ     24              ; enemy spies at most (2 a floor)
SREC            equ     16              ; an enemy's record:
S_ROW           equ     0               ; ... its top row (standing),
S_X             equ     2               ; ... its x (left pixel),
S_DIR           equ     3               ; ... $01 right, $FF left, 0: none
S_POSE          equ     4               ; ... 0, 1 walking, 2 ducking,
S_XMIN          equ     5               ; ... its stretch,
S_XMAX          equ     6
S_WT            equ     7               ; ... updates till it may jump or duck,
S_JT            equ     8               ; ... updates of a jump left,
S_DT            equ     9               ; ... of a duck,
S_FT            equ     10              ; ... till it fires,
S_OT            equ     11              ; ... as drawn: its top line (signed),
S_OX            equ     13              ; ... x, pose, drawn at all
S_OP            equ     14
S_OK            equ     15
NSHOT           equ     3               ; shots each (in flight at most)
NPOOL           equ     18              ; shots in all (a pool: 6 enemies'
                                        ; ... worth: those near are few)
HREC            equ     16              ; a shot's record:
H_ON            equ     0               ; ... flying,
H_X             equ     1               ; ... x (8.8: whole, fraction),
H_XF            equ     2
H_DIR           equ     3               ; ... way ($01, $FF),
H_ROW           equ     4               ; ... row (2),
H_MIN           equ     6               ; ... its range,
H_MAX           equ     7
H_OX            equ     8               ; ... as drawn: x, line, drawn
H_OL            equ     9
H_OK            equ     10
H_OWN           equ     11              ; ... whose (the enemy's number),
H_SAVE          equ     12              ; ... the 4 bytes under it as drawn
SHOT_ROW        equ     10              ; (rows below an enemy's top: its
SHOT_ROWD       equ     22              ; ... chest standing, crouching: a
                                        ; ... crouch is under the first, a
                                        ; ... jump over the second)
NCAR            equ     3               ; the cars: the center one, and
                                        ; ... one each side on the lower floors
CAR_Y0          equ     HB_TOP+HB_FLOOR_H-4-CAR_H+2 ; (its floor level with
                                        ; ... floor 0's: its floor's two
                                        ; ... lines on the slab's first two)

                org     BSS
vt              rmb     2               ; the view's top row (building)
vt_to           rmb     2               ; ... where it's going
cy              rmb     2               ; the car being worked on (a copy
cdir            rmb     1               ; ... of its record): its top row,
cpause          rmb     1               ; ... down ($00) or up ($FF),
cdist           rmb     1               ; ... updates still to pause,
cfl             rmb     1               ; ... lines to the next floor, the
c_ot            rmb     2               ; ... floor it's at or left, its top
c_ok            rmb     1               ; ... line as drawn (signed), drawn
c_sb            rmb     1               ; ... at all, its shaft's byte, its
c_fmin          rmb     1               ; ... top and bottom floors, its
c_fmax          rmb     1               ; ... pause at a floor
c_pt            rmb     1
c_pad           rmb     1               ; ... who's in it (car_tab: 0 empty,
                                        ; ... 1 us, 2 us shooting right, 3 left)
CREC            equ     c_pad+1-cy      ; (a car's record: 14 bytes)
cars            rmb     NCAR*CREC       ; the cars (the center one first)
c_nt            rmb     2               ; car_draw: its top line now,
c_lo            rmb     1               ; ... lines lo .. hi-1 shown,
c_hi            rmb     1
c_l             rmb     1               ; ... the line,
c_t             rmb     2               ; ... scratch
c_src           rmb     2
c_rec           rmb     2               ; the car's record
c_d             rmb     2
c_dst           rmb     2
c_dd            rmb     1               ; car_draw: its row drawn next, past
c_de            rmb     1               ; ... the last drawn, the rows of a
c_n             rmb     1               ; ... part, its 4 bytes
c_w0            rmb     2
c_w1            rmb     2
scr             rmb     1               ; the scroll drew lines this update
seed            rmb     2               ; the random numbers
xs_t            rmb     2
lvl             rmb     1               ; the level (1-)
ps_n            rmb     1               ; place_secrets: doors still to place,
ps_slot         rmb     1               ; ... the next free slot,
ps_g            rmb     1               ; ... the group (floor*2 + side),
ps_best         rmb     1               ; ... the farthest's distance,
ps_cnt          rmb     1               ; ... candidates, the one taken,
ps_k            rmb     1               ; ... a counter,
ps_f            rmb     2               ; ... the floor's record,
ps_d            rmb     2               ; ... the slot's place
ps_lo           rmb     1               ; ... the group's doors
g_used          rmb     24              ; each group (2 a floor: NFLOORS
g_md            rmb     24              ; ... checked below): chosen; its
fl_slot         rmb     12              ; ... distance to the nearest chosen;
                                        ; ... each floor's slot ($FF: none)
rkey            rmb     1               ; R held, L held, S held
lkey            rmb     1
skey            rmb     1
sh_new          rmb     1               ; shots_draw: old places (0), new (1)
d_spd           rmb     2               ; the level's enemies: shots' speed
d_fbase         rmb     1               ; ... (8.8), updates between shots
d_fmask         rmb     1               ; ... (base + random AND mask), a
d_jump          rmb     1               ; ... a dodge's chance (our shot at
d_duck          rmb     1               ; ... it), a crouched aim's (out of
d_aim           rmb     1               ; ... 256), its stop to shoot (gun out; fires
                                        ; ... AIM_HOLD before its end)
p_mode          rmb     1               ; us: 0 in the elevator, 1 on a floor,
p_side          rmb     1               ; ... the floor's side (0 left, 1
p_jx            rmb     1               ; ... right), a jump's way across,
p_st            rmb     1               ; ... updates of a shot's pose left,
p_fk            rmb     1               ; ... SPACE held, the car to be drawn
p_cd            rmb     1               ; ... anew (its art changed),
p_rem           rmb     1               ; ... the car: lines past a floor,
p_cfl           rmb     1               ; ... the floor, our floor (on one)
p_fl            rmb     1
sp_artb         rmb     2               ; spy_draw: the art (theirs, ours),
sp_drew         rmb     1               ; ... it drew (not unchanged), us in
sp_incar        rmb     1               ; ... the car (its inside behind us)
cm_h            rmb     1               ; car_move: hurrying, its step, the
c0_off          rmb     1               ; ... floors the center car's been
                                        ; ... to out of view
cm_st           rmb     1
c0_force        rmb     1               ; the center car drawn anew (its art)
c0_wait         rmb     1               ; the game's start: the car waits for us
p_car           rmb     2               ; our car (in it, or the one by us:
p_sb            rmb     1               ; ... its record), its shaft's byte,
p_px            rmb     1               ; ... pixel, our x riding it
p_rx            rmb     1
cab_tab         rmb     3*4             ; the cables on the view: each car's
cab_n           rmb     1               ; ... lines (lo, past hi), its place
dr_lo           rmb     1               ; draw_run: its first line
p_fall          rmb     1               ; falling down a shaft (1), fallen (2),
p_fv            rmb     1               ; ... the fall's speed (lines), its
p_fcar          rmb     1               ; ... car below us, the wait fallen,
p_dtime         rmb     1
p_ox            rmb     1               ; a jump's step: the x before
p_snap          rmb     1               ; our x snapped (a fall's start): our
                                        ; ... figure taken off whole first
p_sq            rmb     1               ; on a car's roof: scrunched
max_top         rmb     2               ; the view's lowest top (MAX_PLAY;
                                        ; ... the way down open: MAX_TOP)
g_open          rmb     1               ; the way down to the garage open
sc_ph           rmb     1               ; the getaway: its phase, updates left
sc_t            rmb     1
ovl_pb          rmb     PB_SIZE         ; the overlay's load: the BIOS's block
art_gone        rmb     1               ; the enemies' art under the fanfare
c_orng          rmb     1               ; orange's bits (TXT_ORANGE; TXT_BLUE: the colors swapped)
sg_sp           rmb     2               ; sg_draw: the art's place, a moment
tl_st           rmb     3               ; the bonus tally: a step (BCD), the
tl_lv           rmb     1               ; ... lives before, steps left, SPACE
tl_n            rmb     1
tl_q            rmb     1
ca_oy           rmb     2*NCAR          ; car_absorb: each car's top before,
ca_lo           rmb     2*NCAR          ; ... the rows its edge swept (lo,
ca_hi           rmb     2*NCAR          ; ... past hi: 0 none), the car, its
ca_c            rmb     2               ; ... ca_oy, an index, any moved
ca_p            rmb     2
ca_i            rmb     1
ca_m            rmb     1
van_x           rmb     1               ; the van: its x (signed), as drawn,
van_ox          rmb     1               ; ... drawn at all
van_ok          rmb     1
s_bld           rmb     20              ; "BUILDING n CLEARED"
vd_l            rmb     2               ; van_draw: its first line, a byte,
vd_b            rmb     1               ; ... its art row, art, a byte's
vd_r0           rmb     1               ; ... value, the byte of its row
vd_a            rmb     2
vd_c            rmb     1
vd_k            rmb     1
mr_s            rmb     2               ; us_mirror: the pose made from, made,
mr_d            rmb     2               ; ... its source row, shift, rows
mr_x            rmb     2               ; ... left, scratch
mr_k            rmb     1
mr_r            rmb     1
mr_t            rmb     1
mr_u            rmb     1
p_wblk          rmb     1               ; W pressed to stand up (or jump out
                                        ; ... of a car): no jump till let go
p_dic           rmb     1               ; dead in a car: our figure in it
p_dk            rmb     1               ; dead: how (0 a fall, 1 shot or
rs_fl           rmb     1               ; ... touched: a collapse), where
rs_x            rmb     1               ; ... we come back: floor, x
safe_fl         rmb     1               ; the floor we came back on: no
safe_t          rmb     1               ; ... enemy out there for a while
emp_t           rmb     1               ; emp_check: updates our floor's had
resp_b          rmb     1               ; a shot enemy's wait, at least
emp_max         rmb     1               ; ... no enemy, how many it may (0:
emp_r           rmb     2               ; ... never: tests), its records
sp_cool         rmb     1               ; updates till another enemy may come
us_shots        rmb     1               ; spies_move: any of our shots flying
d_rcr           rmb     1               ; ... our shot this near: a crouch
d_rjp           rmb     1               ; ... under it, a jump over it
p_ref           rmb     2               ; spies_move: our row (the rider's in
                                        ; ... a car), for "on its floor"
si_top          rmb     1               ; spies_init: none on the top floor
top_pend        rmb     1               ; the top floor's enemy still to come
p_lfl           rmb     1               ; on a car's roof: the floor it's level
                                        ; ... with
ce_t            rmb     2               ; c_ends: scratch
c_cv            rmb     2               ; c_clip: the view (old lines: the
v_drawn         rmb     2               ; ... last drawn's, v_drawn), new
ps_sl           rmb     1               ; ps_knob: the slot, its knob line,
ps_ks           rmb     2               ; ... door line, the floor's knob
ps_ds           rmb     2               ; ... and door lines
ps_kl           rmb     2
ps_dl           rmb     2
sk_l            rmb     2               ; spy_draw: the knob line's line
vf_y            rmb     2               ; view_follow: what's followed: top,
vf_b            rmb     2               ; ... bottom
sp_us           rmb     1               ; spy_draw: us (the lines we leave:
sp_rm           rmb     1               ; ... our car's shaft as it is on
sp_rd           rmb     2               ; ... each: its art, its cable or
sp_ra           rmb     2               ; ... empty), its row's mode, art
cab_t           rmb     2               ; cab_make, cab_run: scratch
cab_h           rmb     2
cab_w           rmb     1
cab_e           rmb     2
cab_x           rmb     2
cab_a           rmb     1
cab_b           rmb     1
cab_c           rmb     1
cab_y           rmb     1
p_force         rmb     1               ; us to be drawn again (an enemy drew
                                        ; ... next to us)
pm_held         rmb     1               ; player_move: SPACE held, pressed
pm_fire         rmb     1               ; ... anew
h_rec           rmb     2               ; shots_hit: the shot
fb_x            rmb     1               ; a figure's box: its x, its rows
fb_top          rmb     2
fb_bot          rmb     2
score           rmb     3               ; the score (BCD, 6 digits), the best
hi              rmb     3               ; ... yet (since the program began),
                                        ; ... the next
next_l          rmb     3               ; ... extra life's, lives in reserve,
lives           rmb     1               ; ... the bar to show them anew,
st_d            rmb     1               ; ... the building's bonus (BCD)
bonus           rmb     3
spf             rmb     1               ; enemies a floor (0-2)
tick            rmb     1               ; updates (for taking turns)
sp_rec          rmb     2               ; spy_draw: the record,
sp_nt           rmb     2               ; ... its top line now,
sp_lo           rmb     1               ; ... the lines to write, lo .. hi-1,
sp_hi           rmb     1
sp_u0           rmb     1               ; ... the bytes, from u0, uw of them,
sp_uw           rmb     1
sp_nb           rmb     1               ; ... its new byte, art,
sp_art          rmb     2
sp_new          rmb     1               ; ... on the view now, before
sp_old          rmb     1
sp_l            rmb     1               ; ... the line,
sp_d            rmb     2               ; ... scratch
sp_s            rmb     2
sp_t            rmb     2
sp_v            rmb     2
sp_ob           rmb     1               ; ... its old byte,
sp_cnt          rmb     1               ; ... rows left
sp_own          rmb     1               ; fire: the enemy's number
sp_first        rmb     2               ; the enemies near the view: from,
sp_last         rmb     2               ; ... to (past)
sp_bg           rmb     4               ; ... the background's bytes,
sp_comp         rmb     16*4            ; ... each row over them
BSS_USED        equ     *               ; (checked below: under BSS_END)

                org     LOW             ; the big tables: the low segment's
spies           rmb     NSPY*SREC       ; ... RAM (nothing loaded there)
shots           rmb     NPOOL*HREC      ; their shots
hb_slots        rmb     24*32           ; each floor's door line (NSLOT, a
                                        ; ... floor), then their knob lines:
                                        ; ... secret doors, open, done
fl_red          rmb     12              ; each floor's red doors (bit a door)
sp_bur          rmb     24              ; each enemy's shots still to fire in
                                        ; ... its aim (a burst: 1-3)
pl_n            rmb     1               ; doors to paint on the screen: how
pl_tab          rmb     6*2             ; ... many, each floor, first byte
DA_REC          equ     6
da_tab          rmb     4*DA_REC        ; doors moving: floor, door, updates
                                        ; ... left, an enemy waiting to come
                                        ; ... out (its record, its way)
ds_f            rmb     1               ; door_set: the floor, door, fill,
ds_d            rmb     1
ds_c            rmb     1
ds_w            rmb     1               ; ... its width open (from the knob's
ds_bm           rmb     3               ; ... side: black), those pixels'
ds_o            rmb     1               ; ... masks, scratch
ds_p            rmb     1
ds_st           rmb     1
ds_b0           rmb     1               ; ... its first byte, masks, places
ds_m            rmb     3
ds_s            rmb     2
ds_k            rmb     2
ds_dp           rmb     2
ds_kp           rmb     2
ds_i            rmb     1
dp_r            rmb     2               ; doors_paint: the row, the line's
dp_l            rmb     2               ; ... place, the lines left
dp_n            rmb     1
reds_left       rmb     1               ; red doors still to enter
p_ph            rmb     1               ; in a red door: the phase (1 going
p_tm            rmb     1               ; ... in, 2 inside, 3 out), updates
p_hid           rmb     1               ; ... left, our figure hidden, the
p_door          rmb     1               ; ... door, its floor
p_dfl           rmb     1
plr             rmb     SREC            ; us: a record as an enemy's (drawn
                                        ; ... by spy_draw, with our art)
spd             rmb     1               ; lines an update
nextt           rmb     1               ; the next update's tick
t0              rmb     2               ; the update's start (FRC)
li              rmb     1               ; ... the line,
cl_d            rmb     2               ; cp_line: the line's last byte,
cl_s            rmb     2               ; ... the stack
vt_old          rmb     2               ; the view drawn
first           rmb     1               ; nothing drawn yet
bp              rmb     2               ; redraw: the boundary,
rw_d            rmb     2               ; ... the scroll (signed),
rw_r            rmb     2               ; ... a boundary's row,
rw_t            rmb     2               ; ... a limit,
rw_lo           rmb     2               ; ... its lines lo .. hi-1,
rw_hi           rmb     2
rw_end          rmb     2               ; ... the lines drawn so far
dr_n            rmb     1               ; draw_run: lines left, the row
dr_rp           rmb     2               ; ... table's place, past its last
dr_hi           rmb     1               ; ... line
pc_n            rmb     1               ; the cars as drawn: how many on
pc_tab          rmb     3*5             ; ... the view, each its lines,
                                        ; ... shaft, art base (pc_make)
pr_n            rmb     1               ; draw_run: a car's edge on the run,
pr_mask         rmb     1               ; ... the cars on all of it,
pr_e            rmb     2               ; ... scratch
pr_c            rmb     2
pr_t            rmb     2
pr_a            rmb     1
pr_x            rmb     2
pr_s            rmb     2
pr_v            rmb     2
LOW_USED        equ     *               ; (the enemies' art from here)

; PROF n: (debug builds) n and the cycles since the update began, to the
; debug port: a profile of the update's parts
PROF            macro   n
                if      DEBUG
                ldd     FRC
                subd    t0
                psha
                ldaa    #n
                DBGA
                pula
                DBGA
                tba
                DBGA
                endif
                endm

                org     CODE
start2:         jsr     intro           ; (then the van, our poses facing
                                        ; ... left: made)
                jsr     redraw
                jsr     cars_draw
                jsr     spies_draw
                jsr     player_draw
                clr     scr
                jsr     frame_init
                ldaa    frame_count
                staa    nextt
loop:           ldaa    frame_count     ; two ticks after the last began
                suba    nextt           ; ... (if it ran late, from now: a
                bmi     loop            ; ... late update never made up by
                ldaa    frame_count     ; ... quick ones after, which would
                adda    #2              ; ... speed everything up a moment)
                staa    nextt
                ldd     FRC
                std     t0
                jsr     snd_frame       ; (a sound's step: an update each)
                if      DEBUG           ; (the test keys: 1-8, R, L, E)
                jsr     keys
                jsr     key_r
                jsr     key_l
                jsr     key_s
                endif
                inc     tick
                PROF    $F9
                jsr     kbd_read        ; (us: the stick)
                jsr     player_move
                ldaa    p_mode          ; (the news, or GAME OVER, up: all
                cmpa    #4              ; ... else held still: nothing over
                bne     lp_go           ; ... the words)
                ldaa    sc_ph
                cmpa    #5
                bcs     lp_go
                jsr     bar_show        ; (the bonus on the score, though)
                jmp     lp_end
lp_go:          ldd     vt              ; (the bass line; not
                subd    #MAX_PLAY       ; ... once the view's gone down into
                bls     lp_bs           ; ... the garage: the getaway's; as
                ldx     bg_line         ; ... it goes down, every sound cut,
                beq     lp_g1           ; ... once (the slow updates then
                jsr     bg_stop         ; ... would drag them out); the
                jsr     snd_stop        ; ... getaway's own after)
                bra     lp_g1
lp_bs:          jsr     bass
lp_g1:
                jsr     spies_move
                jsr     doors_tick      ; (doors open: closing in time)
                jsr     emp_check       ; (our floor empty a while: one out)
                PROF    $FA
                jsr     cars_move
                jsr     p_ride          ; (on a roof: with the car)
                jsr     car_absorb      ; (a car moving onto a shot: gone)
                jsr     shots_hit
                jsr     touch           ; (an enemy touching us: dead)
                jsr     g_check         ; (all the red doors, the ground
                                        ; ... floor: the way down opens)
                jsr     view_follow
                jsr     view_move
                jsr     top_spawn       ; (the top floor out of view: its
                                        ; ... enemy, maybe)
                clr     sh_new          ; (the shots off first, before the
                jsr     shots_draw      ; ... scroll and all: each puts back
                jsr     redraw          ; ... what was under it; last, on
                jsr     doors_paint     ; ... top of everything, again)
                PROF    $FD
                jsr     cars_draw
                PROF    $FB
                jsr     spies_draw
                jsr     player_draw
                jsr     van_draw        ; (the garage's van, in view)
                jsr     bar_show        ; (the score, the lives: changed)
                PROF    $FC
                inc     sh_new
                jsr     shots_draw
                clr     scr             ; (the scroll's lines: all redrawn)
lp_end:         ldd     FRC             ; its cycles: to the debug port
                subd    t0
                psha
                ldaa    #$FE
                DBGA
                pula
                DBGA
                tba
                DBGA
                jmp     loop

                if      DEBUG           ; (a test key: debug builds only)
; keys: 1-8 the speed
keys:           ldx     #keytab
ky_b1:          ldaa    0,x
                beq     ky_r
                staa    P1DAT
                ldaa    KBD
                anda    1,x
                beq     ky_hit
                inx
                inx
                inx
                bra     ky_b1
ky_hit:         ldaa    2,x
                staa    spd
ky_r:           ldaa    #$FF
                staa    P1DAT
                rts
keytab:         fcb     $FF-$02,$10,1   ; 1 (column 1, row 4)
                fcb     $FF-$04,$10,2
                fcb     $FF-$08,$10,3
                fcb     $FF-$10,$10,4
                fcb     $FF-$20,$10,6
                fcb     $FF-$40,$10,8
                fcb     $FF-$80,$10,12  ; 7
                fcb     $FF-$01,$20,16  ; 8 (column 0, row 5)
                fcb     0
                endif

                if      DEBUG           ; (a test key: debug builds only)
; key_r: R pressed: the secret doors placed anew (everything drawn again)
key_r:          ldaa    #$FF-$04        ; (column 2, row 2)
                staa    P1DAT
                ldab    KBD
                ldaa    #$FF
                staa    P1DAT
                clra
                bitb    #$04
                bne     kq_f1
                inca
kq_f1:          cmpa    rkey
                beq     kq_r
                staa    rkey
                tsta
                beq     kq_r
                jsr     secrets
                ldaa    #1
                staa    first
kq_r:           rts
                endif

; set_level: the level's enemies (d_tab by lvl, the 6th and on alike):
; level 1 easy (slow shots, seldom, hardly a jump or a crouch); each
; level on a little more
set_level:      ldab    lvl
                cmpb    #6
                bls     sl_f1
                ldab    #6
sl_f1:          decb
                pshb                    ; (enemies' pace: an empty floor's
                ldaa    #6              ; ... 3 s in building 1, 0.2 s less a
                mul                     ; ... building, 2 s from building 6;
                negb                    ; ... a shot one's replacement 2.7-4.8
                addb    #EMPTY_T        ; ... s in building 1, down to 1-3 s
                stab    emp_max         ; ... from 6)
                pulb
                pshb
                ldaa    #5
                sba
                ldab    #10
                mul
                addb    #30
                stab    resp_b
                pulb
                ldaa    #9
                mul
                addd    #d_tab
                std     sp_s
                ldx     sp_s
                ldd     0,x
                std     d_spd
                ldd     2,x
                std     d_fbase
                ldd     4,x
                std     d_jump
                ldaa    6,x
                staa    d_aim
                ldd     7,x
                staa    d_rcr
                stab    d_rjp
                rts
;               shots' speed, wait between shots (base, mask), a dodge's
;               chance (our shot at it: a crouch under a chest shot, a jump
;               over a low one), a crouched aim's (a low shot), its stop to
;               shoot (the warning: it less AIM_HOLD), how near our shot is
;               when it crouches, jumps (just in time at that speed).  The
;               first building: no dodging, no crouching at all
d_tab:          fdb     $0140
                fcb     90, 63, 0, 0, 36, 9, 12
                fdb     $0180
                fcb     75, 63, 64, 40, 32, 11, 14
                fdb     $01C0
                fcb     60, 63, 104, 64, 28, 12, 16
                fdb     $0200
                fcb     50, 31, 144, 88, 24, 14, 18
                fdb     $0240
                fcb     40, 31, 184, 112, 20, 15, 20
                fdb     $0280
                fcb     30, 31, 224, 136, 16, 17, 22

                if      DEBUG           ; (a test key: debug builds only)
; key_l: L pressed: the next level (1-6), its secret doors placed
key_l:          ldaa    #$FF-$10        ; (column 4, row 1)
                staa    P1DAT
                ldab    KBD
                ldaa    #$FF
                staa    P1DAT
                clra
                bitb    #$02
                bne     kl_f1
                inca
kl_f1:          cmpa    lkey
                beq     kl_r
                staa    lkey
                tsta
                beq     kl_r
                ldaa    lvl
                inca
                cmpa    #7
                bcs     kl_f2
                ldaa    #1
kl_f2:          staa    lvl
                jsr     set_level
                jsr     secrets
                ldaa    #1
                staa    first
kl_r:           rts
                endif

; d_bit: door ds_d of floor ds_f: X its floor's red bits (fl_red), A its
; bit
d_bit:          ldx     #fl_red
                ldab    ds_f
                abx
                ldab    ds_d
                ldaa    #1
db_b1:          tstb
                beq     db_r
                asla
                decb
                bra     db_b1
db_r:           rts

; door_set: door ds_d of floor ds_f filled with ds_c ($55 blue, $AA
; orange), open ds_w pixels (0-8: black, from its knob's side) in the
; floor's slot: its door line and its knob line (the knob put back,
; white, where it's shut); then to be painted on the screen (pl_tab)
; ds_open: ds_bm = the masks of door ds_d's ds_w open pixels: from its
; knob's side (a door left of the center shaft: its right; else its left)
ds_open:        clr     ds_bm
                clr     ds_bm+1
                clr     ds_bm+2
                ldab    ds_w
                beq     dso_r
                stab    ds_p+0
                ldaa    ds_f            ; (its left pixel, less its first
                ldab    #8              ; ... byte's: its fill's first, o)
                mul
                addd    #hb_dx
                addb    ds_d
                adca    #0
                std     ds_s
                ldx     ds_s
                ldaa    0,x
                inca
                ldab    ds_b0
                aslb
                aslb
                sba
                staa    ds_o
                ldaa    ds_f            ; (left of the shaft: from o+7 down;
                ldab    #8              ; ... else from o up)
                mul
                addd    #hb_floor
                std     ds_s
                ldx     ds_s
                ldab    #1
                ldaa    6,x
                cmpa    ds_d
                bls     dso_f1
                ldab    #$FF
                ldaa    ds_o
                adda    #7
                staa    ds_o
dso_f1:         stab    ds_st
dso_b1:         ldaa    ds_o            ; (each: its pair's mask, its byte)
                anda    #3
                ldx     #dso_pm
                tab
                abx
                ldaa    0,x
                ldab    ds_o
                lsrb
                lsrb
                ldx     #ds_bm
                abx
                oraa    0,x
                staa    0,x
                ldaa    ds_o
                adda    ds_st
                staa    ds_o
                dec     ds_p
                bne     dso_b1
dso_r:          rts
dso_pm:         fcb     $C0,$30,$0C,$03
door_set:       ldaa    ds_f
                ldab    #8
                mul
                addd    #hb_floor
                std     ds_s
                ldx     ds_s
                ldab    2,x             ; (the floor's door and knob lines)
                aslb
                pshx
                ldx     #hb_pp
                abx
                ldd     0,x
                std     ds_dp
                pulx
                ldab    7,x
                aslb
                pshx
                ldx     #hb_pp
                abx
                ldd     0,x
                std     ds_kp
                pulx
                ldx     4,x             ; (the door: first byte, masks)
                ldab    ds_d
                aslb
                aslb
                abx
                ldab    0,x
                stab    ds_b0
                ldaa    1,x
                staa    ds_m
                ldaa    2,x
                staa    ds_m+1
                ldaa    3,x
                staa    ds_m+2
                jsr     ds_open         ; (the open part's pixels: ds_bm)
                ldaa    ds_f            ; (the places: slot, knob slot,
                ldab    #32             ; ... door line, knob line)
                mul
                addd    #hb_slots
                addb    ds_b0
                adca    #0
                std     ds_s
                addd    #NSLOT*32
                std     ds_k
                ldd     ds_dp
                addb    ds_b0
                adca    #0
                std     ds_dp
                ldd     ds_kp
                addb    ds_b0
                adca    #0
                std     ds_kp
                clr     ds_i
dst_b1:         ldx     #ds_m           ; (each byte: the fill in its mask)
                ldab    ds_i
                abx
                ldaa    0,x
                staa    dp_n
                coma
                ldx     ds_s
                anda    0,x
                staa    dp_r
                ldx     #ds_bm          ; (the fill: not where it's open)
                ldab    ds_i
                abx
                ldaa    0,x
                coma
                anda    dp_n
                staa    dp_n
                ldx     ds_s
                anda    ds_c
                oraa    dp_r
                staa    0,x
                ldx     ds_k
                staa    0,x
                tst     ds_c            ; (closed: the knob, white: where
                beq     dst_f1          ; ... the knob line differs, in the
                ldx     ds_kp           ; ... mask)
                ldaa    0,x
                ldx     ds_dp
                eora    0,x
                tab
                andb    #$55
                aslb
                stab    dp_r
                tab
                andb    #$AA
                lsrb
                orab    dp_r
                stab    dp_r
                oraa    dp_r
                anda    dp_n
                ldx     ds_k
                oraa    0,x
                staa    0,x
dst_f1:         ldx     ds_s
                inx
                stx     ds_s
                ldx     ds_k
                inx
                stx     ds_k
                ldx     ds_dp
                inx
                stx     ds_dp
                ldx     ds_kp
                inx
                stx     ds_kp
                inc     ds_i
                ldaa    ds_i
                cmpa    #3
                beq     dst_e
                jmp     dst_b1
dst_e:
                ldab    pl_n            ; (to paint: floor, first byte)
                cmpb    #6
                bcc     dst_r
                aslb
                ldx     #pl_tab
                abx
                ldaa    ds_f
                staa    0,x
                ldaa    ds_b0
                staa    1,x
                inc     pl_n
dst_r:          rts

; rnd: the next pseudo-random number in D (xorshift 7, 9, 8, as BUMPER
; JUMPER's)
rnd:            ldd     seed
                std     xs_t
                ldaa    xs_t+1
                lsra
                ldab    xs_t
                lsrb
                bcc     rn_f0
                oraa    #$80
rn_f0:          eora    xs_t
                staa    xs_t
                ldab    xs_t+1
                lsrb
                ldab    xs_t+1
                bcc     rn_f1
                eorb    #$80
rn_f1:          stab    xs_t+1
                ldaa    xs_t
                lsra
                eora    xs_t+1
                staa    xs_t+1
                ldaa    xs_t
                eora    xs_t+1
                staa    xs_t
                ldd     xs_t
                std     seed
                rts

                if      DEBUG           ; (a test key: debug builds only)
; key_s: S pressed: enemies a floor 0, 1, 2 (placed anew)
key_s:          ldaa    #$FF-$20        ; (E: column 5, row 0; S walks)
                staa    P1DAT
                ldab    KBD
                ldaa    #$FF
                staa    P1DAT
                clra
                bitb    #$01
                bne     ks_f1
                inca
ks_f1:          cmpa    skey
                beq     ks_r
                staa    skey
                tsta
                beq     ks_r
                clr     top_pend
                bsr     spies_init      ; (the enemies placed anew)
                ldaa    #1
                staa    first           ; (everything drawn again)
ks_r:           rts
                endif

; spies_init: the enemies placed at random, their shots none: each
; view's three floors 1 to 3 of them (none of the views empty), each on
; a floor of the three and a side at random; a narrow floor one at most,
; a wide one two (two records a floor: left, right)
spies_init:     ldx     #spies
si_b0:          clr     S_DIR,x
                clr     S_OK,x
                ldab    #SREC
                abx
                cpx     #spies+NSPY*SREC
                bne     si_b0
                ldx     #shots
si_b1:          clr     H_ON,x
                clr     H_OK,x
                ldab    #HREC
                abx
                cpx     #shots+NPOOL*HREC
                bne     si_b1
                jsr     mix_seed
si_seeded:                              ; (tests may set the seed here)
                ldaa    #2              ; (two records a floor: left, right)
                staa    spf
                clr     sp_l            ; each view's three floors (0-2,
si_g:           jsr     rnd             ; ... 3-5, 6-8, 9-11): 1 to 3
                tab                     ; ... enemies (top bits: 0-3,
                lsrb                    ; ... not 3)
                lsrb
                lsrb
                lsrb
                lsrb
                lsrb
                cmpb    #3
                beq     si_g
                incb
                stab    sp_cnt
                tst     si_top          ; (the top floor none: its view's
                beq     si_p            ; ... two floors, one each at most)
                tst     sp_l
                bne     si_p
                cmpb    #3
                bne     si_p
                dec     sp_cnt
si_p:           jsr     rnd             ; (one: a floor of the three, a
                tab                     ; ... side, both at random)
                lsrb
                lsrb
                lsrb
                lsrb
                lsrb
                lsrb
                cmpb    #3
                beq     si_p
                addb    sp_l
                stab    sp_own          ; (the floor; the top one none, at
                bne     si_p0           ; ... the game's start)
                tst     si_top
                bne     si_p
si_p0:
                ldaa    #2*SREC         ; (its records: left, right)
                mul
                addd    #spies
                std     sp_v
                ldx     sp_v
                ldaa    sp_own          ; (a narrow floor: one at most)
                cmpa    #SIDE_F
                bcc     si_p1
                tst     S_DIR,x
                bne     si_p
                tst     SREC+S_DIR,x
                bne     si_p
si_p1:          jsr     si_bit
                stab    sp_t+1
                ldaa    #SREC           ; (that side free?)
                mul
                addd    sp_v
                std     sp_rec
                ldx     sp_rec
                tst     S_DIR,x
                bne     si_p
                ldaa    sp_l            ; (si_one: floor in sp_l)
                psha
                ldaa    sp_own
                staa    sp_l
                ldab    sp_t+1
                jsr     si_one
                pula
                staa    sp_l
                dec     sp_cnt
                bne     si_p
                ldaa    sp_l            ; (the next three)
                adda    #3
                staa    sp_l
                cmpa    #NFLOORS
                bcc     si_r
                jmp     si_g
si_r:           rts
; top_spawn: the game's start left the top floor empty; once it's out
; of view, its chance of an enemy, as any floor's: none or one, a side
; at random
top_spawn:      tst     top_pend
                beq     ts_r
                tst     sp_cool         ; (another just out: not yet; we
                bne     ts_r            ; ... just back there: not yet)
                tst     safe_t
                beq     ts_go
                tst     safe_fl
                beq     ts_r
ts_go:
                ldd     vt
                subd    #HB_TOP+HB_FLOOR_H
                bcs     ts_r
                clr     top_pend
                jsr     si_bit
                tstb
                beq     ts_r
                jsr     si_bit
                stab    sp_t+1
                ldaa    #SREC
                mul
                addd    #spies
                std     sp_rec
                clr     sp_l
                ldab    sp_t+1
                ldaa    #SPAWN_GAP
                staa    sp_cool
                jmp     si_one
ts_r:           rts

; sp_spawn: enemy sp_rec (its floor, its side) anew, out of a blue door
; of its side's group (one at random, not red): the door opens, it
; stands in it, walking off a way at random; the door closes after
DOOR_T          equ     40              ; (updates a door moves and stays
                                        ; ... open: opening, then shutting)
ENEMY_DIE       equ     15              ; (updates a shot enemy's crouched,
                                        ; ... dying)
SPAWN_GAP       equ     30              ; (updates between enemies coming out)
sp_spawn:       ldd     sp_rec          ; (its number: floor 2f + side)
                subd    #spies
                lsrd
                lsrd
                lsrd
                lsrd
                stab    sp_t+1
                lsrb
                stab    sp_l
                stab    ds_f
                ldab    sp_t+1
                andb    #1
                stab    sp_own
                jsr     si_one
                ldaa    ds_f            ; (its group's doors)
                ldab    #8
                mul
                addd    #hb_floor
                std     sp_s
                ldx     sp_s
                clra
                ldab    6,x
                tst     sp_own
                beq     spn_f1
                ldaa    6,x
                ldab    3,x
                subb    6,x
spn_f1:         staa    ps_lo
                stab    ps_k
spn_b1:         jsr     rnd             ; (one, not red, on its stretch)
                andb    #3
                cmpb    ps_k
                bcc     spn_b1
                addb    ps_lo
                stab    ds_d
                jsr     d_bit
                anda    0,x
                bne     spn_b1
                ldaa    ds_f
                ldab    #8
                mul
                addd    #hb_dx
                addb    ds_d
                adca    #0
                std     sp_s
                ldx     sp_s
                ldaa    0,x
                inca
                ldx     sp_rec
                cmpa    S_XMIN,x
                bcs     spn_b1
                cmpa    S_XMAX,x
                bhi     spn_b1
                ldaa    ds_f            ; (its x: the door's, +1, on its
                ldab    #8              ; ... stretch)
                mul
                addd    #hb_dx
                addb    ds_d
                adca    #0
                std     sp_s
                ldx     sp_s
                ldaa    0,x
                inca
                ldx     sp_rec
                cmpa    S_XMIN,x
                bcc     spn_f2
                ldaa    S_XMIN,x
spn_f2:         cmpa    S_XMAX,x
                bls     spn_f3
                ldaa    S_XMAX,x
spn_f3:         staa    S_X,x
                jsr     si_bit          ; (a way)
                ldaa    #1
                tstb
                beq     spn_f4
                ldaa    #$FF
spn_f4:         ldx     sp_rec
                staa    S_DIR,x
                ldab    ds_f            ; (the red door we came out of: not
                cmpb    p_dfl           ; ... it, gone again, a second on)
                bne     spn_f5
                ldab    ds_d
                cmpb    p_door
                bne     spn_f5
                ldaa    #$FF
                staa    S_POSE,x
                ldaa    #30
                staa    S_WT,x
                rts
spn_f5:         jsr     sib_fix
                ldaa    #SPAWN_GAP      ; (none other out for a while)
                staa    sp_cool
                jmp     door_open

; door_open: door ds_d of floor ds_f opened (black) for DOOR_T updates
; (da_tab; none free: not opened)
door_open:      ldx     #da_tab
dop_b1:         tst     2,x
                beq     dop_f1
                ldab    #DA_REC
                abx
                cpx     #da_tab+4*DA_REC
                bne     dop_b1
                rts                     ; (none free: it's out now)
dop_f1:         ldaa    ds_f
                staa    0,x
                ldaa    ds_d
                staa    1,x
                ldaa    #DOOR_T
                staa    2,x
                ldd     sp_rec          ; (it waits, unseen, till it's open)
                std     3,x
                ldaa    S_DIR,x
                pshx
                ldx     sp_rec
                ldaa    S_DIR,x
                clr     S_DIR,x
                pulx
                staa    5,x
                ldaa    #3              ; (a third open: silent, the bass
                                        ; ... line playing)
                staa    ds_w
cp_1:           ldaa    #TXT_BLUE       ; (cp_*: the colors' bits, swapped
                staa    ds_c            ; ... by the start if need be)
                jmp     door_set

; doors_tick: each open door's time; up: closed (red if it's red, else
; blue)
doors_tick:     ldx     #da_tab
dtk_b1:         tst     2,x
                beq     dtk_nx
                dec     2,x
                stx     dp_l
                ldaa    2,x             ; (its step: by the time left)
                ldab    #6              ; (a third, a half at 8, all at 16:
                cmpa    #DOOR_T-8       ; ... the enemy out then, half a
                beq     dtk_st          ; ... second's warning)
                cmpa    #6
                beq     dtk_st
                ldab    #8
                cmpa    #DOOR_T-16
                beq     dtk_op
                ldab    #3
                cmpa    #4
                beq     dtk_st
                tsta
                bne     dtk_nx
                ldx     dp_l            ; (shut: silent)
                clrb
dtk_st:         stab    ds_w            ; (that width open)
                ldaa    0,x
                staa    ds_f
                ldaa    1,x
                staa    ds_d
                jsr     d_bit           ; (its color: red, or blue)
cp_2:           ldab    #TXT_BLUE
                anda    0,x
                beq     dtk_f1
cp_3:           ldab    #TXT_ORANGE
dtk_f1:         stab    ds_c
                jsr     door_set
                ldx     dp_l
dtk_nx:         ldab    #DA_REC
                abx
                cpx     #da_tab+4*DA_REC
                bne     dtk_b1
                rts
dtk_op:         pshb                    ; (open: its enemy out)
                ldd     3,x
                beq     dtk_o1
                ldaa    5,x
                ldx     3,x
                staa    S_DIR,x
                clr     S_OK,x
                ldx     dp_l
dtk_o1:         pulb
                bra     dtk_st

; emp_check: our floor (on it, not falling) with no enemy alive on it for
; emp_max updates (3 s): one out of a door there (sp_spawn), when another
; may come out at all.  The top floor at a building's start (its enemy
; still to come) spared
EMPTY_T         equ     90
emp_check:      ldaa    p_mode
                cmpa    #1
                bne     ec_z
                tst     p_fall
                bne     ec_z
                ldaa    p_fl
                bne     ec_f0
                tst     top_pend
                bne     ec_z
ec_f0:          ldab    #2*SREC         ; (its two records)
                mul
                addd    #spies
                std     emp_r
                ldx     emp_r
                bsr     ec_live
                bcs     ec_z
                ldab    #SREC
                abx
                bsr     ec_live
                bcs     ec_z
                ldaa    emp_t           ; (empty: a while?)
                cmpa    emp_max
                bcc     ec_go
                inc     emp_t
                rts
ec_go:          tst     emp_max         ; (0: never)
                beq     ec_z
                tst     sp_cool
                bne     ec_r
                tst     safe_t
                bne     ec_r
                ldx     emp_r           ; (the other side's record: out of
                ldaa    plr+S_X         ; ... a door there, not on us; it
                cmpa    #60             ; ... shoots across.  RIDER_X,
                bhi     ec_f1           ; ... defined later: checked at the
                                        ; ... end)
                ldab    #SREC
                abx
ec_f1:          stx     sp_rec
                ldaa    #1
                staa    S_DIR,x
                jsr     sp_spawn
ec_z:           clr     emp_t
ec_r:           rts
; ec_live: carry set if enemy X is alive (there, not gone)
ec_live:        tst     S_DIR,x
                beq     ecl_no
                ldaa    S_POSE,x
                cmpa    #$FF
                beq     ecl_no
                sec
                rts
ecl_no:         clc
                rts

; d_close: door ds_d of floor ds_f shut in steps (a da_tab entry: no
; enemy; none free: at once)
d_close:        ldx     #da_tab
dcl_b1:         tst     2,x
                beq     dcl_f1
                ldab    #DA_REC
                abx
                cpx     #da_tab+4*DA_REC
                bne     dcl_b1
                clr     ds_w            ; (none free: shut now)
                jsr     d_bit
cp_4:           ldab    #TXT_BLUE
                anda    0,x
                beq     dcl_f0
cp_5:           ldab    #TXT_ORANGE
dcl_f0:         stab    ds_c
                jmp     door_set
dcl_f1:         ldaa    ds_f
                staa    0,x
                ldaa    ds_d
                staa    1,x
                ldaa    #7
                staa    2,x
                clr     3,x
                clr     4,x
                rts

; doors_paint: the doors changed (pl_tab) painted on the screen: their
; bytes on their floor's door rows on the view, from the slots; the
; figures on those floors drawn again over them
doors_paint:    tst     pl_n
                bne     dpt_go
                rts
dpt_go:         ldx     #pl_tab
dpt_b1:         stx     dp_l
                ldaa    0,x             ; (the floor's door rows' first)
                staa    ds_f
                ldab    1,x
                stab    ds_b0
                ldab    #8
                mul
                addd    #hb_floor
                std     ds_s
                ldx     ds_s
                ldd     0,x
                std     dp_r
                clr     dp_n            ; (each of its DOOR_LINES rows)
dpt_b2:         ldd     dp_r
                subd    vt
                bmi     dpt_nx
                std     ds_k
                subd    #VIEW
                bcc     dpt_nx
                ldaa    ds_k+1          ; (its line's place)
                adda    #BAR
                ldab    #ROW_BYTES
                mul
                addd    #SCREEN
                addb    ds_b0
                adca    #0
                std     ds_k
                ldaa    ds_f            ; (its slot: the knob line on its
                ldab    dp_n            ; ... row)
                cmpb    #KNOB_ROW
                bne     dpt_f1
                adda    #NSLOT
dpt_f1:         ldab    #32
                mul
                addd    #hb_slots
                addb    ds_b0
                adca    #0
                std     ds_s
                ldx     ds_s
                ldd     0,x
                std     ds_dp
                ldaa    2,x
                ldx     ds_k
                staa    2,x
                ldd     ds_dp
                std     0,x
dpt_nx:         ldd     dp_r
                addd    #1
                std     dp_r
                inc     dp_n
                ldaa    dp_n
                cmpa    #DOOR_LINES
                bne     dpt_b2
                ldaa    ds_f            ; (its figures: drawn again)
                ldab    #2*SREC
                mul
                addd    #spies
                std     ds_s
                ldx     ds_s
                ldaa    #$FE
                staa    S_OP,x
                staa    SREC+S_OP,x
                ldaa    p_mode
                beq     dpt_f2
                ldaa    p_fl
                cmpa    ds_f
                bne     dpt_f2
                inc     p_force
dpt_f2:         ldx     dp_l
                inx
                inx
                dec     pl_n
                beq     dpt_r
                jmp     dpt_b1
dpt_r:          rts

; mix_seed: the free-running counter mixed into the random numbers (a
; new roll depends on just when it's made; reading FRC is safe: only a
; write disturbs it)
mix_seed:       ldd     FRC
                eora    seed
                eorb    seed+1
                bne     ms_f1           ; (never 0: xorshift would stay 0)
                tsta
                bne     ms_f1
                incb
ms_f1:          std     seed
                rts

; si_bit: B = 0 or 1 at random (a top bit)
si_bit:         jsr     rnd
                clrb
                asla
                rolb
                rts
; si_one: B = side (0 left, 1 right): enemy sp_rec on floor sp_l
si_one:         stab    sp_t
                ldaa    sp_l            ; (its stretch)
                ldab    #4
                mul
                addd    #hb_walk
                std     sp_s
                ldx     sp_s
                tst     sp_t
                beq     so_f1
                inx
                inx
so_f1:          ldaa    0,x
                ldab    1,x
                ldx     sp_rec
                staa    S_XMIN,x
                stab    S_XMAX,x
                staa    S_X,x
                ldaa    sp_l            ; (its top row)
                ldab    #HB_FLOOR_H
                mul
                addd    #HB_TOP+SPY_ROW
                std     S_ROW,x
                ldaa    #1
                staa    S_DIR,x
                clr     S_POSE,x
                clr     S_JT,x
                clr     S_DT,x
                clr     S_OK,x
                jsr     rnd
                ldx     sp_rec
                andb    #63
                addb    d_aim
                incb
                stab    S_FT,x
                ldaa    #50
                staa    S_WT,x
                ldaa    S_XMAX,x        ; (anywhere on its stretch, either
                suba    S_XMIN,x        ; ... way: not all in step)
                staa    sp_t
so_b2:          jsr     rnd
                anda    #31
                cmpa    sp_t
                bhi     so_b2
                ldx     sp_rec
                adda    S_XMIN,x
                staa    S_X,x
                bsr     si_bit
                ldaa    #1
                tstb
                beq     so_f2
                ldaa    #$FF
so_f2:          ldx     sp_rec
                staa    S_DIR,x
                jmp     sib_fix

; sib_fix: enemy sp_rec and the one on the other side of its floor: the
; same way, near the same place on their stretches (in step, like ducks
; in a gallery): it turns the other way
sib_fix:        ldd     sp_rec          ; (the other: its record's pair)
                subd    #spies
                eorb    #SREC
                addd    #spies
                std     sp_s
                ldx     sp_s
                tst     S_DIR,x
                beq     sbf_r
                ldaa    S_POSE,x
                cmpa    #$FF
                beq     sbf_r
                ldaa    S_X,x           ; (its place on its stretch)
                suba    S_XMIN,x
                staa    sp_t
                ldab    S_DIR,x
                ldx     sp_rec
                cmpb    S_DIR,x
                bne     sbf_r
                ldaa    S_X,x           ; (ours, less its: within 5?)
                suba    S_XMIN,x
                suba    sp_t
                bpl     sbf_f1
                nega
sbf_f1:         cmpa    #6
                bcc     sbf_r
                neg     S_DIR,x
sbf_r:          rts

; spies_move: each enemy: a jump or a duck under way, or now and then
; begun; else a pixel along its stretch every second update (turning at
; its ends); its pose; and it fires when its time comes (a shot free)
JUMP_T          equ     20              ; (updates of a jump: up 12 lines (a
JUMP_H          equ     12              ; ... figure's top then the doors' top:
                                        ; ... its drawing's limit), quickly, and
                                        ; ... a hang there: clear of a low shot
                                        ; ... (10 up) 11 updates of its 20)
AIM_HOLD        equ     10              ; (updates it stays after it fires)
spies_move:     tst     safe_t          ; (our floor free of enemies a while)
                beq     smv_s0
                dec     safe_t
smv_s0:         tst     sp_cool         ; (one out lately: none other yet)
                beq     smv_c0
                dec     sp_cool
smv_c0:         clr     us_shots        ; (any of our shots flying?)
                ldx     #shots
smv_c1:         tst     H_ON,x
                beq     smv_c2
                ldaa    H_OWN,x
                cmpa    #$FF
                bne     smv_c2
                inc     us_shots
                bra     smv_c3
smv_c2:         ldab    #HREC
                abx
                cpx     #shots+NPOOL*HREC
                bne     smv_c1
smv_c3:         jsr     sp_range        ; (only those near the view)
                ldd     #$4000          ; (our row: an enemy on our floor
                ldab    p_mode          ; ... is within half a floor of it;
                cmpb    #3              ; ... in a car, the rider's; inside
                bcc     smv_r0          ; ... a door, or getting away, none)
                ldd     plr+S_ROW
                tst     p_mode
                bne     smv_r0
                ldx     p_car
                ldd     0,x
                addd    #CAR_H-2-32     ; (RIDER_R0, defined later)
smv_r0:         std     p_ref
                ldx     sp_first
                cpx     sp_last
                bne     smv_b1
                jmp     shots_move
smv_b1:         stx     sp_rec
                tst     S_DIR,x
                beq     smv_skip
                ldaa    S_POSE,x        ; (gone: hit: taken off, its wait,
                cmpa    #$FF            ; ... then another comes out of a
                bne     smv_al          ; ... blue door there)
                tst     S_OK,x
                bne     smv_skip
                dec     S_WT,x
                bne     smv_skip
                tst     sp_cool         ; (another just out: a while yet)
                beq     smv_sb
                jsr     rnd
                ldx     sp_rec
                anda    #15
                inca
                staa    S_WT,x
                bra     smv_skip
smv_sb:         jsr     sp_spawn
                bra     smv_skip
smv_al:
                jsr     sp_near         ; (its floor on the view, near it)
                bcc     smv_f0
smv_skip:       jmp     smv_nx
smv_f0:         ldx     sp_rec
                ldaa    S_DT,x          ; (dying: a moment crouched, then
                bpl     smv_lv          ; ... gone: in a while maybe another
                deca                    ; ... out of a door there)
                staa    S_DT,x
                cmpa    #$80
                bne     smv_dg
                ldaa    #$FF
                staa    S_POSE,x
                clr     S_DT,x
                jsr     rnd
                ldx     sp_rec
                andb    #63             ; (1-3 s and up, by the building:
                addb    resp_b          ; ... floors not left empty)
                stab    S_WT,x
smv_dg:         jmp     smv_nx
smv_lv:         ldd     p_ref           ; (not on our floor: it patrols, no
                subd    S_ROW,x         ; ... more: no shots, no jump, no
                addd    #HB_FLOOR_H/2-1 ; ... duck; its count held short of
                bmi     sm_off          ; ... its aim, a jump under way done)
                subd    #HB_FLOOR_H-1
                bcs     sm_onf
sm_off:         tst     S_JT,x
                beq     smo_f1
                dec     S_JT,x
smo_f1:         clr     S_DT,x
                ldaa    d_aim
                inca
                cmpa    S_FT,x
                bcc     smo_f2
                dec     S_FT,x
                jmp     smv_walk
smo_f2:         staa    S_FT,x
                jmp     smv_walk
sm_onf:         ldaa    p_fall          ; (we're dead: it stands still, over
                cmpa    #2              ; ... us maybe, till we're back)
                bne     sm_on
                jmp     smv_nx
sm_on:          tst     S_JT,x          ; (jumping: on with it; its aim waits
                beq     sm_nj           ; ... till it's down)
                dec     S_JT,x
                ldaa    S_FT,x
                cmpa    d_aim
                bls     sm_wk0
                dec     S_FT,x
sm_wk0:         jmp     smv_walk
sm_nj:          ldaa    S_FT,x          ; aiming: stopped, gun out (the last
                cmpa    d_aim           ; ... d_aim updates of the count)
                bhi     sm_norm
                bne     sm_a1
                ldab    plr+S_X         ; (begun: turned toward us: in an
                ldaa    #1              ; ... elevator, x is the rider's)
                cmpb    S_X,x
                bhi     sm_a0
                ldaa    #$FF
sm_a0:          staa    S_DIR,x
                jsr     sp_burst        ; (its burst: 1 to 3 shots)
                jsr     rnd             ; (crouched for it, by the level's
                ldx     sp_rec          ; ... chance: a low shot)
                cmpa    d_duck
                bcc     sm_a1
                ldaa    S_FT,x
                inca
                staa    S_DT,x
sm_a1:          tst     S_DT,x          ; (aiming, standing: our shot coming
                bne     sm_a1c          ; ... at it, it may dodge still: a
                jsr     sm_dodge        ; ... crouch (the aim goes on, low),
                ldx     sp_rec          ; ... a jump (the aim waits for it))
                tst     S_JT,x
                beq     sm_a1c
                bra     smv_pose
sm_a1c:         tst     S_DT,x          ; (crouching: it stays down through
                beq     sm_a2           ; ... the aim)
                ldaa    S_FT,x
                inca
                cmpa    S_DT,x
                bls     sm_a1b
                staa    S_DT,x
sm_a1b:         dec     S_DT,x
sm_a2:          dec     S_FT,x          ; (the shot: AIM_HOLD updates
                ldaa    S_FT,x          ; ... before the aim's end)
                cmpa    #AIM_HOLD
                bne     sm_a3
                jsr     fire
                jsr     sp_bnext        ; (more of its burst: again soon)
                ldx     sp_rec
sm_a3:          tst     S_FT,x          ; (done: the next time, the level's
                bne     sm_a4           ; ... wait and an aim)
                jsr     rnd
                andb    d_fmask
                addb    d_fbase
                addb    d_aim
                ldx     sp_rec
                stab    S_FT,x
sm_a4:          bra     smv_pose
sm_norm:        dec     S_FT,x
smv_f1:         tst     S_DT,x
                beq     smv_f2
                dec     S_DT,x
                bra     smv_pose
smv_f2:         jsr     sm_dodge        ; (our shot coming at it: maybe a
                bcs     smv_pose        ; ... dodge, by the level)
smv_walk:       ldaa    sp_rec+1        ; (a pixel every second update, the
                lsra                    ; ... enemies taking turns: by the
                lsra                    ; ... record's parity, SREC 16)
                lsra
                lsra
                eora    tick
                anda    #1
                bne     smv_pose
                ldaa    S_X,x
                adda    S_DIR,x
                cmpa    S_XMIN,x
                bcs     smv_turn
                cmpa    S_XMAX,x
                bhi     smv_turn
                staa    S_X,x
                bra     smv_pose
smv_turn:       neg     S_DIR,x
smv_pose:       tst     S_JT,x          ; (aiming, not jumping: shooting,
                bne     smv_p0          ; ... standing 3 or crouching 5, +1
                ldaa    S_FT,x          ; ... facing left)
                cmpa    d_aim
                bhi     smv_p0
                ldaa    #3
                tst     S_DT,x
                beq     smv_pa
                ldaa    #5
smv_pa:         tst     S_DIR,x
                bpl     smv_p2
                inca
                bra     smv_p2
smv_p0:         ldaa    #2              ; (ducking 2; else walking 0, 1 by
                tst     S_DT,x          ; ... its x; facing left, +7)
                bne     smv_pl
                ldaa    S_X,x
                lsra
                lsra
                anda    #1
smv_pl:         tst     S_DIR,x
                bpl     smv_p2
                adda    #7
smv_p2:         staa    S_POSE,x
smv_nx:         ldx     sp_rec
                ldab    #SREC
                abx
                cpx     sp_last
                beq     smv_r
                jmp     smv_b1
smv_r:          bsr     sp_apart
                jmp     shots_move

; sp_apart: the hall's floors (under the center shaft: both a floor's
; enemies walk all of it): two come within 12 pixels, they turn, each
; away from the other (a figure's third byte, drawn on the pattern, would
; wipe the other's pixels; and they don't walk through each other)
sp_apart:       ldx     #spies+2*SREC*(SIDE_F+1)
spa_b1:         tst     S_DIR,x
                beq     spa_nx
                tst     SREC+S_DIR,x
                beq     spa_nx
                ldaa    S_POSE,x
                cmpa    #$FF
                beq     spa_nx
                ldaa    SREC+S_POSE,x
                cmpa    #$FF
                beq     spa_nx
                ldab    #1              ; (this one right of the other: it
                ldaa    S_X,x           ; ... right, the other left)
                suba    SREC+S_X,x
                bcc     spa_f1
                nega
                negb
spa_f1:         cmpa    #12
                bcc     spa_nx
                stab    S_DIR,x
                negb
                stab    SREC+S_DIR,x
spa_nx:         ldab    #2*SREC
                abx
                cpx     #spies+2*SREC*NFLOORS
                bne     spa_b1
                rts

; sp_burst: enemy sp_rec's aim begun: its burst, 0-2 shots after the
; first, at random (as ours: three in flight at most, fire's rule)
SHOT_GAP        equ     6               ; (updates between a burst's shots:
                                        ; ... AIM_HOLD + it within d_aim)
sp_burst:       jsr     rnd
                lsra
                lsra
                lsra
                lsra
                lsra
                lsra
                cmpa    #3
                beq     sp_burst
                psha
                bsr     sp_bx
                pula
                staa    0,x
                rts
; sp_bx: X = enemy sp_rec's burst count (sp_bur)
sp_bx:          ldd     sp_rec
                subd    #spies
                lsrd
                lsrd
                lsrd
                lsrd
                addd    #sp_bur
                std     sp_s
                ldx     sp_s
                rts
; sp_bnext: a shot of enemy sp_rec's burst fired: more to come, its
; count to the shot set back SHOT_GAP; but crouched, that was the last
; (low shots are jumped, and a jump clears only one: a low burst would
; be no dodging; its next aim sets the count anew)
sp_bnext:       bsr     sp_bx
                tst     0,x
                beq     sbn_r
                dec     0,x
                ldx     sp_rec
                tst     S_DT,x
                bne     sbn_r
                ldaa    #AIM_HOLD+SHOT_GAP
                staa    S_FT,x
sbn_r:          rts

; sm_dodge: enemy sp_rec walking: one of our shots on its floor coming
; at it, just near enough (a chest shot: d_rcr pixels, a low one:
; d_rjp): once a shot, by the level's chance (d_jump), it crouches under
; it or jumps over it.  Carry set if it did
sm_dodge:       tst     d_jump          ; (the first building, or none of
                beq     dg_nn           ; ... ours flying: no)
                tst     us_shots
                bne     dg_go
dg_nn:          clc
                rts
dg_go:          ldx     #shots
dg_b1:          stx     sp_s
                tst     H_ON,x
                beq     dg_nx
                ldaa    H_OWN,x
                cmpa    #$FF
                bne     dg_nx
                ldd     H_ROW,x         ; (its height on it: chest, low)
                ldx     sp_rec
                subd    S_ROW,x
                tsta
                bne     dg_nx
                cmpb    #SHOT_ROW
                beq     dg_k1
                cmpb    #SHOT_ROWD
                bne     dg_nx
                ldab    d_rjp
                bra     dg_k2
dg_k1:          ldab    d_rcr
dg_k2:          stab    sp_t            ; (how near: the time it needs)
                ldx     sp_s            ; (coming at it: how far)
                ldaa    H_X,x
                staa    sk_l
                tst     H_DIR,x
                bmi     dg_lt
                ldx     sp_rec          ; (going right: its x less the shot's)
                ldaa    S_X,x
                suba    sk_l
                bra     dg_d
dg_lt:          ldx     sp_rec          ; (going left: the shot's less its
                suba    S_X,x           ; ... right end)
                bcs     dg_nx
                suba    #8
dg_d:           bcs     dg_nx           ; (past it, or going away)
                cmpa    sp_t
                bhi     dg_nx
                ldd     sp_s            ; (this shot: once)
                cmpb    S_WT,x
                beq     dg_nx
                stab    S_WT,x
                jsr     rnd
                ldx     sp_rec
                cmpa    d_jump
                bcc     dg_nx
                ldx     sp_s
                ldab    H_ROW+1,x
                ldx     sp_rec
                subb    S_ROW+1,x
                cmpb    #SHOT_ROW
                bne     dg_jp
                ldaa    #12             ; (a chest shot: down under it)
                staa    S_DT,x
                sec
                rts
dg_jp:          ldaa    #JUMP_T         ; (a low one: up over it)
                staa    S_JT,x
                sec
                rts
dg_nx:          ldx     sp_s
                ldab    #HREC
                abx
                cpx     #shots+NPOOL*HREC
                beq     dg_no
                jmp     dg_b1
dg_no:          ldx     sp_rec          ; (X its record again: the walk and
                clc                     ; ... the pose after write through
                rts                     ; ... it; was the shots' end: the
                                        ; ... floors' door slots after them)

; fire: enemy sp_rec fires, if one of its three shots is free: from its
; front, at its chest, its way
fire:           ldd     sp_rec          ; (its number: / SREC, 16)
                subd    #spies
                lsrd
                lsrd
                lsrd
                lsrd
                stab    sp_own
                clr     sp_cnt          ; its shots flying, a free one
                clra
                clrb
                std     sp_s
                ldx     #shots
fr_b1:          tst     H_ON,x
                bne     fr_f0
                tst     sp_s            ; (free: the first)
                bne     fr_nx
                stx     sp_s
                bra     fr_nx
fr_x:           rts                     ; (no shot)
fr_f0:          ldab    H_OWN,x
                cmpb    sp_own
                bne     fr_nx
                inc     sp_cnt
fr_nx:          ldab    #HREC
                abx
                cpx     #shots+NPOOL*HREC
                bne     fr_b1
                ldaa    sp_cnt          ; (three flying: no more)
                cmpa    #NSHOT
                bcc     fr_x
                ldx     sp_s            ; (none free)
                beq     fr_x
fr_go:
                ldx     sp_rec          ; (its floor: the shot's range, the
                ldd     S_ROW,x         ; ... building's sides: across the
                subd    #HB_TOP+SPY_ROW ; ... floor, over an empty shaft)
                clr     sp_cnt
fr_fl:          subd    #HB_FLOOR_H
                bcs     fr_fl1
                inc     sp_cnt
                bra     fr_fl
fr_fl1:         ldab    sp_cnt
                aslb
                ldx     #hb_span
                abx
                ldd     0,x
                std     sp_t
                ldx     sp_rec
                ldaa    S_X,x           ; (from its front: none if that's
                ldab    S_DIR,x         ; ... past its stretch's end)
                bmi     fr_f1
                adda    #8
                cmpa    sp_t+1
                bhi     fr_no
                bra     fr_f2
fr_f1:          suba    #4
                bcs     fr_no
                cmpa    sp_t
                bcs     fr_no
fr_f2:          psha
                ldd     S_ROW,x         ; (at its chest: standing, or low,
                addd    #SHOT_ROW       ; ... crouching)
                std     sp_d
                ldaa    S_POSE,x
                jsr     pose_low
                bcc     fr_f3
                ldd     sp_d
                addd    #SHOT_ROWD-SHOT_ROW
                std     sp_d
fr_f3:
                ldaa    S_DIR,x
                ldx     sp_s
                staa    H_DIR,x
                pula
                staa    H_X,x
                clr     H_XF,x
                ldd     sp_d
                std     H_ROW,x
                ldd     sp_t
                staa    H_MIN,x
                stab    H_MAX,x
                ldaa    #1
                staa    H_ON,x
                ldaa    sp_own
                staa    H_OWN,x
                ldx     #s_esht         ; (its sound)
                ldaa    #2
                jmp     snd_play
fr_no:          rts

; shots_hit: each shot against what it can hit: ours (H_OWN $FF) an
; enemy (gone), theirs us (counted, for now): over its figure (fig_box:
; its pixels and its rows by its pose and jump), its 4 pixels and 2
; rows.  Nothing else stops a shot (cars, the others: through them; the
; far wall).  After the cars move (ours may come onto one)
CABLE           equ     $03             ; (a shaft's cable: its 8th pixel,
                                        ; ... the last of its second byte)
RIDER_X         equ     SHAFT_PX+4      ; (our pixels in the car, our rows)
RIDER_R0        equ     CAR_H-2-32
shots_hit:      ldx     #shots
sht_b1:         stx     h_rec
                tst     H_ON,x
                beq     sht_nx
                ldab    H_OWN,x
                cmpb    #$FF
                beq     sht_ours
                bsr     us_box          ; theirs: us?
                bcs     sht_nx
                jsr     box_hit
                bcc     sht_nx
                ldx     h_rec
                clr     H_ON,x
                jsr     p_die
                bra     sht_nx
sht_ours:       ldx     sp_first        ; ours: an enemy near the view?
                cpx     sp_last
                beq     sht_nx
sht_b2:         stx     sp_rec
                tst     S_DIR,x
                beq     sht_n2
                tst     S_OK,x
                beq     sht_n2
                tst     S_DT,x          ; (dying: shots go by)
                bmi     sht_n2
                ldaa    S_POSE,x
                cmpa    #$FF
                beq     sht_n2
                bsr     fig_box
                jsr     box_hit
                bcc     sht_n2
                ldx     #s_hit          ; (its sound; an extra life's over it)
                ldaa    #5
                jsr     snd_play
                ldx     #p100           ; (hit: 100; it falls on its back
                jsr     add_pts         ; ... a moment (pose 10: edie_art),
                ldx     sp_rec          ; ... then it's gone; the shot too)
                ldaa    #10
                staa    S_POSE,x
                ldaa    S_X,x           ; (falling, a pixel or three left: its
                anda    #$FC            ; ... art at shift 0 only)
                staa    S_X,x
                ldaa    #$80+ENEMY_DIE
                staa    S_DT,x
                clr     S_JT,x
                ldx     h_rec
                clr     H_ON,x
                bra     sht_nx
sht_n2:         ldx     sp_rec
                ldab    #SREC
                abx
                cpx     sp_last
                bne     sht_b2
sht_nx:         ldx     h_rec
                ldab    #HREC
                abx
                cpx     #shots+NPOOL*HREC
                beq     sht_r
                jmp     sht_b1
sht_r:          rts
; us_box: our figure's box (fb_x, fb_top, fb_bot): in the car, its
; rider's (carry set if we're not there: never so); on a floor, ours
us_box:         ldaa    p_mode          ; (inside a door, or getting away:
                cmpa    #3              ; ... nowhere a shot goes)
                bcs     ub_f0
                ldd     #$7000
                std     fb_top
                std     fb_bot
                clc
                rts
ub_f0:          tsta
                bne     ub_floor
                ldaa    plr+S_X         ; (in the car: x is the rider's)
                staa    fb_x
                ldx     p_car
                ldd     0,x
                addd    #RIDER_R0
                std     fb_top
                addd    #31
                std     fb_bot
                clc
                rts
ub_floor:       ldx     #plr
                stx     sp_rec
; fig_box: figure sp_rec's box: fb_x its pixels (8), fb_top .. fb_bot its
; rows (its jump's height off; crouching: its top 12 lower)
fig_box:        ldx     sp_rec
                ldab    S_JT,x
                ldx     #jumptab
                abx
                ldab    0,x
                clra
                std     fb_bot          ; (scratch: the jump)
                ldx     sp_rec
                ldaa    S_X,x
                staa    fb_x
                ldd     S_ROW,x
                subd    fb_bot
                std     fb_top
                addd    #31
                std     fb_bot
                ldaa    S_POSE,x        ; (crouching: 2, 5, 6, 9)
                bsr     pose_low
                bcc     fbx_r
                ldd     fb_top
                addd    #12
                std     fb_top
fbx_r:          clc
                rts

; pose_low: carry set if pose A is a crouch (2, 5, 6, 9)
pose_low:       cmpa    #2
                beq     pl_yes
                cmpa    #5
                beq     pl_yes
                cmpa    #6
                beq     pl_yes
                cmpa    #9
                beq     pl_yes
                clc
                rts
pl_yes:         sec
                rts
; box_hit: shot h_rec over the box: carry set (its x .. x+3 on fb_x ..
; +7, its row .. row+1 on fb_top .. fb_bot)
box_hit:        ldx     h_rec
                ldaa    H_X,x
                adda    #3
                cmpa    fb_x
                bcs     bh_no
                ldaa    fb_x
                adda    #7
                cmpa    H_X,x
                bcs     bh_no
                ldd     H_ROW,x
                addd    #1
                subd    fb_top
                bcs     bh_no
                ldd     fb_bot
                subd    H_ROW,x
                bcs     bh_no
                sec
                rts
bh_no:          clc
                rts

; bar_show: the score and the lives in reserve in the bar, when they've
; changed
bar_show:       tst     st_d
                beq     bs_r
                clr     st_d
                ldd     score           ; (past the best: the best now)
                subd    hi
                bcs     bs_f0
                bne     bs_hi
                ldaa    score+2
                cmpa    hi+2
                bls     bs_f0
bs_hi:          ldd     score
                std     hi
                ldaa    score+2
                staa    hi+2
bs_f0:          ldaa    #TXT_WHITE
                staa    txt_col
                ldx     #TXT_AT(9,1)
                ldaa    #3
                staa    tx_n
                ldd     #score
                jsr     txt_bcd
                ldx     #TXT_AT(9,10)
                ldaa    #3
                staa    tx_n
                ldd     #hi
                jsr     txt_bcd
                ldaa    lvl             ; (the building: two digits)
                ldab    #'0'-1
bs_b1:          incb
                suba    #10
                bcc     bs_b1
                adda    #'0'+10
                psha
                tba
                ldx     #TXT_AT(9,21)
                jsr     txt_char
                pula
                jsr     txt_char
                ldx     #TXT_AT(9,28)
                ldaa    lives
                cmpa    #9
                bls     bs_f1
                ldaa    #9
bs_f1:          adda    #'0'
                jmp     txt_char
bs_r:           rts

; add_pts: X = points (3 BCD bytes): on the score; past the next extra
; life's (10,000, then every 5,000): a life more, with a chime
add_pts:        ldaa    score+2
                adda    2,x
                daa
                staa    score+2
                ldaa    score+1
                adca    1,x
                daa
                staa    score+1
                ldaa    score
                adca    0,x
                daa
                staa    score
                inc     st_d
                ldaa    score           ; (past the next life's?)
                cmpa    next_l
                bhi     ap_life
                bcs     ap_r
                ldaa    score+1
                cmpa    next_l+1
                bhi     ap_life
                bcs     ap_r
                ldaa    score+2
                cmpa    next_l+2
                bcs     ap_r
ap_life:        inc     lives
                ldaa    next_l+1        ; (the next: 5,000 on)
                adda    #$50
                daa
                staa    next_l+1
                ldaa    next_l
                adca    #0
                daa
                staa    next_l
                ldx     #s_life
                ldaa    #7
                jmp     snd_play
ap_r:           rts
p100:           fcb     $00,$01,$00
p500:           fcb     $00,$05,$00
s_life:         fcb     3, SND_TONE
                fdb     679, 0
                fcb     3, SND_TONE
                fdb     571, 0
                fcb     3, SND_TONE
                fdb     453, 0
                fcb     6, SND_TONE
                fdb     340, 0
                fcb     0

; new_game0: a game's start: the score 0, the next life at 10,000, two
; lives in reserve
new_game0:      clr     score
                clr     score+1
                clr     score+2
                ldd     #$0100
                std     next_l
                clr     next_l+2
                ldaa    #2
                staa    lives
                ldaa    #1
                staa    st_d
                rts

; shots_move: each shot its way by the level's speed (d_spd, 8.8);
; past its range (the building's sides): gone
shots_move:     ldx     #shots
shm_b1:         tst     H_ON,x
                beq     shm_nx
                ldd     H_X,x
                tst     H_DIR,x
                bmi     shm_l
                addd    d_spd
                bcs     shm_off
                cmpa    H_MAX,x
                bhi     shm_off
                bra     shm_s
shm_l:          subd    d_spd
                bcs     shm_off
                cmpa    H_MIN,x
                bcs     shm_off
shm_s:          std     H_X,x
                bra     shm_nx
shm_off:        clr     H_ON,x
shm_nx:         ldab    #HREC
                abx
                cpx     #shots+NPOOL*HREC
                bne     shm_b1
                rts

; car_absorb: each car that moved: the rows its leading edge swept (under
; it going down, over it going up); an enemy's shot there, in its shaft,
; is taken in: gone.  (A shot coming at a car from the side isn't swept:
; it goes on, to its rider if there's one.)  A car moved more than 8 lines
; (made anew) only noted.  The bands first (none moved: done), then the
; shots once
car_absorb:     clr     ca_m
                ldx     #cars
                clr     ca_i
cab_b1:         stx     ca_c
                ldab    ca_i            ; (its before; its band: lo, hi, x)
                ldx     #ca_oy
                abx
                stx     ca_p
                ldx     ca_c
                ldd     0,x
                ldx     ca_p
                subd    0,x
                beq     cab_no
                bmi     cab_up
                tsta                    ; (down: under its old bottom to
                bne     cab_no          ; ... under its new)
                cmpb    #8
                bhi     cab_no
                ldd     0,x
                addd    #CAR_H
                std     6,x
                ldx     ca_c
                ldd     0,x
                addd    #CAR_H
                bra     cab_hi
cab_up:         cmpa    #$FF            ; (up: its new top to its old)
                bne     cab_no
                cmpb    #-8
                bcs     cab_no
                ldd     0,x
                std     12,x            ; (hi, for now: lo first below)
                ldx     ca_c
                ldd     0,x
                ldx     ca_p
                std     6,x
                ldd     12,x
cab_hi:         ldx     ca_p
                std     12,x
                inc     ca_m
                bra     cab_nx
cab_no:         ldx     ca_p            ; (none: hi 0)
                clr     12,x
                clr     13,x
cab_nx:         ldx     ca_c            ; (noted: before, next time)
                ldd     0,x
                ldx     ca_p
                std     0,x
                inc     ca_i
                inc     ca_i
                ldx     ca_c
                ldab    #CREC
                abx
                cpx     #cars+NCAR*CREC
                bne     cab_b1
                tst     ca_m
                beq     cab_r
                ldx     #shots          ; (the enemies' shots in a band)
cab_b2:         tst     H_ON,x
                beq     cab_n2
                ldaa    H_OWN,x
                inca
                beq     cab_n2
                stx     ca_c
                clr     ca_i
cab_b3:         ldab    ca_i            ; (each car's band)
                ldx     #ca_oy
                abx
                stx     ca_p
                ldd     12,x            ; (none)
                beq     cab_n3
                ldx     ca_c            ; (its rows in it)
                ldd     H_ROW,x
                ldx     ca_p
                subd    12,x
                bcc     cab_n3
                ldx     ca_c
                ldd     H_ROW,x
                addd    #1
                ldx     ca_p
                subd    6,x
                bcs     cab_n3
                ldaa    ca_i            ; (its pixels in the shaft's inside:
                ldab    #CREC/2         ; ... the car's record (the index
                mul                     ; ... counts by 2), its shaft)
                ldx     #cars
                abx
                ldab    9,x
                aslb
                aslb
                ldx     ca_c
                ldaa    H_X,x
                adda    #2
                sba
                bcs     cab_n3
                cmpa    #17
                bcc     cab_n3
                clr     H_ON,x
                bra     cab_n4
cab_n3:         inc     ca_i
                inc     ca_i
                ldaa    ca_i
                cmpa    #2*NCAR
                bne     cab_b3
cab_n4:         ldx     ca_c
cab_n2:         ldab    #HREC
                abx
                cpx     #shots+NPOOL*HREC
                bne     cab_b2
cab_r:          rts

; sp_near: enemy sp_rec: carry clear if its floor's rows are on the view
; (or within a floor of it)
sp_near:        ldx     sp_rec
                ldd     S_ROW,x
                addd    #HB_FLOOR_H
                subd    vt
                bcs     spn_no          ; (above the view)
                subd    #VIEW+2*HB_FLOOR_H
                bcc     spn_no          ; (below it)
                clc
                rts
spn_no:         sec
                rts

; spies_draw: each enemy drawn where it is now (spy_draw)
spies_draw:     ldd     #spy_art        ; (their art; never in a car)
                std     sp_artb
                clr     sp_incar
                ldx     sp_first        ; (the range: spies_move's)
                cpx     sp_last
                bne     sd_b1
                rts
sd_b1:          stx     sp_rec
                tst     S_DIR,x
                beq     sd_nx
                tst     S_OK,x          ; (drawn: always looked at; else
                bne     sd_go           ; ... only near the view)
                bsr     sp_near
                bcs     sd_nx
sd_go:          clr     sp_drew
                ldx     sp_rec          ; (dying: flat on its back, pose 10
                ldd     #spy_art        ; ... of art that's edie_art)
                tst     S_DT,x
                bpl     sd_f1
                ldd     #edie_art-10*384
sd_f1:          std     sp_artb
                bsr     spy_draw
                tst     sp_drew         ; (drawn next to us: us again)
                beq     sd_nx
                jsr     near_us
                bcc     sd_nx
                inc     p_force
sd_nx:          ldx     sp_rec
                ldab    #SREC
                abx
                cpx     sp_last
                bne     sd_b1
                rts

; sp_range: sp_first .. sp_last: the records of the enemies on the floors
; from the one above the view to the one below it (spf a floor, in floor
; order)
sp_range:       ldd     vt              ; (the floor at the view's top,
                subd    #HB_TOP+HB_FLOOR_H  ; ... less one; 0 at least)
                bcc     spr_f1
                clra
                clrb
spr_f1:         clr     sp_cnt          ; (rows / floor height)
spr_b1:         subd    #HB_FLOOR_H
                bcs     spr_f2
                inc     sp_cnt
                bra     spr_b1
spr_f2:         ldaa    sp_cnt
                ldab    spf
                mul
                aslb                    ; (records: * SREC, 16)
                rola
                aslb
                rola
                aslb
                rola
                aslb
                rola
                addd    #spies
                std     sp_first
                ldaa    sp_cnt          ; (to: 5 floors on, the last at most:
                adda    #5              ; ... above, 3 shown, below)
                cmpa    #NFLOORS
                bls     spr_f3
                ldaa    #NFLOORS
spr_f3:         ldab    spf
                mul
                aslb
                rola
                aslb
                rola
                aslb
                rola
                aslb
                rola
                addd    #spies
                std     sp_last
                rts

; spy_draw: enemy sp_rec where it is now: its top line sp_nt (its row,
; less its jump's height, less the view's top), its pose, its x.  If
; nothing changed (and no scroll): nothing.  Else the lines of its old
; and new places (on the view), the bytes of both (u0, uw: 3 or 4):
; each line its row's art over the background (its floor's door line),
; or the background alone
spy_draw:       ldx     sp_rec
                ldaa    S_POSE,x        ; (gone: hit: its new place off the
                cmpa    #$FF            ; ... view: its old taken off)
                bne     spd_alive
                ldd     #$4000
                std     sp_nt
                bra     spd_go
spd_alive:
                ldab    S_JT,x          ; (its jump's height)
                ldx     #jumptab
                abx
                ldab    0,x
                clra
                std     sp_t
                ldx     sp_rec
                ldd     S_ROW,x
                subd    sp_t
                subd    vt
                std     sp_nt
                tst     scr             ; (the scroll: drawn anew)
                bne     spd_go
                tst     S_OK,x
                beq     spd_go
                subd    S_OT,x
                bne     spd_go
                ldaa    S_X,x
                cmpa    S_OX,x
                bne     spd_go
                ldaa    S_POSE,x
                cmpa    S_OP,x
                bne     spd_go
                rts
spd_go:         inc     sp_drew         ; (it draws: noted, for neighbors)
                ldaa    S_X,x           ; (its byte now, before)
                lsra
                lsra
                staa    sp_nb
                ldaa    S_OX,x
                lsra
                lsra
                staa    sp_ob
                tst     S_OK,x          ; the old lines it left: their
                bne     sg_f0           ; ... background (each line its own
                jmp     sg_draw         ; ... row's: a scroll may have moved
sg_f0:          ldd     sp_nt           ; ... the building), 3 bytes at ob
                subd    S_OT,x
                bne     sg_f1
                bra     sg_col
sg_f1:          std     sp_v            ; (d: the move on the screen)
                bmi     sg_up
                subd    #SPY_H
                bcc     sg_all
                ldd     S_OT,x          ; (down: ot .. ot+d-1)
                std     sp_t
                addd    sp_v
                bra     sg_rng
sg_up:          addd    #SPY_H
                bmi     sg_all
                ldd     sp_nt           ; (up: nt+32 .. ot+31)
                addd    #SPY_H
                std     sp_t
                ldd     S_OT,x
                addd    #SPY_H
                bra     sg_rng
sg_all:         ldd     S_OT,x          ; (a whole height or more: all)
                std     sp_t
                addd    #SPY_H
sg_rng:         jsr     sg_clip         ; (on the view: lines lo .. hi-1)
                bcs     sg_col
                ldaa    sp_ob
                staa    sp_u0
sg_eb:          jsr     sf_bgline
                inc     sp_l
                ldaa    sp_l
                cmpa    sp_hi
                bcs     sg_eb
sg_col:         ldx     sp_rec          ; the old byte column it left, on the
                ldaa    sp_ob           ; ... lines both old and new
                cmpa    sp_nb
                bne     sg_c0
                jmp     sg_draw
sg_c0:          bcs     sg_c1           ; (old to the left: its first byte;
                adda    #2              ; ... to the right: its last)
sg_c1:          staa    sp_u0
                ldd     S_OT,x          ; (the later top, the earlier end)
                subd    sp_nt
                bmi     sg_c2
                ldd     S_OT,x
                std     sp_t
                ldd     sp_nt
                bra     sg_c3
sg_c2:          ldd     sp_nt
                std     sp_t
                ldd     S_OT,x
sg_c3:          addd    #SPY_H
                jsr     sg_clip
                bcs     sg_draw
                tst     scr             ; (no scroll: its own door line's
                bne     sg_cb           ; ... byte, down the column)
                jsr     sg_door
                ldab    sp_u0
                abx
                ldaa    0,x
                ldab    sp_u0           ; (in the car: its inside's byte)
                jsr     in_car
                psha
                ldaa    sp_l
                adda    #BAR
                ldab    #ROW_BYTES
                mul
                addd    #SCREEN
                addb    sp_u0
                adca    #0
                std     sp_d
                ldx     sp_d
                ldaa    sp_hi
                suba    sp_l
                staa    sp_cnt
                pula
                ldab    #ROW_BYTES
sg_cq:          staa    0,x
                abx
                dec     sp_cnt
                bne     sg_cq
                jsr     sk_line         ; (the knobs' line in it: its own)
                ldd     sk_l
                tsta
                bne     sg_draw
                cmpb    sp_l
                bcs     sg_draw
                cmpb    sp_hi
                bcc     sg_draw
                stab    sp_l
                jsr     sf_bgbyte
                bra     sg_draw
sg_cb:          jsr     sf_bgbyte       ; (a scroll: each line's own row)
                inc     sp_l
                ldaa    sp_l
                cmpa    sp_hi
                bcs     sg_cb
sg_draw:        ldd     sp_nt           ; its lines now, on the view
                std     sp_t
                addd    #SPY_H
                jsr     sg_clip
                bcc     sg_d0
                ldx     sp_rec          ; (none: not drawn)
                clr     S_OK,x
                rts
sg_d0:          jsr     sg_door         ; its door line's 3 bytes at nb
                ldab    sp_nb           ; ... (in the car, where the shaft
                abx                     ; ... is: the car's inside)
                ldaa    0,x
                ldab    sp_nb
                jsr     in_car
                staa    sp_bg
                ldaa    1,x
                ldab    sp_nb
                incb
                jsr     in_car
                staa    sp_bg+1
                ldaa    2,x
                ldab    sp_nb
                addb    #2
                jsr     in_car
                staa    sp_bg+2
                ldx     sp_rec          ; its art: pose, shift
                ldaa    S_POSE,x
                asla
                asla
                ldab    S_X,x
                andb    #3
                aba
                ldab    #96
                mul
                addd    sp_artb
                std     sp_art
                ldab    sp_l            ; (the first line's place in it)
                subb    sp_nt+1
                lsrb                    ; (odd: the second line of a row:
                bcc     sg_d1           ; ... that line alone)
                jsr     sg_one
                inc     sp_l
sg_d1:          ldab    sp_hi           ; (lines left: rows, and a half)
                subb    sp_l
                lsrb
                stab    sp_cnt
                beq     sg_d2
                ldab    sp_l            ; (the first full row's art)
                subb    sp_nt+1
                lsrb
                ldaa    #6
                mul
                addd    sp_art
                subd    #1
                std     sp_s
                ldaa    sp_l            ; (its first line on the screen)
                adda    #BAR
                ldab    #ROW_BYTES
                mul
                addd    #SCREEN
                addb    sp_nb
                adca    #0
                std     sp_d
                ldaa    sp_cnt          ; (past them: the line after)
                asla
                adda    sp_l
                psha
                ldx     sp_d
                sei
                sts     cl_s
                lds     sp_s
sg_b1:          pula                    ; (each byte: mask, art)
                anda    sp_bg
                pulb
                aba
                staa    0,x
                staa    ROW_BYTES,x
                pula
                anda    sp_bg+1
                pulb
                aba
                staa    1,x
                staa    ROW_BYTES+1,x
                pula
                anda    sp_bg+2
                pulb
                aba
                staa    2,x
                staa    ROW_BYTES+2,x
                ldab    #2*ROW_BYTES
                abx
                sts     sg_sp           ; (a moment for the sound's interrupt
                lds     cl_s            ; ... each row, on our own stack: a
                cli                     ; ... figure takes ~1,300 cycles, a
                nop                     ; ... note's edge mustn't wait that
                sei                     ; ... long: it's heard as a rasp)
                lds     sg_sp
                dec     sp_cnt
                bne     sg_b1
                lds     cl_s
                cli
                pula
                staa    sp_l
sg_d2:          ldaa    sp_l            ; (a half row at the end: that line)
                cmpa    sp_hi
                bcc     sg_dk
                jsr     sg_one
sg_dk:          bsr     sg_knob         ; (the knobs' line: over its own)
sg_d3:          ldx     sp_rec          ; (as drawn)
                ldd     sp_nt
                std     S_OT,x
                ldaa    S_X,x
                staa    S_OX,x
                ldaa    S_POSE,x
                staa    S_OP,x
                ldaa    #1
                staa    S_OK,x
                rts

; sk_line: sk_l = figure sp_rec's floor's knobs' line on the view
; (signed; its row KNOB_DY below the figure's top, standing)
sk_line:        ldx     sp_rec
                ldd     S_ROW,x
                addd    #KNOB_DY
                subd    vt
                std     sk_l
                rts

; sg_knob: the figure just drawn (lines max(nt, 0) .. sp_hi-1) over its
; door line's bytes: the knobs' line among them drawn again over its own
; (the knobs)
sg_knob:        bsr     sk_line
                ldd     sk_l
                tsta
                bne     skn_r
                cmpb    sp_hi
                bcc     skn_r
                ldd     sp_nt           ; (at or past the first line drawn)
                bpl     skn_f1
                clra
                clrb
skn_f1:         tsta
                bne     skn_r
                cmpb    sk_l+1
                bhi     skn_r
                ldx     sp_rec          ; (its row's bytes at nb: the bg)
                ldd     S_ROW,x
                addd    #KNOB_DY+hb_rows
                std     sp_s
                ldx     sp_s
                ldab    0,x
                aslb
                ldx     #hb_pp
                abx
                ldd     0,x
                addb    sp_nb
                adca    #0
                std     sp_s
                ldx     sp_s
                ldaa    0,x
                ldab    sp_nb
                bsr     in_car
                staa    sp_bg
                ldaa    1,x
                ldab    sp_nb
                incb
                bsr     in_car
                staa    sp_bg+1
                ldaa    2,x
                ldab    sp_nb
                addb    #2
                bsr     in_car
                staa    sp_bg+2
                ldaa    sk_l+1
                staa    sp_l
                jmp     sg_one
skn_r:          rts

; sg_one: line sp_l alone: its row's art over the door line's bytes
sg_one:         ldab    sp_l
                subb    sp_nt+1
                lsrb
                ldaa    #6
                mul
                addd    sp_art
                std     sp_s
                ldaa    sp_l
                adda    #BAR
                ldab    #ROW_BYTES
                mul
                addd    #SCREEN
                addb    sp_nb
                adca    #0
                std     sp_d
                ldx     sp_s
                ldd     0,x
                anda    sp_bg
                aba
                staa    sp_t
                ldd     2,x
                anda    sp_bg+1
                aba
                staa    sp_t+1
                ldd     4,x
                anda    sp_bg+2
                aba
                ldx     sp_d
                staa    2,x
                ldd     sp_t
                std     0,x
                rts

; in_car: A = a background byte at byte B of a line: for us (sp_incar
; set) where B is in our car's shaft: the car at our floor (1), the
; car's inside's byte instead; the car below us (2), the cable put in
; (X kept)
in_car:         tst     sp_incar
                beq     ic_r
                subb    p_sb
                bcs     ic_r
                cmpb    #4
                bcc     ic_r
                psha
                ldaa    sp_incar
                cmpa    #2
                pula
                beq     ic_cab
                pshx
                ldx     #car_int
                abx
                ldaa    0,x
                pulx
ic_r:           rts
ic_cab:         cmpb    #1
                bne     ic_r
                oraa    #CABLE
                rts

; sg_door: X = enemy sp_rec's door line (its pattern's place)
sg_door:        ldx     sp_rec
                ldd     S_ROW,x
                addd    #hb_rows
                std     sp_s
                ldx     sp_s
                ldab    0,x
                aslb
                ldx     #hb_pp
                abx
                ldx     0,x
                rts

; sg_clip: lines sp_t .. D-1 (signed): those on the view, sp_l (= lo)
; .. sp_hi-1; carry set if none
sg_clip:        std     sp_v            ; (hi: no lower than the view's end)
                bmi     sgc_no
                beq     sgc_no
                subd    #VIEW
                bcs     sgc_f1
                ldd     #VIEW
                std     sp_v
sgc_f1:         ldd     sp_t            ; (lo: no higher than 0)
                bpl     sgc_f2
                clra
                clrb
sgc_f2:         subd    #VIEW
                bcc     sgc_no
                addd    #VIEW
                stab    sp_l
                ldaa    sp_v+1
                staa    sp_hi
                cmpb    sp_hi
                bcc     sgc_no
                clc
                rts
sgc_no:         sec
                rts

; sf_bgline: line sp_l, 3 bytes from sp_u0: its row's background
sf_bgline:      tst     sp_us           ; (us: our car's shaft as it is)
                bne     sfl_us
                jsr     sf_src
                ldd     0,x
                std     sp_t
                ldaa    2,x
sfl_st:         ldx     sp_d
                staa    2,x
                ldd     sp_t
                std     0,x
                rts
sfl_us:         bsr     row_mode
                jsr     sf_src
                ldaa    0,x
                ldab    sp_u0
                bsr     bg_us
                staa    sp_t
                ldaa    1,x
                ldab    sp_u0
                incb
                bsr     bg_us
                staa    sp_t+1
                ldaa    2,x
                ldab    sp_u0
                addb    #2
                bsr     bg_us
                bra     sfl_st
; sf_bgbyte: line sp_l, byte sp_u0: its row's background
sf_bgbyte:      tst     sp_us
                beq     sfb_f1
                bsr     row_mode
sfb_f1:         bsr     sf_src
                ldaa    0,x
                tst     sp_us
                beq     sfb_f2
                ldab    sp_u0
                bsr     bg_us
sfb_f2:         ldx     sp_d
                staa    0,x
                rts

; row_mode: line sp_l's row against our car: its car's (sp_rm 3, sp_ra
; that row's art), above it (2: the cable), below (0: the shaft empty)
row_mode:       ldab    sp_l
                clra
                addd    vt
                ldx     p_car
                subd    0,x
                bmi     rm_up
                std     sp_rd
                subd    #CAR_H
                bcc     rm_dn
                ldab    13,x            ; (its row's 4 bytes)
                ldaa    sp_rd+1
                jsr     c_row
                stx     sp_ra
                ldaa    #3
                staa    sp_rm
                rts
rm_up:          ldaa    #2
                staa    sp_rm
                rts
rm_dn:          clr     sp_rm
                rts

; bg_us: A = a pattern byte at byte B of line sp_l: in our car's shaft,
; as it is there (row_mode) (X kept)
bg_us:          subb    p_sb
                bcs     bgu_r
                cmpb    #4
                bcc     bgu_r
                tst     sp_rm
                beq     bgu_r
                psha
                ldaa    sp_rm
                cmpa    #2
                pula
                bne     bgu_art
                cmpb    #1
                bne     bgu_r
                oraa    #CABLE
bgu_r:          rts
bgu_art:        pshx
                ldx     sp_ra
                abx
                ldaa    0,x
                pulx
                rts
; sf_src: line sp_l, byte sp_u0: X = its row's pattern there, sp_d the
; screen's place
sf_src:         ldaa    sp_l
                adda    #BAR
                ldab    #ROW_BYTES
                mul
                addd    #SCREEN
                addb    sp_u0
                adca    #0
                std     sp_d
                ldab    sp_l
                clra
                addd    vt
                addd    #hb_rows
                std     sp_s
                ldx     sp_s
                ldab    0,x
                aslb
                ldx     #hb_pp
                abx
                ldab    sp_u0
                clra
                addd    0,x
                std     sp_s
                ldx     sp_s
                rts
jumptab:        fcb     0, 2, 4, 6, 8, 10, 11, 12, 12, 12, 12, 12, 12, 12, 11, 10
                fcb     8, 6, 4, 2, 0           ; (2 lines a step at most: a figure's
                                                ; ... drawing clears 2 left lines)

; shots_draw: each shot: sh_new 0: its old place given the background;
; 1: its new drawn (4 white pixels, 2 lines, over its floor's door line)
shots_draw:     tst     sh_new          ; (old places: those drawn, last
                bne     sh_new1         ; ... first: one drawn over another
                ldx     #shots+(NPOOL-1)*HREC   ; ... saved some of it)
sh_b0:          stx     sp_rec
                tst     H_OK,x
                beq     sh_n0
                bsr     shot_draw
sh_n0:          ldd     sp_rec
                subd    #HREC
                std     sp_rec
                ldx     sp_rec
                cpx     #shots-HREC
                bne     sh_b0
                rts
sh_new1:        ldx     #shots          ; (new places: those flying)
sh_b1:          stx     sp_rec
                tst     H_ON,x
                beq     sh_nx
                bsr     shot_draw
sh_nx:          ldx     sp_rec
                ldab    #HREC
                abx
                cpx     #shots+NPOOL*HREC
                bne     sh_b1
                rts
shot_draw:      tst     sh_new
                bne     shd_f1
                tst     H_OK,x          ; the old place: the 4 bytes under
                beq     shd_r           ; ... it put back (taken off first,
                clr     H_OK,x          ; ... before anything else is drawn)
                ldaa    H_OX,x
                ldab    H_OL,x
                bsr     shd_at
                ldx     sp_rec
                ldd     H_SAVE,x
                std     sp_t
                ldd     H_SAVE+2,x
                ldx     sp_d
                std     ROW_BYTES,x
                ldd     sp_t
                std     0,x
shd_r:          rts
shd_f1:         ldd     H_ROW,x         ; the new: on the view?
                subd    vt
                bmi     shd_r
                std     sp_t
                subd    #VIEW-1
                bcc     shd_r
                ldab    sp_t+1
                stab    H_OL,x
                ldaa    H_X,x
                staa    H_OX,x
                inc     H_OK,x
                bsr     shd_at
                ldx     sp_d            ; (the bytes under it saved)
                ldd     0,x
                std     sp_t
                ldd     ROW_BYTES,x
                ldx     sp_rec
                std     H_SAVE+2,x
                ldd     sp_t
                std     H_SAVE,x
                ldab    H_X,x           ; (white over whatever's there, at
                andb    #3              ; ... its shift)
                aslb
                ldx     #shotm
                abx
                ldd     0,x
                std     sp_v
                ldx     sp_d
                ldd     0,x
                oraa    sp_v
                orab    sp_v+1
                std     0,x
                ldd     ROW_BYTES,x
                oraa    sp_v
                orab    sp_v+1
                std     ROW_BYTES,x
                rts
; shd_at: A = x, B = line: sp_d its 2 bytes on the screen
shd_at:         lsra
                lsra
                staa    sp_l
                tba
                adda    #BAR
                ldab    #ROW_BYTES
                mul
                addd    #SCREEN
                addb    sp_l
                adca    #0
                std     sp_d
                rts
shotm:          fcb     $FF,$00, $3F,$C0, $0F,$F0, $03,$FC   ; (4 white pixels)

; ---- us
P_ST_T          equ     8               ; (updates our shooting pose shows)
FALL_WAIT       equ     45              ; (fallen: updates before the next of us)
SQ_T            equ     20              ; (scrunched: updates crouched, then dead)
player_init:    clr     p_mode          ; (in the elevator, at the top)
                clr     p_fall
                clr     p_sq
                clr     p_wblk
                clr     p_st
                ldaa    #$FF
                staa    p_fk
                clr     p_cd
                ldx     #plr
                ldaa    #1
                staa    S_DIR,x
                clr     S_POSE,x
                clr     S_JT,x
                clr     S_DT,x
                clr     S_OK,x
                ldaa    #RIDER_X
                staa    S_X,x
                ldd     #HB_TOP+SPY_ROW
                std     S_ROW,x
                ldx     #cars           ; (the center car: us in it; it goes
                bsr     p_set           ; ... down after its pause, steered or
                ldaa    #1              ; ... not; but stepped out of at the
                staa    cars+13         ; ... top, it waits there for us till
                staa    c0_wait         ; ... it's taken us away)
                rts

; p_set: X = our car's record: p_car, its shaft's byte, pixel, our x in it
p_set:          stx     p_car
                ldaa    9,x
                staa    p_sb
                asla
                asla
                staa    p_px
                adda    #4
                staa    p_rx
                rts

; p_near: on a floor, our car: the one whose shaft we're by (the side
; shafts on their floors only)
p_near:         ldx     #cars
                ldab    p_fl
                cmpb    #SIDE_F
                bcs     pn_set
                ldaa    plr+S_X
                cmpb    #SIDE_F         ; (floor SIDE_F: three cars, by x;
                beq     pn_f0           ; ... under it, a hall: the side
                cmpa    #RIDER_X        ; ... cars only, by our half)
                bhi     pn_f2
                bra     pn_lt
pn_f0:          cmpa    #40
                bcc     pn_f1
pn_lt:          ldx     #cars+CREC
                bra     pn_set
pn_f1:          cmpa    #80
                bls     pn_set
pn_f2:          ldx     #cars+2*CREC
pn_set:         bra     p_set

; car0_at: p_cfl, p_rem: our car's floor and its lines past it
car0_at:        pshx
                ldx     p_car
                ldd     0,x
                pulx
                subd    #CAR_Y0
                clr     p_cfl
c0_b1:          subd    #HB_FLOOR_H
                bcs     c0_f1
                inc     p_cfl
                bra     c0_b1
c0_f1:          addd    #HB_FLOOR_H
                stab    p_rem
                rts

; player_move: us, by the stick (joy)
player_move:    ldab    joy             ; (SPACE pressed anew)
                andb    #J_FIRE
                beq     pm_nf
                tst     pm_held
                bne     pm_nf0
                ldaa    #1
                staa    pm_held
                staa    pm_fire
                bra     pm_f0
pm_nf:          clr     pm_held
pm_nf0:         clr     pm_fire
pm_f0:          ldaa    p_mode          ; (0 in a car, 1 on a floor, 2 on a
                beq     pm_car          ; ... car's roof)
                cmpa    #2
                bne     pm_f0f
                jmp     pm_roof
pm_f0f:         cmpa    #3
                bne     pm_f0g
                jmp     pm_inside
pm_f0g:         cmpa    #4
                bne     pm_f0h
                jmp     pm_scene
pm_f0h:         jmp     pm_floor
pm_car:         tst     p_fall          ; in the elevator (dead: the wait)
                beq     pmc_al
                jmp     p_falling
pmc_al:         bsr     car0_at
                tst     g_open          ; (the right car at the garage, us
                beq     pmc_a0          ; ... in it: the getaway)
                ldx     p_car
                cpx     #cars+2*CREC
                bne     pmc_a0
                tst     p_rem
                bne     pmc_a0
                ldaa    p_cfl
                cmpa    #NFLOORS
                bne     pmc_a0
                jmp     sc_start
pmc_a0:
                ldab    joy             ; (facing: A, S)
                bitb    #J_LEFT
                beq     pmc_f1
                ldaa    #$FF
                staa    plr+S_DIR
pmc_f1:         bitb    #J_RIGHT
                beq     pmc_f2
                ldaa    #1
                staa    plr+S_DIR
pmc_f2:         tst     p_st            ; (a shot's pose: on, then back;
                beq     pmc_f2a         ; ... else facing our way)
                dec     p_st
                bne     pmc_f3
pmc_f2a:        jsr     p_rider
pmc_f3:         tst     pm_fire         ; (fire: standing only, here)
                beq     pmc_f4
                tst     p_st
                bne     pmc_f4
                jsr     p_fire
                bcc     pmc_f4
                ldaa    #P_ST_T
                staa    p_st
                ldaa    #2
                tst     plr+S_DIR
                bpl     pmc_f3a
                inca
pmc_f3a:        ldx     p_car
                staa    13,x
                inc     p_cd
                bra     pmc_f4
pmc_x:          jmp     pm_end
pmc_f4:         tst     p_rem           ; (at a floor: A or S out; W with
                bne     pmc_x           ; ... it, a jump out that way; Z
                ldab    joy             ; ... with it, nothing: only W or
                bitb    #J_LEFT|J_RIGHT ; ... Z alone steers)
                beq     pmc_x
                bitb    #J_DOWN
                bne     pmc_x
                ldx     p_car           ; (a side car: out its open side
                cpx     #cars+CREC      ; ... only)
                bne     pmc_o0
                bitb    #J_RIGHT
                beq     pmc_x
pmc_o0:         cpx     #cars+2*CREC
                bne     pmc_o2
                bitb    #J_LEFT
                beq     pmc_x
pmc_o2:         clr     p_side          ; (that side)
                bitb    #J_LEFT
                bne     pmc_o1
                inc     p_side
pmc_o1:         pshb                    ; out: on the floor, at the shaft
                ldaa    #1
                staa    p_mode
                clr     p_st
                ldaa    p_cfl
                ldab    #HB_FLOOR_H
                mul
                addd    #HB_TOP+SPY_ROW
                std     plr+S_ROW
                ldaa    p_cfl           ; (our floor; we walk out from the
                staa    p_fl            ; ... car's middle, as we stand)
                jsr     p_stand
                clr     plr+S_DT
                clr     plr+S_JT
                clr     plr+S_OK
                ldx     p_car           ; (the car: empty; on its own: a
                clr     13,x            ; ... pause, then on its way)
                ldaa    p_cfl
                staa    5,x
                ldaa    #HB_FLOOR_H
                staa    4,x
                ldaa    12,x
                staa    3,x
                inc     p_cd
                pulb                    ; (W with it: out in a jump, that
                bitb    #J_UP           ; ... way; standing up first)
                beq     pmc_r
                ldaa    #1
                bitb    #J_LEFT
                beq     pmc_j1
                ldaa    #$FF
pmc_j1:         staa    plr+S_DIR
                staa    p_jx
                ldaa    #JUMP_T
                staa    plr+S_JT
                ldaa    #1
                staa    p_wblk
                jsr     p_stand
pmc_r:          jmp     pm_end
pm_floor:       tst     p_fall          ; on a floor (falling: on with it)
                beq     pmf_nf
                jmp     p_falling
pmf_nf:         jsr     p_near          ; (our car: by us)
                ldx     #plr
                tst     S_JT,x          ; (jumping: on with it, across too:
                beq     pmf_f1          ; ... 1 1/2 pixels an update)
                dec     S_JT,x
                tst     p_jx
                beq     pmf_j2l
                jsr     p_jstep
                bsr     pmf_jq          ; (the cable touched: falling, or
                bne     pmf_fe          ; ... on the roof)
                ldaa    plr+S_JT
                lsra
                bcc     pmf_j2l
                jsr     p_jstep
                bsr     pmf_jq
                beq     pmf_j2l
pmf_fe:         jmp     pm_end
pmf_jq:         ldaa    p_fall          ; (Z clear: still on a floor, jumping)
                bne     pmf_jr
                ldaa    p_mode
                cmpa    #2
                bne     pmf_jz
                tsta
pmf_jr:         rts
pmf_jz:         clra
                rts
pmf_j2l:        tst     plr+S_JT        ; (down: on the floor, or a fall)
                bne     pmf_j3
                jsr     p_land
pmf_j3:         jsr     p_stand
                jmp     pm_end
pmf_f1:         tst     p_st            ; (a shot's pose: held a moment)
                beq     pmf_f2
                dec     p_st
                jmp     pm_pose
pmf_f2:         ldab    joy             ; (all of us in the car, at our
                bitb    #J_LEFT|J_RIGHT ; ... floor: W or Z alone rides it,
                bne     pmf_f2a         ; ... from anywhere in it: to its
                bitb    #J_UP|J_DOWN    ; ... middle)
                beq     pmf_f2a
                ldaa    S_X,x           ; (x px+1 .. px+7)
                suba    p_px
                beq     pmf_f2a
                cmpa    #8
                bcc     pmf_f2a
                jsr     p_carhere
                bcc     pmf_f2a
                ldaa    p_rx
                staa    plr+S_X
                jsr     p_into
                jmp     pm_end
pmf_f2a:        jsr     p_crouch        ; (Z: down, staying; W: up again)
pmf_f3:         tst     pm_fire         ; (fire: standing or crouching)
                beq     pmf_f4
                jsr     p_fire
                bcc     pmf_f4
                ldaa    #P_ST_T
                staa    p_st
                bra     pm_pose
pmf_f4:         ldx     #plr
                tst     S_DT,x
                beq     pmf_f5
                bra     pm_pose
pmf_f5:         ldab    joy             ; (W: a jump: up, or that way; just
                bitb    #J_UP           ; ... stood up, W let go first)
                beq     pmf_f6
                tst     p_wblk
                bne     pmf_f6
pmf_f5a:        jsr     p_atred         ; (at a red door's knob: in it,
                bcc     pmf_f5b         ; ... not a jump)
                jmp     p_enter
pmf_f5b:        ldx     #plr            ; (our record again: p_atred took X)
                ldab    joy
                ldaa    #JUMP_T
                staa    S_JT,x
                clra
                bitb    #J_LEFT
                beq     pmf_j1
                ldaa    #$FF
                staa    S_DIR,x
pmf_j1:         bitb    #J_RIGHT
                beq     pmf_j2
                ldaa    #1
                staa    S_DIR,x
pmf_j2:         staa    p_jx
                jsr     p_stand
                bra     pm_end
pmf_f6:         bitb    #J_LEFT|J_RIGHT ; (A, S: a pixel that way)
                beq     pm_pose
                ldaa    #$FF
                bitb    #J_LEFT
                bne     pmf_w1
                ldaa    #1
pmf_w1:         staa    S_DIR,x
                adda    S_X,x
                jsr     p_clamp         ; (our stretch: to the car's middle
                staa    plr+S_X         ; ... if it's at our floor)
                jsr     p_carhere
                bcs     pmf_w3
                jsr     p_edge          ; (else: onto its roof, or a fall)
                tst     p_fall
                bne     pmf_we
                ldaa    p_mode
                cmpa    #2
                beq     pmf_we
                bra     pm_pose
pmf_we:         bra     pm_end
pmf_w3:         ldaa    plr+S_X
                cmpa    p_rx            ; (there: in it; walking still, out
                bne     pm_pose         ; ... the other side next)
                jsr     p_into
                bra     pm_end
pm_pose:        ldx     #plr            ; our pose: shooting (standing 3,
                tst     p_st            ; ... crouching 5, +1 left);
                beq     po_f1           ; ... crouching 2; walking 0, 1
                ldaa    #3
                tst     S_DT,x
                beq     po_f0
                ldaa    #5
po_f0:          tst     S_DIR,x
                bpl     po_f3
                inca
                bra     po_f3
po_f1:          ldaa    #2              ; (facing left: +7)
                tst     S_DT,x
                bne     po_fl
                ldaa    S_X,x
                lsra
                lsra
                anda    #1
po_fl:          tst     S_DIR,x
                bpl     po_f3
                adda    #7
po_f3:          staa    S_POSE,x
pm_end:         ldaa    plr+S_JT        ; (a jump begun: its sound)
                cmpa    #JUMP_T
                bne     pme_f0
                ldx     #s_jump
                ldaa    #1
                jsr     snd_play
pme_f0:         tst     p_cd            ; (the car's art changed: drawn anew)
                beq     pme_r
                clr     p_cd
                inc     c0_force        ; (not forgetting where it was:
                                        ; ... it may move this update too)
pme_r:          rts

; p_walk: X = our floor's stretch on our side (hb_walk: lo, hi); our side
; by our x (left of the car's middle, or right)
p_walk:         clr     p_side
                ldaa    plr+S_X
                cmpa    #RIDER_X
                bls     pw_f0
                inc     p_side
pw_f0:          ldaa    p_fl
                ldab    #4
                mul
                addd    #hb_walk
                std     sp_s
                ldx     sp_s
                tst     p_side
                beq     pw_r
                inx
                inx
pw_r:           rts

; p_clamp: A = an x: kept on our stretch, which reaches into our car's
; shaft if it's at our floor (else the shaft's edge stops us): the center
; shaft at the stretches' inner ends; on the side shafts' floors, the
; side shafts at their outer ends
p_clamp:        psha
                bsr     p_walk
                pula
                cmpa    0,x             ; (below the low end: the left
                bcc     pk_f1           ; ... side's outer, the right's inner)
                tst     p_side
                bne     pk_f3
                ldab    p_fl
                cmpb    #SIDE_F
                bcc     pk_f3
                ldaa    0,x
                rts
pk_f1:          cmpa    1,x             ; (past the high end: the left
                bls     pk_ok           ; ... side's inner, the right's outer)
                tst     p_side
                beq     pk_f3
                ldab    p_fl
                cmpb    #SIDE_F
                bcc     pk_f3
                ldaa    1,x
                rts
pk_f3:          psha                    ; (into a shaft: our car here, or
                bsr     p_carhere       ; ... clear of our lines: its roof
                bcs     pk_in           ; ... level with us, or the shaft
                jsr     p_clear         ; ... empty (to fall in); else its
                bcs     pk_in           ; ... edge a wall)
                pula
                ldaa    plr+S_X
                rts
pk_in:          pula
pk_ok:          rts

; p_carhere: carry set if our car is at our floor (stopped there)
p_carhere:      jsr     car0_at
                tst     p_rem
                bne     pch_no
                ldaa    p_cfl
                cmpa    p_fl
                bne     pch_no
                sec
                rts
pch_no:         clc
                rts

; p_indoor: carry set if we're in our car's doorway: some of us over its
; shaft's inside (x from px-6 to px+14), not just beside it
p_indoor:       ldaa    plr+S_X
                adda    #6
                suba    p_px
                bcs     pid_no
                cmpa    #21
                bcc     pid_no
                sec
                rts
pid_no:         clc
                rts

; p_inshaft: carry set if any of us is in our car's shaft (x between
; px-10 and px+18: the stretches' ends by it)
p_inshaft:      ldaa    plr+S_X
                adda    #10
                suba    p_px
                beq     pis_no
                cmpa    #28
                bcc     pis_no
                sec
                rts
pis_no:         clc
                rts

; p_atred: carry set if we're at a red door's knob on our floor (our
; pixels over it, a pixel or two either side): p_door that door
KNOB_G          equ     2               ; (the grace)
p_atred:        ldx     #fl_red
                ldab    p_fl
                abx
                ldaa    0,x
                beq     par_no
                staa    dp_n            ; (its red doors' bits)
                ldaa    p_fl
                ldab    #8
                mul
                addd    #hb_floor
                std     ds_s
                ldx     ds_s
                ldaa    6,x
                staa    ds_b0           ; (the split: left doors before it)
                ldaa    p_fl
                ldab    #8
                mul
                addd    #hb_dx
                std     ds_s
                clr     p_door
par_b1:         lsr     dp_n
                bcc     par_nx
                ldx     ds_s            ; (its knob: left of the shaft d+7,
                ldab    p_door          ; ... right d+2)
                abx
                ldaa    0,x
                adda    #2
                ldab    p_door
                cmpb    ds_b0
                bcc     par_f1
                adda    #5
par_f1:         psha                    ; (x <= knob + grace)
                adda    #KNOB_G
                cmpa    plr+S_X
                pula
                bcs     par_nx
                suba    #KNOB_G+7       ; (x + 7 >= knob - grace)
                bcs     par_yes
                cmpa    plr+S_X
                bls     par_yes
par_nx:         inc     p_door
                tst     dp_n
                bne     par_b1
par_no:         clc
                rts
par_yes:        sec
                rts

; p_enter: into red door p_door: it opens; a moment, we're inside (gone,
; out of harm's way), it closes; a while, it opens, we're out in front
; of it, it closes blue: done
DOOR_IN         equ     8               ; (updates the door's open, in or out)
DOOR_STAY       equ     60              ; (updates inside)
p_enter:        ldaa    p_fl
                staa    p_dfl
                staa    ds_f
                ldaa    p_door
                staa    ds_d
                ldaa    #3
                staa    p_mode
                ldaa    #1
                staa    p_ph
                ldaa    #DOOR_IN
                staa    p_tm
                clr     p_hid
                clr     plr+S_JT
                clr     plr+S_DT
                clr     p_st
                bsr     pin_w3          ; (its door: a third open)
                jsr     p_stand
                jmp     pm_end

; pm_inside: in a red door (p_enter's phases; inside, Z comes out at
; once)
pm_inside:      ldaa    p_ph            ; (inside, Z: out now, not waiting)
                cmpa    #2
                bne     pin_t
                ldab    joy
                bitb    #J_DOWN
                bne     pin_go
pin_t:          dec     p_tm
                beq     pin_go
                ldaa    p_ph            ; (going in or out: the door opens
                cmpa    #2              ; ... on: two thirds, then all)
                beq     pin_r
                ldab    #6
                ldaa    p_tm
                cmpa    #DOOR_IN-2
                beq     pin_w
                ldab    #8
                cmpa    #DOOR_IN-4
                bne     pin_r
pin_w:          stab    ds_w
                ldaa    p_dfl
                staa    ds_f
                ldaa    p_door
                staa    ds_d
cp_6:           ldaa    #TXT_ORANGE
                staa    ds_c
                jsr     door_set
pin_r:          jmp     pm_end
pin_w3:         ldab    #3              ; (a third open: silent; its
                bra     pin_w           ; ... chime when we're out)
pin_go:         ldaa    p_dfl
                staa    ds_f
                ldaa    p_door
                staa    ds_d
                ldaa    p_ph
                cmpa    #2
                beq     pin_out
                bhi     pin_done
                ldaa    #1              ; (in: gone, the door shutting)
                staa    p_hid
                jsr     d_close
                ldaa    #DOOR_STAY
                staa    p_tm
                ldaa    #2
                staa    p_ph
                jmp     pm_end
pin_out:        clr     p_hid           ; (out: the door open, us in front)
                ldaa    p_dfl
                ldab    #8
                mul
                addd    #hb_dx
                addb    p_door
                adca    #0
                std     ds_s
                ldx     ds_s
                ldaa    0,x
                inca
                staa    plr+S_X
                bsr     pin_w3          ; (its door opening)
                ldaa    #DOOR_IN
                staa    p_tm
                ldaa    #3
                staa    p_ph
                jsr     p_stand
                jmp     pm_end
pin_done:       ldx     #s_got          ; (done: a chime, 500)
                ldaa    #6
                jsr     snd_play
                ldx     #p500
                jsr     add_pts
                ldaa    p_dfl
                staa    ds_f
                ldaa    p_door
                staa    ds_d
                jsr     d_bit           ; (not red: done; it shuts blue)
                coma
                anda    0,x
                staa    0,x
                jsr     d_close
                dec     reds_left
                ldaa    #1
                staa    p_mode
                clr     p_ph
                jmp     pm_end

; us_mirror: our poses facing left (7-9: walking, walking, crouching)
; made from 0-2, mirrored, into RAM the program doesn't load: the
; screen's hidden bottom rows (the gutter: nothing's drawn there) and
; above the program (LOADM's stack while it loads, free after).  Each
; pixel pair's order reversed in each byte, the bytes reversed: shift
; s from shift 4-s (12 pixels across); shift 0 from its own 8 pixels
US_M7           equ     $5800           ; (the gutter: 384 bytes a pose)
US_M8           equ     $5800+384
US_M9           equ     CODE_END        ; (above the program, below $B000)
us_mtab:        fdb     US_M7-7*384     ; (each less its pose's offset: the
                fdb     US_M8-8*384     ; ... art's base, as spy_draw wants)
                fdb     US_M9-9*384
us_mirror:      ldx     #us_art         ; (pose 0 -> 7, 1 -> 8, 2 -> 9)
                stx     mr_s
                ldx     #US_M7
                bsr     mr_pose
                ldx     #us_art+384
                stx     mr_s
                ldx     #US_M8
                bsr     mr_pose
                ldx     #us_art+768
                stx     mr_s
                ldx     #US_M9
mr_pose:        stx     mr_d            ; (one: its 4 shifts, 16 rows each)
                clr     mr_k
mrp_b1:         ldab    mr_k            ; (its source: shift 4-k; 0: 0)
                beq     mrp_f1
                ldaa    #4
                sba
                tab
mrp_f1:         ldaa    #96
                mul
                addd    mr_s
                std     mr_x
                ldaa    #16
                staa    mr_r
mrp_b2:         ldx     mr_x            ; (a row: 3 mask/art pairs)
                tst     mr_k
                bne     mrp_s
                ldab    #2              ; (shift 0: pair 1, pair 0, blank)
                bsr     mr_pair
                clrb
                bsr     mr_pair
                ldx     mr_d
                ldd     #$FF00
                std     0,x
                inx
                inx
                stx     mr_d
                bra     mrp_nx
mrp_s:          ldab    #4              ; (else: pairs 2, 1, 0)
                bsr     mr_pair
                ldab    #2
                bsr     mr_pair
                clrb
                bsr     mr_pair
mrp_nx:         ldd     mr_x
                addd    #6
                std     mr_x
                dec     mr_r
                bne     mrp_b2
                inc     mr_k
                ldaa    mr_k
                cmpa    #4
                bne     mrp_b1
                rts
; mr_pair: B = a pair's place in the source row (mr_x): its mask and art,
; each mirrored, to mr_d (on 2)
mr_pair:        ldx     mr_x
                abx
                ldaa    0,x
                bsr     mr_rev
                psha
                ldaa    1,x
                bsr     mr_rev
                tab
                pula
                ldx     mr_d
                std     0,x
                inx
                inx
                stx     mr_d
                rts
; mr_rev: A = a byte: its four pixel pairs in the other order (X kept)
mr_rev:         staa    mr_t
                clra
                ldab    #4
mrr_b1:         asla
                asla
                psha
                ldaa    mr_t
                anda    #3
                staa    mr_u
                pula
                oraa    mr_u
                lsr     mr_t
                lsr     mr_t
                decb
                bne     mrr_b1
                rts

; p_crouch: crouching sticks: Z, down (A, S then only turn us); down,
; W stands us up (that W only: a jump wants it let go and pressed
; again: p_wblk); W let go: p_wblk off
p_crouch:       ldab    joy
                bitb    #J_UP
                bne     pcr_f0
                clr     p_wblk
pcr_f0:         ldx     #plr
                tst     S_DT,x
                beq     pcr_up
                bitb    #J_UP           ; (down: W stands us up)
                beq     pcr_turn
                clr     S_DT,x
                ldaa    #1
                staa    p_wblk
                rts
pcr_up:         bitb    #J_DOWN         ; (up: Z puts us down)
                beq     pcr_r
                inc     S_DT,x
pcr_turn:       bitb    #J_LEFT         ; (A, S: that way, still down)
                beq     pcr_t1
                ldaa    #$FF
                staa    S_DIR,x
pcr_t1:         bitb    #J_RIGHT
                beq     pcr_r
                ldaa    #1
                staa    S_DIR,x
pcr_r:          rts

; p_stand: our pose standing (walking's first), facing our way
p_stand:        clra
                tst     plr+S_DIR
                bpl     pst_f1
                ldaa    #7
pst_f1:         staa    plr+S_POSE
                rts

; pm_roof: on our car's roof, riding it: the car on its way (no
; steering); Z a crouch (A, S turn), W a jump straight up (with A or S,
; and the roof level with a floor: off that way), SPACE a shot either
; way; A, S a step on our side of the cable (it blocks: px, px+1 left
; of it, px+6, px+7 right), off its edge onto a floor it's level with
pm_roof:        tst     p_fall          ; (scrunched dead: the wait)
                beq     pr_f0
                jmp     p_falling
pr_f0:          ldx     #plr
                tst     p_sq            ; (scrunched: crouching a moment,
                beq     pr_f0a          ; ... then dead)
                ldaa    #1
                staa    S_DT,x
                dec     p_sq
                beq     pr_sqd
                jmp     pm_pose
pr_sqd:         inc     p_sq            ; (the car still stopped)
                jsr     p_die
                jmp     pm_pose
pr_f0a:         tst     S_JT,x          ; (a jump: up and down again)
                beq     pr_f1
                dec     S_JT,x
                bsr     p_stand
                jmp     pm_end
pr_f1:          tst     p_st            ; (a shot's pose: held a moment)
                beq     pr_f2
                dec     p_st
                jmp     pm_pose
pr_f2:          bsr     p_crouch        ; (Z: down, staying; W: up again)
pr_f3:          tst     pm_fire         ; (fire: standing or crouching)
                beq     pr_f4
                jsr     p_fire
                bcc     pr_f4
                ldaa    #P_ST_T
                staa    p_st
                jmp     pm_pose
pr_f4:          ldx     #plr
                tst     S_DT,x
                beq     pr_f5
                jmp     pm_pose
pr_f5:          ldab    joy             ; (W; just stood up, let go first)
                bitb    #J_UP
                beq     pr_f6
                tst     p_wblk
                bne     pr_f6
                bitb    #J_LEFT|J_RIGHT ; (that way, off: level with a floor,
                beq     pr_up           ; ... a floor that side)
                jsr     p_levr
                bcc     pr_up
                ldaa    #$FF
                bitb    #J_LEFT
                bne     pr_j1
                ldaa    #1
pr_j1:          staa    S_DIR,x
                jsr     p_offok
                bcc     pr_up
                ldaa    p_lfl           ; (a jump from a floor now)
                staa    p_fl
                ldaa    #1
                staa    p_mode
                ldaa    S_DIR,x
                staa    p_jx
                ldaa    #JUMP_T
                staa    S_JT,x
                jsr     p_stand
                jmp     pm_end
pr_up:          ldaa    #JUMP_T         ; (straight up)
                staa    S_JT,x
                clr     p_jx
                jsr     p_stand
                jmp     pm_end
pr_f6:          bitb    #J_LEFT|J_RIGHT ; (A, S: a step)
                bne     pr_w0
                jmp     pm_pose
pr_w0:          ldaa    #$FF
                bitb    #J_LEFT
                bne     pr_w1
                ldaa    #1
pr_w1:          staa    S_DIR,x
                adda    S_X,x
                staa    p_ox            ; (the new x, its place on the roof)
                suba    p_px
                cmpa    #2              ; (left of the cable: px, px+1)
                bcs     pr_ok
                cmpa    #6              ; (right of it: px+6, px+7)
                beq     pr_ok
                cmpa    #7
                beq     pr_ok
                cmpa    #8              ; (past the edges: off, onto a floor)
                beq     pr_off
                cmpa    #$FF
                beq     pr_off
                jmp     pm_pose         ; (the cable: no)
pr_off:         bsr     p_levr
                bcc     pr_no
                bsr     p_offok
                bcc     pr_no
                ldaa    p_lfl
                staa    p_fl
                ldaa    #1
                staa    p_mode
pr_ok:          ldaa    p_ox
                staa    plr+S_X
pr_no:          jmp     pm_pose

; p_levr: on a roof: carry set if the car's level with a floor (p_lfl:
; that floor, the one above the car's)
p_levr:         jsr     car0_at
                tst     p_rem
                bne     plr_no
                ldaa    p_cfl
                beq     plr_no
                deca
                staa    p_lfl
                sec
                rts
plr_no:         clc
                rts

; p_offok: off a roof our way (S_DIR): carry set if there's a floor that
; side (a side shaft's outer side is the building's wall)
p_offok:        ldx     p_car
                ldaa    plr+S_DIR
                bmi     pok_l
                cpx     #cars+2*CREC
                beq     pok_no
                bra     pok_y
pok_l:          cpx     #cars+CREC
                beq     pok_no
pok_y:          ldx     #plr
                sec
                rts
pok_no:         ldx     #plr
                clc
                rts

; p_nudge: our car (its copy, just moved) coming through our lines
; (from our jump's top to our feet), not yet at our floor: we're pushed
; back off its shaft's edge, to our stretch's end (taken off whole)
p_nudge:        ldd     plr+S_ROW       ; (its top above our feet?)
                addd    #SPY_H
                subd    cy
                bls     pn_r
                ldd     cy              ; (its bottom below our jump's top?)
                addd    #CAR_H+JUMP_H
                subd    plr+S_ROW
                bls     pn_r
                ldaa    p_fl            ; (at our floor: its doorway, as is)
                ldab    #HB_FLOOR_H
                mul
                addd    #CAR_Y0
                subd    cy
                beq     pn_r
                jsr     p_sfloor        ; (in the center shaft at its
                bcc     pnu_f0          ; ... floor, our middle in it:
                ldaa    plr+S_X         ; ... crushed)
                adda    #4
                suba    p_px
                cmpa    #16
                bcs     pn_die
pnu_f0:         ldaa    plr+S_X         ; (our side's end)
                cmpa    p_px
                bcc     pn_rt
                ldaa    p_px            ; (the stretch's end: by the wall)
                suba    #9
                bra     pn_x
pn_rt:          ldaa    p_px
                adda    #16
pn_x:           staa    plr+S_X
                ldaa    #1
                staa    p_snap
pn_r:           rts
pn_die:         jmp     p_die

; touch: on a floor (not falling, not fallen), an enemy on it as near
; as to touch (our pixels and its overlapping 3 or more): dead, as a
; fall (a moment, then the next of us)
TOUCH_X         equ     5               ; (x apart less than this: touching)
touch:          ldaa    p_mode
                cmpa    #1
                bne     tc_r
                tst     p_fall
                bne     tc_r
                ldx     sp_first
tc_b1:          cpx     sp_last
                beq     tc_r
                tst     S_DIR,x
                beq     tc_nx
                ldaa    S_POSE,x
                cmpa    #$FF
                beq     tc_nx
                tst     S_DT,x          ; (dying: no harm)
                bmi     tc_nx
                ldd     S_ROW,x         ; (its floor ours?)
                subd    plr+S_ROW
                bne     tc_nx
                ldaa    S_X,x           ; (near enough?)
                suba    plr+S_X
                bpl     tc_f1
                nega
tc_f1:          cmpa    #TOUCH_X+1
                bcs     tc_dead
tc_nx:          ldab    #SREC
                abx
                bra     tc_b1
tc_dead:        jmp     p_die
tc_r:           rts

; the getaway: the right car at the garage with us in it: a moment, we
; step out (the car empty, our figure drawn), walk left to the van, get
; in (gone: its door's thud), it drives off left (its engine), off the
; screen; then BUILDING n CLEARED / MISSION ACCOMPLISHED! (a fanfare),
; a while (or SPACE); then the next building
VAN_X0          equ     70              ; (the van's x, waiting: its right
VAN_ROW         equ     HB_STREET+ST_ROWS+44-2*VAN_H   ; ... end by the right
                                        ; ... shaft; its rows on the garage
                                        ; ... floor)
sc_start:       ldaa    #4
                staa    p_mode
                ldaa    #1
                staa    sc_ph
                ldaa    #15
                staa    sc_t
                ldaa    #NFLOORS        ; (our figure where the rider was:
                staa    p_fl            ; ... the car's inside behind it)
                ldd     #HB_TOP+SPY_ROW+NFLOORS*HB_FLOOR_H
                std     plr+S_ROW
                ldaa    p_rx
                staa    plr+S_X
                ldaa    #$FF
                staa    plr+S_DIR
                clr     plr+S_OK
                clr     p_hid
                clr     plr+S_DT
                clr     plr+S_JT
                jsr     p_stand
                ldx     p_car           ; (the car: empty)
                clr     13,x
                inc     c0_force
                jmp     pm_end
pm_scene:       ldaa    sc_ph
                cmpa    #1
                bne     psc_2
                dec     sc_t            ; (1: a moment)
                bne     psc_r
                inc     sc_ph
psc_r:          jmp     pm_end
psc_2:          cmpa    #2              ; (2: to the van)
                bne     psc_3
                dec     plr+S_X
                ldaa    plr+S_X
                lsra
                lsra
                anda    #1
                adda    #7
                staa    plr+S_POSE
                ldaa    plr+S_X
                cmpa    #VAN_X0+VAN_PX
                bne     psc_r
                ldaa    #1              ; (in: gone, the door shut)
                staa    p_hid
                inc     sc_ph
                ldaa    #15
                staa    sc_t
                ldx     #s_door
                ldaa    #6
                jsr     snd_play
                jmp     pm_end
psc_3:          cmpa    #3              ; (3: a moment)
                bne     psc_4
                dec     sc_t
                bne     psc_r
                inc     sc_ph
                ldx     #s_van
                ldaa    #6
                jsr     snd_play
                jmp     pm_end
psc_4:          cmpa    #4              ; (4: away, left, off the screen)
                bne     psc_5
                ldaa    van_x
                suba    #2
                staa    van_x
                cmpa    #-(VAN_PX+4)
                bne     psc_r
                inc     sc_ph           ; (gone: the news, its tune: the
                jsr     ovl_ld          ; ... overlay's, loaded now; none
                bcs     psc_new0        ; ... there: the next building)
                jsr     OVL_NEWS
                jmp     pm_end
psc_5:          ldx     #OVL_STEP       ; (5 the news, 10 GAME OVER: the
                cmpa    #10             ; ... overlays'; carry: over, A 0:
                bne     psc_f5
                ldx     #OVL3_STEP
psc_f5:         jsr     0,x
                bcc     psc_e
                tsta                    ; ... the next building, else a
                beq     psc_new0        ; ... new game)
                jsr     new_game0
                clr     lvl
psc_new0:       jsr     new_bld
psc_e:          jmp     pm_end

; bass: the bass line under the play (sndbg.asm); its tempo rises as we go down the building, by the deepest view
; reached (bs_vmax: never back; new_bld starts it again at the top): from
; the line's own (about 112 a minute) to near half as fast again
bass:           ldd     vt              ; (the deepest view yet: deeper,
                subd    bs_vmax         ; ... the tempo anew: 16 + a 64th of
                bls     bsl_f2          ; ... the rows below the top view,
                ldd     vt              ; ... 16 .. 23)
                std     bs_vmax
                subd    #VT0
                lsrd
                lsrd
                lsrd
                lsrd
                lsrd
                lsrd
                addb    #16
                stab    bg_rate
bsl_f2:         ldx     bg_line         ; (on, not playing: from the start)
                bne     bsl_go
                ldx     #bass_line      ; (D: its first note at once)
                clra
                clrb
                jsr     bg_start
bsl_go:         jmp     bg_frame
bs_vmax:        fdb     VT0
; s_jump: a jump: a rising sweep, plucked (here: the low segment's full)
s_jump:         fcb     8, SND_TONE|SND_PWM
                fdb     1100, -90
                fcb     128, -12
                fcb     0

; g_over: dead with no life in reserve: GAME OVER (the overlay's; none
; there: a new game at once)
g_over:         bsr     go_ld
                bcs     gov_e
                jmp     OVL3_OVER
gov_e:          jsr     new_game0
                clr     lvl
                jmp     new_bld

; secrets: the red doors placed anew (place_secrets: in SPIESBEG.BIN,
; loaded at OVL2_BASE, over US_M9: our poses made again after)
secrets:        ldd     #s_beg
                bsr     file_ld
                bcs     scr_r           ; (not there: as they were)
                jsr     place_secrets
                jmp     us_mirror
scr_r:          rts
s_beg:          fcc     "SPIESBEG"

; ovl_ld: the overlay (OVL_FILE, at OVL_BASE: the screen's gutter, free
; once the van's gone or the game's over; new_bld makes its contents
; anew) loaded from the SD card through the MCX BIOS.  Carry: not there
ovl_ld:         ldd     #s_ovl
; file_ld: D = a file's name (8 letters, a DECB binary): loaded from the
; SD card to its own addresses.  Carry: not there
file_ld:        std     sp_s
                jsr     snd_stop
                ldx     #ovl_pb         ; (the parameter block: all 0 but
                ldab    #PB_SIZE        ; ... the name, its length, the
ol_b1:          clr     0,x             ; ... mode)
                inx
                decb
                bne     ol_b1
                ldd     sp_s
                std     ovl_pb+PB_NAME
                ldaa    #8
                staa    ovl_pb+PB_NLEN
                ldaa    #PB_LOADM
                staa    ovl_pb+PB_MODE
                clra                    ; (the SD card)
                ldab    #BIOS_LOAD
                ldx     #ovl_pb
                jmp     MCX_BIOS
s_ovl:          fcc     "SPIESEND"
; go_ld: SPIESOVR.BIN (GAME OVER, the best score) loaded at OVL2_BASE;
; carry: not there
go_ld:          ldd     #s_go
                bra     file_ld
s_go:           fcc     "SPIESOVR"
s_art:          fcc     "SPIESART"
; intro: the helicopter brings us (SPIESINT.BIN, over the enemies' art;
; SPIESEND.BIN in the gutter for its music player; either not there: no
; intro, we start in the center car); then the enemies' art back (if the
; intro or the fanfare was over it), the gutter's contents made anew
intro:          ldd     #s_ovl
                bsr     file_ld
                ldd     #s_int
                bcc     in_f0
                incb                    ; (no SPIESEND, no player: a name
in_f0:          bsr     art_run         ; ... not on the card, "PIESINTS")
                jsr     van_mk
                jmp     us_mirror
; art_run: D = a file's name: loaded over the enemies' art, run (from its
; start); art_back: the art back if it's gone (from the SD card); the
; updates' timing from now (the sine player restarts the frame count)
art_run:        bsr     file_ld
                bcs     art_back
                ldaa    #1
                staa    art_gone
                jsr     LOW_USED
art_back:       tst     art_gone
                beq     ab_f1
                ldd     #s_art
                bsr     file_ld
                clr     art_gone
ab_f1:          ldaa    frame_count
                staa    nextt
                rts
s_int:          fcc     "SPIESINT"
s_sad:          fcc     "SPIESSAD"

s_door:         fcb     4, SND_NOISE
                fdb     3600, 0
                fcb     0
s_van:          fcb     36, SND_TONE
                fdb     7000, -90
                fcb     0

; new_bld: the next building: a level on (harder), its red doors, its
; enemies (none on the top floor at first), the cars as they began, us
; in the center car at the top, the garage shut, everything drawn anew
new_bld:        inc     lvl
                inc     st_d            ; (the bar: BLDG at once)
                jsr     set_level
                jsr     secrets
                ldaa    #1
                staa    si_top
                staa    top_pend
                jsr     spies_init
                clr     si_top
                ldx     #car_init       ; (the cars as they began)
                stx     c_src
                ldx     #cars
                stx     c_dst
nb_b1:          ldx     c_src
                ldaa    0,x
                inx
                stx     c_src
                ldx     c_dst
                staa    0,x
                inx
                stx     c_dst
                cpx     #cars+NCAR*CREC
                bne     nb_b1
                jsr     player_init
                clr     g_open          ; (the garage shut again)
                ldx     #hb_rows+HB_STREET
                ldab    #ST_ROWS
                ldaa    #PAT_ST_SHUT
nb_b2:          staa    0,x
                inx
                decb
                bne     nb_b2
                ldd     #MAX_PLAY
                std     max_top
                clr     sc_ph
                ldaa    #VAN_X0
                staa    van_x
                clr     van_ok
                clr     p_hid
                clr     safe_t
                clr     sp_cool
                ldd     #VT0
                std     vt
                std     vt_to
                std     bs_vmax         ; (the bass's tempo: from the top; its
                ldab    #16             ; ... line from its start: place_secrets)
                stab    bg_rate
                ldaa    #1
                staa    first
                jmp     intro           ; (the intro, then the art and the
                                        ; ... gutter made anew)


; van_draw: the van, in the garage, in view (the way down open): drawn
; anew after a scroll, a move, or the first time; the column it leaves
; (moving left) given the garage back (black); off the screen's left
; edge: clipped

van_draw:       tst     g_open
                beq     vd_r
                ldd     #VAN_ROW        ; (its first line on the view)
                subd    vt
                std     vd_l
                subd    #VIEW
                bcc     vd_r            ; (below the view)
                ldaa    van_x
                cmpa    #-(VAN_PX+4)    ; (gone left)
                ble     vd_r
                tst     scr
                bne     vd_go
                tst     van_ok
                beq     vd_go
                cmpa    van_ox
                bne     vd_mv
vd_r:           rts
vd_mv:          ldaa    van_ox          ; (moved: its old last byte left?)
                asra
                asra
                staa    vd_b
                ldaa    van_x
                asra
                asra
                cmpa    vd_b
                beq     vd_go
                ldaa    vd_b            ; (old last byte: black)
                adda    #VAN_B-1
                staa    vd_b
                bmi     vd_go
                cmpa    #ROW_BYTES
                bcc     vd_go
                clr     vd_c
                bsr     vd_lines
vd_go:          ldaa    van_x           ; (its art: shift 0 or 2)
                staa    van_ox
                ldaa    #1
                staa    van_ok
                ldx     #van_art
                ldab    van_x
                andb    #2
                beq     vd_f1
                ldx     #VAN_S2
vd_f1:          stx     vd_a
                clr     vd_r0           ; (each art row, two lines)
vd_b1:          ldaa    van_x           ; (its bytes: on the screen's)
                asra
                asra
                staa    vd_b
                clr     vd_k
vd_b2:          ldaa    vd_b
                bmi     vd_n2
                cmpa    #ROW_BYTES
                bcc     vd_n2
                ldx     vd_a
                ldab    vd_k
                abx
                ldaa    0,x
                staa    vd_c
                bsr     vd_two
vd_n2:          inc     vd_b
                inc     vd_k
                ldaa    vd_k
                cmpa    #VAN_B
                bne     vd_b2
                ldx     vd_a
                ldab    #VAN_B
                abx
                stx     vd_a
                inc     vd_r0
                ldaa    vd_r0
                cmpa    #VAN_H
                bne     vd_b1
                rts
; vd_lines: byte vd_b of every van line: vd_c (each art row's two lines)
vd_lines:       clr     vd_r0
vdl_b1:         bsr     vd_two
                inc     vd_r0
                ldaa    vd_r0
                cmpa    #VAN_H
                bne     vdl_b1
                rts
; vd_two: byte vd_b of art row vd_r0's two lines (on the view): vd_c
vd_two:         ldab    vd_r0
                aslb
                clra
                addd    vd_l
                bsr     vd_one
                ldab    vd_r0
                aslb
                incb
                clra
                addd    vd_l
vd_one:         tsta                    ; (D: a line: on the view?)
                bmi     vdo_r
                subd    #VIEW
                bcc     vdo_r
                addd    #VIEW+BAR
                ldaa    #ROW_BYTES
                mul
                addd    #SCREEN
                addb    vd_b
                adca    #0
                std     sk_l
                ldx     sk_l
                ldaa    vd_c
                staa    0,x
vdo_r:          rts

; gc_fl: A = g_open (its updates since, from 1): the barrier back at 4,
; gone at 8, back at 12, gone for good at 16 (two flashes)
gc_fl:          cmpa    #16
                bcc     gc_r
                inca
                staa    g_open
                bita    #3
                bne     gc_r
                anda    #4
                beq     gc_f2
                ldaa    #PAT_ST_SHUT-PAT_ST_OPEN
gc_f2:          adda    #PAT_ST_OPEN
; gc_pat: A = the street's pattern: its rows, and those in view drawn
; again (only those: the cars and their cables kept, as a scroll does)
gc_pat:         ldx     #hb_rows+HB_STREET
                ldab    #ST_ROWS
gc_b1:          staa    0,x
                inx
                decb
                bne     gc_b1
                jsr     pc_make         ; (the cars, their cables: as drawn)
                ldab    #6
                jsr     cab_make
                ldd     #HB_STREET      ; (its first line on the view)
                subd    vt
                bmi     gc_f3
                tsta                    ; (below the view: none)
                bne     gc_r
                cmpb    #VIEW
                bcc     gc_r
                ldaa    #VIEW           ; (from it: ST_ROWS, the view's
                sba                     ; ... bottom first maybe)
                cmpa    #ST_ROWS
                bcs     gc_f4
                ldaa    #ST_ROWS
gc_f4:          jmp     draw_run
gc_f3:          addd    #ST_ROWS        ; (above the view's top: the lines
                ble     gc_r            ; ... from it, if any)
                tba
                clrb
                jmp     draw_run
gc_r:           rts

; g_check: every red door done and us on the ground floor (our row, a
; rider's in a car, within half a floor of its): the way down opens,
; with a sound: the street under the right shaft open (drawn anew), its
; car's lowest floor the garage, the view allowed down to it
GROUND_ROW      equ     HB_TOP+SPY_ROW+(NFLOORS-1)*HB_FLOOR_H
g_check:        ldaa    g_open          ; (open: the barrier flashing, a
                bne     gc_fl           ; ... while)
                tst     reds_left
                bne     gc_r
                tst     p_fall
                bne     gc_r
                ldaa    p_mode          ; (inside a door: not yet)
                cmpa    #3
                beq     gc_r
                ldd     plr+S_ROW
                tst     p_mode
                bne     gc_f1
                ldx     p_car
                ldd     0,x
                addd    #CAR_H-2-32
gc_f1:          subd    #GROUND_ROW-HB_FLOOR_H/2+1
                bcs     gc_r
                subd    #HB_FLOOR_H-1
                bcc     gc_r
                inc     g_open
                ldaa    #PAT_ST_OPEN
                bsr     gc_pat
                ldaa    #NFLOORS        ; (the right car: down to the garage)
                staa    cars+2*CREC+11
                ldd     #MAX_TOP
                std     max_top
                ldx     #s_open
                ldaa    #8
                jmp     snd_play
; s_open: the way down open: a rumble going deeper (noise, slowing), the
; barrier flashing with it
s_open:         fcb     20, SND_NOISE
                fdb     900, 40
                fcb     0

; p_ride: on a roof: our row with the car's (after it moved).  Riding
; up to the shaft's top (we don't get off): our head would go a step
; past it: scrunched (the car stops there, we crouch a moment: then
; dead)
p_ride:         ldaa    p_mode
                cmpa    #2
                bne     prd_r
                ldx     p_car
                ldd     0,x
                subd    #SPY_H
                std     plr+S_ROW
                tst     p_fall          ; (fallen, or scrunched: as we are)
                bne     prd_r
                tst     p_sq
                bne     prd_r
                ldaa    10,x            ; (the shaft's top: its top floor's
                ldab    #HB_FLOOR_H     ; ... first row)
                mul
                addd    #HB_TOP+CAR_SPD
                std     ce_t
                ldab    plr+S_JT        ; (our top, a step on: past it?
                ldx     #jumptab        ; ... scrunched: the car stops, we
                abx                     ; ... crouch a moment, dead)
                ldab    0,x
                clra
                std     sk_l
                ldd     plr+S_ROW
                subd    sk_l
                subd    ce_t
                bpl     prd_r
                ldaa    #SQ_T
                staa    p_sq
                ldaa    #1
                staa    plr+S_DT
                clr     plr+S_JT
                clr     p_st
                ldaa    #2              ; (the crouch, facing our way)
                tst     plr+S_DIR
                bpl     prd_f1
                ldaa    #9
prd_f1:         staa    plr+S_POSE
prd_r:          rts

; p_jstep: a jump's pixel across (p_jx): on our stretch; into our car's
; shaft only if the car's clear of our lines, else its edge a wall: the
; car above our jump, across the empty shaft; the car below our feet,
; its cable in the way: touched, a fall from there.  A side shaft's far
; wall the end
p_jstep:        ldaa    plr+S_X
                staa    p_ox
                adda    p_jx
                staa    plr+S_X
                jsr     p_inshaft
                bcs     pj_sh
                ldaa    p_ox            ; (on the floor: the stretch's ends;
                staa    plr+S_X         ; ... p_clamp stays at the old x)
                ldaa    p_ox
                adda    p_jx
                jsr     p_clamp
                staa    plr+S_X
                rts
pj_sh:          jsr     p_carhere       ; (the car at our floor: into it,
                bcs     pj_f1           ; ... through it)
                ldx     p_car           ; (the car below us: its cable up
                ldd     0,x             ; ... through our floor: touched, we
                subd    #SPY_H          ; ... fall from it)
                subd    plr+S_ROW
                bmi     pj_nb
                ldaa    plr+S_X         ; (touching: the cable, px+7, in
                suba    p_px            ; ... our pixels x .. x+7)
                cmpa    #8
                bcc     pj_f1
                jsr     p_level         ; (its roof level with us: on it,
                bcc     pj_cf           ; ... the jump going on, straight)
                clr     p_jx
                jmp     p_toroof
pj_cf:          bra     p_cabfall
pj_nb:          bsr     p_clear         ; (the car above our jump: across)
                bcs     pj_f1
                ldaa    p_ox            ; (the car in the way: the edge)
                staa    plr+S_X
                rts
pj_f1:          ldx     p_car           ; (a side shaft: within it)
                cpx     #cars+CREC
                bne     pj_f2
                ldaa    p_px
                inca
                cmpa    plr+S_X
                bls     pj_r
                staa    plr+S_X
                rts
pj_f2:          cpx     #cars+2*CREC
                bne     pj_r
                ldaa    p_px
                adda    #7
                cmpa    plr+S_X
                bcc     pj_r
                staa    plr+S_X
pj_r:           rts

; p_cabfall: the cable touched mid-jump: a fall from where we are
p_cabfall:      ldab    plr+S_JT        ; (our row: the jump's height off)
                ldx     #jumptab
                abx
                ldab    0,x
                clra
                std     cab_t
                ldd     plr+S_ROW
                subd    cab_t
                std     plr+S_ROW
                clr     plr+S_JT
                jmp     pld_fall

; p_clear: carry set if our car's clear of our lines: its top below our
; feet, or its bottom above our jump's top
p_clear:        ldx     p_car
                ldd     0,x
                subd    #SPY_H
                subd    plr+S_ROW
                bpl     pc_yes
                ldd     0,x
                addd    #CAR_H+JUMP_H
                subd    plr+S_ROW
                bmi     pc_yes
                beq     pc_yes
                clc
                rts
pc_yes:         sec
                rts

; p_land: a jump done: over our car's shaft, our middle over it: on its
; roof if it's level with us (there we stand, on its edge), else a fall
; (in the shaft, straight down)
p_land:         jsr     p_inshaft
                bcc     pld_r
                ldaa    plr+S_X
                adda    #4
                suba    p_px
                cmpa    #16
                bcc     pld_r
                jsr     p_carhere       ; (the car at our floor: in it)
                bcc     pld_f0
                ldaa    p_rx
                staa    plr+S_X
                jmp     p_into
pld_f0:         bsr     p_level
                bcc     pld_fall
pld_r:          rts

; p_edge: walking: past our stretch's end, over our car's shaft (the car
; not at our floor): its roof level with us, onto it at its edge (px
; from the left, px+7 from the right); else our middle over the shaft,
; a fall
p_edge:         jsr     p_inshaft
                bcc     pld_r
                bsr     p_level
                bcc     pe_f1
                ldaa    plr+S_X
                cmpa    p_px
                beq     p_toroof
                suba    #7
                cmpa    p_px
                beq     p_toroof
                rts
pe_f1:          ldaa    plr+S_X
                adda    #4
                suba    p_px
                cmpa    #16
                bcs     pld_fall
                rts

; p_toroof: onto our car's roof
p_toroof:       ldaa    #2
                staa    p_mode
                rts

; p_level: carry set if our car's roof is level with our floor (the car
; at the floor below, stopped)
p_level:        jsr     car0_at
                tst     p_rem
                bne     plv_no
                ldaa    p_fl
                inca
                cmpa    p_cfl
                bne     plv_no
                sec
                rts
plv_no:         clc
                rts

pld_fall:       bsr     p_sfloor        ; (the center shaft at its last
                bcs     pld_r           ; ... floor: a floor, no fall)
                jsr     rs_calc         ; (we come back where we fell from)
                ldaa    #1
                staa    p_fall
                staa    p_snap
                clr     p_fv
                clr     plr+S_DT
                clr     p_st
                ldaa    p_px            ; (within the shaft: px+1 .. px+7)
                inca
                cmpa    plr+S_X
                bls     pld_f1
                staa    plr+S_X
pld_f1:         adda    #6
                cmpa    plr+S_X
                bcc     pld_f2
                staa    plr+S_X
pld_f2:         clr     p_fcar          ; (our car below us: we fall to its
                ldx     p_car           ; ... roof)
                ldd     0,x
                subd    plr+S_ROW
                bmi     pld_r
                inc     p_fcar
                rts

; p_sfloor: carry set if our car's shaft has a floor where we are: the
; center one, at its last floor (SIDE_F)
p_sfloor:       ldx     p_car
                cpx     #cars
                bne     psf_no
                ldaa    p_fl
                cmpa    #SIDE_F
                bne     psf_no
                sec
                rts
psf_no:         clc
                rts

; p_falling: down the shaft, faster each update (8 lines at most), to
; our car's roof, or past the view's (the shafts go on down under the
; street): fallen.  A
; moment, then the next of us: at the top again
p_falling:      ldaa    p_fall
                cmpa    #2
                beq     pfl_dead
                ldaa    p_fv
                cmpa    #8
                bcc     pfl_f1
                inca
                staa    p_fv
pfl_f1:         ldab    p_fv
                clra
                addd    plr+S_ROW
                std     plr+S_ROW
                tst     p_fcar          ; (on the car's roof?)
                beq     pfl_f2
                ldx     p_car
                ldd     0,x
                subd    #SPY_H
                subd    plr+S_ROW
                bpl     pfl_f2
                ldd     0,x
                subd    #SPY_H
                std     plr+S_ROW
                bra     pfl_hit
pfl_f2:         ldx     p_car           ; (the center shaft: its bottom,
                cpx     #cars           ; ... floor SIDE_F's floor)
                bne     pfl_f3
                ldd     #HB_TOP+SIDE_F*HB_FLOOR_H+SPY_ROW
                subd    plr+S_ROW
                bpl     pfl_f3
                ldd     #HB_TOP+SIDE_F*HB_FLOOR_H+SPY_ROW
                std     plr+S_ROW
                bra     pfl_hit
pfl_f3:         ldd     plr+S_ROW       ; (the side shafts: no bottom, on
                                        ; ... down, to a basement unseen;
                                        ; ... past the view?)
                subd    vt
                subd    #VIEW
                bpl     pfl_hit
                ldaa    #1              ; (falling: legs together)
                tst     plr+S_DIR
                bpl     pfl_f4
                ldaa    #8
pfl_f4:         staa    plr+S_POSE
                jmp     pm_end
pfl_hit:        bsr     p_die           ; fallen: dead
                jmp     pm_end
pfl_dead:       bsr     p_dying
                jmp     pm_end

; p_die: we're dead (shot, touched, scrunched, fallen): where we'll come
; back worked out (a fall's, when it began), a moment's wait (a collapse
; and a blink, or a fall's end and a blink), the car we're in or on
; staying
DIE_T           equ     120             ; (updates dead (4 s): doubled over,
DIE_F1          equ     DIE_T-6         ; ... then slumped, its music playing
                                        ; ... (die_line, plucked, the bass's
                                        ; ... line put aside: a rest, it,
                                        ; ... a pause); then back)
SAFE_T          equ     90              ; (updates our floor's free of enemies)
p_die:          ldaa    p_fall
                cmpa    #2
                beq     pdi_r
                clr     p_dk            ; (falling: where we come back's
                tsta                    ; ... known; no collapse)
                bne     pdi_f1
                inc     p_dk
                bsr     rs_calc
pdi_f1:         ldaa    #2
                staa    p_fall
                ldaa    #DIE_T
                staa    p_dtime
                clr     plr+S_JT
                clr     p_st
                clr     plr+S_DT
                ldaa    #$FE            ; (drawn anew: its death's art)
                staa    plr+S_OP
                clr     p_dic           ; (in a car: the car empty, our
                tst     p_mode          ; ... figure drawn in it, over its
                bne     pdi_f2          ; ... inside: on a floor, as it
                inc     p_dic           ; ... were, the car staying)
                ldaa    #1
                staa    p_mode
                ldaa    rs_fl           ; (our floor: the one we'll be back
                staa    p_fl            ; ... on, near it)
                ldx     p_car
                clr     13,x
                inc     c0_force
                ldd     0,x
                addd    #CAR_H-2-32
                std     plr+S_ROW
                clr     plr+S_OK
pdi_f2:         ldx     #die_line       ; (its music, after a rest: the
                ldd     #32*16          ; ... bass's player's, in its place)
                jsr     bg_start
                jmp     snd_stop
pdi_r:          rts

; p_dying: dead, the wait: doubled over, then slumped (die_art; player_draw
; draws it), lying there (in a car too); then back
p_dying:        jsr     bg_frame        ; (its music: the bass off or on)
                dec     p_dtime
                bne     pdy_r
                jmp     p_regen
pdy_r:          rts

; rs_calc: where we'd come back if dead now: the nearest floor, on our
; side of the center shaft (on a floor: where we are, off any shaft's
; edge; in a car or on its roof: the floor nearest it, beside its shaft;
; a side shaft's: its inner side)
rs_calc:        ldaa    p_mode
                cmpa    #1
                bne     rsc_car
                ldaa    p_fl            ; (on a floor: that floor; at a
                staa    rs_fl           ; ... shaft's edge (a fall), beside
                jsr     p_inshaft       ; ... it; else beside the center
                bcc     rsc_cn          ; ... shaft, our side of it: not
                ldaa    plr+S_X         ; ... where we died, an enemy maybe
                cmpa    p_px            ; ... out of a door there)
                bcs     rsc_lt
                bra     rsc_rt
rsc_cn:         ldaa    plr+S_X
                cmpa    #RIDER_X
                bcs     rsc_cl
                ldaa    #SHAFT_PX+16
                staa    rs_x
                rts
rsc_cl:         ldaa    #SHAFT_PX-9
                staa    rs_x
                rts
rsc_car:        ldd     plr+S_ROW       ; (our row: on a roof ours, in a car
                tst     p_mode          ; ... the rider's)
                bne     rsc_f1
                ldx     p_car
                ldd     0,x
                addd    #CAR_H-2-32
rsc_f1:         subd    #HB_TOP+SPY_ROW-HB_FLOOR_H/2
                bpl     rsc_f2
                clra
                clrb
rsc_f2:         clr     rs_fl           ; (the nearest floor)
rsc_b1:         subd    #HB_FLOOR_H
                bcs     rsc_f3
                inc     rs_fl
                bra     rsc_b1
rsc_f3:         ldaa    rs_fl
                cmpa    #NFLOORS
                bcs     rsc_f4
                ldaa    #NFLOORS-1
rsc_f4:         ldx     p_car           ; (a side shaft: its floors, its
                cpx     #cars           ; ... inner side)
                beq     rsc_c
                cmpa    #SIDE_F
                bcc     rsc_f5
                ldaa    #SIDE_F
rsc_f5:         staa    rs_fl
                cpx     #cars+CREC
                beq     rsc_rt
                bra     rsc_lt
rsc_c:          staa    rs_fl           ; (the center: our side; in the
                ldaa    plr+S_X         ; ... middle, the way we face)
                suba    p_rx
                bhi     rsc_rt
                bcs     rsc_lt
                tst     plr+S_DIR
                bpl     rsc_rt
rsc_lt:         ldaa    p_px            ; (beside the shaft, left)
                suba    #9
                staa    rs_x
                rts
rsc_rt:         ldaa    p_px            ; (right)
                adda    #16
                staa    rs_x
rsc_r:          rts

; p_regen: back, where rs_calc said, after a clean slate: the screen
; drawn anew at our floor's view, every enemy placed anew (their shots
; gone), our floor's gone a while (SAFE_T at least: out of doors again,
; maybe, after); standing; the car we were in empty (its counts set
; from its place: it goes on)
p_regen:        tst     lives           ; (none in reserve: the game's over)
                bne     prg_l1
                jmp     g_over
prg_l1:         dec     lives
                inc     st_d
                clr     bg_line         ; (the bass again, from its start)
                clr     bg_line+1
                tst     p_dic           ; (a car we died in: it goes on,
                beq     prg_f1          ; ... empty)
                clr     p_dic
                jsr     c_resync
prg_f1:         ldaa    #1
                staa    p_mode
                clr     p_snap
                clr     p_fall
                clr     p_sq
                clr     p_hid
                clr     p_st
                clr     p_wblk
                clr     plr+S_DT
                clr     plr+S_JT
                clr     plr+S_OK        ; (the screen's drawn anew)
                ldaa    rs_fl
                staa    p_fl
                ldab    #HB_FLOOR_H
                mul
                addd    #HB_TOP+SPY_ROW
                std     plr+S_ROW
                ldaa    rs_x
                staa    plr+S_X
                jsr     p_stand
                jsr     spies_init      ; (every enemy anew, no shots)
                clr     top_pend
                clr     sp_cool
                ldaa    rs_fl           ; (our floor's: gone a while)
                staa    safe_fl
                ldaa    #SAFE_T
                staa    safe_t
                ldaa    rs_fl
                ldab    #2*SREC
                mul
                addd    #spies
                std     sp_rec
                bsr     prg_foe
                ldd     sp_rec
                addd    #SREC
                std     sp_rec
                bsr     prg_foe
                ldx     #da_tab         ; (doors open: shut now)
prg_d1:         tst     2,x
                beq     prg_d2
                ldaa    #1
                staa    2,x
prg_d2:         inx
                inx
                inx
                cpx     #da_tab+4*DA_REC
                bne     prg_d1
                clr     cars+8          ; (the cars drawn anew)
                clr     cars+CREC+8
                clr     cars+2*CREC+8
                ldaa    rs_fl           ; (the view: our floor's, at once)
                bsr     view_of
                std     vt
                std     vt_to
                ldaa    #1
                staa    first
                rts
prg_foe:        ldx     sp_rec          ; (one: alive, it leaves; to come
                tst     S_DIR,x         ; ... back, not before SAFE_T)
                beq     pfo_r
                ldaa    S_POSE,x
                cmpa    #$FF
                beq     pfo_f1
                staa    S_POSE,x
                ldaa    #$FF
                staa    S_POSE,x
                bra     pfo_f2
pfo_f1:         ldaa    S_WT,x
                cmpa    #SAFE_T
                bcc     pfo_r
pfo_f2:         jsr     rnd
                ldx     sp_rec
                anda    #63
                adda    #SAFE_T
                staa    S_WT,x
pfo_r:          rts

; view_of: A = a floor: D = its view's top (the three floors with it:
; VT0 + a view a step, the last held at the building's bottom)
view_of:        clrb                    ; (its view's number: floor / 3)
vo_b1:          suba    #3
                bcs     vo_f1
                incb
                bra     vo_b1
vo_f1:          ldaa    #STEP_VIEW
                mul
                addd    #VT0
                std     sk_l
                subd    max_top
                bls     vo_f2
                ldd     max_top
                std     sk_l
vo_f2:          ldd     sk_l
                rts

; c_resync: car p_car's counts from its place (steered, they're not kept
; between floors): the floor it left, the lines to the next, its way
c_resync:       ldx     p_car
                ldd     0,x
                subd    #CAR_Y0
                clr     sk_l
crs_b1:         subd    #HB_FLOOR_H
                bcs     crs_f1
                inc     sk_l
                bra     crs_b1
crs_f1:         addd    #HB_FLOOR_H     ; (B: lines past floor sk_l)
                tstb
                bne     crs_f2
                ldaa    sk_l            ; (at a floor: a pause there)
                staa    5,x
                ldaa    #HB_FLOOR_H
                staa    4,x
                ldaa    12,x
                staa    3,x
                rts
crs_f2:         clr     3,x
                tst     2,x
                bne     crs_up
                negb                    ; (down: from floor sk_l, the rest)
                addb    #HB_FLOOR_H
                stab    4,x
                ldaa    sk_l
                staa    5,x
                rts
crs_up:         stab    4,x             ; (up: from the floor below)
                ldaa    sk_l
                inca
                staa    5,x
                rts

; p_rider: our car's art: us in it facing our way (car_tab 1 right,
; 4 left); changed: drawn anew
p_rider:        ldaa    #1
                tst     plr+S_DIR
                bpl     pri_f1
                ldaa    #4
pri_f1:         ldx     p_car
                cmpa    13,x
                beq     pri_r
                staa    13,x
                inc     p_cd
pri_r:          rts

; p_into: in the car's middle: in it (its art: us standing; our figure
; taken off where it was drawn: a jump in may have left some of it
; outside the shaft; inside, its lines put back are the car's)
p_into:         clr     p_mode
                clr     p_st
                clr     plr+S_DT
                bsr     p_rider
                ldx     p_car
                ldaa    12,x            ; (its pause afresh: then on its
                staa    3,x             ; ... way, with us, if we don't
                inc     p_cd            ; ... steer)
                rts

; p_fire: one of our shots (three at most, H_OWN $FF): from our gun, its
; way; at our chest standing, low crouching; in the car, the rider's.
; Carry set if it went
p_fire:         clr     sp_cnt          ; (ours flying, a free one)
                clra
                clrb
                std     sp_s
                ldx     #shots
pf_b1:          tst     H_ON,x
                bne     pf_f0
                tst     sp_s
                bne     pf_nx
                stx     sp_s
                bra     pf_nx
pf_f0:          ldab    H_OWN,x
                cmpb    #$FF
                bne     pf_nx
                inc     sp_cnt
pf_nx:          ldab    #HREC
                abx
                cpx     #shots+NPOOL*HREC
                bne     pf_b1
                ldaa    sp_cnt
                cmpa    #NSHOT
                bcc     pf_no0
                ldx     sp_s
                bne     pf_go
pf_no0:         clc
                rts
pf_go:          tst     p_mode          ; (where: the car's rider, or us)
                bne     pf_fl
                ldx     p_car
                ldd     0,x
                addd    #RIDER_R0+SHOT_ROW
                std     sp_d
                ldaa    plr+S_X
                bra     pf_x
pf_fl:          ldd     plr+S_ROW
                addd    #SHOT_ROW
                tst     plr+S_DT
                beq     pf_f1
                addd    #SHOT_ROWD-SHOT_ROW
pf_f1:          std     sp_d
                ldaa    plr+S_X
pf_x:           tst     plr+S_DIR       ; (from the gun: right x+8, left x-4)
                bmi     pf_l
                adda    #8
                bra     pf_f2
pf_l:           suba    #4
pf_f2:          staa    sp_t            ; (the floor of that row: its range)
                ldd     sp_d
                subd    #HB_TOP
                bcc     pf_f3
                clra
                clrb
pf_f3:          clr     sp_cnt
pf_b2:          subd    #HB_FLOOR_H
                bcs     pf_f4
                inc     sp_cnt
                bra     pf_b2
pf_f4:          ldab    sp_cnt
                cmpb    #NFLOORS
                bcs     pf_f5
                ldab    #NFLOORS-1
pf_f5:          aslb
                ldx     #hb_span
                abx
                ldd     0,x
                ldx     sp_s
                staa    H_MIN,x
                stab    H_MAX,x
                ldaa    sp_t
                staa    H_X,x
                clr     H_XF,x
                ldaa    plr+S_DIR
                staa    H_DIR,x
                ldd     sp_d
                std     H_ROW,x
                ldaa    #$FF
                staa    H_OWN,x
                ldaa    #1
                staa    H_ON,x
                ldx     #s_shot         ; (its sound)
                ldaa    #3
                jsr     snd_play
                sec
                rts
pf_no:          clc
                rts

; player_draw: us on a floor (spy_draw with our art); in the car, the
; car's art has us (our figure taken off if it was drawn)
player_draw:    ldd     #us_art         ; (dead on a floor or a roof: our
                ldab    plr+S_POSE      ; ... death's art, doubled over then slumped;
                cmpb    #7              ; ... poses 7-9: made at the start,
                bcs     pdw_a0          ; ... in their own places)
                subb    #7
                aslb
                ldx     #us_mtab
                abx
                ldd     0,x
                bra     pdw_a1
pdw_a0:         ldd     #us_art
pdw_a1:         std     sp_artb
                ldaa    p_fall
                cmpa    #2
                bne     pdw_f0
                ldab    #1              ; (its frame: by the time left)
                ldaa    p_dtime
                cmpa    #DIE_F1
                bls     pdw_f1
                clrb
pdw_f1:         cmpb    plr+S_POSE      ; (changed: drawn anew)
                beq     pdw_f2
                ldaa    #$FE
                staa    plr+S_OP
pdw_f2:         stab    plr+S_POSE
                ldd     #die_art
                std     sp_artb
pdw_f0:
                clr     sp_incar        ; (on a floor with our car at it:
                ldaa    p_mode          ; ... the car's inside behind us in
                beq     pd_f0           ; ... the shaft; the car below us:
                cmpa    #2              ; ... its cable, on its roof too)
                beq     pd_cab
                jsr     p_carhere
                bcc     pd_fb
                inc     sp_incar
                bra     pd_f0
pd_fb:          ldx     p_car
                ldd     0,x
                subd    #SPY_H
                subd    plr+S_ROW
                bmi     pd_f0
pd_cab:         ldaa    #2
                staa    sp_incar
pd_f0:          tst     p_dic           ; (dead in a car: its inside behind
                beq     pd_f0b          ; ... us)
                ldaa    #1
                staa    sp_incar
pd_f0b:          ldaa    #1              ; (us: the lines we leave, as the
                staa    sp_us           ; ... shaft is)
                bsr     pd_us
                clr     sp_us
                rts
pd_us:          ldx     #plr
                stx     sp_rec
                tst     p_snap          ; (snapped: taken off where it was,
                beq     pd_us1          ; ... then drawn where it is)
                clr     p_snap
                tst     p_mode
                beq     pd_us1
                tst     S_OK,x
                beq     pd_us1
                ldaa    S_POSE,x
                psha
                ldaa    #$FF
                staa    S_POSE,x
                jsr     spy_draw
                pula
                ldx     #plr
                staa    S_POSE,x
pd_us1:
                ldaa    p_mode          ; (in a car, inside a door, or a
                beq     pd_off          ; ... blink's off: not drawn; drawn
                tst     p_hid           ; ... before: taken off)
                beq     pd_go
pd_off:         tst     S_OK,x
                beq     pd_r
                ldaa    S_POSE,x
                psha
                ldaa    #$FF
                staa    S_POSE,x
                jsr     spy_draw
                pula
                staa    plr+S_POSE
                tst     p_mode          ; (on a floor: the enemies next to
                beq     pd_r            ; ... where we were laid over again:
                ldaa    #1              ; ... taking us off wrote their
                staa    plr+S_OK        ; ... bytes; near_us by where we
                bsr     pd_lay          ; ... were drawn)
                clr     plr+S_OK
pd_r:           rts
pd_go:          tst     p_force         ; (an enemy drew next to us: we're
                beq     pd_g1           ; ... drawn again)
                clr     p_force
                ldaa    #$FE
                staa    plr+S_OP
pd_g1:          clr     sp_drew
                jsr     spy_draw
                tst     sp_drew         ; (we drew: the enemies next to us
                beq     pd_r2           ; ... laid over again, on top: our
pd_lay:         ldx     sp_first        ; ... window wrote their bytes)
                cpx     sp_last
                beq     pd_r2
pd_b1:          stx     sp_rec
                tst     S_DIR,x
                beq     pd_n1
                tst     S_OK,x
                beq     pd_n1
                ldaa    S_POSE,x
                cmpa    #$FF
                beq     pd_n1
                bsr     near_us
                bcc     pd_n1
                bsr     m_draw
pd_n1:          ldx     sp_rec
                ldab    #SREC
                abx
                cpx     sp_last
                bne     pd_b1
pd_r2:          rts

; near_us: enemy sp_rec (as drawn): carry set if we're on a floor, drawn,
; on its floor, and its 3 bytes and ours (as drawn) within a byte of
; each other (our window, old and new, may take in its bytes)
near_us:        tst     p_mode
                beq     nu_no
                tst     plr+S_OK
                beq     nu_no
                ldx     sp_rec
                ldd     S_ROW,x
                subd    plr+S_ROW
                bne     nu_no
                ldaa    S_OX,x          ; (its byte, ours: 4 apart at most)
                lsra
                lsra
                staa    sp_t
                ldaa    plr+S_OX
                lsra
                lsra
                suba    sp_t
                bcc     nu_f1
                nega
nu_f1:          cmpa    #4
                bhi     nu_no
                sec
                rts
nu_no:          clc
                rts

; m_draw: enemy sp_rec laid over the screen as drawn (its top line, x,
; pose): each byte (screen AND mask) OR art, on its lines on the view
m_draw:         ldx     sp_rec
                ldaa    S_OP,x          ; (its art: pose, shift)
                asla
                asla
                ldab    S_OX,x
                andb    #3
                aba
                ldab    #96
                mul
                tst     S_DT,x          ; (dying: pose 10 of edie_art's
                bpl     md_f1           ; ... base, as spies_draw's)
                addd    #edie_art-10*384-spy_art
md_f1:          addd    #spy_art
                std     sp_art
                ldd     S_OT,x          ; (its lines on the view)
                std     sp_t
                addd    #SPY_H
                jsr     sg_clip
                bcs     md_r
                ldx     sp_rec
                ldaa    S_OX,x
                lsra
                lsra
                staa    sp_nb
md_b1:          ldab    sp_l            ; (the line's art row: (L - top) / 2)
                clra
                subd    sp_t
                lsrb
                ldaa    #6
                mul
                addd    sp_art
                std     sp_s
                ldaa    sp_l
                adda    #BAR
                ldab    #ROW_BYTES
                mul
                addd    #SCREEN
                addb    sp_nb
                adca    #0
                std     sp_d
                ldaa    #3
                staa    sp_cnt
md_b2:          ldx     sp_s
                ldd     0,x             ; (mask, art)
                inx
                inx
                stx     sp_s
                ldx     sp_d
                anda    0,x
                aba
                staa    0,x
                inx
                stx     sp_d
                dec     sp_cnt
                bne     md_b2
                inc     sp_l
                ldaa    sp_l
                cmpa    sp_hi
                bcs     md_b1
md_r:           rts

; car_ctl: our car, us in it (its copy loaded): W up, Z down (2
; lines; not past its top or bottom floor), even against the way it was
; going.  Neither: between floors, on to the next; at a floor, its pause,
; then on its own the way it was going (as it would empty: pausing at
; each floor, turning at its ends), us riding
car_ctl:        jsr     car0_at
                ldab    joy             ; (W or Z with A or S: not steering,
                bitb    #J_LEFT|J_RIGHT ; ... a jump out, or nothing)
                beq     ct_s0
                clrb
ct_s0:
                bitb    #J_UP|J_DOWN    ; (steered: no more waiting)
                beq     ct_f0
                clr     c0_wait
ct_f0:          bitb    #J_UP
                beq     ct_f1
                tst     p_rem           ; (at its top floor: no)
                bne     ct_up
                ldaa    p_cfl
                cmpa    c_fmin
                beq     ct_hold
ct_up:          ldaa    #$FF
                staa    cdir
                bra     ct_mv
ct_f1:          bitb    #J_DOWN
                beq     ct_f2
                tst     p_rem
                bne     ct_dn
                ldaa    p_cfl
                cmpa    c_fmax
                beq     ct_hold
ct_dn:          clr     cdir
                bra     ct_mv
ct_hold:        ldaa    c_pt            ; (held at an end: a pause after)
                staa    cpause
                rts
ct_f2:          tst     p_rem           ; (let go between floors: on)
                bne     ct_mv
                tst     cpause          ; (at a floor: its pause, then on
                beq     ct_go           ; ... its own way)
                dec     cpause
                rts
ct_go:          ldaa    p_cfl           ; (at its ends: the other way)
                tst     cdir
                bne     ct_g1
                cmpa    c_fmax
                bne     ct_mv
                com     cdir
                bra     ct_mv
ct_g1:          cmpa    c_fmin
                bne     ct_mv
                clr     cdir
ct_mv:          clr     c0_wait         ; (moving with us: no more waiting)
                jsr     c_ends          ; (at its shaft's end: the other way)
                ldd     cy
                tst     cdir
                bne     ct_m1
                addd    #CAR_SPD
                bra     ct_m2
ct_m1:          subd    #CAR_SPD
ct_m2:          std     cy
                ldx     p_car           ; (car0_at reads the record)
                std     0,x
                jsr     car0_at         ; (at a floor now: its pause; its
                tst     p_rem           ; ... count as car_move keeps it,
                bne     ct_r            ; ... for when we leave)
                ldaa    c_pt
                staa    cpause
                ldaa    p_cfl
                staa    cfl
                ldaa    #HB_FLOOR_H
                staa    cdist
ct_r:           rts

; car_move: the car down (or up) CAR_SPD lines; at a floor, a pause;
; at the bottom or the top floor, the other way
car_move:       jsr     cm_hurry        ; (the center car out of view: its
                tst     cpause          ; ... pauses half, its speed twice:
                beq     cm_go           ; ... back to us in half the time)
                ldaa    p_mode          ; (at our floor, us on it or in a
                lsra                    ; ... door there, modes 1 and 3: its
                bcc     cm_p0           ; ... pause a third longer)
                ldaa    p_fl
                cmpa    cfl
                bne     cm_p0
                ldaa    tick
                anda    #3
                beq     cm_r0
cm_p0:          dec     cpause
                beq     cm_r0
                tst     cm_h
                beq     cm_r0
                dec     cpause
cm_r0:          rts
cm_go:          jsr     c_ends          ; (at its shaft's end: the other way)
                ldab    #CAR_SPD        ; (its step: twice, hurrying, if the
                tst     cm_h            ; ... floor's lines take it evenly)
                beq     cm_f0
                ldaa    cdist
                bita    #2*CAR_SPD-1
                bne     cm_f0
                ldab    #2*CAR_SPD
cm_f0:          stab    cm_st
                ldd     cy
                tst     cdir
                bne     cm_up
                addb    cm_st
                adca    #0
                bra     cm_f1
cm_up:          subb    cm_st
                sbca    #0
cm_f1:          std     cy
                ldaa    cdist
                suba    cm_st
                staa    cdist
                bne     cm_r
                ldaa    #HB_FLOOR_H     ; (at a floor: a pause)
                staa    cdist
                ldaa    c_pt
                staa    cpause
                tst     cm_h            ; (the center car out of view: two
                beq     cm_f1a          ; ... floors on away from it, it
                tst     cdir            ; ... turns back to us; on its way
                beq     cm_aw1          ; ... back, counted afresh)
                ldd     cy              ; (going up: away if above the view)
                subd    vt
                bmi     cm_away
                bra     cm_f1a
cm_aw1:         ldd     cy              ; (going down: away if below it)
                subd    vt
                bmi     cm_f1a
                subd    #VIEW
                bcs     cm_f1a
cm_away:        inc     c0_off
                ldaa    c0_off
                cmpa    #2
                bcs     cm_f1b
                clr     c0_off
                ldaa    cfl             ; (the floor it'd go on from: one
                tst     cdir            ; ... back, as it turns)
                bne     cm_t1
                inca
                bra     cm_t2
cm_t1:          deca
cm_t2:          staa    cfl
                com     cdir
                rts
cm_f1a:         ldx     c_rec           ; (in view: counted afresh; only
                cpx     #cars           ; ... the center car's)
                bne     cm_f1b
                clr     c0_off
cm_f1b:
                ldaa    cfl
                tst     cdir
                bne     cm_f2
                inca
                staa    cfl
                cmpa    c_fmax
                bne     cm_r
                com     cdir            ; (its bottom floor: up again)
                rts
cm_f2:          deca
                staa    cfl
                cmpa    c_fmin
                bne     cm_r
                clr     cdir            ; (its top floor: down again)
cm_r:           rts

; c_ends: the car (its copy) at or past its shaft's end, the way it's
; going (its top floor going up, its bottom going down): it turns.  Its
; place itself, not its counts: whatever the way it got there, no car
; leaves its shaft
c_ends:         tst     cdir
                beq     ce_dn
                ldaa    c_fmin          ; (up: its top floor's row)
                ldab    #HB_FLOOR_H
                mul
                addd    #CAR_Y0
                std     ce_t
                ldd     cy
                subd    ce_t
                bhi     ce_r
                clr     cdir
                rts
ce_dn:          ldaa    c_fmax          ; (down: its bottom floor's row)
                ldab    #HB_FLOOR_H
                mul
                addd    #CAR_Y0
                subd    cy
                bhi     ce_r
                ldaa    #$FF
                staa    cdir
ce_r:           rts

; cm_hurry: cm_h set if this is the center car and it's out of the view
cm_hurry:       clr     cm_h
                ldx     c_rec
                cpx     #cars
                bne     ch_r
                ldd     cy              ; (its bottom above the view's top?)
                addd    #CAR_H
                subd    vt
                bls     ch_yes
                ldd     vt              ; (its top below the view's bottom?)
                addd    #VIEW
                subd    cy
                bhi     ch_r
ch_yes:         inc     cm_h
ch_r:           rts

; cars_move, cars_draw: each car (its record copied in, then back)
cars_move:      ldx     #cars
cmv_b1:         stx     c_rec
                jsr     car_load
                cpx     p_car           ; (our car with us in it:
                bne     cmv_f1          ; ... ours to steer; dead in it,
                tst     p_mode          ; ... it stays)
                bne     cmv_f1
                tst     p_fall
                bne     cmv_f2
                jsr     car_ctl
                bra     cmv_f2
cmv_f1:         cpx     p_car           ; (ours, us in its shaft, on our way
                bne     cmv_f1a         ; ... in or out: it stays)
                tst     c0_wait         ; (stepped out of at the start: it
                bne     cmv_f2          ; ... waits for us at the top)
                tst     p_fall          ; (us falling, or fallen, or
                bne     cmv_f2          ; ... scrunched on its roof, or
                tst     p_sq            ; ... getting away: it stays)
                bne     cmv_f2
                ldaa    p_mode
                cmpa    #4
                beq     cmv_f2
                ldaa    p_mode          ; (us on its roof: on its way)
                cmpa    #2
                beq     cmv_f1a
                jsr     p_inshaft       ; (us at its shaft's edge, on a
                bcc     cmv_f1a         ; ... floor: it stays while we're
                tst     plr+S_JT        ; ... in the air over it, it's at
                bne     cmv_f2          ; ... our floor (its doorway), or
                jsr     p_carhere       ; ... its roof's level with us; in
                bcc     cmv_lv          ; ... its doorway: in its shaft, not
                jsr     p_indoor        ; ... waiting beside it)
                bcs     cmv_f2
                bra     cmv_go
cmv_lv:         jsr     p_level         ; (its roof level with us, us
                bcc     cmv_go          ; ... stepping onto it, in its
                jsr     p_indoor        ; ... doorway: it waits)
                bcs     cmv_f2
cmv_go:         jsr     car_move        ; (else on its way: coming through
                jsr     p_nudge         ; ... us, we're pushed back off it)
                bra     cmv_f2
cmv_f1a:        jsr     car_move
cmv_f2:         bsr     car_save
                ldx     c_rec
                ldab    #CREC
                abx
                cpx     #cars+NCAR*CREC
                bne     cmv_b1
                rts
cars_draw:      ldx     #cars           ; (then: the view they're drawn in)
cdr_b1:         stx     c_rec
                bsr     car_load
                jsr     car_draw
                bsr     car_save
                ldx     c_rec
                ldab    #CREC
                abx
                cpx     #cars+NCAR*CREC
                bne     cdr_b1
                clr     c0_force
                ldd     vt
                std     v_drawn
                rts
car_load:       ldd     0,x
                std     cy
                ldd     2,x
                std     cy+2
                ldd     4,x
                std     cy+4
                ldd     6,x
                std     cy+6
                ldd     8,x
                std     cy+8
                ldd     10,x
                std     cy+10
                ldd     12,x
                std     cy+12
                rts
car_save:       ldx     c_rec
                ldd     cy
                std     0,x
                ldd     cy+2
                std     2,x
                ldd     cy+4
                std     4,x
                ldd     cy+6
                std     6,x
                ldd     cy+8
                std     8,x
                ldd     cy+10
                std     10,x
                ldd     cy+12
                std     12,x
                rts
; the cars at the start: top row, direction, pause, lines to the next
; floor, floor, (top line drawn, drawn), shaft, top and bottom floors,
; pause at a floor, someone in it (the center one: us; the sides empty)
car_init:       fdb     CAR_Y0
                fcb     0, CAR_PAUSE, HB_FLOOR_H, 0
                fdb     0
                fcb     0, SHAFT_B, 0, SIDE_F, CAR_PAUSE, 1
                fdb     CAR_Y0+(SIDE_F+1)*HB_FLOOR_H
                fcb     0, 10, HB_FLOOR_H, SIDE_F+1
                fdb     0
                fcb     0, SIDE_L_B, SIDE_F, NFL-1, 90, 0
                fdb     CAR_Y0+(NFL-1)*HB_FLOOR_H
                fcb     $FF, 50, HB_FLOOR_H, NFL-1
                fdb     0
                fcb     0, SIDE_R_B, SIDE_F, NFL-1, 65, 0

; view_follow: the view that holds our car, while we ride it (in it,
; or on its roof, us too): the
; car out of the view it's going to (vt_to), that way, a view on.  While
; the view still scrolls, only the way the car is moving (a car turned
; back before the scroll's done: the scroll turns back with it)
view_follow:    ldaa    p_mode          ; (getting away: as it is; on a
                cmpa    #4              ; ... floor, or inside a door:
                bne     vf_m4
                rts
vf_m4:
                cmpa    #1              ; ... the view it's going to has us,
                beq     vf_fl           ; ... from our jump's top to our
                cmpa    #3              ; ... feet; else our floor's, its
                bne     vf_go           ; ... three with it: stepped out as
vf_fl:          ldd     plr+S_ROW       ; ... it scrolled, it could leave us
                subd    #JUMP_H         ; ... half off it)
                subd    vt_to
                bcs     vf_fv
                ldd     plr+S_ROW
                addd    #SPY_H
                subd    vt_to
                subd    #VIEW
                bls     vf_no
vf_fv:          ldaa    p_fl
                jsr     view_of
                std     vt_to
vf_no:          rts
vf_go:
                ldx     p_car           ; (followed: the car, from its top
                ldd     0,x             ; ... to its bottom; us on its roof,
                std     vf_y            ; ... from our jump's top)
                addd    #CAR_H
                std     vf_b
                ldaa    p_mode
                cmpa    #2
                bne     vf_y0
                ldd     vf_y
                subd    #SPY_H+JUMP_H
                std     vf_y
vf_y0:
                ldd     vt
                subd    vt_to
                beq     vf_f0
                bcs     vf_sd           ; (scrolling: only the car's way)
                ldx     p_car
                tst     2,x             ; (scrolling up: the car going
                beq     vf_dn           ; ... down?)
                bra     vf_up
vf_sd:          ldx     p_car
                tst     2,x             ; (scrolling down: going up?)
                bne     vf_up
                rts
vf_f0:          ldd     vf_y            ; (still: its top above the view's?)
                subd    vt_to
                bcs     vf_go_up
vf_dn:          ldd     vf_b            ; (its bottom past the view's end?
                subd    vt_to           ; ... unsigned: above the view
                                        ; ... reads as far below)
                bcc     vfx1
                rts
vfx1:
                subd    #VIEW
                bhi     vfx2
                rts
vfx2:
                ldd     vt_to
                addd    #STEP_VIEW
                std     c_t             ; (no CMPD on the 6803)
                subd    max_top
                bls     vf_d1
                ldd     max_top
                std     c_t
vf_d1:          ldaa    p_mode          ; (on a roof: not past our top; us
                cmpa    #2              ; ... and the car taller than a
                bne     vf_s1           ; ... car alone, a car stopped at a
                ldd     vf_y            ; ... floor needn't fit the views
                subd    c_t             ; ... three floors apart: else up
                bcc     vf_s1           ; ... and down, over and over)
                ldd     vf_y
                subd    #VT0            ; (no higher than the first view)
                bcc     vf_d2
                ldd     #VT0+0
                bra     vf_d3
vf_d2:          ldd     vf_y
vf_d3:          std     c_t
                bra     vf_s1
vf_up:          ldd     vf_y            ; (its top above the view's?)
                subd    vt_to
                bcs     vfx3
                rts
vfx3:
vf_go_up:       ldd     vt_to
                subd    #STEP_VIEW
                bcc     vf_u1
                clra
                clrb
vf_u1:          std     c_t
                subd    #VT0            ; (on a roof, our top held in view:
                bcc     vf_u2           ; ... no higher than the first view)
                ldaa    p_mode
                cmpa    #2
                bne     vf_u2
                ldd     #VT0
                std     c_t
vf_u2:
                ldaa    p_mode          ; (on a roof: not past the car's
                cmpa    #2              ; ... bottom)
                bne     vf_s1
                ldd     vf_b
                subd    #VIEW
                bcs     vf_s1
                subd    c_t
                bls     vf_s1
                ldd     vf_b
                subd    #VIEW
                std     c_t
vf_s1:          ldd     c_t
vf_set:         std     vt_to
vf_r:           rts

; view_move: the view on toward vt_to by spd
view_move:      ldd     vt
                subd    vt_to
                beq     vm_r
                bcs     vm_down         ; (vt above the target: down)
                ldd     vt              ; up by spd, not past it
                subb    spd
                sbca    #0
                std     cl_d
                subd    vt_to
                ldd     cl_d
                bcc     vm_s
                ldd     vt_to
                bra     vm_s
vm_down:        ldd     vt
                addb    spd
                adca    #0
                std     cl_d
                subd    vt_to
                ldd     cl_d
                bls     vm_s
                ldd     vt_to
vm_s:           std     vt
vm_r:           rts

; car_draw: the car where it is now (top line c_nt = cy - vt).  Moved
; on the screen (by its own move, the scroll's, or both): the lines it
; left given the shaft back (a few), then its lines drawn.  Not moved:
; nothing, unless the scroll drew lines (they cross the shaft): drawn.
; A move of a whole car or more: every old line that isn't a new one
; given the shaft back
car_draw:       ldd     cy              ; (above the view: its floor's lines
                subd    vt              ; ... kept at the view's top, the
                std     c_nt            ; ... shaft closed there, not open
                subd    #2-CAR_H        ; ... to nothing)
                bge     cd_f0a
                ldd     #2-CAR_H
                std     c_nt
cd_f0a:         ldd     c_nt
                tst     c_ok
                bne     cd_f00
                jmp     cd_draw
cd_f00:         subd    c_ot            ; (the move on the screen; after a
                bne     cd_f0           ; ... scroll, the scroll's in it)
                tst     scr             ; (still, but the scroll's lines
                bne     cd_dr           ; ... may cross it: drawn again;
                ldx     c_rec           ; ... or our car's art
                cpx     p_car           ; ... changed)
                bne     cd_r0
                tst     c0_force
                beq     cd_r0
cd_dr:          jmp     cd_draw
cd_r0:          jmp     cd_r
cd_f0:          std     c_d             ; (the move: c_clip uses c_t)
                ldd     v_drawn         ; (the old lines: in the last view)
                std     c_cv
                ldd     c_d
                bmi     cd_up
                subd    #CAR_H          ; (down by less than the car: the
                bcc     cd_all          ; ... old top lines ot .. ot+d-1)
                ldd     c_ot
                jsr     c_clip
                bcs     cd_draw
                ldaa    c_lo
                adda    c_d+1
                cmpa    c_hi
                bcc     cd_e1
                staa    c_hi
                bra     cd_e1
cd_up:          addd    #CAR_H          ; (up: the old bottom lines
                bmi     cd_all          ; ... nt+CAR_H .. ot+CAR_H-1)
                ldd     c_ot
                jsr     c_clip
                bcs     cd_draw
                ldd     c_nt            ; (lo: nt+CAR_H, if on the view)
                addd    #CAR_H
                std     c_d
                bmi     cd_e1
                subd    #VIEW
                bcc     cd_draw
                ldaa    c_d+1
                cmpa    c_lo
                bls     cd_e1
                staa    c_lo
                staa    c_l
cd_e1:          ldaa    c_l             ; those lines: the shaft back
                cmpa    c_hi
                bcc     cd_draw
                jsr     c_bg
                inc     c_l
                bra     cd_e1
cd_all:         ldd     c_ot            ; every old line not a new one
                jsr     c_clip
                bcs     cd_draw
cd_b1:          ldab    c_l
                clra
                subd    c_nt
                bmi     cd_bg
                subd    #CAR_H
                bcs     cd_nx           ; (a line of the car now)
cd_bg:          jsr     c_bg
cd_nx:          inc     c_l
                ldaa    c_l
                cmpa    c_hi
                bcs     cd_b1
cd_draw:        ldd     vt              ; its lines: roof, inside, rider
                std     c_cv            ; ... (two lines a row), floor
                ldd     c_nt
                jsr     c_clip
                bcs     cd_r
                ldab    c_l             ; (its rows: d .. de-1)
                subb    c_nt+1
                stab    c_dd
                ldab    c_hi
                subb    c_nt+1
                stab    c_de
                jsr     c_dest
                ldaa    #2              ; (the roof: white)
                bsr     cd_len
                ldx     #car_white
                bsr     cd_fill
                ldaa    #CAR_RR0        ; (the inside, down to the rider)
                bsr     cd_len
                ldx     #car_int
                bsr     cd_fill
                ldaa    #CAR_RR0+2*CAR_RRN ; (the rider: its rows, or the
                bsr     cd_len          ; ... inside, empty)
                ldab    c_pad
                bne     cd_rid
                ldx     #car_int
                bsr     cd_fill
                bra     cd_flr
cd_rid:         bsr     cd_rider
cd_flr:         ldaa    #CAR_H          ; (the floor: white)
                bsr     cd_len
                ldx     #car_white
                bsr     cd_fill
cd_r:           ldd     c_nt
                std     c_ot
                ldaa    #1
                staa    c_ok
                rts

; cd_len: A = a part's end row: c_n = its rows from c_dd (to it, or to
; the car's end drawn, c_de; none if past)
cd_len:         cmpa    c_de
                bls     cdl_f1
                ldaa    c_de
cdl_f1:         suba    c_dd
                bcc     cdl_f2
                clra
cdl_f2:         staa    c_n
                rts
; cd_fill: X = 4 bytes: on c_n lines from c_dst (c_dd, c_dst on)
cd_fill:        ldaa    c_n
                beq     cdf_r
                adda    c_dd
                staa    c_dd
                ldd     0,x
                std     c_w0
                ldd     2,x
                std     c_w1
                ldx     c_dst
cdf_b1:         ldd     c_w0
                std     0,x
                ldd     c_w1
                std     2,x
                ldab    #ROW_BYTES
                abx
                dec     c_n
                bne     cdf_b1
                stx     c_dst
cdf_r:          rts
; cd_rider: c_n lines of the rider (car_tab by c_pad) from row c_dd:
; each art row on two lines (a pair at a time pulled off the stack,
; interrupts off; a lone line first or last)
cd_rider:       tst     c_n
                beq     cdf_r
                ldab    c_pad
                aslb
                ldx     #car_tab
                abx
                ldx     0,x
                ldaa    c_dd            ; (its row: (d - CAR_RR0) / 2)
                suba    #CAR_RR0
                psha
                lsra
                asla
                asla
                tab
                abx
                stx     c_src
                pula
                lsra                    ; (odd: a pair's second line alone)
                bcc     cri_f1
                bsr     cri_one
cri_f1:         ldaa    c_n             ; (the pairs)
                lsra
                beq     cri_f2
                staa    c_l
                ldx     c_src
                dex
                stx     c_src
                ldx     c_dst
                sei
                sts     cl_s
                lds     c_src
cri_b1:         pula
                pulb
                std     0,x
                std     ROW_BYTES,x
                pula
                pulb
                std     2,x
                std     ROW_BYTES+2,x
                ldab    #2*ROW_BYTES
                abx
                sts     c_src           ; (the sound's interrupt, a moment
                lds     cl_s            ; ... each row, as sg_draw's)
                cli
                nop
                sei
                lds     c_src
                dec     c_l
                bne     cri_b1
                sts     c_src
                lds     cl_s
                cli
                stx     c_dst
                ldx     c_src
                inx
                stx     c_src
                ldaa    c_n
                anda    #$FE
                adda    c_dd
                staa    c_dd
                ldaa    c_n
                anda    #1
                staa    c_n
cri_f2:         tst     c_n             ; (a lone line last)
                bne     cri_one
                rts
cri_one:        ldx     c_src           ; (one line of row c_src: then the
                ldd     0,x             ; ... next row's, if a pair's first)
                std     c_w0
                ldd     2,x
                ldx     c_dst
                std     2,x
                ldd     c_w0
                std     0,x
                ldab    #ROW_BYTES
                abx
                stx     c_dst
                ldaa    c_dd
                inca
                staa    c_dd
                dec     c_n
                suba    #CAR_RR0        ; (that line a row's second: the
                lsra                    ; ... next row's next)
                bcs     cri_r
                ldx     c_src
                inx
                inx
                inx
                inx
                stx     c_src
cri_r:          rts

; c_row: A = a car's row (0 .. CAR_H-1), B = its rider (car_tab): X = its
; 4 bytes (roof, floor: white; the rider's rows; else its inside)
c_row:          cmpa    #2
                bcs     crw_w
                cmpa    #CAR_H-2
                bcc     crw_w
                cmpa    #CAR_RR0
                bcs     crw_i
                cmpa    #CAR_RR0+2*CAR_RRN
                bcc     crw_i
                tstb
                beq     crw_i
                suba    #CAR_RR0
                lsra
                asla
                asla
                psha
                aslb
                ldx     #car_tab
                abx
                ldx     0,x
                pulb
                abx
                rts
crw_i:          ldx     #car_int
                rts
crw_w:          ldx     #car_white
                rts

; c_clip: D = the car's top line (signed): c_lo .. c_hi-1 its lines on
; the view (c_l = c_lo); carry set if none
c_clip:         std     c_t
                pshb                    ; (lo: no higher than the shaft's
                psha                    ; ... top: a car at its top floor
                ldaa    c_fmin          ; ... has its roof in the slab above
                ldab    #HB_FLOOR_H     ; ... the shaft, not drawn there: a
                mul                     ; ... figure's lines there would cut
                addd    #HB_TOP         ; ... it; in the view it's drawn in:
                subd    c_cv            ; ... its old lines, the last's)
                std     c_src
                pula
                pulb
                subd    c_src
                bpl     cc_f0
                ldd     c_src
                bra     cc_f0a
cc_f0:          ldd     c_t
cc_f0a:         tsta
                bpl     cc_f1
                clra
                clrb
cc_f1:          subd    #VIEW
                bcc     cc_none
                addd    #VIEW
                stab    c_lo
                stab    c_l
                ldd     c_t
                addd    #CAR_H
                bmi     cc_none
                std     c_t
                subd    #VIEW
                bcs     cc_f2
                ldd     #VIEW
                bra     cc_f3
cc_f2:          ldd     c_t
cc_f3:          stab    c_hi
                ldaa    c_lo
                cmpa    c_hi
                bcc     cc_none
                clc
                rts
cc_none:        sec
                rts

; c_bg: the shaft given back on line c_l (its pattern's bytes there; the
; patterns' shafts are empty: the cable's put in above the car)
c_bg:           ldab    c_l
                clra
                addd    vt
                addd    #hb_rows
                std     c_t
                ldx     c_t
                ldab    0,x
                aslb
                ldx     #hb_pp
                abx
                ldd     0,x
                addb    c_sb
                adca    #0
                std     c_src
                bsr     c_dest
                ldx     c_src
                bsr     c_copy4
                ldab    c_l             ; (above the car now: its cable;
                clra                    ; ... below it, the shaft empty;
                subd    c_nt            ; ... above the shaft's top, none:
                bpl     cb_r            ; ... a car at its top floor has
                ldaa    c_fmin          ; ... its roof in the slab above)
                ldab    #HB_FLOOR_H
                mul
                addd    #HB_TOP
                subd    vt
                std     c_t
                ldab    c_l
                clra
                subd    c_t
                bmi     cb_r
                ldx     c_dst
                ldaa    1,x
                oraa    #CABLE
                staa    1,x
cb_r:           rts

; c_copy4: X = 4 bytes: to c_dst
c_copy4:        ldd     0,x
                std     c_t
                ldd     2,x
                ldx     c_dst
                std     2,x
                ldd     c_t
                std     0,x
                rts

; c_dest: c_dst = line c_l's shaft bytes on the screen
c_dest:         ldaa    c_l
                adda    #BAR
                ldab    #ROW_BYTES
                mul
                addd    #SCREEN
                addb    c_sb
                adca    #0
                std     c_dst
                rts

; redraw: the lines the scroll changed.  After a scroll of d lines only a
; line with a pattern change (a boundary, hb_bnd) within d rows of it can
; differ: down, line L (row vt+L) differs for a boundary r with
; vt+L-d < r <= vt+L (L = r-vt .. r-vt+d-1); up by e, for vt+L < r <=
; vt+L+e (L = r-vt-e .. r-vt-1).  Those lines drawn, nothing else; a
; jump of a whole view or more (or the first): every line
redraw:         tst     first
                beq     rw_f00
                jmp     rw_all
rw_f00:         ldd     vt
                subd    vt_old
                bne     rw_f0
                rts
rw_f0:          jsr     pc_make         ; (the cars as drawn: kept whole)
                ldab    #6              ; (the cables down to them: as
                jsr     cab_make        ; ... drawn)
                ldd     vt
                subd    vt_old
                std     rw_d            ; (signed: + down)
                ldab    #1              ; (lines drawn: the car's too)
                stab    scr
                ldd     rw_d            ; (its sign again: LDD sets N)
                bpl     rw_f1           ; (A's sign, from the STD)
                coma                    ; (up: e = -d)
                comb
                addd    #1
rw_f1:          subd    #VIEW
                bcs     rw_f1a
                jmp     rw_all
rw_f1a:
                clr     rw_end          ; (lines drawn so far: below this)
                clr     rw_end+1
                ldd     vt_old          ; the boundaries from the first
                tst     rw_d            ; ... past the lower view top
                bpl     rw_f2
                ldd     vt
rw_f2:          jsr     bnd_from
rw_b1:          ldx     bp              ; each boundary r
                ldd     0,x
                std     rw_r
                ldaa    rw_d            ; (past the view's bottom: done;
                bmi     rw_u1           ; ... down: r >= vt+VIEW, up:
                ldd     vt              ; ... r > vt_old+VIEW)
                addd    #VIEW
                std     rw_t
                ldd     rw_r
                subd    rw_t
                bcc     rw_done
                ldd     rw_r            ; (down: lo = r-vt, hi = lo+d)
                subd    vt
                std     rw_lo
                addd    rw_d
                std     rw_hi
                bra     rw_f3
rw_u1:          ldd     vt_old
                addd    #VIEW
                subd    rw_r
                bcs     rw_done
                ldd     rw_r            ; (up: hi = r-vt, lo = hi-e)
                subd    vt
                std     rw_hi
                addd    rw_d
                std     rw_lo
rw_f3:          ldd     rw_lo           ; (lo no lower than 0 and what's
                bpl     rw_f4           ; ... drawn already; hi no higher
                clra                    ; ... than the view)
                clrb
rw_f4:          std     rw_lo
                subd    rw_end
                bcc     rw_f5
                ldd     rw_end
                std     rw_lo
rw_f5:          ldd     rw_hi
                subd    #VIEW
                bcs     rw_f6
                ldd     #VIEW
                std     rw_hi
rw_f6:          ldd     rw_hi
                std     rw_end
                ldaa    rw_hi+1         ; the lines lo .. hi-1
                suba    rw_lo+1
                bls     rw_nx
                ldab    rw_lo+1
                bsr     draw_run
rw_nx:          ldx     bp
                inx
                inx
                stx     bp
                jmp     rw_b1
rw_done:        ldd     vt
                std     vt_old
                rts
rw_all:         clr     first
                clr     pc_n            ; (every line: the cars drawn after,
                clrb                    ; ... where they are now: the cables
                jsr     cab_make        ; ... down to there)
                ldaa    #1
                staa    scr
                ldaa    #VIEW
                clrb
                bsr     draw_run
                bra     rw_done

; bnd_from: D = a row: bp = the first boundary past it
bnd_from:       std     rw_t
                ldx     #hb_bnd
bf_b1:          ldd     0,x
                subd    rw_t
                bhi     bf_r
                inx
                inx
                bra     bf_b1
bf_r:           stx     bp
                rts

; draw_run: A = lines (1-VIEW), B = the first: each drawn with its row's
; pattern (the row's place and the line's stepped, not worked out anew).
; A car shown on a line (pc_tab, made by redraw: where the cars are as
; drawn) keeps its 4 bytes there: the line copied by a cp_line variant
; that leaves those two words alone (cp_tab: one for each set of cars,
; left 1, center 2, right 4).  So a car stays whole until car_draw moves
; it, not cut by the shaft meanwhile (the beam would see it).  The cars
; on the run: found once a run
draw_run:       staa    dr_n
                stab    li
                stab    dr_lo
                adda    li
                staa    dr_hi           ; (the run: li .. dr_hi-1)
                clr     pr_mask         ; (the cars on it: those on all its
                clr     pr_n            ; ... lines, as a set; any on only
                ldx     #pc_tab         ; ... some (an edge within): line by
                ldab    pc_n            ; ... line, pr_n set)
                beq     dr_f0
                stab    pr_t
dr_c1:          ldaa    0,x             ; (lines lo .. hi-1: on the run?)
                cmpa    dr_hi
                bcc     dr_c2
                ldaa    1,x
                cmpa    li
                bls     dr_c2
                ldaa    0,x             ; (on all of it?)
                cmpa    li
                bhi     dr_c3
                ldaa    1,x
                cmpa    dr_hi
                bcs     dr_c3
                ldaa    2,x
                oraa    pr_mask
                staa    pr_mask
                bra     dr_c2
dr_c3:          inc     pr_n
dr_c2:          inx
                inx
                inx
                inx
                inx
                dec     pr_t
                bne     dr_c1
dr_f0:          ldab    pr_mask         ; (the variant for the whole run)
                aslb
                ldx     #cp_tab
                abx
                ldx     0,x
                stx     dr_call+1
                ldab    li
                clra
                addd    vt
                addd    #hb_rows
                std     dr_rp
                ldaa    li
                adda    #BAR
                ldab    #ROW_BYTES
                mul
                addd    #SCREEN+31
                std     cl_d
dr_b1:          ldx     dr_rp           ; (its pattern's place)
                ldab    0,x
                inx
                stx     dr_rp
                aslb
                ldx     #hb_pp
                abx
                ldx     0,x
                tst     pr_n
                bne     dr_m
dr_call:        jsr     cp_line         ; (patched: the run's variant)
dr_nx:          ldd     cl_d
                addd    #ROW_BYTES
                std     cl_d
                inc     li
                dec     dr_n
                bne     dr_b1
                jmp     cab_run
dr_m:           stx     pr_x            ; (cars on the run: those on this
                ldx     #pc_tab         ; ... line, as a set)
                ldab    pc_n
                stab    pr_t
                clrb
dm_b1:          ldaa    li
                cmpa    0,x
                bcs     dm_nx
                cmpa    1,x
                bcc     dm_nx
                orab    2,x
dm_nx:          inx
                inx
                inx
                inx
                inx
                dec     pr_t
                bne     dm_b1
                aslb                    ; (its variant)
                ldx     #cp_tab
                abx
                ldx     0,x
                stx     dm_call+1
                ldx     pr_x
dm_call:        jsr     cp_line         ; (patched: the variant)
                bra     dr_nx

; cab_make: cab_tab, cab_n: each car's cable on the view: from its
; shaft's top (its top floor's first row) down to its top: as drawn
; (B = 6: c_ot) or where it is now (B = 0: cy - vt); each lo, past hi,
; its byte's place on the view's line 0
cab_make:       stab    cab_w
                clr     cab_n
                ldx     #cab_tab
                stx     cab_e
                ldx     #cars
cmk_b1:         stx     cab_x
                ldaa    10,x            ; (its shaft's top: lo)
                ldab    #HB_FLOOR_H
                mul
                addd    #HB_TOP
                subd    vt
                bpl     cmk_f1
                clra
                clrb
cmk_f1:         std     cab_t
                ldx     cab_x           ; (its top: hi)
                tst     cab_w
                bne     cmk_ot
                ldd     0,x
                subd    vt
                bra     cmk_f2
cmk_ot:         ldd     6,x
cmk_f2:         bmi     cmk_nx          ; (above the view: none)
                beq     cmk_nx
                std     cab_h
                subd    #VIEW           ; (no lower than the view's end)
                bcs     cmk_f3
                ldd     #VIEW
                std     cab_h
cmk_f3:         ldd     cab_t           ; (lo past hi: none)
                subd    cab_h
                bcc     cmk_nx
                ldab    9,x             ; (the cable's byte: the shaft's
                incb                    ; ... second)
                clra
                addd    #SCREEN+BAR*ROW_BYTES
                ldx     cab_e
                std     2,x
                ldaa    cab_t+1
                ldab    cab_h+1
                std     0,x
                ldab    #4
                abx
                stx     cab_e
                inc     cab_n
cmk_nx:         ldx     cab_x
                ldab    #CREC
                abx
                cpx     #cars+NCAR*CREC
                bne     cmk_b1
                rts

; cab_run: the cables on draw_run's lines (dr_lo .. dr_hi-1): their
; pixels put in (four lines a step)
cab_run:        ldab    cab_n
                beq     crn_r
                stab    cab_c
                ldx     #cab_tab
crn_b1:         ldaa    0,x             ; (lo past the run, hi before it:
                cmpa    dr_hi           ; ... none)
                bcc     crn_nx
                ldab    1,x
                cmpb    dr_lo
                bls     crn_nx
                cmpa    dr_lo           ; (lo .. hi on the run)
                bcc     crn_f1
                ldaa    dr_lo
crn_f1:         cmpb    dr_hi
                bls     crn_f2
                ldab    dr_hi
crn_f2:         stx     cab_x
                staa    cab_a
                subb    cab_a
                stab    cab_y           ; (the lines)
                ldab    #ROW_BYTES      ; (lo's place)
                mul
                addd    2,x
                std     cab_t
                ldab    cab_y
                ldx     cab_t
crn_b2:         ldaa    0,x
                oraa    #CABLE
                staa    0,x
                decb
                beq     crn_e
                ldaa    ROW_BYTES,x
                oraa    #CABLE
                staa    ROW_BYTES,x
                decb
                beq     crn_e
                ldaa    2*ROW_BYTES,x
                oraa    #CABLE
                staa    2*ROW_BYTES,x
                decb
                beq     crn_e
                ldaa    3*ROW_BYTES,x
                oraa    #CABLE
                staa    3*ROW_BYTES,x
                decb
                beq     crn_e
                pshb
                ldab    #4*ROW_BYTES
                abx
                pulb
                bra     crn_b2
crn_e:          ldx     cab_x
crn_nx:         inx
                inx
                inx
                inx
                dec     cab_c
                bne     crn_b1
crn_r:          rts

; pc_make: pc_tab, pc_n: the cars as drawn (c_ot), each its lines on the
; view (lo, past hi), shaft byte, art base (the art less 4 * its top:
; + 4 * a line, that line's art)
pc_make:        clr     pc_n
                ldx     #pc_tab
                stx     pr_e
                ldx     #cars
pm_b1:          stx     pr_c
                tst     8,x             ; (drawn at all?)
                bne     pmx1
                jmp     pm_nx
pmx1:
                ldaa    10,x            ; (lo: no higher than its shaft's
                ldab    #HB_FLOOR_H     ; ... top, nor 0)
                mul
                addd    #HB_TOP
                subd    vt_old
                std     pr_s
                ldd     vt_old          ; (the view going up: the top as the
                subd    vt              ; ... new view has it, lower: the
                bls     pmk_k           ; ... lines above it the car never
                addd    pr_s            ; ... draws, copied as the scroll's)
                std     pr_s
pmk_k:          ldd     6,x             ; (its top as drawn)
                std     pr_t
                subd    pr_s
                bpl     pmk_f0
                ldd     pr_s
                bra     pmk_f0a
pmk_f0:         ldd     pr_t
pmk_f0a:        tsta
                bpl     pm_f1
                clra
                clrb
pm_f1:          subd    #VIEW
                bcs     pmx2
                bra     pm_nx
pmx2:           ; (below the view)
                addd    #VIEW
                stab    pr_a
                ldd     pr_t            ; (hi: no lower than the view's)
                addd    #CAR_H
                bpl     pmx3
                bra     pm_nx
pmx3:
                bne     pmx4
                bra     pm_nx
pmx4:
                std     pr_v
                subd    #VIEW
                bcs     pm_f2
                ldd     #VIEW
                std     pr_v
pm_f2:          ldx     pr_e
                ldaa    pr_a
                staa    0,x
                ldaa    pr_v+1
                staa    1,x
                pshx
                ldx     pr_c
                ldaa    9,x             ; (its bit: by its shaft)
                pulx
                ldab    #1
                cmpa    #SIDE_L_B
                beq     pm_f3
                ldab    #2
                cmpa    #SHAFT_B
                beq     pm_f3
                ldab    #4
pm_f3:          stab    2,x
                clr     3,x             ; (the art's place: not used)
                clr     4,x
                ldab    #5
                abx
                stx     pr_e
                inc     pc_n
pm_nx:          ldx     pr_c
                ldab    #CREC
                abx
                cpx     #cars+NCAR*CREC
                beq     pm_r
                jmp     pm_b1
pm_r:           rts

; cp_line: X = a pattern: to the line ending at cl_d (32 bytes pushed,
; the last first; interrupts off meanwhile, the stack being the screen).
; cpv1-cpv7: the same, leaving alone the words of the cars in the set
; (bit 0 left: bytes SIDE_L_B..+3, 1 center: SHAFT_B.., 2 right:
; SIDE_R_B..): the stack stepped past them
CPV_L           equ     0               ; (the shafts' first bytes, known
CPV_C           equ     14              ; ... here: checked against the
CPV_R           equ     28              ; ... building's at the end)
cp_tab:         fdb     cp_line, cpv1, cpv2, cpv3, cpv4, cpv5, cpv6, cpv7
CPV             macro   m
                sei
                sts     cl_s
                lds     cl_d
i               set     30
                rept    16
                if      ((m&1)&&(i>=CPV_L)&&(i<CPV_L+4))||((m&2)&&(i>=CPV_C)&&(i<CPV_C+4))||((m&4)&&(i>=CPV_R)&&(i<CPV_R+4))
                des
                des
                else
                ldd     i,x
                pshb
                psha
                endif
i               set     i-2
                endm
                lds     cl_s
                cli
                rts
                endm
cpv1:           CPV     1
cpv2:           CPV     2
cpv3:           CPV     3
cpv4:           CPV     4
cpv5:           CPV     5
cpv6:           CPV     6
cpv7:           CPV     7
cp_line:        sei
                sts     cl_s
                lds     cl_d
i               set     30
                rept    16
                ldd     i,x
                pshb
                psha
i               set     i-2
                endm
                lds     cl_s
                cli
                rts


#include "gfx.asm"
#include "frame.asm"
#include "input.asm"
#include "text.asm"
#include "sound.asm"
#include "spies_bld.inc"
                CODE_CHECK
                org     LOW_USED        ; the enemies' art: in the low segment
#include "spies_art.inc"
; the play's sounds: shots (ours, theirs), an enemy hit, a door's
; creak and thud, a red door done (the jump's: by the bass's notes)
s_shot:         fcb     2, SND_TONE     ; (tight: a quick falling zip)
                fdb     240, 70
                fcb     0
s_esht:         fcb     3, SND_TONE
                fdb     400, 90
                fcb     0
s_hit:          fcb     3, SND_NOISE
                fdb     500, 0
                fcb     10, SND_TONE|SND_PWM    ; (its fall plucked, low and
                fdb     900, 90                 ; ... long: a heavy thud dying
                fcb     128, -12                ; ... away)
                fcb     0
s_creak:        fcb     8, SND_NOISE    ; (a door opening: a hushed whoosh)
                fdb     3200, -180
                fcb     0
s_shut:         fcb     1, SND_NOISE    ; (a door shut: its latch, tk-tk)
                fdb     700, 0
                fcb     2, SND_REST
                fdb     0, 0
                fcb     1, SND_NOISE
                fdb     1100, 0
                fcb     0
s_got:          fcb     4, SND_TONE
                fdb     339, 0          ; (E6)
                fcb     4, SND_TONE
                fdb     254, 0          ; (A6)
                fcb     0
; van_mk (here in the low segment: run once): the van's art at a shift of 2 pixels (VAN_S2, in the screen's
; gutter), from shift 0's: each row's bytes a nibble on
VAN_S2          equ     $5B00           ; (under US_M8's end: free RAM)
van_mk:         ldx     #van_art
                stx     sp_s
                ldx     #VAN_S2
                stx     sp_d
                ldaa    #VAN_H
                staa    sp_cnt
vm_b1:          clr     sp_t            ; (each row: nothing left of it)
                ldaa    #VAN_B
                staa    sp_t+1
vm_b2:          ldx     sp_s
                ldab    0,x
                inx
                stx     sp_s
                ldaa    sp_t            ; (the byte before's last two
                stab    sp_t            ; ... pixels, this one's first two)
                lsrd
                lsrd
                lsrd
                lsrd
                ldx     sp_d
                stab    0,x
                inx
                stx     sp_d
                dec     sp_t+1
                bne     vm_b2
                dec     sp_cnt
                bne     vm_b1
                rts
; the death's notes (die_line): plucked, an octave over the bass's, the
; last rung out slower
bh_a3:          fcb     15, SND_TONE|SND_PWM
                fdb     2034, 0
                fcb     128, -8
                fcb     0
bh_f3:          fcb     15, SND_TONE|SND_PWM
                fdb     2563, 0
                fcb     128, -8
                fcb     0
bh_d3:          fcb     15, SND_TONE|SND_PWM
                fdb     3047, 0
                fcb     128, -8
                fcb     0
bh_c3:          fcb     30, SND_TONE|SND_PWM
                fdb     3420, 0
                fcb     128, -3
                fcb     0
                LOW_CHECK

; ------------------------------------------------------------ SPIESBEG
; SPIESBEG.BIN: at OVL2_BASE (over US_M9, made again after), loaded by
; secrets when a building's red doors are placed; split off as SPIESEND
                org     OVL2_BASE
; place_secrets: every floor's door rows back to its all-blue line; then
; 4 + level groups chosen (10 at most): the first at random, each next
; at random among those (not chosen) farthest from all chosen, the
; distance two a floor apart and one to the other side (simulated over
; thousands of games: evenest spread, still varied); on each, a door at
; random made orange-red
place_secrets:  clr     bg_line         ; (a new building: the bass line from
                clr     bg_line+1       ; ... its start, fresh)
                jsr     mix_seed
ps_seeded:                              ; (tests set the seed here: the
                                        ; ... layout then theirs, whatever
                                        ; ... the timer)
                ldx     #hb_floor       ; (each floor: its slot its door
                clr     ps_k            ; ... line, its knob line, all blue;
ps_b0:          stx     ps_f            ; ... its door rows on them; no red)
                ldab    2,x
                ldaa    ps_k
                jsr     ps_copy
                ldx     ps_f
                ldab    7,x
                ldaa    ps_k
                adda    #NSLOT
                jsr     ps_copy
                ldaa    ps_k
                adda    #HB_SLOT0
                jsr     ps_rows
                ldaa    ps_k
                adda    #HB_SLOT0+NSLOT
                jsr     ps_krow
                ldx     #fl_red
                ldab    ps_k
                abx
                clr     0,x
                inc     ps_k
                ldx     ps_f
                ldab    #8
                abx
                cpx     #hb_floor+NFLOORS*8
                bne     ps_b0
                ldx     #g_used         ; (nothing chosen: distances far;
ps_b1:          clr     0,x             ; ... the narrow floors' groups out
                ldaa    #$FF            ; ... of it: no red doors till the
                staa    24,x            ; ... building's wide)
                cpx     #g_used+2*RED_F
                bcc     ps_b1b
                inc     0,x
ps_b1b:         inx
                cpx     #g_used+24
                bne     ps_b1
                ldaa    lvl             ; (how many: 4 + level, 10 at most)
                adda    #4
                cmpa    #10
                bls     ps_f0
                ldaa    #10
ps_f0:          staa    ps_n
                staa    reds_left
ps_b2:          jsr     rnd             ; the first: any group of the wide
                andb    #31             ; ... floors
                cmpb    #24
                bcc     ps_b2
                cmpb    #2*RED_F
                bcs     ps_b2
                stab    ps_g
ps_b3:          jsr     ps_place        ; place it; then the next
                dec     ps_n
                bne     ps_f1
                clr     pl_n            ; (drawn anew: nothing to paint;
                ldx     #da_tab         ; ... no door open)
ps_da:          clr     2,x
                ldab    #DA_REC
                abx
                cpx     #da_tab+4*DA_REC
                bne     ps_da
                rts
ps_f1:          clr     ps_best         ; (the farthest's distance)
                ldx     #g_used
ps_b4:          tst     0,x
                bne     ps_f2
                ldaa    24,x
                cmpa    ps_best
                bls     ps_f2
                staa    ps_best
ps_f2:          inx
                cpx     #g_used+24
                bne     ps_b4
                bsr     ps_count        ; (candidates: how many that far)
                stab    ps_cnt
ps_b5:          jsr     rnd             ; (one of them at random)
                andb    #31
                cmpb    ps_cnt
                bcc     ps_b5
                stab    ps_k
                ldx     #g_used         ; (the k'th)
                clrb
ps_b6:          tst     0,x
                bne     ps_f4
                ldaa    24,x
                cmpa    ps_best
                bcs     ps_f4
                tst     ps_k
                beq     ps_f5
                dec     ps_k
ps_f4:          inx
                incb
                bra     ps_b6
ps_f5:          stab    ps_g
                bra     ps_b3
; ps_count: B = the groups not chosen at ps_best or farther
ps_count:       ldx     #g_used
                clrb
pc_b1:          tst     0,x
                bne     pc_f1
                ldaa    24,x
                cmpa    ps_best
                bcs     pc_f1
                incb
pc_f1:          inx
                cpx     #g_used+24
                bne     pc_b1
                rts

RED_F           equ     4               ; (the first floor with red doors: the
                                        ; ... building's wide from there)
; ps_place: group ps_g chosen: a door of the group made red (orange)
; in its floor's slot, every group's distance brought down to its
; distance from this one
ps_place:       ldab    ps_g
                ldx     #g_used
                abx
                inc     0,x
                cmpb    #2*SIDE_F+2     ; (under the center shaft, the hall:
                bcs     pp_f0           ; ... a group, its two halves used)
                eorb    #1
                ldx     #g_used
                abx
                inc     0,x
                eorb    #1
pp_f0:          lsrb                    ; (its floor's record)
                stab    ds_f
                ldaa    #8
                mul
                addd    #hb_floor
                std     ps_f
                ldx     ps_f            ; the group's doors: left 0 .. split-1,
                clra                    ; ... right split .. n-1
                ldab    6,x
                ldaa    ps_g
                anda    #1
                beq     pp_f2
                ldaa    6,x             ; (right: from split, n - split doors)
                ldab    3,x
                subb    6,x
                bra     pp_f3
pp_f2:          clra                    ; (left: from 0, split doors)
pp_f3:          staa    ps_lo
                stab    ps_k
pp_b2:          jsr     rnd             ; (one at random)
                andb    #3
                cmpb    ps_k
                bcc     pp_b2
                addb    ps_lo
                stab    ds_d
                jsr     d_bit           ; (red: its bit, its fill)
                oraa    0,x
                staa    0,x
                ldaa    c_orng
                staa    ds_c
                clr     ds_w
                jsr     door_set
                ldx     #g_used         ; every group's distance: no more
                clrb                    ; ... than its distance from this
pp_b4:          stab    ps_k
                tba                     ; (2 * floors apart)
                lsra
                psha
                ldaa    ps_g
                lsra
                staa    ps_cnt
                pula
                suba    ps_cnt
                bcc     pp_f4
                nega
pp_f4:          asla
                staa    ps_cnt
                ldaa    ps_k            ; (+1 the other side)
                eora    ps_g
                anda    #1
                adda    ps_cnt
                cmpa    24,x
                bcc     pp_f5
                staa    24,x
pp_f5:          inx
                ldab    ps_k
                incb
                cmpb    #24
                bcs     pp_b4
                rts
; ps_krow: A = a pattern: floor ps_f's knobs' row set to it
ps_krow:        psha
                ldx     ps_f
                ldd     0,x
                addd    #hb_rows+KNOB_ROW
                std     ps_d
                ldx     ps_d
                pula
                staa    0,x
                rts

; ps_copy: B = a pattern, A = a slot: the pattern copied into it
ps_copy:        psha
                aslb
                ldx     #hb_pp
                abx
                ldd     0,x
                std     ps_kl
                pula
                ldab    #32
                mul
                addd    #hb_slots
                std     ps_ks
                ldab    #32
pcp_b1:         ldx     ps_kl
                ldaa    0,x
                inx
                stx     ps_kl
                ldx     ps_ks
                staa    0,x
                inx
                stx     ps_ks
                decb
                bne     pcp_b1
                rts

; ps_rows: A = a pattern: the door rows of floor ps_f set to it
ps_rows:        psha                    ; (LDD takes A)
                ldx     ps_f
                ldd     0,x
                addd    #hb_rows
                std     ps_d
                ldx     ps_d
                pula
                ldab    #DOOR_LINES
ps_r1:          staa    0,x
                inx
                decb
                bne     ps_r1
                rts

                if      *>OVL2_END+1
                error   "SPIESBEG's past OVL2_END"
                endif

; ------------------------------------------------------------ the overlay
; SPIESEND.BIN: at OVL_BASE (the screen's gutter), loaded by ovl_ld when
; the van's gone (the news); assembled with the game (its symbols),
; split off by tools/split.py.  Its entries: a jump each
                org     OVL_BASE
                jmp     ov_news
                jmp     ov_step
; ov_news: the news up; the fanfare (sine music, the whole CPU:
; SPIESMUS.BIN over the enemies' art, put back by new_bld); then the bonus
; on the score, a ding; then a while (or SPACE)
ov_news:        ldaa    #60             ; (2 s after the bonus)
                staa    sc_t
                jsr     sc_news
                ldd     #s_mus
                jsr     file_ld
                bcs     on_b            ; (not there: no fanfare)
                ldaa    #1
                staa    art_gone
                ldx     spy_art         ; (the fanfare: the file's first)
                jsr     sdm_play
on_b:           jmp     sc_bonus
s_ding:         fcb     12, SND_TONE    ; (a ding: G6)
                fdb     285, 0
                fcb     0
s_mus:          fcc     "SPIESMUS"
; ov_step: an update of the news (sc_ph 5): carry clear, on; set, over
; (A 0: the next building)
ov_step:        dec     sc_t            ; (the news a while, or SPACE)
                beq     psc_new
                tst     pm_fire
                bne     psc_new
                clc
                rts
psc_new:        clra                    ; (over: the next building)
                sec
                rts

; sc_news: BUILDING n CLEARED / MISSION ACCOMPLISHED!, big, mid-view
sc_news:        ldx     #s_bld          ; ("BUILDING ", n, " CLEARED")
                ldd     #s_bld1
                jsr     str_cpy
                ldaa    lvl             ; (n: its digits)
                clrb
snw_b1:         cmpa    #10
                bcs     snw_f1
                suba    #10
                incb
                bra     snw_b1
snw_f1:         psha
                tstb
                beq     snw_f2
                addb    #'0'
                stab    0,x
                inx
snw_f2:         pula
                adda    #'0'
                staa    0,x
                inx
                ldd     #s_bld2
                jsr     str_cpy
                clr     0,x
                ldx     #TXT_AT(BAR+48,3)   ; (a black box round its two
                ldd     #26*256+44          ; ... lines: 8 lines, 2 bytes each
                jsr     box_clr             ; ... side; the bonus's after)
                ldaa    c_orng          ; (orange: it shows on the building)
                staa    txt_col
                ldx     #TXT_AT(BAR+56,7)
                ldd     #s_bld
                jsr     txt_str2
                ldx     #TXT_AT(BAR+76,5)
                ldd     #s_done
                jmp     txt_str2
; sc_bonus: after the fanfare, the bonus: its line, on the score, a ding
sc_bonus:       clr     bonus           ; (the bonus: 1,000 a building, the
                clr     bonus+2         ; ... tenth on 10,000)
                ldaa    lvl
                cmpa    #10
                bcs     snw_b0
                ldaa    #$01
                staa    bonus
                clr     bonus+1
                bra     snw_b9
snw_b0:         asla
                asla
                asla
                asla
                staa    bonus+1
snw_b9:         ldx     #TXT_AT(BAR+92,3)   ; (the box on down, then BONUS
                ldd     #26*256+22          ; ... n000)
                jsr     box_clr
                ldx     #TXT_AT(BAR+96,10)
                ldd     #s_bonus
                jsr     txt_str2
                tst     bonus
                beq     snw_b8
                ldd     #s_10k
                jsr     txt_str2
                bra     snw_tl
snw_b8:         pshx                    ; (its 4 digits: n000)
                ldx     #s_bld
                ldaa    bonus+1
                lsra
                lsra
                lsra
                lsra
                adda    #'0'
                staa    0,x
                ldaa    #'0'
                staa    1,x
                staa    2,x
                staa    3,x
                clr     4,x
                pulx
                ldd     #s_bld
                jsr     txt_str2
; then its tally: on the score a tenth at a time, a sine blip each (the
; music loaded: SPIESMUS.BIN), a chord at the end (else a square ding);
; SPACE: the rest at once.  An extra life: its jingle after
snw_tl:         clr     tl_st
                clr     tl_st+2
                ldaa    bonus+1         ; (a tenth: a digit down)
                lsra
                lsra
                lsra
                lsra
                ldab    bonus
                aslb
                aslb
                aslb
                aslb
                aba
                staa    tl_st+1
                ldaa    lives
                staa    tl_lv
                clr     tl_q
                ldaa    #10
                staa    tl_n
tl_b1:          ldx     #tl_st
                jsr     add_pts
                jsr     bar_show
                tst     art_gone
                beq     tl_f1
                tst     tl_q
                bne     tl_f1
                ldx     spy_art+2       ; (the blip)
                jsr     sdm_play
                bcc     tl_f1
                inc     tl_q            ; (SPACE: no more)
tl_f1:          dec     tl_n
                bne     tl_b1
                ldaa    lives
                cmpa    tl_lv
                bne     tl_life
                tst     tl_q
                bne     tl_r
                tst     art_gone
                beq     tl_sq
                ldx     spy_art+4       ; (the chord)
                jmp     sdm_play
tl_sq:          ldx     #s_ding
                ldaa    #5
                jmp     snd_play
tl_life:        ldx     #s_life
                ldaa    #7
                jmp     snd_play
tl_r:           rts
; box_clr: X = a screen place, A = bytes across, B = lines: all black
box_clr:        staa    sp_t
bxc_b1:         ldaa    sp_t
                pshx
bxc_b2:         clr     0,x
                inx
                deca
                bne     bxc_b2
                pulx
                pshb
                ldab    #ROW_BYTES
                abx
                pulb
                decb
                bne     bxc_b1
                rts
; str_cpy: X = to, D = a string (0 ended): copied (not the 0); X past it
str_cpy:        std     sk_l
scp_b1:         pshx
                ldx     sk_l
                ldaa    0,x
                inx
                stx     sk_l
                pulx
                tsta
                beq     scp_r
                staa    0,x
                inx
                bra     scp_b1
scp_r:          rts
s_bld1:         fcc     "BUILDING "
                fcb     0
s_bld2:         fcc     " CLEARED"
                fcb     0
s_done:         fcc     "MISSION ACCOMPLISHED!"
                fcb     0
s_bonus:        fcc     "BONUS "
                fcb     0
s_10k:          fcc     "10000"
                fcb     0
; the getaway's sounds: the van's door, its engine pulling away, the news
#include "sdmusic.asm"
                if      *>OVL_END+1
                error   "the overlay's past OVL_END"
                endif

; ------------------------------------------------------------ SPIESOVR
; SPIESOVR.BIN: GAME OVER and the best score (SPIES.HI), run at OVL2_BASE
; (where SPIESBEG runs, over US_M9: made again by new_bld), assembled at
; OVL3_ORG out of SPIESBEG's way; loaded by go_ld at the start (the best
; read) and when the game's over.  Its entries: a jump each
                org     OVL3_ORG
                phase   OVL2_BASE
                jmp     hi_load
                jmp     go_step
                jmp     ov_over
; go_step: an update of GAME OVER (sc_ph 10): carry clear, on; set,
; over (A 1: a new game)
go_step:
psc_ov:         dec     sc_t            ; (GAME OVER a while, or SPACE:
                beq     psc_ng          ; ... a new game)
                tst     pm_fire
                bne     psc_ng
                clc
                rts
psc_ng:         sei                     ; (over: the title, over our main
                ldaa    TCSR            ; ... segment: our frame tick off first,
                anda    #~TCSR_EOCI&$FF ; ... its handler about to be loaded over;
                staa    TCSR            ; ... not there: a new game, the tick on)
                ldab    #1              ; (the colors, for the title: 1 as
                ldaa    c_orng          ; ... they are, 2 swapped; told after
                cmpa    #TXT_BLUE       ; ... it's loaded, over our variables)
                bne     png_f0
                incb
png_f0:         pshb
                ldd     #s_ttl2
                jsr     file_ld
                pulb
                bcs     png_f1
                stab    TTL_SIG+4
                jmp     TTL_ENTRY
png_f1:         jsr     frame_init
                ldaa    #1
                sec
                rts
s_ttl2:         fcc     "SPIESTTL"


; ov_over: GAME OVER, big, mid-view (a sad sound), a while, then a new
; game
ov_over:        jsr     hi_new          ; (a new best: saved)
                ldaa    #4
                staa    p_mode
                ldaa    #10
                staa    sc_ph
                ldaa    #150
                staa    sc_t
                ldx     #TXT_AT(BAR+58,9)   ; (a black box round it: 8 lines,
                ldd     #13*256+26          ; ... 2 bytes, each side)
                jsr     go_box
                ldaa    c_orng
                staa    txt_col
                ldx     #TXT_AT(BAR+66,11)
                ldd     #s_over
                jsr     txt_str2
                ldd     #s_sad          ; (its tune in sine: SPIESSAD's
                jsr     file_ld         ; ... second, over the enemies'
                bcs     ov_sq           ; ... art: new_bld puts it back)
                ldaa    #1
                staa    art_gone
                jsr     LOW_USED+6
                ldaa    frame_count
                staa    nextt
                rts
ov_sq:          ldx     #s_gover        ; (not there: a sad sound)
                ldaa    #9
                jmp     snd_play
s_gover:        fcb     8, SND_TONE
                fdb     1356, 0
                fcb     8, SND_TONE
                fdb     1520, 0
                fcb     8, SND_TONE
                fdb     1708, 0
                fcb     20, SND_TONE
                fdb     2283, 30
                fcb     0
s_over:         fcc     "GAME OVER"
                fcb     0
; go_box: X = a screen place, A = bytes across, B = lines: all black
go_box:         staa    sp_t
gbx_b1:         ldaa    sp_t
                pshx
gbx_b2:         clr     0,x
                inx
                deca
                bne     gbx_b2
                pulx
                pshb
                ldab    #ROW_BYTES
                abx
                pulb
                decb
                bne     gbx_b1
                rts

; ---- the best score
; In SPIES.HI on the SD card: "HS", the score (3 BCD bytes), a checksum
; (the sum of the five), as the other games keep theirs.  Read at start,
; written when a game ends with a new best, through the MCX32-SD BIOS's
; data-file calls; a missing or bad file is 0, card errors are ignored.
hi_pb:          ldx     #ovl_pb         ; (the parameter block: zeros, then
                ldab    #PB_SIZE        ; ... the name, A = access | file)
hp_b1:          clr     0,x
                inx
                decb
                bne     hp_b1
                staa    ovl_pb+PB_MODE
                ldd     #s_hifile
                std     ovl_pb+PB_NAME
                ldaa    #S_HIFILE_LEN
                staa    ovl_pb+PB_NLEN
                ldd     #hi_buf
                std     ovl_pb+PB_BUF
                ldd     #HI_SIZE
                std     ovl_pb+PB_LEN
                rts
hi_bios:        clra                    ; (B = the function)
                ldx     #ovl_pb
                jmp     MCX_BIOS
hi_load:        ldaa    #HI_FILE        ; (closed first, as BASIC does)
                bsr     hi_pb
                ldab    #BIOS_CLOSE
                bsr     hi_bios
                ldaa    #PB_IN|HI_FILE
                bsr     hi_pb
                ldab    #BIOS_OPEN
                bsr     hi_bios
                bcs     hl_r            ; (none yet: 0)
                ldab    #BIOS_READ
                bsr     hi_bios
                ldaa    #HI_FILE
                staa    ovl_pb+PB_MODE
                ldab    #BIOS_CLOSE
                bsr     hi_bios
                ldd     hi_buf          ; (ours, and whole?)
                subd    #'H'*256+'S'
                bne     hl_r
                bsr     hi_sum
                cmpa    hi_buf+5
                bne     hl_r
                ldd     hi_buf+2
                std     hi
                ldaa    hi_buf+4
                staa    hi+2
hl_r:           rts
hi_sum:         ldx     #hi_buf         ; (A = the sum of the first five)
                clra
                ldab    #5
hs_b1:          adda    0,x
                inx
                decb
                bne     hs_b1
                rts
; hi_new: the game's over: a score that's the best (not 0) saved
hi_new:         ldd     score
                subd    hi
                bne     hl_r
                ldaa    score+2
                cmpa    hi+2
                bne     hl_r
                ldd     score
                bne     hi_save
                tst     score+2
                beq     hl_r
hi_save:        ldd     #'H'*256+'S'
                std     hi_buf
                ldd     hi
                std     hi_buf+2
                ldaa    hi+2
                staa    hi_buf+4
                bsr     hi_sum
                staa    hi_buf+5
                ldaa    #HI_FILE
                jsr     hi_pb
                ldab    #BIOS_CLOSE
                jsr     hi_bios
                ldaa    #PB_OUT|HI_FILE ; (made if it's new)
                jsr     hi_pb
                ldab    #BIOS_OPEN
                jsr     hi_bios
                bcs     hv_r
                ldab    #BIOS_WRITE
                jsr     hi_bios
                ldaa    #PB_OUT|HI_FILE ; (an output file's close)
                staa    ovl_pb+PB_MODE
                ldab    #BIOS_CLOSE
                jmp     hi_bios
hv_r:           rts
s_hifile:       fcc     "SPIES.HI"
S_HIFILE_LEN    equ     *-s_hifile
hi_buf:         fcb     0, 0, 0, 0, 0, 0
                if      *>OVL2_END+1
                error   "SPIESOVR's past OVL2_END"
                endif
                dephase

; ------------------------------------------------------------ SPIESINT
; SPIESINT.BIN: the intro, the helicopter bringing us to the roof: run
; over the enemies' art (LOW_USED to art_end: SPIESART.BIN puts it back
; after), assembled at INT_ORG out of the way; loaded by intro, with
; SPIESEND in the gutter (its sine music player).  Its last bytes are
; the building's first rows (hb_rows: those over the art), all 0: sky.
;
; The view from row 0: the night sky, the moon, the roof and the top
; floor at its bottom.  The music, the picture still; the helicopter
; heard, then seen, coming down slowly, its rotor turning; its line let
; down; we climb down it to the roof and stand a moment; the line up,
; the helicopter away up, its sound dying.  Silence: we walk left to the
; hatch, it opens, we drop through, it shuts.  The view scrolls down to
; the game's start (us in the top floor's hall, under the hatch; the
; center car waiting at the top for us); dum, dum, dum-dum.  SPACE (or
; any key in the music): straight to the start.  A building after the
; first: from us on its roof (no music, no helicopter), to the hatch
INT_ROOF        equ     HB_TOP-8        ; the roof's first line (the view at 0)
INT_HOVER       equ     25              ; the helicopter's top line, hovering
INT_ROPE0       equ     INT_HOVER+28    ; its line: from under it to just
INT_ROPE1       equ     INT_ROOF-8      ; ... over the roof
INT_STAND       equ     INT_ROOF-32     ; our top line, on the roof
INT_X0          equ     60              ; our x on the line (byte 15),
INT_HX          equ     HATCH_X+2       ; ... at the hatch (2 in)
INT_CLIP        equ     INT_ROOF+14     ; (dropping: seen down to here)
INT_HB          equ     HATCH_X/4       ; the hatch's first byte (of 3)
INT_HC          equ     10              ; the helicopter's first byte (of 12)
                org     INT_ORG
                phase   LOW_USED
int_go:         sts     in_sp
                ldaa    c_orng          ; (the colors swapped (the title's
                cmpa    #TXT_BLUE       ; ... check): our art's and the stars'
                bne     ig_f2           ; ... too)
                ldx     #int_heli
ig_b1:          jsr     ig_sw
                inx
                cpx     #int_art_e
                bne     ig_b1
                ldx     #int_stars      ; (line, byte, its bits; 0: the end)
ig_b2:          tst     0,x
                beq     ig_f2
                inx
                inx
                jsr     ig_sw
                inx
                bra     ig_b2
ig_f2:          ldaa    frame_count
                staa    in_next
                ldaa    #1              ; (SPACE held now: no skip till it's
                staa    in_prev         ; ... let go)
                staa    p_mode          ; us: in the top floor's hall, under
                clr     p_fl            ; ... the hatch, facing right (drawn
                clr     p_side          ; ... once we've dropped in); the
                ldaa    #INT_HX         ; ... center car empty, waiting
                staa    plr+S_X
                clr     cars+13
                ldd     #0              ; the view from row 0
                std     vt
                std     vt_to
                ldaa    #1
                staa    first
                jsr     redraw
                jsr     doors_paint
                jsr     cars_draw
                clr     scr
                inc     st_d            ; (the bar's numbers)
                jsr     bar_show
                ldx     #int_stars      ; the stars: line, byte, its bits
is_b1:          stx     in_e
                ldaa    0,x
                beq     is_f1
                jsr     in_addr
                stx     in_d
                ldx     in_e
                ldab    1,x
                ldaa    2,x
                ldx     in_d
                abx
                staa    0,x
                ldx     in_e
                inx
                inx
                inx
                bra     is_b1
is_f1:          ldx     #int_moon       ; the moon
                stx     in_s
                ldaa    #2
                staa    in_w
                ldaa    #10
                staa    in_l
im_b1:          ldaa    in_l
                ldab    #25
                jsr     in_row2
                inc     in_l
                inc     in_l
                ldaa    in_l
                cmpa    #10+2*INT_MOON_H
                bne     im_b1
                ldaa    lvl             ; (a building after the first: we're
                deca                    ; ... on its roof already, a moment;
                beq     im_up           ; ... then the hatch: the frame
                jsr     frame_init      ; ... tick on, as the music leaves
                clr     in_next         ; ... it)
                ldaa    c_orng          ; ENTERING BUILDING n..., big, in
                staa    txt_col         ; ... the sky
                ldx     #TXT_AT(BAR+50,5)
                ldd     #int_ent
                jsr     txt_str2
                ldaa    lvl             ; (n: its digits)
                clrb
ie_b1:          cmpa    #10
                bcs     ie_f1
                suba    #10
                incb
                bra     ie_b1
ie_f1:          psha
                tstb
                beq     ie_f2
                tba
                adda    #'0'
                jsr     txt_char2
ie_f2:          pula
                adda    #'0'
                jsr     txt_char2
                ldd     #int_dots
                jsr     txt_str2
                ldaa    #INT_X0
                staa    in_x
                clr     in_pose
                jsr     in_walk
                ldaa    #30
                jsr     in_pause
                jmp     iw_b1
im_up:          jsr     in_wait         ; (the keys let go first: one down
                tst     joy             ; ... would stop the music)
                bne     im_up
                ldx     #tune_intro     ; the music
                jsr     sdm_play
                bcc     im_f1
                jmp     in_skip
im_f1:          ldaa    frame_count     ; (its frame count: from 0 again)
                staa    in_next
                ldaa    #15             ; (a moment's silence)
                jsr     in_pause
                ldaa    #4              ; the helicopter heard, far off,
                staa    in_chop         ; ... then nearer (a chop every 3
                                        ; ... updates at most: any closer
                                        ; ... and it blurs into a hiss)
                staa    in_cc
                ldaa    #20
                jsr     in_pause
                ldaa    #3
                staa    in_chop
                ldaa    #25
                jsr     in_pause
                ldaa    #-30            ; seen: coming down (slower near
                staa    in_y            ; ... the end)
                ldaa    #1
                staa    in_hon
                staa    in_mv
ih_b1:          inc     in_y
                jsr     in_wait
                ldaa    in_y
                cmpa    #INT_HOVER-12
                blt     ih_f1
                jsr     in_wait
ih_f1:          ldaa    in_y
                cmpa    #INT_HOVER
                bne     ih_b1
                clr     in_mv           ; hovering
                ldaa    #15
                jsr     in_pause
                ldaa    #INT_ROPE0      ; its line let down
                staa    in_l
ir_b1:          ldaa    in_l
                jsr     in_rope
                inc     in_l
                ldaa    in_l
                jsr     in_rope
                inc     in_l
                jsr     in_wait
                ldaa    in_l
                cmpa    #INT_ROPE1
                bcs     ir_b1
                ldaa    #10
                jsr     in_pause
                ldaa    #INT_ROPE0      ; us down it, hand over hand
                staa    in_t
ic_b1:          jsr     in_hang
                jsr     in_wait
                jsr     in_wait
                inc     in_t
                ldaa    in_t
                cmpa    #INT_STAND+1
                bne     ic_b1
                ldaa    #INT_X0         ; on the roof, standing (facing
                staa    in_x            ; ... left): a moment
                clr     in_pose
                jsr     in_walk
                ldaa    #30
                jsr     in_pause
                ldaa    #INT_STAND-1    ; the line up
                staa    in_l
iu_b1:          ldaa    in_l
                jsr     in_unrope
                dec     in_l
                ldaa    in_l
                jsr     in_unrope
                dec     in_l
                jsr     in_wait
                ldaa    in_l
                cmpa    #INT_ROPE0
                bcc     iu_b1
                ldaa    #1              ; the helicopter away up
                staa    in_mv
ia_b1:          dec     in_y
                ldaa    in_y
                cmpa    #INT_HOVER-8
                bgt     ia_f1
                dec     in_y
ia_f1:          jsr     in_wait
                ldaa    in_y
                cmpa    #-30
                bgt     ia_b1
                clr     in_hon
                ldaa    #3              ; its sound dying
                staa    in_chop
                ldaa    #15
                jsr     in_pause
                ldaa    #4              ; (far off: 3.5 s)
                staa    in_chop
                ldaa    #105
                jsr     in_pause
                clr     in_chop
                ldaa    #20             ; silence
                jsr     in_pause
iw_b1:          ldaa    in_x            ; us to the hatch: 2 pixels every
                suba    #2              ; ... other update, a step's pose
                staa    in_x            ; ... each 4
                lsra
                lsra
                anda    #1
                staa    in_pose
                jsr     in_walk
                jsr     in_wait
                jsr     in_wait
                ldaa    in_x
                cmpa    #INT_HX
                bne     iw_b1
                clr     in_pose
                jsr     in_walk
                ldaa    #10
                jsr     in_pause
                ldx     #s_creak        ; the hatch open: its panel gone, its
                ldaa    #2              ; ... lid up beside it
                jsr     snd_play
                ldaa    #INT_ROOF
                staa    in_l
ho_b1:          ldaa    in_l
                jsr     in_clr3
                inc     in_l
                ldaa    in_l
                cmpa    #INT_ROOF+8
                bne     ho_b1
                ldaa    #$0F
                jsr     in_lid
                ldaa    #12
                jsr     in_pause
                ldaa    #INT_STAND      ; us down through it, falling
                staa    in_t
                ldaa    #1
                staa    in_v
id_b1:          jsr     in_drop
                jsr     in_wait
                ldaa    in_t
                adda    in_v
                staa    in_t
                ldaa    in_v
                cmpa    #4
                beq     id_f1
                inc     in_v
id_f1:          ldaa    in_t
                cmpa    #INT_CLIP
                bcs     id_b1
                ldaa    #INT_STAND      ; (all of us gone: those lines
                staa    in_l            ; ... black)
id_b2:          ldaa    in_l
                jsr     in_clr3
                inc     in_l
                ldaa    in_l
                cmpa    #INT_CLIP
                bne     id_b2
                jsr     player_draw     ; us below, in the hall
                ldaa    #12
                jsr     in_pause
                ldaa    #8              ; the hatch shut (the roof's lines
                ldab    #INT_ROOF       ; ... anew), its lid down
                jsr     draw_run
                clra
                jsr     in_lid
                ldx     #s_shut
                ldaa    #2
                jsr     snd_play
                ldaa    #20
                jsr     in_pause
                ldd     #VT0            ; the view down to the start
                std     vt_to
isc_b1:         jsr     in_wait
                jsr     view_move
                jsr     redraw
                jsr     doors_paint
                jsr     cars_draw
                jsr     player_draw
                clr     scr
                ldd     vt
                subd    #VT0
                bne     isc_b1
                ldaa    #10
                jsr     in_pause
                inc     sdm_hold        ; dum, dum, dum-dum (whole: keys
                ldx     #tune_sting     ; ... pressed still from the last
                jsr     sdm_play        ; ... building don't cut it short)
                clr     sdm_hold
                rts

; in_skip: SPACE: straight to the start (the screen all anew)
in_skip:        lds     in_sp
                jsr     snd_stop
                ldd     #VT0
                std     vt
                std     vt_to
                ldaa    #1
                staa    first
                rts

; ig_sw: the byte at X, its pixels' two bits swapped (orange, blue)
ig_sw:          ldaa    0,x
                tab
                anda    #$AA
                lsra
                andb    #$55
                aslb
                aba
                staa    0,x
                rts

; in_pause: A = updates: waited
in_pause:       staa    in_n
ip_b1:          bsr     in_wait
                dec     in_n
                bne     ip_b1
                rts

; in_wait: an update's wait (2 frames from the last's start; late: from
; now), the sound's step, the rotor's chop, the helicopter drawn (its
; rotor turning); SPACE pressed anew: the skip
in_wait:        ldaa    frame_count
                suba    in_next
                bmi     in_wait
                ldaa    frame_count
                adda    #2
                staa    in_next
                jsr     snd_frame
                tst     in_chop
                beq     iwt_f1
                dec     in_cc
                bne     iwt_f1
                ldaa    in_chop
                staa    in_cc
                ldx     #s_chop
                ldaa    #1
                jsr     snd_play
iwt_f1:         tst     in_hon
                beq     iwt_f2
                ldaa    in_hf
                eora    #1
                staa    in_hf
                bsr     in_heli
iwt_f2:         jsr     kbd_read
                ldaa    joy
                anda    #J_FIRE
                ldab    in_prev
                staa    in_prev
                tsta
                beq     iwt_r
                tstb
                beq     in_skip
iwt_r:          rts

; in_heli: the helicopter, its top at line in_y (signed), its rotor's
; frame in_hf; moving (in_mv): a blank row above and below it too
in_heli:        ldaa    #12
                staa    in_w
                ldx     #int_heli
                stx     in_s
                clr     in_row
                ldaa    in_y
                staa    in_hl
                tst     in_mv
                beq     ihd_b1
                suba    #2
                bsr     in_blank2
ihd_b1:         ldaa    in_hl
                ldab    #INT_HC
                tst     in_row            ; (the other frame: its blade, row
                bne     ihd_n           ; ... 0)
                tst     in_hf
                beq     ihd_n
                ldx     #int_heli_b0
                stx     in_s
                jsr     in_row2
                ldx     #int_heli+12
                stx     in_s
                bra     ihd_t
ihd_n:          jsr     in_row2
ihd_t:          tst     in_hf           ; (and its tail rotor: rows 3-9's
                beq     ihd_nx          ; ... first bytes)
                ldab    in_row
                subb    #3
                bcs     ihd_nx
                cmpb    #7
                bcc     ihd_nx
                ldx     #int_heli_bt
                abx
                ldaa    0,x
                staa    in_b
                ldaa    in_hl
                ldab    #INT_HC
                jsr     in_put
                ldaa    in_hl
                inca
                ldab    #INT_HC
                jsr     in_put
ihd_nx:         inc     in_hl
                inc     in_hl
                inc     in_row
                ldaa    in_row
                cmpa    #INT_HELI_H
                bne     ihd_b1
                tst     in_mv
                beq     ihd_r
                ldaa    in_hl
                bra     in_blank2
ihd_r:          rts
; in_blank2: A = a line: it and the next black under the helicopter
in_blank2:      staa    in_l2
                ldx     in_s
                pshx
                ldx     #int_zero
                stx     in_s
                ldab    #INT_HC
                bsr     in_line
                ldaa    in_l2
                inca
                ldab    #INT_HC
                bsr     in_line
                pulx
                stx     in_s
                rts

; in_row2: A = a line, B = a byte across, in_s = a row (in_w bytes): on
; that line and the next; in_s past it
in_row2:        staa    in_l2
                stab    in_c2
                bsr     in_line
                ldaa    in_l2
                inca
                ldab    in_c2
                bsr     in_line
                ldd     in_s
                addb    in_w
                adca    #0
                std     in_s
                rts
; in_line: A = a line of the view (not in it, 176-255: nothing), B = a
; byte across, in_s = bytes (in_w of them): copied there
in_line:        cmpa    #VIEW
                bcc     iln_r
                stab    in_c
                bsr     in_addr
                ldab    in_c
                abx
                ldd     in_s
                std     in_e
                ldab    in_w
iln_b1:         pshx
                ldx     in_e
                ldaa    0,x
                inx
                stx     in_e
                pulx
                staa    0,x
                inx
                decb
                bne     iln_b1
iln_r:          rts
; in_put: A = a line (as in_line), B = a byte across: in_b there
in_put:         cmpa    #VIEW
                bcc     ipt_r
                stab    in_c
                bsr     in_addr
                ldab    in_c
                abx
                ldaa    in_b
                staa    0,x
ipt_r:          rts
; in_addr: A = a line of the view: X = its screen address
in_addr:        ldab    #ROW_BYTES
                mul
                addd    #SCREEN+BAR*ROW_BYTES
                std     in_a
                ldx     in_a
                rts
; in_rope, in_unrope: A = a line: the helicopter's line on it, or not
in_rope:        ldab    #$C0
                stab    in_b
                ldab    #16
                bra     in_put
in_unrope:      clr     in_b
                ldab    #16
                bra     in_put
; in_clr3: A = a line: the hatch's 3 bytes on it black
in_clr3:        staa    in_l3
                clr     in_b
                ldab    #INT_HB
                bsr     in_put
                ldaa    in_l3
                ldab    #INT_HB+1
                bsr     in_put
                ldaa    in_l3
                ldab    #INT_HB+2
                bra     in_put
; in_lid: A = the lid's byte (0: gone): the lines above the hatch's left
in_lid:         staa    in_b
                ldaa    #INT_ROOF-12
                staa    in_l3
il_b1:          ldaa    in_l3
                ldab    #INT_HB-1
                bsr     in_put
                inc     in_l3
                ldaa    in_l3
                cmpa    #INT_ROOF
                bne     il_b1
                rts
; in_hang: us on the line, our top at in_t (the line above us: the line)
in_hang:        clr     in_b
                ldaa    in_t
                deca
                ldab    #15
                bsr     in_put
                ldaa    in_t
                deca
                bsr     in_rope
                ldx     #int_hang
                stx     in_s
                ldaa    #2
                staa    in_w
                ldaa    in_t
                staa    in_l
ihg_b1:         ldaa    in_l
                ldab    #15
                jsr     in_row2
                inc     in_l
                inc     in_l
                ldaa    in_l
                suba    in_t
                cmpa    #32
                bne     ihg_b1
                rts
; in_walk: us on the roof, walking left: pose in_pose (0-1) at in_x
; (even); the byte to our right black (where we were)
in_walk:        ldaa    in_x
                anda    #3
                lsra
                adda    in_pose
                adda    in_pose
                ldab    #48
                mul
                addd    #int_walk
                std     in_s
                ldaa    #3
                staa    in_w
                ldaa    in_x
                lsra
                lsra
                staa    in_col
                ldaa    #INT_STAND
                staa    in_l
iwk_b1:         clr     in_b
                ldaa    in_l
                ldab    in_col
                addb    #3
                jsr     in_put
                ldaa    in_l
                inca
                ldab    in_col
                addb    #3
                jsr     in_put
                ldaa    in_l
                ldab    in_col
                jsr     in_row2
                inc     in_l
                inc     in_l
                ldaa    in_l
                cmpa    #INT_STAND+32
                bne     iwk_b1
                rts
; in_drop: us dropping through the hatch, our top at in_t (seen above
; INT_CLIP only); the lines we left (4 at most) black
in_drop:        ldaa    in_t
                suba    #4
                staa    in_l
idr_b0:         ldaa    in_l
                cmpa    in_t
                beq     idr_f0
                jsr     in_clr3
                inc     in_l
                bra     idr_b0
idr_f0:         ldx     #int_walk+48    ; (standing: pose 0, shift 2)
                stx     in_s
                ldaa    #3
                staa    in_w
                ldaa    in_t
                staa    in_l
idr_b1:         ldaa    in_l
                cmpa    #INT_CLIP
                bcc     idr_r
                ldab    #INT_HB
                jsr     in_line
                inc     in_l
                ldaa    in_l
                cmpa    #INT_CLIP
                bcc     idr_r
                ldab    #INT_HB
                jsr     in_line
                inc     in_l
                ldd     in_s
                addd    #3
                std     in_s
                ldaa    in_l
                suba    in_t
                cmpa    #32
                bne     idr_b1
idr_r:          rts

s_chop:         fcb     1, SND_NOISE    ; (the rotor: a chop)
                fdb     1000, 0
                fcb     0
int_stars:      fcb     6, 2, $30       ; (line, byte, its bits: none where
                fcb     20, 6, $03      ; ... the helicopter, its line or we
                fcb     35, 1, $0C      ; ... go)
                fcb     50, 8, $C0
                fcb     66, 4, $10
                fcb     78, 12, $04
                fcb     90, 26, $30
                fcb     12, 23, $0C
                fcb     30, 29, $C0
                fcb     47, 24, $01
                fcb     60, 30, $0C
                fcb     72, 21, $40
                fcb     100, 28, $C0
                fcb     95, 3, $C0
                fcb     0
int_ent:        fcc     "ENTERING BUILDING "
                fcb     0
int_dots:       fcc     "..."
                fcb     0
int_zero:       fcb     0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
#include "intro_art.inc"
int_art_e:                              ; (the art's end: swapped, if need be)
#include "intro_tun.inc"                ; (and the sting: their notes shared)
in_sp:          fdb     0               ; (its variables: here)
in_s:           fdb     0
in_e:           fdb     0
in_d:           fdb     0
in_a:           fdb     0
in_next:        fcb     0
in_prev:        fcb     0
in_chop:        fcb     0
in_cc:          fcb     0
in_hon:         fcb     0
in_mv:          fcb     0
in_hf:          fcb     0
in_y:           fcb     0
in_hl:          fcb     0
in_row:         fcb     0
in_l:           fcb     0
in_l2:          fcb     0
in_l3:          fcb     0
in_c:           fcb     0
in_c2:          fcb     0
in_t:           fcb     0
in_x:           fcb     0
in_pose:        fcb     0
in_col:         fcb     0
in_v:           fcb     0
in_n:           fcb     0
in_b:           fcb     0
in_w:           fcb     0
                if      *>hb_rows
                error   "SPIESINT's past the art it borrows"
                endif
                rmb     hb_rows-*       ; (the building's first rows: sky)
                rept    art_end-hb_rows
                fcb     0
                endm
                dephase

; ------------------------------------------------------------ the bass
; Loaded with the program after the variables (BSS_USED to BSS_END):
; the engine's background line (sndbg.asm), the bass line under the
; play: plucked notes (pulse-width decays), the sounds over it.  bass:
; each update of play (not the scenes: the line picks up after)
                org     BSS_USED
#include "sndbg.asm"
; the line: D minor, about 112 a minute (faster lower down): D, D-D, A, G | D, D-D, F, E;
; D, D-D, A, C | B flat, A, G, A; round again, no rest
bass_line:
                fcb     32
                fdb     bn_d2
                fcb     16
                fdb     bn_d2
                fcb     16
                fdb     bn_d2
                fcb     32
                fdb     bn_a2
                fcb     32
                fdb     bn_g2
                fcb     32
                fdb     bn_d2
                fcb     16
                fdb     bn_d2
                fcb     16
                fdb     bn_d2
                fcb     32
                fdb     bn_f2
                fcb     32
                fdb     bn_e2
                fcb     32
                fdb     bn_d2
                fcb     16
                fdb     bn_d2
                fcb     16
                fdb     bn_d2
                fcb     32
                fdb     bn_a2
                fcb     32
                fdb     bn_c3
                fcb     32
                fdb     bn_as2
                fcb     32
                fdb     bn_a2
                fcb     32
                fdb     bn_g2
                fcb     32              ; (the last: a quarter, then round
                fdb     bn_a2           ; ... again at once, no rest)
                fcb     0
bn_d2:          fcb     15, SND_TONE|SND_PWM   ; (D2, plucked: cut short by
                fdb     6097, 0              ; ... the next note when it
                fcb     128, -8                 ; ... comes sooner)
                fcb     0
bn_a2:          fcb     15, SND_TONE|SND_PWM   ; (A2, plucked: cut short by
                fdb     4067, 0              ; ... the next note when it
                fcb     128, -8                 ; ... comes sooner)
                fcb     0
bn_g2:          fcb     15, SND_TONE|SND_PWM   ; (G2, plucked: cut short by
                fdb     4567, 0              ; ... the next note when it
                fcb     128, -8                 ; ... comes sooner)
                fcb     0
bn_f2:          fcb     15, SND_TONE|SND_PWM   ; (F2, plucked: cut short by
                fdb     5126, 0              ; ... the next note when it
                fcb     128, -8                 ; ... comes sooner)
                fcb     0
bn_e2:          fcb     15, SND_TONE|SND_PWM   ; (E2, plucked: cut short by
                fdb     5430, 0              ; ... the next note when it
                fcb     128, -8                 ; ... comes sooner)
                fcb     0
bn_c3:          fcb     15, SND_TONE|SND_PWM   ; (C3, plucked: cut short by
                fdb     3420, 0              ; ... the next note when it
                fcb     128, -8                 ; ... comes sooner)
                fcb     0
bn_as2:         fcb     15, SND_TONE|SND_PWM   ; (AS2, plucked: cut short by
                fdb     3842, 0              ; ... the next note when it
                fcb     128, -8                 ; ... comes sooner)
                fcb     0
; die_line: a life lost: the respawn's motif (tunes/respawn.tun), its
; lower voice, plucked: the fall, then doo, doo-doo, dooo (down a step to
; C), a rest before it (p_die: bg_start's wait) and a pause after.  Its end a long rest: we're
; back (DIE_T) before the line could come round again, at the bass's
; quickest tempo too (16/23 of its frames), so no end mark
die_line:       fcb     8
                fdb     bh_a3
                fcb     8
                fdb     bh_f3
                fcb     8
                fdb     bh_d3
                fcb     18
                fdb     bh_d3
                fcb     9
                fdb     bh_d3
                fcb     9
                fdb     bh_d3
                fcb     127
                fdb     bh_c3
                fcb     127
                fdb     0
                if      *>BSS_END
                error   "the bass's past BSS_END"
                endif

; ------------------------------------------------------------ the start
; start: the program's start, run once: loaded with it into the screen's
; gutter (GUT_RUN, free till the intro loads SPIESEND there; assembled at
; GUT_ORG out of the overlay's way: split.py writes it to load at
; GUT_RUN), then start2 (in the main segment) goes on
                org     GUT_ORG
                phase   GUT_RUN
start:          sei
                lds     #STACK_TOP
                jsr     gfx_init
                ldd     TTL_SIG         ; (the title just been: its loader's
                subd    #'T'*256+'T'    ; ... signature there, its flag set:
                bne     st_ttl          ; ... once; else the title first)
                ldaa    TTL_SIG+2
                cmpa    #'L'
                bne     st_ttl
                tst     TTL_SIG+3
                bne     st_t1
st_ttl:         ldd     #s_ttl          ; (SPIESTTL.BIN: over our main segment;
                jsr     file_ld         ; ... not there: on without it)
                bcs     st_t2
                jmp     TTL_ENTRY
st_t1:          clr     TTL_SIG+3
                ldaa    #TXT_ORANGE     ; (the colors: as the title's check
                staa    c_orng          ; ... found them: 2, swapped)
                ldab    TTL_SIG+4
                cmpb    #2
                bne     st_t2
                jsr     cs_all
                bra     st_t3
st_t2:          ldaa    #TXT_ORANGE     ; (no title: as they are)
                staa    c_orng
st_t3:
                clra                    ; (the best: SPIES.HI's, if it's
                clrb                    ; ... there; else none yet)
                std     hi
                staa    hi+2
                jsr     go_ld
                bcs     st_f0
                jsr     OVL3_HI
st_f0:          ldaa    #1              ; nothing drawn yet
                staa    first
                ldd     FRC             ; (a new game's secrets: from the
                oraa    #1              ; ... time, never 0)
                std     seed
                ldaa    #1
                staa    lvl
                jsr     set_level
                ldd     #s_beg          ; (the red doors: as secrets does,
                jsr     file_ld         ; ... but our poses facing left not
                bcs     st_f1           ; ... made yet: they'd be made here,
                jsr     place_secrets   ; ... over this code; the intro
st_f1:                                  ; ... makes them)
                ldaa    #1
                staa    spf
                staa    si_top          ; (the game's start: none on the top
                staa    top_pend        ; ... floor, where we begin; its
                jsr     spies_init      ; ... chance comes when it's out of
                clr     si_top          ; ... view)
                ldd     #MAX_PLAY       ; (the garage shut, out of view)
                std     max_top
                clr     g_open
                clr     sc_ph
                ldaa    #VAN_X0         ; (the van waiting)
                staa    van_x
                clr     van_ok
                clra                    ; (the updates' count from 0: the
                staa    tick            ; ... cars' waits the same every time)
                staa    art_gone        ; (the enemies' art: as loaded)
                jsr     new_game0       ; (the score, the lives)
                ldaa    c_orng          ; (the bar's labels; under them,
                staa    txt_col         ; ... bar_show's numbers)
                ldx     #TXT_AT(2,1)
                ldd     #s_labels
                jsr     txt_str
                ldd     #VT0
                std     vt
                std     vt_to
                ldx     #car_init       ; (the cars' records)
                stx     c_src
                ldx     #cars
                stx     c_dst
ci_b1:          ldx     c_src
                ldaa    0,x
                inx
                stx     c_src
                ldx     c_dst
                staa    0,x
                inx
                stx     c_dst
                cpx     #cars+NCAR*CREC
                bne     ci_b1
                jsr     player_init     ; (after the cars: our car's record)
                ldaa    #4
                staa    spd
                jmp     start2
; cs_all: the colors swapped (the title's check: this machine's artifact
; colors the other way round): every pixel's two bits swapped (10 orange,
; 01 blue; 11, 00 as they are: masks too) in the art and the patterns,
; the colors' bits in the code (cp_*) and the variable for the overlays
; (c_orng), and the art's reload from its swapped copy (SPIESARX.BIN)
cs_all:         ldaa    #TXT_BLUE
                staa    c_orng
                ldx     #csw_list
csa_b1:         stx     c_src
                ldd     2,x             ; (a stretch: from, to (past))
                std     sp_d
                ldx     0,x
                beq     csa_r
csa_b2:         ldaa    0,x
                tab
                anda    #$AA
                lsra
                andb    #$55
                aslb
                aba
                staa    0,x
                inx
                cpx     sp_d
                bne     csa_b2
                ldx     c_src
                inx
                inx
                inx
                inx
                bra     csa_b1
csa_r:          ldaa    #'X'            ; ("SPIESARX")
                staa    s_art+7
                rts
csw_list:       fdb     hb_pats, hb_floor       ; (the line patterns)
                fdb     us_art, car_tab         ; (ours, the car's walls)
                fdb     car_art, hb_pp          ; (the riders, the van)
                fdb     spy_art, art_end        ; (the enemies')
                fdb     cp_1+1, cp_1+2
                fdb     cp_2+1, cp_2+2
                fdb     cp_3+1, cp_3+2
                fdb     cp_4+1, cp_4+2
                fdb     cp_5+1, cp_5+2
                fdb     cp_6+1, cp_6+2
                fdb     0
s_ttl:          fcc     "SPIESTTL"
s_labels:       fcc     "SCORE   HI-SCORE   BLDG  LIVES"
                fcb     0
                if      *>OVL_BASE+$300
                error   "the start's past the gutter's free part"
                endif
                dephase
                if      (CPV_L<>SIDE_L_B)||(CPV_C<>SHAFT_B)||(CPV_R<>SIDE_R_B)
                error   "CPV_L, CPV_C, CPV_R: not the building's shafts"
                endif
                if      (BSS_USED>BSS_END)||(LOW_USED>LOW_END)
                error   "variables past their areas"
                endif
                if      (VAN_S2<US_M8+384)||(VAN_S2+VAN_H*VAN_B>$5C00)
                error   "VAN_S2: not in the gutter's free end"
                endif
                if      VAN_X0<>SIDE_R_B*4-2-VAN_PX
                error   "VAN_X0: the van's right end by the right shaft (SIDE_R_B*4-2-VAN_PX)"
                endif
                if      SHAFT_PX+4<>60
                error   "emp_check's side test: RIDER_X"
                endif
                if      (NFLOORS<>12)||(NSLOT<>12)
                error   "g_used, fl_red, hb_slots: sized for 12 floors, a slot each"
                endif
