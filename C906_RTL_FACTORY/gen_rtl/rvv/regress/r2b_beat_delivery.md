# R2b step 2ai — the two-access data error, localised to the load response

## What was failing

Two back-to-back `vle32.v`/`vse32.v` groups (`~/rvv_tmp/inst_r2b_two.pat`), with the
RVV load/store bridge switched on:

```
R2B src 1000: 11 22 33 44 | 00 00 00 00
R2B dst 2000: 12 23 12 23          <- expected 12 23 34 45
R2B sig 3000: 0000 0000 0000 0000
```

## The trace that localises it

Two probes, one build (`+RVV_DBG36` = every LSU delivery the sequencer sees, and
every sequencer RF write; `+RVV_DBG13` = the RF port):

```
15035000 D deliv=0 data=0000002200000011 dcpa=1000 bv=ff shift=0
15065000 W2 ele=0 wbank=10 wrow=c dw=0000002200000011 deliv=1 bidx=0 bok=1
17215000 D deliv=1 data=0000002200000011 dcpa=1010 bv=ff shift=0   <- STALE
17245000 W2 ele=2 wbank=11 wrow=d dw=0000002200000011 deliv=2 bidx=1 bok=1
17325000 D deliv=2 data=0000006600000055 dcpa=1010 bv=ff shift=0   <- correct, too late
```

So:

1. Beat 0 (address 0x1000) is delivered correctly and written to `v8[0]`.
2. Beat 1 (address 0x1010) is *first* delivered with **beat 0's data** (`11 22`) but the
   *correct* beat-1 address (`dcpa=1010`) and a full byte valid (`bv=ff`). The
   sequencer takes it in order (`bidx=1`) and writes `11 22` into `v8` beat 1.
3. 1100 ns later the **same address** is delivered again with the correct data
   (`55 66` at 0x1010 ... i.e. the second group's payload), but `deliv_cnt` is
   already past it, and the walk has moved on.

Everything downstream is then self-consistent: `vadd.vi` adds 1 to a stale operand,
and the store writes `12 23 12 23`. The arithmetic, the store data path and the RF
port are all correct; the **load response for the second beat is wrong**.

## Consequences for the design

- The delivery is **not** distinguishable by address: both deliveries carry the beat's
  own address. An address-matching guard in the sequencer would *not* filter the stale
  one. Whatever fixes this must stop the stale `data_vld` from being emitted, not teach
  the consumer to ignore it.
- `bv=ff` on the stale delivery means the DC declared all eight bytes of that beat
  valid while its `rdata` still held the previous line. That is the shape of
  `aq_lsu_lfb.v`:

  ```
  assign lfb_dc_data_vld = rvalid & ldbus[`LSU_LD_WB_EN];
  assign lfb_dc_data     = rresp[1] ? {`LSU_DATAW{1'b1}}
                                    : (ldbus[`LSU_LD_ADDR_3] ? rdata[127:64] : rdata[63:0]);
  ```

  The half select uses the transaction's own saved address (correct, and it must stay
  that way — the live `dc_pa[3]` belongs to a different access by the time the response
  lands). What is wrong is the `rvalid` side: the second request is answered with a
  valid whose accompanying `rdata` is the previous line's.

- Two requests to consecutive lines within one vector walk therefore interact through
  the LFB. The plausible mechanisms, both consistent with the trace, are: the second
  request merged into the first entry as a second waiter and inherits that entry's
  `rdata`; or the entry is reused while its `rdata` still holds the old line. Either
  way the "which line is this" identity and the "which load is waiting" identity are
  the same register, which is exactly the separation the LFB needs.

## Plan (LFB0 first, as agreed)

1. Probe the LFB around 17100..17400 (`entry vld/allocation`, `rvalid`, `rready`,
   `rresp`, `rdata`, waiter bitmap, the entry's saved address) to confirm which of the
   two mechanisms it is, instead of guessing.
2. Adopt LFB0: a request that cannot be answered from the entry's own completed refill
   must wait for the previous refill and be replayed against the cache, rather than be
   signalled valid against a stale `rdata`. This is a functional baseline; LFB1
   (request-specific half selection in the merged case) and LFB2 (several waiters on one
   line) come later.
3. Re-run the two-access program, then the single-access `RVV_R2b`, then the three
   gates.

Never: replace the response half select with the live `dc_pa[3]`.

## What is already correct and stays

- beat 0 of every walk: correct data, correct RF bank/row, correct write enable.
- the RF port addressing (`bank = off[3]`, `row = off[10:4]`), per beat, for both e32
  elements of a beat.
- the store path and the store data shift.
- `vadd.vi`/`vse32.v` given a correct operand.

## Addendum (step 2aj): the LFB / DC side of the same failure

`+RVV_DBG37` prints, every cycle the LFB or the DC is live, the AXI return, the
responding entry, the entry's saved `ldbus`, and the DC's own stage.  One refill, one
answer, and then the stage has already moved:

```
15015000 L arv=1 rv=0 ridf=01 cmpl=00 ldbus=002053fc88 dcpa=1000 hit=0 vls=1 ddv=0 | arblo=0000002200000011
15025000 L arv=0 rv=1 ridf=01 cmpl=01 ldbus=002053fc88 dcpa=1000 hit=0 vls=1 ddv=1 | rlo=0000002200000011 rhi=0000004400000033
15115000 L arv=0 rv=0 ridf=01 cmpl=00 ldbus=002043fc88 dcpa=1010 hit=0 vls=1 ddv=0 | rlo=0000002200000011 rhi=0000004400000033
```

Read this with the source buffer the program builds: four scalar stores put 0x11,
0x22, 0x33, 0x44 at 0x1000..0x100F and 0x55..0x88 at 0x1010..0x101F.  So the refill
word really is `[0x11 0x22 | 0x33 0x44]`, `lv` beat 0 takes the low half (right), and
the high half of the very same word is 0x33 0x44 -- the data beat 1 must get.

Three measured facts:

1. `lfb_dc_data_vld` fires **once** (`ddv=1` at 15025) for this walk.  The second
   beat's answer therefore does *not* come from a second LFB response; it comes through
   the hit/wakeup side of `dc_ld_reply`, which is
   `(dc_cache_hit | dc_expt_vld | dc_vec_nop) & lfb_dc_data_vld` -- i.e. it is matched
   against **whatever the DC stage is holding at that moment**, and by 15115 the stage
   is already on the next access (`dcpa=1010`).
2. The entry's `ldbus` changes (`...53fc88` -> `...43fc88`) right after the first
   response pops, so the entry is freed and reallocated for the following request
   while the walk still needs the first line's other half.  That is normal for the
   scalar path (pop on `bus_cmplt`), and it is exactly what a walk spanning two beats of
   one line cannot survive: the line leaves the LFB before its second half is consumed.
3. `dc_cache_hit=0` throughout and `dc_ld_reply=1` throughout -- the vector load is
   parked on `lfb_dc_full`, not on a hit.

So the identity confusion is confirmed and it is on the *consumer* side as well as the
producer side: `lfb_dc_data_vld` is a one-cycle pulse carrying the responding entry's
data, and the DC consumes it against the access it happens to be presenting.  For the
scalar path "one access outstanding, one response" makes the two the same thing.  For a
walk that reads two beats of one line they are not.

### What this means for the fix

- LFB0 (wait for the previous refill, then re-access the cache) is necessary but not
  sufficient: the second beat must be able to consume the line *after* the entry is
  freed, which the cache can serve only if the vector access presents the beat's own
  address (0x1008) and the D-cache is looked up for it rather than the LFB.
- The resp-owner must travel with the pulse.  The minimal version for one outstanding
  vector access is a `vls_beat` tag on the response path, compared in the sequencer, so
  that `data_vld` for beat N cannot be taken as beat N+1's answer.
- Before changing RTL, print the AG's beat address for the load walk
  (`vsplit`/`ag_pipe_addr` for element 2) -- if it is 0x1008, the AG is right and only
  the answer path is wrong; if it is 0x1010, the walk's beat stride is 16 and the
  response is being blamed for an addressing error.

## Correction (step 2ak): the load walk is re-armed before it issues its second beat

The addendum above blames the answer path.  `+RVV_DBG22` (committed probe, sequencer and
AG per cycle) says something simpler and more upstream: **the vector load never presents
its second beat**.  State codes are `0..5 = IDLE, REQ, ELEM, HOLD, NEXT, WAITENG`.

The load walk, compressed (`ele`, `bn` = element and beat number, `rw` = the rw block):

```
stt=1 rw=0 ele=0 bn=0 | pa=101c bv=f0 sv=1   <- S_REQ, first beat
stt=2 rw=1..3 ele=0 bn=0 | pa=1000 bv=ff     <- S_ELEM for 212 cycles, beat 0 at 0x1000
stt=2 rw=4        ele=0 bn=0 | pa=1000       <- the beat's RF write
stt=5 rw=0 ele=0 bn=0 | pa=1010 bv=ff        <- S_WAITENG, ele back to 0
stt=1 rw=0 ele=0 bn=0 | pa=1010              <- S_REQ for the *next* instruction
stt=2 rw=1..3 ele=0 bn=0 | pa=1010
```

`ele=2 bn=1` never appears on the load side.  Every one of the eight `ele=2 bn=1` lines in
the whole run is the store walk (`pa=2000`, then `pa=2008` -- correct there).  And the
state after beat 0 is `S_WAITENG`, which the sequencer only enters from `S_IDLE` on
`start`, with `ele <= vstart`.  So the walk was not advanced by `S_NEXT`; it was re-armed
by the following vector instruction while `v8` still needed its second doubleword, and the
beat-1 write that does appear later (`ele=2`, 17245) is fed by whatever delivery arrives
next -- the answer to the *next* access.

That is one defect, not two: the load walk does not survive its own first beat.  The LFB
response observation above still holds (one response, entry freed, pulse matched against
the DC stage), but it is a consequence here, not the cause.

### Consequences for the doc and the fix

- The `S_NEXT` path is exercised by the store walk and works there (`ele 0 -> 2`,
  `pa 2000 -> 2008`).  Whatever ends the load walk early is load-specific: either
  `(ele + n_b) >= vl_r` is true for the load (`vl_r` too small, or `n_b` too big -- for
  e32 `perb` must be 2, `n_b` = 2), or `start` is asserted again for the next instruction
  before `S_NEXT` completes, which the `stt=5` + `ele=0` pair suggests.
- Next probe must print, in one window covering 12800..17400 with the 220-line cap
  removed: `VSEQ.state ele beat_no n_b vl_r ele+ n_b`, `start`, `seq_vl`, `seq_vstart`,
  and `S_NEXT` ever being entered.  That splits "walk ended early" from "walk was
  restarted".
- Do not change the LFB for this.  LFB0 remains the right eventual structure, but it
  cannot fix a walk that asks for one beat.

## Root cause (step 2al): `start` is a level, so the walk can only ever run one segment

`aq_core.v:2846`:

```
assign rvv_lsu_seq_req = rvv_lsu_ex1_vec && !rvv_lsu_seq_busy && rvv_vec_score_ok;
```

`start` is therefore not "this instruction was issued", it is "the EX1 slot currently
holds a vector memory instruction, no walk is running, and the scoreboard allows".  Three
consequences, all of them visible in the measurements above:

1. A walk that ends -- for any reason -- is restarted by the *same* instruction while it
   is still in EX1, and `S_IDLE`'s arm branch reloads `ele <= vstart`.  The walk has no
   memory of the beats it already completed; progress lives only inside `busy`.
2. `.flush (rtu_yy_xx_flush)` clears `state`, `busy`, and `ele`, and the seq has no way to
   distinguish "the instruction is gone" from "the instruction is being replayed".  With a
   level `start`, the same cycle can both flush the walk and immediately re-arm it at
   `vstart`.
3. Nothing in the core holds the instruction in EX1 until the walk's `done`: the EX1 slot
   is released on the LSU handshake, which is the *beat's* handshake.  So the instruction
   leaves after beat 0 and beats 1..n are never presented -- measured: `pa` goes 0x1000 to
   the next instruction's 0x1010 with `ele` back at 0, and no `ele=2 bn=1` line exists for
   any load in the run.

The store walk looks healthy (`ele 0 -> 2`, `pa 0x2000 -> 0x2008`) because the store's
`S_HOLD` waits for `st_vld && st_ack`, i.e. the beat's own take, which keeps `busy`
asserted long enough for the walk to advance once.  The load has no such wait: its beat
completes when the RF write issues, and the slot is free one cycle later.

### The fix, in the order it has to be done

1. `start` becomes a one-shot: a pulse registered on the issue of a vector memory
   instruction, and a walk in progress must not be re-armable.  (A `started` bit in the
   sequencer, cleared by `done` or `flush`, is enough.)
2. The walk keeps ownership of the instruction until `done`: `rvv_lsu_seq_busy` (or a new
   `rvv_lsu_seq_hold`) must gate the EX1 release / scoreboard clear for the vector memory
   instruction, so the slot cannot be handed to the next instruction mid-walk.
3. `flush` keeps clearing the walk, but the re-arm after a flush must be a *new* start
   pulse, not the level.
4. Only then does the LFB question become relevant, and for the current walk shape -- two
   beats, one line -- the second beat can then consume the line's high half through the
   DC's own lookup, because the entry may be freed by the time the beat is presented.

Do not touch `aq_lsu_lfb.v` before 1..3 are in: the measured failure is a walk that asks
for one beat out of four.

## Correction (step 2am): the walk is right, and the beat ack is not the cause

`+RVV_DBG38` prints one line per sequencer state change.  The load walk is **correct in
every bookkeeping field**, and it really does two beats:

```
12865000 Q stt=1 ele=0 bn=0 n_b=2 vl_r=4 sew_r=2 perb=2 store=0 busy=1 vd=8   S_REQ
12875000 Q stt=2 ele=0 bn=0 ...                                              S_ELEM, beat 0
15075000 Q stt=4 ele=0 bn=0 ...                                              S_NEXT
15085000 Q stt=1 ele=2 bn=1 ...                                              S_REQ, beat 1
15095000 Q stt=2 ele=2 bn=1 ...                                              S_ELEM, beat 1
17255000 Q stt=4 ele=2 bn=1 ...                                              S_NEXT
17265000 Q stt=0 ele=4 bn=2 n_b=0 ... done=1 busy=0                          walk complete
```

So the earlier "one beat out of four" reading was wrong: `sew_r=2`, `perb=2`, `n_b=2`,
`ele 0 -> 2 -> 4`, `beat_no 0 -> 1 -> 2`, `vl_r=4`.  The defect is downstream of the walk.

Two things were then tried and measured, and neither is the cause:

1. **The offset-install contract.**  `aq_lsu_ag.v` installs `ag_req_buffer_src1_data <=
   vsplit_up_offset` and the vsplit advances `cons` on `beat_ack` (= the sequencer's ack),
   so an ack that is wide, or two acks one cycle apart, installs base+8 and then base+16 --
   and `pa=1010` does appear for 16 cycles after beat 1 is requested.  Adding an
   edge-detected ack (`beat_ack && !ack_q`) in `aq_lsu_vsplit.v`, with a tb case that holds
   the ack one extra cycle (negative control: old RTL 8528 errors, new RTL PASS), was
   therefore built and run: **the two-access program fails byte-identically**
   (`dst 2000 = 12 23 12 23`).  Reverted -- correct hardening, not this bug, and it does
   not go into the tree without a measured effect.
2. **The LFB half select.**  Beat 1's delivered doubleword was `11 22`, i.e. the low half
   of line 0x1000, which is what `ldbus[LSU_LD_ADDR_3] = 0` produces.  That is only
   consistent with the beat being presented at an address whose bit 3 is 0 (0x1000, or
   0x1010) -- not with 0x1008.

### So the open question is now exactly one

What address does beat 1's access actually carry to the DC?  Next probe, no cap: print
`VAG.ag_req_buffer_src0_data`, `VAG.ag_req_buffer_src1_data`, `VAG.vsplit_base_up`,
`VAG.vsplit_offset_up`, `VAG.vsplit_up_offset`, `VDC.dc_pa` around the two beats
(12860..17400).  Three outcomes and their meaning:

- `src1 = 8`, `dc_pa = 0x1008` -> the address is right, and the wrong half comes from the
  LFB entry that answers it (then LFB1: the response must select by the waiter's own
  address, or the beat must not merge into the previous beat's entry).
- `src1` is 8 but `dc_pa` is 0x1000 -> the AG presents the base and the offset does not
  reach the address adder for the vector path.
- `src1 = 16` -> the offset is installed twice and the edge-detected ack above is needed
  after all (then it must also be shown to fix this program before it is committed).

## Measurement (step 2an): the buffer holds the right address, the DC does not see it

`+RVV_DBG39` prints the AG's request buffer halves and `dc_pa` at every sequencer state
change (`.ag_req_buffer_src0_data` / `src1_data`, `vsplit base_up/offset_up/up_offset`,
`cons`).  Baseline, two-access program:

```
12855000 stt=0 | bu=0 ou=1 upo=0  cons=0  | src0=1000 src1=1c | pa=101c   <- start install
12875000 stt=2 | bu=0 ou=0 upo=8  cons=0  | src0=1000 src1=0  | pa=1000   beat 0
15085000 stt=1 | bu=1 ou=1 upo=8  cons=0  | src0=1000 src1=0  | pa=1000   beat 1 requested
15095000 stt=2 | bu=0 ou=0 upo=10 cons=8  | src0=1000 src1=8  | pa=1000   beat 1 in flight
17255000 stt=4 | bu=0 ou=0 upo=10 cons=8  | src0=1010 src1=0  | pa=1010   ...
```

Two defects are visible at once, and both were fixed in the AG and verified to disappear:

- the offset install and the beat's own create are one cycle apart (the sequencer's ack
  stalls the create cycle), and the create branch then overwrote `src1` with
  `ag_create_offset` (0) -- so beat 1 carried `src1=0`;
- a create from the *next* vector instruction (0x1010) reloaded both halves during the
  walk -- so beat 1's base became `0x1010`.

With the create branches gated by the walk (`src0` only on `vsplit_first_beat`, `src1`
never while `vsplit_busy`), the buffer is right and stays right:

```
15095000 stt=2 | src0=1000 src1=8 | pa=1000
17255000 stt=4 | src0=1000 src1=8 | pa=1010
```

**And the program still fails byte-identically** (`dst 2000 = 12 23 12 23`).  The reason is
the last column: at the cycle the beat is created, `dc_pa` is still `0x1000`, i.e. the
address the DC receives is the one computed *before* the install landed.  The buffer is
correct one cycle too late for the create that uses it.  So the remaining fix is not in
the buffer at all: the beat's request must be held one more cycle after the install
(`lsu_stall` today covers only the ack cycle), or the AG must present the beat's address
from a register that is updated by the install, so that the create and the address it
carries come from the same value.

Reverted again: the AG gating is correct and proven at the buffer, but it does not fix the
program on its own, so it stays out of the tree until it does.

## Measurement (step 2ao): stalling the beat one more cycle does not change the address

`lsu_stall` was extended to cover the cycle after the ack (`busy && (seq_ack ||
ack_q)`), so the beat's create lands two cycles after the install and cannot possibly
sample the old buffer value.  Unit test passes (6997 checks).  Result on the two-access
program: **`dst 2000` is still `12 23 12 23`**, i.e. the beat still reads the line's low
half; only the failure signature moved (`sig 3000: fbad ffff` instead of all zeros).

Therefore the stale address is not a create/install skew in the AG's request buffer.  It
is downstream: whatever the DC latches as `dc_pa` for the beat was computed before the
install, and the extra cycle at the request does not reach it.  The next probe has to be
taken there -- `ag_dc_hint_addr` / the DA stage's `hint_addr_low` / `dc_pa` in the cycle
the beat's access is created -- rather than at the request buffer.

Also noted, and separate -- and **not** an RTL defect: the fail path's `sw` of 0x0bad
reads back as `fbad ffff` because `~/rvv_tmp/mk_r2b.py` encodes `li t4, 0x0bad` as a single
`addi`, whose 12-bit immediate is the sign-extended 0xa5a/0xbad, so the register really
holds 0xfffffbad.  The same applies to `li t4, 0x5a5a` (the pass signature).  The test
generator needs `lui+addi` for immediates above 0x7ff; until it does, the signature the
program writes is not 0x5a5a and the tb's pass check cannot succeed even when the data is
right.

## Static finding (step 2ap): a hit promises 8 bytes and compares 64

`aq_lsu_lfb_entry.v:506`:

```
assign dc_hit_lfb_addr_x = (dc_xx_pa[21:6] == lfb_pa[21:6]) & lfb_entry_vld;
```

The compare is on the 64-byte block, but the data a hit is good for is one doubleword:
`lfb_dc_data` picks `rdata[127:64]` or `rdata[63:0]` by **the entry's own** saved
`ldbus[LSU_LD_ADDR_3]`, i.e. by the address of the request that created the entry.  So a
2nd request in the same 64-byte block but in the other doubleword hits, and is handed the
first requester's half.  Tightening the compare to bit 3 is the structural fix, and it was
built and run:

- `dc_hit_lfb_addr_x = (dc_xx_pa[21:3] == lfb_pa[21:3]) & lfb_entry_vld` -- the two-access
  program still gives `dst 2000 = 12 23 12 23`, byte-identical.

So this latent bug is real but **not** what the R2b walk is hitting: either the beat's
address really is 0x1000 by the time it reaches the DC (not 0x1008), or its data does not
come through `lfb_dc_data` at all.  Both are still open, and the previous measurement
(buffer `src0=1000 src1=8`, `dc_pa=1000` at the create cycle) points at the former.

Reverted, so the tree keeps only changes that fix the failing program.

### Where the address can still be lost

`aq_lsu_ag.v:1834-1838` forms the DC's address from `ag_pipe_addr` (or `ag_pipe_pa`), and
for a unit-stride access replaces the low four bits with `hint_addr_low`, which is
`{ag_addr[3],3'b0}` for an 8-byte access -- bit 3 survives, so this is not obviously it.
What has not been printed yet is `ag_dc_addr` / `ag_pipe_addr` **in the cycle the beat is
created**, which is the value the DC actually takes.  That is the next probe, and it should
be printed together with `ag_dc_bytes_vld` so the address and the lanes are seen as one
pair.

## Measurement (step 2aq): the beat's access is created correctly -- 0x1008, all lanes

`+RVV_DBG40` prints every AG->DC create with `ag_dc_addr`, `ag_dc_bytes_vld`,
`ag_pipe_addr` and the DC's `dc_pa`/`dc_bytes_vld`/`dc_inst_vld`.  The load walk:

```
12865000 C pa=1000 bv=ff |pipe=1000 | dcpa=101c dciv=1 vls=0   beat 0 created, 0x1000
15095000 C pa=1008 bv=ff |pipe=1008 | dcpa=1000 dciv=0 vls=1   beat 1 presented, 0x1008
15105000 C pa=1010 bv=ff |pipe=1010 | dcpa=1008 dciv=1 vls=1   DC takes 0x1008; the AG
                                                               is already on the next
                                                               instruction's 0x1010
```

So the second beat's access carries **0x1008 with all eight bytes enabled**, and the DC
accepts exactly that (`dciv=1` in the cycle its `dc_pa` is 0x1008).  The whole AG side --
request buffer, `vsplit` offsets, `hint_addr_low`, `ag_dc_addr` -- is therefore correct, and
so is the `dc_pa` that reaches the cache and the LFB.

That also settles the store side in the same run (`pa=2000`, then `pa=2008`, then the next
instruction's `pa=2010`; `dciv` alternates because the AG's request is a level held until
the DC takes it -- not a duplicated beat).

Conclusion: the failure is entirely in the **DC -> LSU response path for a beat served from
a line that is already in the cache or already in an LFB entry**, not in the address.  It
agrees with the earlier finding that beat 1's delivered doubleword is the low half of line
0x1000 (`11 22`), i.e. beat 0's data: the access is for 0x1008 and what comes back is
0x1000's doubleword.

Next: watch `dc_cache_hit`, `lfb_dc_hit_addr`, `lfb_dc_uncmplt_vreg`, `lfb_dc_data_vld`
and the DC's data in the two cycles after 15105.  If `dc_cache_hit` is 1 the data comes from
the cache array and the vector beat's mux/shift is the suspect; if it is 0 the beat is
taking an LFB entry of the same 64-byte block and the half select by the entry's own
address is the suspect (the latent bug recorded at `aq_lsu_lfb_entry.v:506`).

## Measurement (step 2ar): the beat's own access gets no hit and the stage moves on

`+RVV_DBG41`, every cycle around the create:

```
15105000 A2 pa=1008 hit=0 unv=0 ha=0 ddv=0 | rv=0 ldb=002043fc88 rlo=11 22 | vld=0
15115000 A2 pa=1010 hit=0 unv=1 ha=1 ddv=0 | rv=0 ldb=002043fc88 rlo=11 22 | vld=0
15125000 ... identical ...
```

At the single cycle the DC holds the beat's address **0x1008**, there is **no cache hit and
no LFB hit** (`hit=0, unv=0, ha=0`), so that access can only be answered by allocating an
LFB entry.  One cycle later the stage holds the *next instruction's* 0x1010, which does hit
(`unv=1, ha=1`) because 0x1010 lies in the same 64-byte block as 0x1000, and stays parked
on that entry for the rest of the window.

So the second beat's access is presented for one cycle and then replaced by the following
instruction's access before anything was allocated for it.  Nothing that follows can be a
response *to the beat*: the only pending entry belongs to a different request, and when it
completes the sequencer takes it in order -- which is exactly the `11 22` it writes into
`v8` beat 1.

Two candidate mechanisms, both consistent with what is now measured:

1. `lfb_dc_full`: the LFB was full for the whole walk (`dc_ld_reply` was permanently 1
   through `dc_cache_miss & (lfb_dc_full | ...)` in the earlier trace), so the beat could
   not allocate, its create was dropped, and the walk ended up waiting on someone else's
   fill.
2. The DC stage advances on the following instruction's request even though the vector
   beat's access was not accepted -- `ag_dc_inst_vld` is a level that the DC took at 15105
   while the AG had already moved to 0x1010, so "taken by the DC" and "this beat's access"
   may be two different requests.

Next: print `lfb_dc_full`, `lfb_create_vld`, `lfb_create_ptr`, the entry valid bits and the
`dc_lfb_*` create side at 15105, which separates 1 from 2 directly.  If it is 1 the fix is
back-pressure (a vector walk must not start a beat it cannot allocate for), not data
selection.

## Measurement (step 2as): the entry is allocated -- the DC just does not keep the access

`+RVV_DBG42`, the LFB's own view around the create:

```
15105000 F pa=1008 full=0 crtv=1 crtp=1 pop=1 evld=00000000 busp=1 arv=00000000
15115000 F pa=1010 full=0 crtv=0 crtp=2 pop=1 evld=00000010 busp=1 arv=00000000
15135000 F pa=1010 full=0 crtv=0 crtp=2 pop=1 evld=00000010 busp=1 arv=00000010
```

So the beat's access **is** taken up: the LFB is not full, `lfb_create_vld` is high with
`create_ptr=1`, and entry 1 becomes valid in the next cycle (`evld=00000010`), later issuing
its own AR (`arv=00000010`).  "The LFB was full and the create was dropped" is excluded.

What happens instead is the second mechanism: in the very next cycle the DC's stage holds the
**next instruction's** 0x1010, which hits entry 1 through the 64-byte compare
(`unv=1 ha=1`, 0x1010 and 0x1008 are in one 64-byte block).  The 0x1010 access then parks on
the beat's entry for the whole fill, and when that fill completes the delivery is taken by
whatever the stage holds.

That is the defect in one sentence: **a vector beat's access is not held in the DC until its
own fill completes**.  The vector stall exists (`lfb_dc_uncmplt_vreg`) and it does fire, but
only for the *following* instruction's access -- the beat itself saw `unv=0` in the cycle it
created its entry, so nothing kept it there, and the next access inherited both the entry and
the response.

### What the fix has to be

- The DC must not accept a vector beat's access and then let the stage move on: after the
  create, the same access has to stay in the stage (or the beat's response has to be matched
  to the beat by identity) until its own entry completes.
- The 64-byte hit compare makes this worse: an unrelated access in the same block claims the
  entry (`aq_lsu_lfb_entry.v:506`, already recorded).  Both changes are needed, and the
  second one alone was measured not to be enough, which is consistent with this picture:
  with the compare at bit 3 the 0x1010 access would miss, but the beat's access would still
  not be held, so the delivery would go to nobody and the walk would hang or take a later
  response.

## Fix (step 2at): the beat may only adopt its own doubleword's LFB entry

Committed as `lsu: a vector beat may only adopt an LFB entry of its own doubleword`
(`1a9709b`), one comparison in `aq_lsu_lfb_entry.v`:

```
assign dc_hit_lfb_vreg_x = lfb_entry_vld & lfb_ld & lfb_vls & !lfb_pf
                           & (dc_xx_pa[`D_TAG_INDEX_WIDTH+6-1:3]
                              == lfb_pa[`D_TAG_INDEX_WIDTH+6-1:3]);   // was ...:6]
```

Measured A/B, same build path, switch `rvv_mem_via_lsu = 1`:

| build | `R2B dst 2000` |
|---|---|
| without the change | `12 23 12 23` |
| with the change | `12 23 34 45` |

That is the vector path finally storing the right second doubleword: the beat at 0x1008 no
longer adopts the entry created for 0x1000 (whose data is the low half of the refill word),
so its own fill is used.

`dc_hit_lfb_addr_x` deliberately stays on the 64-byte block.  Tightening it too was measured
to hang the scalar loads that follow the vector stores -- the vector stall is the only place
where the doubleword has to be part of the match, because it is the only place where a hit
hands the DC a *specific* doubleword out of the entry's saved address.

Gates with the change in the tree and the switch off (no vector traffic):

```
unit : 71 PASS / 0 FAIL      (run_unit.sh)
lint : LINT_RC=0
smoke: SMOKE_RC=0, RVV_R2_PASS, RVV_R3_PASS
```

## Still open

The program does not finish: after the vector stores, the scalar `lw` that follows never
returns, so neither the pass nor the fail signature is written (`sig 3000: 0000...`) and the
tb fails on "scalar loads did not see the vector stores".  This is independent of the change
above -- it is present in the baseline build too (where the dst assertion fires first and
hides it).  The next thing to chase is therefore the scalar load behind a just-completed
vector store: `vse32.v` writes 0x2000 correctly and the `lw` at 0x2000 then hangs, which
points at the store's LFB entry not being released (or the scalar load matching it and
waiting for a pop that never comes).

## Measurement (step 2au): the LFB's AR pointer stops addressing the pending entry

`+RVV_DBG44`, from the moment the scalar store at 0x3008 is stuck:

```
18005000 G pa=3008 | arv=00000000 popen=00000000 wben=00001111 refd=00000000 cmpl=00000000 refv=0 | evld=00001000 pop=3 crt=4 busp=4 ardy=0 rv=0
18695000 G pa=3008 | arv=00000000 popen=00000000 wben=00001111 refd=00000000 cmpl=00000000 refv=0 | evld=00001000 pop=3 crt=4 busp=4 ardy=0 rv=0
```

Read together with the previous probe (`+RVV_DBG43`: `pa=3008`, `rep=1`, `full=0`,
`evld=00001000`, `pop=3`, `crt=4`), the whole deadlock is:

- entry 3 is the only valid entry, it has `wb_en` set and no refill done (`refd=0`);
- it never asserts its own AR (`arv=00000000`), because the arbitration pointer sits on
  **`lfb_bus_ptr=4`** while the entry that needs the bus is 3 -- the pointer has already
  moved past it;
- `arready` is 0 for the whole window, so nothing advances;
- `lfb_pop_ptr=3` cannot advance because entry 3 never completes;
- and the scalar store at 0x3008 waits on `lfb_dc_hit_addr` (the 64-byte compare matching
  entry 3, which holds 0x3000) exactly like the vector beats did.

So the failure behind the whole run is in the LFB's AR arbitration pointer: it can end up
pointing past the only entry that still needs the bus, and then the entry's refill is never
issued and every later access to that 64-byte block waits forever.  This is the same class
of bug as everything else found today -- one piece of state answering for two different
things -- but on the grant side rather than on the match side.

Next: read how `lfb_bus_ptr` advances (what enables it, and whether it can advance on an
`arready` that belongs to another entry's grant) and make the grant strictly "the entry the
pointer names, and only advance when that entry's AR was actually accepted".

## Attempt (step 2av): the scalar FP regression program cannot run in this harness yet

The P0 fixed in `9ba7cfa` needs an FP program to prove it (`fld/fld/fadd.d/fsd/ld`, run with
the switch at 0 and at 1).  A generator for it exists (`~/rvv_tmp/mk_fp.py`,
`inst_fp.pat`), but it cannot be exercised yet, and the reason is the harness, not the RTL:

- the tb's own guard requires an RVV `vset` retirement, so a bare FP program fails that
  assert before the memory dump ("RVV smoke missed immediate vset Dirty retirement");
- with a `vsetvli` inserted the guard passes, but the frozen memory dump shows
  `src 1000: 00 ...`, `dst 2000: 00 ...`, i.e. **not one store of the program reached
  memory**;
- stripping the program down to the two stores, no FP instructions and no `mstatus.FS`
  write (`NOFP=1 NOFS=1`) still leaves the whole 0x1000 region untouched, and moving the
  `vsetvli` after the stores (the order the working R2b program uses) changes nothing.

So the obstacle is in how this tb expects a program to be shaped/loaded, not in the float
path.  The next step for the FP gate is to diff the generated pattern against the working
R2b one field by field (both start with the identical `addi`/`csrrs` prefix, then diverge),
and to check whether the loader wants a minimum length or an alignment the R2b pattern
happens to satisfy.

Until then the P0 fix stands on a static argument only: every scalar float load/store shares
`ag_func[10]` with FVLS (`FUNC_FLH/FLW/FLD/FSH/FSW/FSD` and the `C.*` forms are all
`12'b0111_0000_xxxx`, `aq_idu_cfig.h:490-522`), so `vector_beat_only` claimed them, and
`ag_dc_inst_vld_dp` then required `vlsu_beat_req`, which they can never get.  What is
measured is that the change is inert where it can be measured: unit 71 PASS / 0 FAIL, smoke
RVV_R2_PASS + RVV_R3_PASS with the switch off, and `dst 2000 = 12 23 34 45` with it on.

## Step 2aw: the fill buffer is not the thing that is stuck, and the lost writes are stores

Four opt-in probes were added for this (`+RVV_DBG45` entry states, `+RVV_DBG46` who a bus
response is attributed to, `+RVV_DBG47` the three rings at rest, `+RVV_DBG48` the rings
printed whenever any of them moves), all off by default.

### The fill buffer drains

`+RVV_DBG48` with the switch on and the two-beat probe program prints every change of
`{rdl_ptr, bus_ptr, create_ptr, pop_ptr, rdl_req, entry_vld, state1..3}`.  The last four
lines, unabridged:

```
17855000 V rdlp=3 bsp=3 cp=4 pp=3 rdlreq=00001000 rgnt=1 rcpl=0 arv=00000000 evld=00001000 st1..3=001
17865000 V rdlp=3 bsp=3 cp=4 pp=3 rdlreq=00000000 rgnt=0 rcpl=1 arv=00000000 evld=00001000 st1..3=002
17875000 V rdlp=4 bsp=3 cp=4 pp=3 rdlreq=00000000 rgnt=1 rcpl=0 arv=00001000 evld=00001000 st1..3=003
17885000 V rdlp=4 bsp=4 cp=4 pp=3 rdlreq=00000000 rgnt=1 rcpl=0 arv=00000000 evld=00001000 st1..3=004
19955000 V rdlp=4 bsp=4 cp=4 pp=4 rdlreq=00000000 rgnt=1 rcpl=0 arv=00000000 evld=00000000 st1..3=000
```

Read it in order: entry 3 is created (`evld=00001000`, `cp=4`), takes its lookup
(`st=001` WRDL, `rdlreq=00001000`, granted, `rcpl` next cycle, `rdlp=4`), moves to RBUS
(`st=003`) with `arv=00001000`, is granted the bus (`bsp` 3 -> 4, `st=004` REF_1), its data
comes back at 19.955M and it pops (`pp=4`, `evld=00000000`).

So the buffer is **empty at the end of the run**, and every entry that was ever created was
served, including the one the probe program's last scalar store was waiting on.  The
earlier hypothesis that `lfb_bus_ptr` runs past the entry that still needs the bus and
strands its refill (`busp=4`, `arv=00000000`, `pa=3008` unchanged) is **not** what stops
this program: `bus_ptr` did sit on an invalid slot for a while, but the ring moved on as
soon as the entry in front of it popped, and the refill was issued.

The response attribution is also intact for these refills: `+RVV_DBG46` shows the read with
`arid=4` (the load-weak-order ID) being routed to exactly the entry that asked
(`sel=1 fin=00000010 cm=00000010` for entry 1, `sel=2 ... cm=00000100` for entry 2), with
`rid_fifo` = `01000000` then `01200000`, i.e. the owner recorded at AR time and consumed at
response time.  That part of the identity chain holds for one-outstanding traffic.

### What is actually missing from memory

The program stores 0x11..0x88 at 0x1000,0x1004,...,0x101C -- one cache line, first group
then second group -- then does the vector work and writes progress markers at 0x3000.
The frozen memory dump is

```
R2B src 1000: 11 22 33 44 | 00 00 00 00
R2B dst 2000: 12 23 34 45
R2B sig 3000: 0111 0000 0000 0000 vs=11
```

* the first four stores landed (0x11, 0x22, 0x33, 0x44), the second four (0x55, 0x66, 0x77,
  0x88, same cache line, issued *earlier* than everything else) did **not**;
* the vector load of the first group therefore read 0x11..0x44 and the destination is the
  matching 0x12/0x23/0x34/0x45;
* the progress marker 0x111 landed, so scalar stores *after* the first vector store do
  drain, while the four earlier stores in the same line never did.

A store that is issued after four other stores reaches memory while those four never do, so
this is a store path -- merge/partial-hit into a line that also has fill-buffer activity --
not the fill buffer and not the vector beat walk.  The next step is on the store buffer:
whether the second group ever entered it, and if it did, which condition holds its drain.

## Step 2ax: the missing stores are a scalar store-path bug, and they predate the vector path

`+RVV_DBG49` prints the store buffer whenever its occupancy, its pointers or the DC
handover change (`stb_entry_vld`, `stb_create_ptr`, `stb_pop_ptr`, `dc_stb_req`,
`dc_pa[11:0]`, `lfb_stb_done`, `stb_full`, `stb_xx_idle`).

The probe program's eight scalar stores (0x11..0x88 at 0x1000,0x1004,...,0x101C) each walk
through the buffer and each is popped:

```
11605000 Y evld=0000 cp=0 pp=0 dcreq=1 pa=000 ...
11615000 Y evld=0001 cp=1 pp=0 dcreq=0 pa=000 ...
11635000 Y evld=0000 cp=1 pp=1 dcreq=0 pa=000 ...
... one create and one pop per store, pa = 000 004 008 00c 010 014 018 01c
12625000 Y evld=0000 cp=3 pp=3 dcreq=1 pa=01c ...
```

So all eight reach the store buffer and leave it.  The buffer is empty at rest
(`evld=0000`, `stb_xx_idle=1` between stores), and the four stores that memory is missing
are in that list.

The decisive part is what the same program does with `rvv_mem_via_lsu` at 0 -- i.e. with
every change this branch made switched off:

```
R2B src 1000: 11 22 33 44 | 00 00 00 00
R2B dst 2000: 00 00 00 00
R2B sig 3000: 0111 0000 0222 0000 vs=11
```

Both progress markers are there (0x111 after the first vector store, 0x222 after the
second), so the program **runs to its end** -- and 0x1010..0x101C is still all zero.  The
destination being zero is expected on that path (the vector access goes to the private
simulation array, not to this memory), but the four missing scalar stores are not: they are
lost with the vector path entirely disabled.

Therefore the leftover R2b verdict is contaminated by a **scalar store-path bug that exists
independently of this branch's work**: the stores are accepted by the store buffer and
popped, and their data does not arrive.  Between the store buffer and memory the natural
suspects are the burst/`wstrb` merge (0x1000..0x100C and 0x1010..0x101C are two different
16-byte beats of one 64-byte line) and the write transaction built from them.

Note the address width used here is only `dc_pa[11:0]`, which is identical for 0x1000,
0x2000 and 0x3000; the next probe must print `dc_pa[15:0]` and the store buffer's outgoing
`awaddr`/`awlen`/`wstrb` so the two beats can be told apart.

### Open question from the same run: which word the 0x222 marker lands in

The probe program writes its markers with `sw t4,0(a2)` (0x111) and `sw t4,4(a2)` (0x222),
with `sw t3,8(a2)` between them holding the word read back from the destination.  With the
switch off the signature reads

```
R2B sig 3000: 0111 0000 0222 0000
```

i.e. 0x111 in the first printed word, zero in the second, 0x222 in the third.  Read
literally that puts the marker written at offset 4 at offset 8, in the slot the read-back
word is written to.  Read as bytes it says something else again.

That ambiguity is not resolved here and it matters, because it is the same shape as the four
lost stores: adjacent stores into one line, landing in the wrong place or not at all.  The
next probe must therefore print the store buffer's outgoing `awaddr`, `awlen` and `wstrb`
together with `dc_pa[15:0]` (the low 12 bits of 0x1000, 0x2000 and 0x3000 are identical, so
the address as printed so far cannot separate the three regions), and the tb's own dump
format must be pinned down before the marker positions are read as evidence.

## Step 2az: retraction -- nothing was lost; the dump only ever showed the first 16 bytes

The two previous entries in this file claimed that four scalar stores (0x1010..0x101C) never
reached memory and that this was a scalar store-path bug.  That was wrong, and the mistake
was in the measuring instrument, not in the RTL.

`RTL_MEM` is the 128-bit SRAM split into one array per byte lane (`ram0`, `ram1`, ...), and
`ramN.mem[A]` is **byte N of the 128-bit word at address A**.  The R2b dump asked for
`ram0/ram4/ram8/ram12` at index `0x100`, which is bytes 0, 4, 8 and 12 of the word at
0x1000 -- that is addresses 0x1000..0x100C, and bytes 1, 2, 3, 5 of the same word are the
zero bytes in between.  The program's second group lives at **index 0x101**, i.e. addresses
0x1010..0x101C, which the dump never touched.  The same applies to the destination: index
0x200 is 0x2000..0x200C only.

The dump now prints both groups (`RTL_MEM.ram{0,4,8,12}.mem[19'h00101]` and `[19'h00201]`),
and with that the picture is

```
switch off                                          switch on
R2B src 1000: 11 22 33 44 | 00 00 00 00             same
R2B dst 2000: 00 00 00 00   (sim array, expected)   R2B dst 2000: 12 23 34 45
R2B src 1010: 55 66 77 88                           R2B src 1010: 55 66 77 88
R2B dst 2010: 00 00 00 00                           R2B dst 2010: 01 01 01 01
R2B sig 3000: 0111 0000 0222 0000                   R2B sig 3000: 0111 0000 0000 0000
```

So all eight scalar stores are in memory in both states.  There is no lost-store bug, and the
"scalar store-path P0" raised in the previous two entries is withdrawn.

### What the corrected dump does show

1. With the switch on, **both** vector stores are correct: 0x2000 = 12 23 34 45 and
   0x2010 = 01 01 01 01.  The second vector store does complete.
2. The second vector **load** is wrong: `vle32.v v9, (a3)` with a3 = 0x1010 should have read
   55 66 77 88 and therefore stored 56 67 78 89; it produced 01 01 01 01, i.e. it read
   zeros.  0x1010 is the next 16-byte beat after the first group, in the same 64-byte line,
   so the second consecutive vector load is not getting its own beat.
3. The program then stops: the scalar `sw t4,4(a2)` that follows the second vector store
   (marker 0x222) never happens, while the same store *before* the second vector store
   (0x111) did.  So after the second vector store the machine stops issuing, and the
   signature's word 1 stays zero.

Points 2 and 3 are two different bugs and both are inside the work this branch is doing --
point 2 is data, point 3 is ownership/retire after a vector store.  The next probe is on the
beat address the second load actually requests (AG's beat descriptor and the per-entry
address bit 4, not just bit 3, since 0x1000 and 0x1010 differ exactly there).

## Step 2ba: the second `vle32.v` never runs a walk at all

`+RVV_DBG50` prints one line per change of the vector walk (`state`, `ele`, `beat_no`,
`deliv_cnt`, `beat_ok_r`, `beat_idx_r`, `vd_r`, load/store, the DC's `dc_pa[15:0]`,
`lsu_data_vld`, `data_seen`).  With the switch on and the two-access probe program, the whole
sequence is 50 lines.  Read as a program, it contains **three** walks, not four:

```
12865000 st=1 ele=0 vd=8 ld      <- vle32.v v8, (a1=0x1000) starts
15035000 st=2 ele=0 pa=1000 dvld=1  ... deliv=1 ok=1 idx=0
15105000 st=2 ele=2 pa=1008 ...
17215000 st=2 ele=2 pa=1010 dvld=1  ... deliv=2 ok=1 idx=1
17335000 st=0 ele=4 bp=2 deliv=3 ok=1 idx=2      <- one delivery too many
17405000 st=5 ele=0 vd=8 st       <- vse32.v v8, (a1=0x2000)
17565000 st=3 ele=0 pa=2000 ...
17645000 st=3 ele=2 pa=2008 ...
17865000 st=1 ele=0 vd=9 st pa=3008   <- vse32.v v9, (a4=0x2010)
19965000 st=3 ele=0 pa=2010 ...
20045000 st=3 ele=2 pa=2018 ...
20075000 st=0 ele=4 bp=2 vd=9 st
20095000 st=0 ele=4 bp=2 vd=9 st pa=3010   <- and then nothing
```

There is no `vd=9 ld` walk between the first load and the first store: the program's second
`vle32.v v9, (a3)` with a3 = 0x1010 never asks for a beat.  That is why v9 stays at its
initial zero, why `vadd.vi` makes it 1 and why the destination's second group is
`01 01 01 01` instead of `56 67 78 89`.  The earlier guess that the second load reads the
wrong beat is refined: it issues no beat at all.

Two more things are visible in the same trace:

* the first load's walk sees `deliv=3` while it only has two beats (`per_beat` = 2 for e32,
  `ele` goes 0 -> 2 -> 4), so one delivery is counted into a walk that has already ended
  (`idx=2` with `ele=4`).  That is the `deliv_cnt`-based attribution the audit warned about,
  and here it is not harmless bookkeeping: it is a delivery belonging to some other access;
* after the second vector store completes (`20065000 st=4`, `20075000 st=0 ele=4`), the
  machine issues nothing further: the scalar `sw` that writes marker 0x222 never runs, while
  the same store before the second vector store did.  So the ownership/retire stall after a
  vector store is real and separate from the missing walk.

Next step: `start` for the second load.  Either the core never pulses it, or the sequencer is
still `busy` with the first walk because of the third delivery, and the pulse is lost.  The
distinguishing probe is `seq_start`/`seq_ack`/`busy` at the sequencer's own port, printed for
every cycle of the second load's dispatch window rather than only on change.

## Step 2bb: only three accesses ever reach the LSU slot, and the second load is not one

`+RVV_DBG52` prints the whole start qualification of a vector access whenever any part of it
changes (`idu_lsu_ex1_sel`, `idu_rvv_lsu_owns_ex1`, `rvv_vec_score_ok`, `rvv_lsu_seq_busy`,
`rvv_lsu_seq_req`, `rvv_mem_inst`, the EX1 opcode, the sequencer state and its `vd`).  Over
the whole program there are exactly **three** cycles with `req=1`:

```
12855000 sel=1 owns=1 score=1 busy=0 req=1 meminst=1 op=07            <- vle32.v v8
17395000 sel=1 owns=1 score=1 busy=0 req=1 meminst=1 op=27 st=0 vd=8  <- vse32.v v8
17855000 sel=1 owns=1 score=1 busy=0 req=1 meminst=1 op=27 st=0 vd=8  <- vse32.v v9
```

`op` is `rvv_idu_ex1_inst[6:0]`: 0x07 is the vector load opcode, 0x27 the vector store one.
Three pulses for four vector memory instructions.  The program's second load
(`vle32.v v9, (a3)`, opcode 0x07) never appears in the LSU's EX1 slot at all: between the
first load's walk ending (17335000) and the first store's start (17395000) the slot shows
`sel=0 owns=0 req=0 meminst=0` in every printed line, i.e. nothing was offered.

So the second `vle32.v` is not "started too late" and not "lost to a busy sequencer": it is
never presented to the LSU.  Whatever drops it happens at or before the IDU's vector-memory
dispatch, and the RTU still retires it -- the program walks on to the two adds and the two
stores, and `vs` ends Dirty.

Note also that the two store walks report `vd=8` for both, the second one included (the
sequencer's `vd_r` only becomes 9 after the walk has been started), so the direction and
register reported at start are the previous access's until the sequencer latches them.

Next step: print every cycle with `sel=1` (not change-triggered) together with the opcode and
`vd`/`rs1`, for the whole run, to see whether an `op=07` for the second load ever reaches the
slot and is simply not qualified -- or whether it never arrives, which would put the bug in
the IDU's dispatch of two consecutive vector loads.

## Step 2bc: the second vector load is piped down as a vector unit op, without the LSU bit

`+RVV_DBG53` prints every instruction as it is piped down to EX1, with the EU field the ID
stage hands over (`ctrl_pipedown_eu_sel`) and the EX1 instruction bits.  `EU_VEC_SEL` is bit
9 and `EU_VLSU_SEL`/`EU_LSU_SEL` is bit 5 (`idu/rtl/aq_idu_cfig.h:120,139`), so a vector
load/store must arrive as `1000100000`.  The three vector memory instructions of the probe
program arrive as

```
12925000 V3 eu=1000100000 ex1inst=...      <- vle32.v v8    VEC + LSU
15105000 V3 eu=1000000000 ex1inst=0206e487 <- vle32.v v9    VEC only
17385000 V3 eu=1000100000 ex1inst=0290b4d7 <- vse32.v v8    VEC + LSU
```

and the two vector ALU ops arrive as `1000000000` as they should.  `0x0206e487` is the
program's second load: opcode 0x07, `rd` = 9.

That closes the link from the earlier steps: `rvv_lsu_owns_ex1 = via_lsu && VEC && LSU`
(`aq_idu_id_ctrl.v:641`) is false for the second load, so `idu_lsu_ex1_sel` is false
(`:650`), so the LSU never sees it; `idu_vidu_ex1_vec_sel` is true (`:655`) and the vector
unit retires it as a non-memory op.  The register therefore keeps its initial zero, the
following `vadd.vi` makes it 1, and 0x2010 receives `01 01 01 01`.

Where the bit is lost is now a narrow question.  The ID-stage mux that rewrites the EU field
(`aq_idu_id_ctrl.v:566-580`) copies `dp_ctrl_dis_inst_eu[EU_VEC_SEL:EU_FP_SEL]` through and
places `dp_ctrl_dis_inst_eu[EU_VLSU_SEL]` in the LSU position, so it cannot drop the bit by
itself -- the input `dp_ctrl_dis_inst_eu` must already have VEC and no VLSU for that
instruction.  The RVV decoder sets `eu_r = EU_VLSU` for both loads
(`rvv/rtl/aq_rvv_decd.v:783`) from the instruction bits alone, and both instructions are
ordinary `vle32.v`.  So the difference appears between the RVV decoder's output and the ID
stage's attached EU field, for the second consecutive vector load.

Next probe: print, for every pipedown, `dp_ctrl_dis_inst_eu` (before the mux) together with
`ctrl_dis_inst_eu` (after it) and the ID-stage instruction word, so the loss is pinned to the
decoder's own output or to whatever attaches it to the instruction.

## Step 2bd: correction -- the second load does reach EX1, with the LSU bit set

The previous entry read the pipedown at 15105000 as "the second load without the LSU bit".
`+RVV_DBG54` prints both ends of the EU field at every pipedown together with the raw vector
instruction, and that reading was wrong: the VEC-only pipedowns are the two `vadd.vi`.  The
six vector pipedowns of the probe program are

```
12765000 eupre=0000010000 (EU_CP0)      <- vsetvli
12845000 eupre=1011100000 (EU_VLSU)     <- vle32.v v8
12925000 eupre=1011100000 (EU_VLSU)     <- vle32.v v9     LSU bit PRESENT
15105000 eupre=1001000010 (EU_VEC)      <- vadd.vi v8
17265000 eupre=1001000010 (EU_VEC)      <- vadd.vi v9
17385000 eupre=1011100000 (EU_VLSU)     <- vse32.v v8
17755000 eupre=1011100000 (EU_VLSU)     <- vse32.v v9
```

and `dp_ctrl_dis_inst_eu` equals `ctrl_dis_inst_eu` for every one of them, so the ID-stage mux
never drops anything.  What `+RVV_DBG53` had shown for the same cycle is the other half of
the picture:

```
12925000 V3 eu=1000100000 ex1inst=... | vecfull=0 lsufull=1
```

The second load is piped down in the very cycle the LSU reports `lsu_idu_full = 1`.  Note
that `ctrl_ex1_eu_full` (`aq_idu_id_ctrl.v:684-694`) is computed from the EU field of the
instruction **already in** EX1 -- which at that cycle is the `vsetvli` (`EU_CP0`) -- so no
stall is asserted, the second load is registered into EX1 with `EU_VLSU`, and from the next
cycle on `ctrl_ex1_stall` holds it there (`ex1_eu_sel[EU_LSU_SEL] && lsu_idu_full`).

So the second load reaches EX1 correctly and then waits for `lsu_idu_full` to drop, which
only happens when the first load's vector access releases the LSU slot.  It never gets
selected: after the first walk ends, the next thing that is piped down is the first `vadd.vi`
(15105000), which means the second load left the slot without ever being issued, and no
`req` pulse appears for it anywhere (`+RVV_DBG52`).

Next step, and it is now a single question: in the cycle the second load is finally eligible
(`ex1_eu_sel` = vector-LSU, `lsu_idu_full` = 0, `rtu_idu_commit` = 1), is
`idu_lsu_ex1_sel` asserted?  If it is not, print which of its four terms is false --
`ctrl_ex1_internal_stall`, `rtu_idu_commit`, `lsu_idu_full`, or `rvv_lsu_owns_ex1`
(which needs `idu_lsu_ex1_func[11]`, FVLS, on the LSU's func word).  A change-triggered probe
on exactly those five signals answers it.

## Step 2be: the second load is selected by the LSU for one cycle and then dropped

`+RVV_DBG55` prints the terms of `idu_lsu_ex1_sel` themselves, change-triggered.  For the
vector-LSU accesses the trace is

```
12855000 eu=1000100000 full=0 cmt=1 istall=0 eufull=0 owns=1 | lsu_sel=1   <- vle32 v8 selected
12935000 eu=1000100000 full=1 cmt=1 istall=0 eufull=1 owns=1 | lsu_sel=0   <- vle32 v9 held
15105000 eu=1000100000 full=0 cmt=1 istall=0 eufull=0 owns=1 | lsu_sel=1   <- vle32 v9 SELECTED
17395000 eu=1000100000 full=0 cmt=1 istall=0 eufull=0 owns=1 | lsu_sel=1   <- vse32 v8
17855000 eu=1000100000 full=0 cmt=1 istall=0 eufull=0 owns=1 | lsu_sel=1   <- vse32 v9
```

`fvls` (bit 11 of the LSU func word) is 0 in every one of these lines, so it is not what
distinguishes anything here -- the selection does not depend on it because `owns` already
carries the qualification.

So the second load *is* selected at 15105000, with `lsu_idu_full` already 0.  `+RVV_DBG52`
shows what happened at that same cycle: `sel=1 owns=1 busy=1 req=0`.  The sequencer was still
busy with the first walk (it runs until 17335000), `rvv_lsu_seq_req` was false for that reason
alone, and the selection pulse is not repeated, so the access is lost.  `lsu_idu_full` is the
LSU's own slot-occupancy flag and it says nothing about the sequencer: it dropped while the
walk was still going.

### The experiment that confirms the mechanism

Made `lsu_idu_full` to the IDU include the sequencer's own busy
(`lsu_idu_full = lsu_idu_full_raw | (rvv_mem_via_lsu && rvv_lsu_seq_busy)`), so the
presentation is held until the sequencer can take it.  Result with the probe program:

```
R2B src 1000: 11 22 33 44 | 00 00 00 00
R2B dst 2000: 00 00 00 00            <- the first vector STORE no longer writes
R2B src 1010: 55 66 77 88
R2B dst 2010: 12 23 78 89            <- the second load now walks and its data arrives
R2B sig 3000: 0000 0000 0222 0000    <- marker 0x111 gone, 0x222 present
```

and `req` pulses: still two, for the first load and the first store.

Two things follow.  First, the missing back-pressure is indeed why the second load vanished:
with it held, the load performs its walk and 0x2010 receives real data instead of `01 01 01 01`.
Second, the change is **not** a fix: the first vector store stops writing, and the second
load's first beat reads 0x1000 instead of 0x1010 (`12 23` are the first group's elements),
i.e. only its second beat gets the right address.  That is the stale-address presentation the
AG comment at `aq_lsu_ag.v:1686` already described (`pa=0x1010` with `ag_pipe_addr=0`).

The change was reverted, not committed: it cannot be shown to be a fix on its own.

Next steps, in this order:
1. the aggressive address presentation for a vector access whose beats come from the request
   buffer (the `ag_pipe_addr = 0` fallback), so a walk's beats carry their own address;
2. only then the back-pressure change, and it must be re-measured against both stores;
3. and the ownership release after a vector store, which is why the marker store 0x222
   appears in one configuration and not the other.

## Step 2bf: the beats are addressed from the next access's offset, not their own

With the back-pressure scaffold of the previous entry in place (uncommitted, since it is not a
fix), `+RVV_DBG50` and `+RVV_DBG56` together show the whole walk of the first vector load:

```
12865000 st=1 ele=0 vd=8 ld                     <- walk starts, VL=4, per_beat=2
12875000 st=2 ele=0 pa=1000   A6 rbv2=1 first=1 | addr=1000 off=0000 src0=1000
15035000 st=2 ele=0 dvld=1                      <- beat 0 delivered
15085000 st=1 ele=2 bp=1
15095000 st=2 ele=2 pa=1010                     <- the slot now shows the SECOND access (a3)
15105000 st=2 ele=2 pa=1018  A6 breq=1 first=0 | addr=1018 off=0008 src0=1010
17215000 st=2 ele=2 dvld=1                      <- beat 1 delivered
17265000 st=0 ele=4                             <- walk ends
```

The first load's beat 1 is supposed to be 0x1008; it is issued at **0x1018**, which is the
second access's beat 1.  `src0` at that moment is 0x1010 (the second load's base) while the
buffer entry's own offset is 0x0008, so the address is "the newest access's base plus the
previous access's offset".  The same lag is visible in the plain scalar path, where the
buffer entry's `src1` is one store behind:

```
11655000 addr=1004 off=0004 src0=1000 bufs1=0000
11815000 addr=1008 off=0008 src0=1000 bufs1=0004
12135000 addr=1010 off=0010 src0=1000 bufs1=000c
```

Consequences measured in the same run: `v8` ends up holding 11 22 77 88 (beat 0 from 0x1000,
beat 1 from 0x1018), the first vector store writes 0x0000 instead of 0x2000, and the second
store's data lands in 0x2010 as 12 23 78 89.  So no vector store writes the right address
while the beat addresses are being taken from the wrong access.

This is the thing to fix before anything else on this path, and it is one question: on the
cycle a beat is created, `ag_pipe_src0_data` must belong to the access the beat belongs to.
Today the AG's base comes from the pipe slot, which has already moved on to the next
instruction, while the offset comes from the request-buffer entry of the *current* walk.  The
two must come from the same place -- the buffer entry has to carry the base as well, or the
slot must be held for the walk's duration.

The scaffold was reverted again; the tree is unchanged and the switch is off.

## Step 2bg: the wrong base is a shared buffer entry, not a stage off-by-one

The obvious fix for the previous entry was tried and measured: make the base come from the
request-buffer entry whenever the *offset* does

```
assign ag_pipe_src0_data = (ag_req_buffer_vld_rep1
                            || (ag_pipe_vls && ag_req_buffer_vld_rep2))
                           ? ag_req_buffer_src0_data : ag_src0_data;
```

and the result is byte-identical to before: beat 1 of the first vector load is still issued at
0x1018, `dst 2010` is still `12 23 78 89`, `dst 2000` is still zero.  So the base was already
coming from the buffer, and **the buffer entry itself holds 0x1010** -- the second access's
base.

`ag_req_buffer_create_vld` (`aq_lsu_ag.v:867-873`) has three sources:

```
assign ag_req_buffer_create_vld = ag_inst_vld && ag_stall
                               || ag_pipe_unalign_req && !unalign_cur_state
                               || ag_vsplit_start && !vsplit_finish_once && !vsplit_on;
```

The vector-walk source is gated by `!vsplit_on`, but the first one is not: whenever the AG is
stalled it writes the entry from the instruction in its slot, and `ag_stall` is exactly the
"LSU full" condition that a second vector access sits in.  That is how the entry ends up
carrying the second load's `src0 = 0x1010` while the first walk is still reading its `src1`
(offset 0x0008, maintained by the sequencer's `offset_up`): **one entry is serving both the
instruction being staged and the walk in progress.**

So this is not an off-by-one in the mux, and no mux change can fix it.  The walk needs its
descriptor (base + offset + length) to be private to the walk: either a second request-buffer
entry for the staged instruction, or the descriptor latched in the sequencer and handed to
the AG with each beat request.  The second is the smaller change and it matches the contract
the audit asked for -- one beat descriptor, produced once, consumed by the AG.

Both experimental edits were reverted; the tree is unchanged and the switch is off.

## Step 2bh: a walk-private base fixes the second beat and loses the first

Two variants were built and measured, on top of the back-pressure scaffold (still
uncommitted: it is what lets a second vector access run at all).

**(a) every beat of a walk uses its own latched base** (`vs_base_r`, loaded on
`ag_vsplit_start`):

```
R2B dst 2000: 00 00 34 45      <- beat 1 of the first store is right (offsets 8,12)
R2B dst 2010: 00 00 00 00
R2B sig 3000: 0000 0000 0222 0000
```

**(b) same, except the walk's first beat keeps the slot's base** (its create coincides with
the start, so the latch still holds the previous walk's base on that cycle):

```
R2B dst 2000: 00 00 34 45
R2B dst 2010: 12 23 00 00
R2B sig 3000: 0000 0000 0222 0000
```

Read together: with the base taken from the walk's own register, the *second* beat of every
store lands at its right address (0x2008 gets 34 45).  What is lost in both variants is the
*first* beat of each store, and in (b) the first beat of the second store writes 0x2010 with
the first store's data -- i.e. the first beat is addressed from the wrong place whichever way
the base is chosen, because on that cycle the slot does not hold the access the beat belongs
to (the scaffold lets the next instruction in while the walk starts).

So the base latch is the right shape and is not yet enough: the walk's **first** beat needs
the same treatment as the others, which means the descriptor has to be complete *before* the
first beat is created -- i.e. latched at start together with the offset and the length, and
selected by "this walk" rather than by "first beat".

Cheaper next experiment: latch `vs_base_r` one cycle earlier (on the create of the request
buffer entry, or on the selection pulse rather than on `ag_vsplit_start`) and drop the
`!vsplit_first_beat` exception, so all beats take one path.

All of these edits were reverted again; the tree is unchanged and the switch is off.

## Step 2bi: three base variants, and the first beat of every access is still lost

All three on top of the uncommitted back-pressure scaffold:

| base for a beat | `dst 2000` | `dst 2010` | sig |
|---|---|---|---|
| request-buffer entry (today) | 00 00 00 00 | 12 23 78 89 | 0x222 only |
| walk latch, all beats | 00 00 34 45 | 00 00 00 00 | 0x222 only |
| walk latch, except the first beat | 00 00 34 45 | 12 23 00 00 | 0x222 only |
| walk latch loaded once (`&& !vsplit_busy`) | 00 00 34 45 | 00 00 00 00 | 0x222 only |

Two facts are stable across all four: the second beat of a store lands at its own address
once the base comes from the walk, and the **first beat of every access is never written**.
The second fact does not depend on which source the base is taken from, which says the
problem with the first beat is not the base mux at all.

`vlsu_vs_start` is a level (`ag_vsplit_start = vlsu_vs_start`, `aq_lsu_ag.v:1702`, driven by
the core's `rvv_lsu_seq_req`), so "the first beat" is not a clean cycle to key anything on:
on that cycle the AG's slot may already hold the next instruction and the entry may already be
the staged one.  `ag_pipe_vls` is `vsplit_busy`, which is 0 before the walk's first beat, so
the very first beat of an access always takes the old path regardless.

That is the structural point the audit predicted: while the descriptor is assembled out of
"whatever the AG happens to have this cycle" there is no way to get the first beat right.
The agreed contract fixes it -- one beat descriptor, produced by the sequencer, latched with
`first_element / element_count / mem_address / mem_byte_enable / rf_byte_enable / last` and
consumed by the AG per beat.  That is the next piece of work; more mux surgery in the AG is
not.

Every experimental edit was reverted; the tree is unchanged and the switch is off.

## Step 2bj: with the walk's base covering the first beat, the first beat is right and the second is lost

Fifth configuration, still on the uncommitted back-pressure scaffold:

```
wire vs_base_sel = vsplit_busy || vec_rb || ag_vsplit_start;
assign ag_pipe_src0_data = vs_base_sel ? vs_base_r : (vld_rep1 ? entry : slot);
```

where `vs_base_r` is latched once (`ag_vsplit_start && !vsplit_busy`) from the slot.

```
R2B dst 2000: 12 23 00 00      <- the first beat of the first store is finally at 0x2000
R2B dst 2010: 01 01 01 01
R2B sig 3000: 0000 0000 0000 0000   <- the machine stops before the first marker
```

So the base was the whole story for the *first* beat: covering that cycle with the walk's own
latch puts 12 23 at 0x2000 for the first time.  What changed hands is the *second* beat: 0x2008
is now empty, and the program no longer reaches the 0x111 marker, so it stalls after the first
store's first beat.

That makes the picture complete and it is why the next step has to be systematic rather than
one more variant: the two beats of a walk are now addressed from different sources on their
create cycles, and which one is right moves with the condition.  The beats need one address,
produced once, for the whole walk -- the descriptor -- instead of a mux that picks a source per
cycle.  Concretely, what the AG needs is `(base, offset)` that both come from the walk and are
both stable from the first beat to the last, and the sequencer already owns the offset
(`vsplit_start_off` for the first beat, `offset_up` for the rest); the base is the missing half
and the latch above is the right place for it -- the remaining work is to make the *second*
beat see the same latch, which means the beat create must not depend on `vec_rb`/`vsplit_busy`
having settled, but on "this beat belongs to the walk in progress" -- a tag, not a level.

Reverted again; tree unchanged, switch off.

## Step 2bk: with the base owned by the walk, the LOAD is now correct and the store is one access ahead

Seventh configuration, on the uncommitted back-pressure scaffold:

* `vs_base_r` latched on the first cycle the slot owns a vector access
  (`vlsu_vs_start && !vec_acc_vld`), from the slot's `ag_src0_data`;
* `ag_pipe_src0_data = vec_acc_vld ? vs_base_r : (entry / slot)`, so **every** beat of a walk,
  including the first, takes the walk's own base.

```
R2B dst 2000: 00 00 00 00
R2B dst 2010: 12 23 34 45
R2B sig 3000: 0000 0000 0222 0000
```

`12 23 34 45` is `(11 22 33 44) + 1`, so **v8 now holds the correct first group** -- both of its
load beats read their own addresses (0x1000 and 0x1008) and the earlier `11 22 77 88` is gone.
The load path is fixed by these two changes.

What is left is the store: `vse32 v8, (a1 = 0x2000)` writes its 16 bytes at **0x2010**, i.e. the
next access's base, so the store's latch is one access ahead of the access it belongs to (and
the second store then writes nothing).  Both the create-cycle condition and the
`!vec_acc_vld` qualification are already in place, so the slot's `ag_src0_data` on the cycle
the store owns the slot is itself the following instruction's -- which means the base has to be
taken from the moment the request-buffer entry is written, not from the slot a cycle later.

Next experiment: latch `vs_base_r` from `ag_req_buffer_src0_data` on the cycle after the entry
is created (`ag_req_buffer_create_vld && ag_vsplit_start`), where the entry is guaranteed to
hold the access that created it.

Reverted again; tree unchanged, switch off.

## Step 2bl: the load walk is now addressed beat by beat; the first store never asks for a beat

Eighth configuration (uncommitted, on the back-pressure scaffold): the walk owns its base
(`vs_base_r`, latched on the first cycle the slot owns a vector access, selected by
`vec_acc_vld`), and the first-beat offset is selected by the same identity instead of
`ag_pipe_vls`.  `+RVV_DBG56` then shows clean walk addresses for the first time:

```
12865000 breq=1 vsb=1 rbv2=1 first=1 | addr=1000 off=0000 src0=1000
15095000 breq=1 vsb=1 rbv2=1 first=0 | addr=1008 off=0008 src0=1000
15105000 breq=1 vsb=1 rbv2=0 first=0 | addr=0000 off=0000 src0=1000
17605000 breq=1 vsb=1 rbv2=1 first=1 | addr=2010 off=0000 src0=2010
17655000 breq=0 vsb=1 rbv2=1 first=0 | addr=2018 off=0008 src0=2010
```

* the first load's two beats are 0x1000 and 0x1008 -- **both right**, with the base coming from
  the latch (0x1000) and the offset from the sequencer (0x0000 then 0x0008).  `v8` holds
  11 22 33 44, so the load path is correct;
* the first store's walk shows **no beat request** at all: `breq=0` on every cycle of its
  window (17405000, 17445000), even though the address the mux produces there is 0x2000 with
  `src0 = 0x2000`.  `beat_req` is gated by `!store_r || data_seen`, so the store's data never
  arrives from the RF for that access -- a different bug, downstream of addressing;
* the second store's beat does go to 0x2010 with `src0 = 0x2010`, i.e. its latch holds the
  *second* store's base while the *first* store's walk is the one running, so the latch is
  being reloaded during a walk even with the `!vec_acc_vld` qualification.

Net: addressing for loads is settled by these two changes; the store path now needs (a) its
first access to get RF data (`data_seen`) and (b) the base latch not to be reloaded while a walk
is in progress.  Both are narrower questions than the one this step answered.

Reverted again; tree unchanged, switch off.

## Step 2bm: the committed tree still passes the core smoke, and the store's RF read cannot hang

Two checks, both on the committed tree (every probe in `tb.v`, switch off):

```
$ TMPDIR=/grid/tmp_compile OUT=/tmp/smoke_g2 bash .../rvv/regress/run_core_smoke.sh
RVV_R3_PASS
grep -c "RVV_R2_PASS\|RVV_R3_PASS" = 2
```

So the twenty-odd opt-in probes added across this investigation do not disturb the smoke flow,
and `RVV_R2_PASS` + `RVV_R3_PASS` still hold there.  (The unit suite does not compile the tb, so
it is unaffected by them; its last measurement was 71 PASS / 0 FAIL.)

The second check narrows the store question from the previous entry.  `beat_req` is
`busy && !beat_created && (!store_r || data_seen)`, and `data_seen` is set in `S_ELEM` when
`rw_done` arrives.  Reading `aq_rvv_lsu_rw.v` for a store (`req_store = 1`):

```
S_IDLE -> S_RD (rd_en) -> S_RESP: store_r -> ele_data/ele_vld, done <= 1, state <= S_IDLE
```

Three cycles, `done` unconditional -- there is no path in which a store's RF read stalls.  So
`data_seen` cannot be what is missing; for a store with no beat request, the gate that is false
is `busy` or `!beat_created`.  `beat_created` is set by `stage_mine` (`stage_busy &&
stage_tag == beat_no`) and cleared in `S_NEXT`, so a `beat_created` left over from the previous
access's last beat blocks every beat of the next one -- and it is cleared only when that
previous access reaches `S_NEXT`.

That is now a single, checkable question: at the first store's `S_ELEM`, what do `busy`,
`beat_created`, `stage_busy` and `stage_tag`/`beat_no` hold?  `+RVV_DBG50` prints `bp`
(`beat_no`) and `seen`; the missing ones are `beat_created` and the stage tag, so the next probe
adds exactly those two.

## Step 2bn: `beat_created` is not the blocker either, and the base latch is reloaded mid-walk

`+RVV_DBG57` prints the two gates `beat_req` depends on that nothing else printed
(`beat_created` and the DC stage's tag), change-triggered.  The first store's walk is healthy:

```
17405000 busy=1 st=5 st created=0 bp=0 | stage=0 tag=1 mine=0     S_WAITENG
17615000 busy=1 st=3 st seen=1 created=0 bp=0 | stage=1 tag=0 mine=1   S_HOLD, beat 0 presented
17645000 busy=1 st=1 st bp=1 ...                                  next beat
17695000 busy=1 st=3 st seen=1 created=0 bp=1 | stage=1 tag=1 mine=1   beat 1 presented
17725000 busy=0 st=0 st bp=2 ...                                  walk finished
```

but afterwards, while the sequencer is idle:

```
17765000 busy=0 st=0 st created=0 bp=2 | stage=0 tag=2 mine=0
17775000 busy=0 st=0 st created=1 bp=2 | stage=0 tag=2 mine=0
17845000 busy=0 st=0 st created=1 bp=2 | stage=1 tag=2 mine=1
```

`stage_mine` is `stage_tag == beat_no`, and the DC stage happens to hold tag 2 while
`beat_no` is 2, so `beat_created` becomes 1 with no walk running.  Guarding that set with
`busy` was implemented and measured: **the result is byte-identical** (`dst 2000 = 0`,
`dst 2010 = 12 23 34 45`), because `S_IDLE`'s `start` clears `beat_created` anyway, so the
leftover never blocked anything.  That hypothesis is closed as wrong.

What the same run does confirm is the remaining item: the walk's base is 0x2010 while the first
store (base 0x2000) is still walking (`src0=2010` at 17605000 with `busy=1`, from `+RVV_DBG56`),
so `vs_base_r` was reloaded during a walk despite `vlsu_vs_start && !vec_acc_vld`.  Both
`!vsplit_busy` and `!vec_acc_vld` qualifications were tried and both leave 0x2010 in place, so
the reload happens on a cycle where `vlsu_vs_start` is high and both of those are already 0 --
which means `vec_acc_vld`/`vsplit_busy` do not describe the first store's walk on that cycle.

Next probe (the only one that can settle it): print `vs_base_r` itself, change-triggered,
together with `vlsu_vs_start`, `vec_acc_vld`, `vsplit_busy` and `ag_src0_data`, so the load
event of the latch is visible.

## Step 2bo: gating delivery capture on `busy` changes nothing, and the LFB match already covers bit 4

Two hypotheses were tested and both are closed.

**(a) A delivery captured while idle poisons the next walk.**  The capture is
`if (lsu_data_vld && !lsu_data_vld_q)` with `beat_idx_r <= deliv_cnt`, so a delivery that
arrives after a walk has ended leaves `beat_ok_r`/`beat_idx_r` describing the previous walk's
doubleword.  Gating it with `busy` was implemented and measured on top of the configuration that
fixes the load addressing: the result is **byte-identical** (`dst 2000 = 0`,
`dst 2010 = 12 23 34 45`, `sig` 0x222 only).  So that is not where v9's wrong content comes
from.

**(b) The second load claims the 0x1000 fill entry because the match ignores bit 4.**  Reading
`aq_lsu_lfb_entry.v:519-521`, `dc_hit_lfb_vreg_x` compares
`dc_xx_pa[`D_TAG_INDEX_WIDTH+6-1:3] == lfb_pa[...]`, i.e. down to bit 3 -- **bit 4 and bit 5 are
included**.  0x1000 and 0x1010 differ at bit 4, so the second load cannot claim the first's
entry.  That hypothesis is closed by reading, without a run.

What the same run does pin down is the shape of the remaining error: `v9` ends up holding
`11 22 33 44`, i.e. v8's content, and the second store writes it out as `12 23 34 45` to 0x2010
-- which is that store's own, correct address (its `src0` is 0x2010 at its first beat).  So the
store addressing from the previous entry's configuration is right, and what is wrong is the
*data* the second load puts in v9: it is the first group's bytes, read through a path this probe
cannot see (the beat data itself, not the address).

Next instrument: print the beat data path for the second load -- `VSEQ.beat_data_r`,
`VSEQ.beat_idx_r`, `VSEQ.beat_ok_r`, `VSEQ.rw_ele_data`/`rw_beat_dw` and `lsu_data`/`deliv_cnt`
at each delivery -- so the doubleword that reaches v9 is visible.  That is a probe on the
sequencer's response side, which is item 4 of the map (response identity); the address work of
items 6/7 stands.

## Step 2bp: the data arithmetic says the second store READ THE WRONG VECTOR REGISTER

From the fixed-addressing configuration the memory is

```
src 1000: 11 22 33 44      src 1010: 55 66 77 88
dst 2000: 00 00 00 00
dst 2010: 12 23 34 45
```

and the program is `vle32 v8 <- 0x1000; vle32 v9 <- 0x1010; vadd.vi v8 += 1;
vadd.vi v9 += 1; vse32 v8 -> 0x2000; ...; vse32 v9 -> 0x2010`.

`12 23 34 45` is `(11 22 33 44) + 1`, i.e. **the first group's bytes, incremented**.  The only way
that lands at 0x2010 -- the address of the *second* store, which the probe shows is correct -- is
that the second store read the register holding the first group, i.e. `v8`, while writing at
`v9`'s address.

That also explains 0x2000 staying empty without any addressing error: if the *first* store also
read v8 (correctly) but its beats were consumed by the second store's walk (both walks address
0x2000/0x2010 from their own base now), the 16 bytes of v8's data end up written once, at
whichever store reached the DC first.

The sequencer takes the register from the core at start:

```
.vd (rvv_idu_ex1_inst[11:7])
```

and latches it once (`vd_r <= vd` on `start`).  `+RVV_DBG52` showed the second store being
started with `vd=8` and `vd_r` only becoming 9 afterwards, which is the same symptom from the
other side: at the cycle the sequencer samples `vd`, `rvv_idu_ex1_inst[11:7]` still carries the
*previous* access's instruction.

So the next instrument is one signal at one moment: `VSEQ.vd_r` (and `u_rw`'s `wr_reg`) during
the second store's RF read, compared with `rvv_idu_ex1_inst[11:7]` in the same cycle.  If
`vd_r` is 8 there, the store data path is reading v8 and the fix belongs to the ownership
handshake -- the access must be sampled (instruction bits included) before the pipe slot can
advance, which is the same requirement as the back-pressure item of the map, not a new one.

## Step 2bq: the second consecutive access now walks -- and what is left

The instrument first, because it changes the reading of the old evidence.  The vector EX1
payload register (`aq_rvv_idu_ex1_pack`, `ex1_vec_inst_data`) advances on `!ctrl_dp_ex1_stall`,
while the LSU's accept (`idu_lsu_ex1_sel`) is a one-cycle strobe qualified by `lsu_idu_full`;
the AG takes its instruction from that strobe (`ag_inst_vld = idu_lsu_ex1_sel`,
`ag_src0_data = idu_lsu_ex1_src0_data`, aq_lsu_ag.v:731-736).  So there is no state anywhere that
holds a vector access "presented but not yet started": either the strobe is consumed the cycle it
appears, or the access is gone.  Every earlier attempt to hold it by raising `lsu_idu_full` also
raised `ctrl_ex1_eu_full` and so froze the pipeline, which deadlocks against `rvv_unit_busy` (the
walker waits in S_WAITENG for the engine to go idle and the engine cannot retire because the pipe
is held) -- measured, `engidle=0` for ever.

### What was changed (patch: `rvv/regress/patches/r2b_second_access_v1.patch`)

1. `aq_rvv_lsu_seq`: the accept strobe is *captured* (`pend_vd/store/sew/vl/vstart`) and the walk
   fires from the capture when the AG's vector pipe says it is idle.  One access outstanding.
2. `aq_lsu_ag`: `vlsu_vs_idle = !vsplit_busy && !vec_last_acked` -- "the previous access is gone".
   `vsplit` ignores a start pulse in the cycle its own `busy` is still high, and that is exactly
   the cycle the next access's pulse used to arrive in.
3. `aq_lsu_ag`: the request-buffer entry is created at the cycle the IDU hands the access over
   (`ag_vsplit_start && !ag_req_buffer_vld`, instead of `!vsplit_on`), and it is popped by one fact
   only, `vec_last_acked` (the walk's last element acknowledged), instead of by the timing
   conditions around `ag_pipe_last_inst`.
4. `aq_core`: `lsu_idu_full` also covers `rvv_lsu_seq_busy | rvv_lsu_seq_pend`, so the IDU cannot
   hand a second vector access to a sequencer that still owes beats.  Only the IDU-side net is
   gated; the LSU's own `lsu_idu_full` keeps its own value.

Measured with the patch and the switch on (`+RVV_DBG58`, `+RVV_DBG52`):

```
12855000 S8 START inst=02056407 vdin=8 store=0    load v8 <- 0x1000
15035000 S8 DELIV data=0000002200000011 cnt=0
17215000 S8 DELIV data=0000004400000033 cnt=1     v8 = 11 22 33 44
17285000 S8 START inst=0206e487 vdin=9 store=0    load v9 <- 0x1010   <- used to be lost
17325000 S8 DELIV data=0000004400000033 cnt=0     (stale: load1's last beat, replayed)
17435000 S8 DELIV data=0000004400000033 cnt=1     (stale again)
19555000 S8 DELIV data=0000006600000055 cnt=2     (the real reply for 0x1010)
19575000 S8 START inst=0205e427 vdin=8 store=1
19685000 S8 TAKE  vd_r=8 data=0000002300000012 beat=0 dcpa=2000
19765000 S8 TAKE  vd_r=8 data=0000004500000034 beat=1 dcpa=2008
23635000 S8 START inst=020764a7 vdin=9 store=1
23815000 S8 TAKE  vd_r=9 data=0000000100000001 beat=0 dcpa=2010
23895000 S8 TAKE  vd_r=9 data=0000004500000034 beat=1 dcpa=2018
```

All four accesses now start, in order, each with the right addresses, and `dst 2000` is right:

```
R2B dst 2000: 12 23 34 45        <- was empty
R2B dst 2010: 0a 0a 34 45
R2B sig 3000: 0111 0000 0222 0000
```

### What is still wrong, and it is two separate things

**(a) Response attribution.**  `beat_ok_r/beat_idx_r` are filled from `deliv_cnt`
(aq_rvv_lsu_seq.v: `if (lsu_data_vld && !lsu_data_vld_q) beat_idx_r <= deliv_cnt`), i.e. the Nth
delivery belongs to the Nth beat.  The second load's walk saw *three* deliveries: two replays of
the previous access's last beat before its own reply arrived.  Counted by order, beats 0 and 1 of
`v9` were given the stale doubleword and the real one was dropped, so `v9` is never written at all
-- it keeps the value `vadd.vi` left in it.  `ld_bytes`/`beat_hit` cannot repair that: the identity
has to come from the DC.  This is the `resp-identity` item of the map, and it is now the first
blocker, not a nicety.

**(b) The program runs again and again.**  `+RVV_DBG52` shows `vle32 v8 <- 0x1000` starting at
12.855, 29.355, 47.865 us ..., and `v9`'s store data counting 01 01, then 02 02, ... `dst 2010`
holds 0a 0a because ten passes have run by the time the tb checks at 200 us.  So something near
the end of the program traps or replays and the code is executed from the top again.  The
sequencer's own trap output (`rvv_lsu_seq_trap`, `rvv_lsu_seq_vl_upval`) is still not connected to
the architectural exception path (map item 3), and `rvv_mem_trap` is still the 0.7.1 memory
unit's -- which the core interprets as an illegal instruction.  That is the next thing to measure:
which instruction traps, and on which pass.

### Correction to Step 2bp

Step 2bp read `dst 2010 = 12 23 34 45` as the second store writing v8's data to v9's
address.  The traces above supersede that: the second store's data take is
`vd_r=9`, i.e. the right register, and what actually happened is that the store's two
beats were written at the addresses of the *next* access while the first store's own
area stayed empty (that was the pre-fix state, before the pop gate and the walk idle
handshake).  Register identity on the store side is not a defect; delivery identity on the
load side is.

### Two smaller things this run pinned down

* The AG creates the entry at the presentation cycle with the instruction's own address
  (`C0 vsstart=0 create=1 dp=1 instvld=1 src0=2000`) and the *fire* cycle shows
  `dp=0 instvld=0 src0=0` -- proof that anything the sequencer needs after the strobe cycle must be
  captured at the strobe cycle, exactly as `pend_*` now does.
* `+RVV_DBG61/62` printed nothing with a `$time` window: `$time` in this tb does not compare against
  the `%0t` values that are printed.  Counter-gated or condition-gated windows work (DBG62's
  `VSEQ.state == S_WAITENG` counter is the pattern to reuse).
## Step 2br: the reply that reaches the second load is the wrong doubleword of the line

`lsu_vlsu_data_vld` (aq_lsu_dc.v:2480) is `da_inst_vld & da_vfls` -- a *level* that is high while
the access sits in the DA stage, with no tag on it.  `dc_data_grant` (:1642) is a store-side
signal (`dc_st_inst & dc_vfls & !dc_wdata_vld`), so the load reply has no handshake at all: the
consumer can only sample the level and hope.  The sequencer samples it on its rising edge and
names the beat by delivery count, which is why the previous step saw stale data in beats.

Filtering by the DC's own stage tag (`stage_tag == beat_no`) does not fix it, and the run shows
why the tag is not the problem:

```
17285000 S8 START vdin=9                        load v9 <- 0x1010
17325000 S8 DELIV data=0000004400000033 cnt=0   <- 0x33,0x44, the doubleword at line offset 8
17435000 S8 DELIV data=0000004400000033 cnt=0   (same again)
19555000 S8 DELIV data=0000006600000055 cnt=1   <- 0x55,0x66, offset 0x10 (the one it wanted)
...
23815000 S8 TAKE  vd_r=9 data=0000004500000034 beat=0 dcpa=2010
23895000 S8 TAKE  vd_r=9 data=0000006700000056 beat=1 dcpa=2018
R2B dst 2010: 34 45 56 67
```

`v9` ends up as `34 45 56 67`: beat 0 got the stale +1 (34,45) and beat 1 got the right one
(56,67).  So the reply for a *hit on a line the previous access already brought in* is presented
as the doubleword at the previous beat's offset, not at this beat's.  That is the same family as
the very first defect of this round (`lfb_dc_data` choosing the 128-bit half by the request's own
address, aq_lsu_lfb.v:1210-1218): the line's identity and the beat's identity are still not
separated in the data path.  `dc_vlsu_stage_tag` correctly says *which access*; what is wrong is
the doubleword taken out of that access's line.

So, with the start fixed, the next two items are exactly the two the map already names:

* `resp-identity`: give the reply a tag (the DC's stage tag travels with the access already) and
  hand it back with the data, so the sequencer stops counting deliveries.
* the line/beat separation in the data path (`lfb_dc_data` / beat rotate), which is now measured
  from the other side: a second access to the same line gets the first access's doubleword.

The v1 patch in `patches/` stops at the start fix plus the tag filter (the file as measured here);
`vlsu_vs_idle`, the capture in the sequencer and the pop gate are what took `dst 2000` from empty
to `12 23 34 45`.


## Step 2bs: R2b passes -- two fixes, and the half-select was the data defect

`RVV_R2b_PASS`:

```
R2B src 1000: 11 22 33 44 | 00 00 00 00
R2B dst 2000: 12 23 34 45
R2B src 1010: 55 66 77 88
R2B dst 2010: 56 67 78 89
R2B sig 3000: 5a5a 0000 0000 0000 vs=11
RVV_R2b_PASS
```

Two changes were needed, and both are in the tree now (`rvv_mem_via_lsu` stays 0, so nothing of
this is on by default):

1. **the second access starts** -- the sequencer captures the accept strobe and fires the walk when
   the AG's vector pipe is idle (`vlsu_vs_idle`), the request-buffer entry is created at the
   presentation cycle and popped only by `vec_last_acked`, and `lsu_idu_full` (IDU side only)
   covers `rvv_lsu_seq_busy | rvv_lsu_seq_pend`.  Details in Step 2bq.
2. **the reply is the access's own doubleword** -- `lfb_dc_data_vld` is now qualified by the half
   the DC's access needs:

```
wire lfb_ld_half_match = !ldbus[`LSU_LD_VLS] ||
                         (ldbus[`LSU_LD_ADDR_3] == dc_xx_pa[3]);
assign lfb_dc_data_vld = rvalid & ldbus[`LSU_LD_WB_EN] & lfb_ld_half_match;
```

   The refill that returns belongs to the entry the bus response named, and `lfb_dc_data` picks its
   half from that entry's *saved* address bit 3 -- which is only sound while the DC has one entry's
   worth of access in its stage.  A vector walk re-created one beat's access while the previous
   entry was still in the LFB, so a refill for 0x1008 came back while the stage held 0x1010 and
   that stale half was handed over as 0x1010's data.  Measured, one doubleword behind per beat:

```
before:  17425000 D4 pa=1010 data=0000004400000033   (0x1008's)   dst 2010 = 34 45 56 67
after :  19555000 S8 DELIV cnt=0 data=0000006600000055 (0x1010's)  dst 2010 = 56 67 78 89
```

The address is the only thing the half depends on, so an entry whose half is not the half the
current access needs cannot be that access's reply.  The gate is conditioned on the *served entry*
being a vector load (`ldbus[LSU_LD_VLS]`), so the scalar path keeps the old behaviour bit for bit.

### What the switch-on configuration still is not

With `rvv_mem_via_lsu = 1` the other two smokes do not pass, and they never did in this
configuration:

```
+RVV_R3_SMOKE  RVV_R3_FAIL beat=0 got=0 expected=0000_0003_ffff_fffe
+RVV_R2_SMOKE  RVV_R2_FAIL out0=0 out1=0
```

Both programs use vector memory instructions whose data did not have to be `56 67 78 89`-exact
before; they are the next thing to look at, and they are the reason the switch stays 0 in the tree.

### The sequencer's unit test follows the new protocol

`tb_aq_rvv_lsu_seq` instantiated the module without `ag_idle`/`req_pend`, so `ag_idle` floated and
the walk never fired -- `run_unit.sh` went from 44 to 43 passing testbenches with a `FAIL
tb_aq_rvv_lsu_seq (no PASS line)`.  The test now drives the AG as *busy on the capture cycle* and
idle afterwards, which is both the real case (two accesses back to back) and the only window in
which the pending register is observable, and it checks the sequence of facts the protocol is made
of:

```
capture cycle      seq_start = 0            the strobe is a capture, not a start
while AG is busy   req_pend  = 1            the access is held, not lost
                   seq_start = 0
AG goes idle       seq_start = (nele != 0)  the walk starts from the captured fields
cycle after        seq_start = 0            one cycle wide
```

`req_pend` is 1 for `vl <= vstart` as well: such an access still has to retire, and it retires from
the captured fields with no beat.  With that, `run_unit.sh` is 45 passed, 0 failed, and
`run_core_smoke.sh` is `RVV_R2_PASS` + `RVV_R3_PASS` with the switch at 0.

## Step 2bu: the other two smokes never tested this path, and the switch-on program stops in the IDU's branch unit

Step 2bs closed with two claims that this step takes back.  One of them was mine from an earlier
round: the `tlb_miss` level that never falls in the tail of the switch-on run is not a stuck
translation.

### `RVV_R2` and `RVV_R3` drive the legacy simulation memory, not system memory

The two programs do not touch `RTL_MEM`.  Their stimulus is placed in `RVV_MEM.mem[...]` and their
results are read back from `RVV_MEM.mem[...]`:

```verilog
// smart_run/logical/tb/tb.v
wire ... RVV_MEM = ... x_rvv_mem ...;      // the RVV unit's own memory model

RVV_R2:  inputs  at RVV_MEM.mem[0x200]   outputs checked at RVV_MEM.mem[0x400]
RVV_R3:  inputs  at RVV_MEM.mem[0x200]   results in  RVV_MEM.mem[0x400..]
RVV_R2b: data    in RTL_MEM               checked in  RTL_MEM
```

`x_rvv_mem` is the simulation-only memory the vector unit addressed before this work.  With
`rvv_mem_via_lsu = 1` the vector unit addresses the real cache hierarchy instead, so those two
programs read a memory nobody writes and write a memory nobody checks.  `RVV_R2_FAIL out0=0 out1=0`
and `RVV_R3_FAIL beat=0 got=0` are what that looks like -- not a regression, and not evidence that
the switch cannot be turned on.

| case | memory the program uses | meaningful with switch = 1 |
| --- | --- | --- |
| `RVV_R2`  | `RVV_MEM` (`x_rvv_mem`) | no |
| `RVV_R3`  | `RVV_MEM` (`x_rvv_mem`) | no |
| `RVV_R2b` | `RTL_MEM` (real system memory) | yes |

So the sentence in Step 2bs -- "they are the reason the switch stays 0 in the tree" -- is struck.
`run_core_smoke.sh` keeps running both at switch 0, where they are the regression that matters:

```
switch 0, /tmp/smoke_g5 and /tmp/smoke_g6:   RVV_R2_PASS   RVV_R3_PASS
```

### The tree's own `RVV_R2b` program: the vector side is right, the scalar side stops issuing

`RVV_R2b/rvv_r2b.S` is not my two-access program.  It is the plain shape:

```
4 x sw (0x1000..)  ->  vle32.v (a0)  ->  vadd.vi  ->  vse32.v (0x2000)
                   ->  lw t3,0(a1) / bne / lw t3,4(a1) / bne ...  ->  0x5a5a signature
```

With the switch on:

```
R2B src 1000: 11 22 33 44 | 00 00 00 00
R2B dst 2000: 12 23 34 45          <- the vector store's data, correct, in system memory
R2B dst 2010: 00 00 00 00
R2B sig 3000: 0000 0000 0000 0000 vs=11
[200000000] Assertion failed: RVV_R2B_FAIL scalar loads did not see the vector stores
```

The store's first doubleword is right, so the vector side of this program works (it is the same
shape the acceptance program already passes).  What is left is the four scalar `lw`s behind it, and
the run shows the core stops issuing long before it reaches them.

### The `tlb_miss` in the tail is the idle level, not a failed translation

`DBG70` (`P0`) shows the AG walking exactly the instructions the program contains and then going
silent:

| time | AG |
| --- | --- |
| 11.435 .. 11.825 us | `instvld=1 addr=1000 1004 1008 100c` -- the four scalar `sw`, `self=0` |
| 14.285 us | `vsplit=1 addr=1000` -- the vector load's first beat |
| 14.295 us | `vsplit=0 addr=1008` -- its second beat |
| 16.655 .. 16.685 us | `vsplit=1 addr=2000`, then `vsplit=0 addr=2008` -- the vector store's two beats |
| 16.775 us | `instvld=1 addr=2000 self=0` -- the first scalar `lw`, and it is *not* stalled |
| 16.805 us .. 200 us | `instvld=0`, `self=1` -- idle for the rest of the run |

`ag_pipe_tlb_miss = ag_pipe_mmu_req && !mmu_pa_vld`, and the MMU is asked to translate only on the
cycles the AG presents an address (`lsu_mmu_va_vld = ag_pipe_dp_sel && ag_pipe_mmu_req`, and
`mmu_xxu_pa_vld` is valid only while `xxu_mmu_va_vld` carries a lookup).  So the term is 1 in *any*
cycle without a lookup -- it is 1 on the very first sampled cycle of every run, at address 0 -- and
a tail that shows `tlbmiss=1` with `instvld=0` says the AG is idle, nothing more.  The earlier
reading, "the DTLB cannot translate `0x2004` and never recovers", is withdrawn: the DTLB is not on
the path of this failure.

### The stall is the branch unit waiting for an operand

`DBG71` (`P6`) names the term of the IDU's ex1 stall:

```
16475000 P6 bjug=0 lsug=1 istall=1 ...      <- the LSU's request buffer, briefly
16485000 P6 bjug=0 lsug=0 istall=0 eufull=0 lsusel=1   <- the vector store dispatches
16765000 P6 bjug=0 lsug=1 istall=1 ...
16775000 P6 bjug=0 lsug=0 istall=0 lsusel=1  <- lw presented to the AG (addr 2000, P0 above)
16785000 P6 bjug=0 lsug=0 istall=0 lsusel=0  <- AG empty
16805000 P6 bjug=1 lsug=0 istall=1 | rbv=0 vsb=0 vacc=0 pop=0
```

and never changes again.  `ctrl_ex1_internal_stall` has exactly two sources:

```verilog
// aq_idu_id_ctrl.v:697
assign ctrl_ex1_internal_stall = ex1_inst_vld && (iu_idu_bju_global_full || lsu_idu_global_full);

// aq_lsu_ag.v:2032
assign lsu_idu_global_full = ag_req_buffer_vld && !vsplit_busy;

// aq_iu_bju.v:478
assign iu_idu_bju_global_full = bju_entry_vld && !(bju_entry_src0_vld && bju_entry_src1_vld);
```

`lsug=0` and `rbv=0` together rule out the LSU half.  The stall is `iu_idu_bju_global_full = 1`:
the branch unit holds an entry whose source operand never becomes valid.  There is exactly one
instruction between the vector store and the first `bne` that has to produce an operand, and it is
`lw t3, 0(a1)` -- so a scalar load is issued, never writes back, and everything behind it stops.
This is a real finding and it is upstream of every beat/half/attribution question Steps 2bf..2br
were about.

### What the data cache says about that load

`DBG72` (`P9`) traces the data cache's view.  Every access it accepts after the vector load is the
vector one, `dc_vls = 1`, and from 166.75 us on its reply is held:

| time | DC |
| --- | --- |
| 14.285 / 14.295 us | `dp=1 addr=1000 vls=1 miss=1` then `addr=1008` -- the vector load's two beats |
| 14.315 / 16.405 us | `lfbidx=1 lfbdat=0/1 unc=1` -- the line is missing and a vector entry waits on it |
| 16.475 / 16.525 us | `lfbidx=0 lfbidle=1` -- LFB empty again, the vector load's data came back |
| 16.635 / 16.715 us | `vld=1 dp=1 addr=2000 vls=1` -- the vector store's first beat |
| 16.675 us on | `rp=1 stbidx=1` -- reply held, and an **STB entry matches the address** |
| 16.695 us on | `stbpart=1` -- and the STB's coverage of the address is only partial |
| 16.805 us | `pc=05c addr=2004 rp=1 stbidx=1 stbpart=1` and it stays there to the end |

Two facts are read off that table and nothing more:

* the `dc_vls` register is loaded only when the cache takes a new access (`dc_vls <= ag_ptw_func[FVLS]`
  under `ag_dc_create_vld`, `aq_lsu_dc.v:1499`), and it is still 1 at the end -- so **no scalar access
  was ever accepted by the data cache**, even though the AG presented one at 16.775 us;
* with the LFB idle and `resp` held, the standing reply blocker is an **STB entry that matches the
  load address and covers it only partially** (`stb_dc_hit_idx` / `stb_dc_multi_or_part_hit`), i.e.
  the store's bytes are still sitting in the store buffer, unfinished, in front of the load.

Whether the cache is holding the vector store or has simply kept stale registers while idle is not
decided by this table -- `dc_vls` is a register, so it says what the last accepted access was, not
what the cache is doing now.  The probe that separates the two cases is `dc_inst_vld` / `dc_xx_idle`
together with the retire PC of the last committed instruction, and that is the next run, not a
conclusion of this step.

### Two candidate defects that measurement rejected

Both were believed to be suspects and neither survived a run:

1. **The AG pop gate does not leak.**  `DBG67` shows `ag_req_buffer_vld` 1 -> 0, `vec_acc_vld` 0 and
   `stall` 0 on the pop cycle (`P7`), so the vector ownership is released and the buffer is freed.
2. **`vec_last_acked || vsplit_done` in `vlsu_vs_idle` makes no difference.**  The change was applied
   and the same program produced the same pass result and the same cycle counts, so it was reverted
   with `git checkout`; it stays only as a robustness candidate for the non-blocking work, where the
   ack and the walk can be genuinely out of step.

Neither of them is the stall, and neither of them is in the tree.

### Where this leaves the switch

The acceptance program from Step 2bs still passes:

```
~/rvv_tmp/r2/inst.pat    RVV_R2b_PASS    dst 2000 = 12 23 34 45   dst 2010 = 56 67 78 89
                                          sig 3000 = 5a5a          VS = Dirty
```

so the switch-on data path is sound for the shape it was built and verified against -- two
consecutive vector accesses, one load and one store, whose second beat must come back from the upper
half of a 128-bit line.  The tree's own program adds a vector store followed by scalar loads that
read what the store wrote, and it stops on the first of those.  Both statements are measured;
neither one is a claim about the other, and the switch stays at 0 in the tree.

### TODO, in the order the evidence now orders it

1. **The scalar load whose data never comes back** (this step).  One probe run: `dc_inst_vld`,
   `dc_xx_idle`, the retire PC, and the STB entry's state for the line -- to decide between "the
   cache is still inside the vector store" and "the load was let go at the AG/DC handoff without
   ever being executed".  The second case would be a lost access, which is worse than a stall and
   would explain `bju_entry_src0_vld` never rising.
2. **The store's three completion events** (`DATA_TAKEN` / `ACCEPTED` / `DRAINED`), because the STB
   entry that blocks the load above is a store that was taken but not finished.  A vector store may
   be allowed to retire before its data drains, but not to hold an entry that blocks the next load.
3. **The trap path.**  The sequencer's `rvv_lsu_seq_trap` / `vl_upval` are still not in the
   architectural exception path, and the old memory trap is interpreted as an illegal instruction.
4. **`ag_xx_no_op` as an exact in-flight count for FENCE.**  `aq_lsu_top.v` still acks a fence from
   `lfb/stb/vb/icc` idle alone, without the AG's or the DC's in-flight state.  Fixed-in-principle is
   not verified, so it stays open until it is.
5. **The cross-RF-beat alignment buffer** for `vstart`/base combinations whose memory beat and RF
   beat have different boundaries.  The element fallback is the short-term answer.
6. **The scalar FP regression proof** (`FLD/FSD/FLW/FSW` with the switch 0 and 1), since the AG's
   ownership gate is written as `ag_func[11] | ag_func[10]` and bit 10 is also `FFLS`.

## Step 2bv: the instructions after the vector store, and what the core is doing when it stops

This step turns the previous one's "a scalar load never writes back" into a list of instructions and a
per-cycle state, and it retires one more reading of my own: the address left in the AG's registers
when the pipe is empty is not an access.

### The program's instructions, from `inst.pat`

The test's image is 38 words; decoding the first 24 of them gives the map the traces are read
against:

| PC | word | instruction |
| --- | --- | --- |
| 0x00 .. 0x34 | | prologue: `li t0,0x200`, `csrs mstatus`, three `lui`, four `sw 0x11/0x22/0x33/0x44`, `li t0,4` |
| 0x38 | `57f0020d` | `vsetvli zero, t0, e32, m1, ta, ma` |
| 0x3c | `07640502` | `vle32.v v8, (a0)` |
| 0x40 | `57b48002` | `vadd.vi v8, v8, 1` |
| 0x44 | `27e40502` | `vse32.v v8, (a1)` |
| 0x48 | `03ae0500` | `lw t3, 0(a1)` |
| 0x4c | `930e2001` | `li t4, 0x12` |
| 0x50 | `6310de01` | `bne t3, t4, fail` |
| 0x54 | `03ae4500` | `lw t3, 4(a1)` |
| 0x58 | `930e3002` | `li t4, 0x23` |
| 0x5c | `6310de01` | `bne t3, t4, fail` |

So the first scalar load after the vector store is at `0x48` and reads `0x2000`; the load at `0x54`
reads `0x2004` -- the address that appeared in the AG's stale register in Step 2bu, and the one I had
wrongly blamed on the DTLB.

### Retirement stops right there

`DBG73` (`P3`) prints the retire PC with the cache's accept strobe and the store buffer's occupancy:

```
10785000 P3 retire=1 pc=0000 | ... stbidle=1 stbvld=0000     (prologue, one per ~8 cycles)
...
12065000 P3 retire=1 pc=003c | dcinst=1 create=0 | ... stbidle=1 stbvld=0000
16475000 P3 retire=1 pc=0040 | ... rbv=1   stbidle=1 stbvld=0000
16485000 P3 retire=1 pc=0044 | ... rbv=0
16595000 P3 retire=1 pc=0048 | ... rbv=1
16765000 P3 retire=1 pc=004c | dcinst=0 create=0 | ... stbidle=0 stbvld=0100
16775000 P3 retire=1 pc=0050 | ... rbv=0                              stbvld=0000
16785000 P3 retire=1 pc=0054 | dcinst=1 create=0 | ... stbidle=0 stbvld=0000
16795000 P3 retire=1 pc=0058 | dcinst=0 create=0 | ... stbidle=0 stbvld=1000
16805000 P3 retire=0 pc=005c | dcinst=0 create=0 | agdp=0 pdp=0 rbv=0 | stbidle=0 stbvld=1000
16815000 P3 retire=0 pc=005c | ...                                stbidle=0 stbvld=0000
```

`rtu_hpcp_retire_pc` is `dp_retire_ex2_cur_pc` (`aq_rtu_retire.v:1280`), the PC of the instruction
that retires.  The last value it carries is `0x0058`, and nothing retires for the remaining 183 us.
Which of the two remaining instructions is the unfinished one is *not* settled by this trace, and the
trace itself says why: read as "the PC of the retiring instruction", the sequence would have
`vle32.v` (`0x3c`) retiring at 12.065 us, which is before its own data arrives at 16.4 us, so at least
part of the sequence must be the head pointer rather than the retiring instruction.  Both readings
put the stop in the shadow of the two `lw`s -- either the load at `0x54` or the `bne` at `0x5c` that
depends on it -- and neither reading gets the core past `0x2004`.  The cycle-level probe named at the
end of this step is what separates them.

Two things about the store buffer are read from the same columns:

* its entries are created and **do** drain -- `0010` at 16.675 us, `0100` at 16.755 us, `1000` at
  16.795 us, `0000` at 16.815 us -- so the vector store's bytes are not stuck in the store buffer
  as an entry that never pops;
* and `stb_xx_idle` is nevertheless **0 for the rest of the run** with no entry valid, which means
  the store buffer's merge or burst state machine is still busy (`stb_xx_idle = ~|entry_vld &
  merge_cur_idle & burst_cur_idle`, `aq_lsu_stb.v:599`).

### The cache is never asked to accept a scalar access

`DBG74` prints the AG's function bits for whatever is in the pipe together with the cache's own
decode of the access it last accepted:

```
12075000 PA create=1 pa=1000 func=1 ld=0 st=1 vls=0 be=f0 | agfunc=08   <- vector load, create
12085000 PA create=0 pa=1000 func=0 ld=1 st=0 vls=1 be=ff | agfunc=08   <- latched: ld, vls
14295000 PA create=1 pa=1008 ... vls=1 be=ff                            <- second beat, create
16485000 PA create=0 pa=0000 func=0 ld=1 st=0 vls=1 be=ff | agfunc=09
16645000 PA create=0 pa=2000 func=1 ld=0 st=1 vls=1 be=ff | agfunc=09   <- vector store latched
16685000 PA create=0 pa=2008 func=1 ld=0 st=1 vls=1 be=ff
16775000 PA create=0 pa=2000 func=1 ld=0 st=1 vls=1 be=ff | agfunc=0a
16795000 PA create=0 pa=0012 func=1 ld=0 st=1 vls=1 be=ff | agfunc=4c
16805000 PA create=0 pa=2004 func=1 ld=0 st=1 vls=1 be=ff | agfunc=0a
```

`ag_dc_create_vld` -- the cache's accept -- fires only for the vector accesses, and the cache's
latched state stays the vector store's (`ld=0 st=1 vls=1`) to the end.  No scalar access is ever
accepted after that store.

The `pa=0012 agfunc=4c` line is the correction this step owes: `0x4c` is the PC of `li t4, 0x12` and
`0x12` is its immediate, so `ag_dc_addr` and `ag_dc_func` are simply showing the ALU instruction that
happens to be in the pipe.  They carry no information on lines where `ag_dc_inst_vld` is low, which
is why "the AG holds 0x2004" from Step 2bu was not evidence of anything.

### What is left, stated as the next question

The chain measured so far:

```
vse32.v retires, its beats go to the cache and its bytes reach memory
        |
        +-- two scalar loads read the same line back
                |
                +-- the first one retires, the second one never does
                        |
                        +-- the cache is never asked to accept either of them
                                |
                                +-- the IDU is held by iu_idu_bju_global_full
```

So the open question is narrower than "the LSU hangs": **why does the IDU present the scalar `lw` to
the AG with `ag_dc_inst_vld_dp = 0` and then let the AG go idle?**  `ag_dc_create_vld` is
`ag_ptw_vld_dp`, i.e. it needs `ag_pipe_dp_sel = ag_dp_sel || ag_req_buffer_vld`, and `ag_dp_sel` is
the IDU's `idu_lsu_ex1_dp_sel`.  A cycle-by-cycle probe on that window -- `idu_lsu_ex1_sel`,
`idu_lsu_ex1_dp_sel`, `idu_lsu_ex1_gateclk_sel`, `ag_pipe_dp_sel`, `ag_dc_inst_vld_dp`,
`ag_dc_create_vld`, `ag_pipe_addr` -- is the next measurement, and it is one build and one run.  A
missing `dp_sel` for a scalar load that the RVV claim has just released is the shape the sequencer's
`pend_*`/`ag_idle` protocol was built around, so that is where to look first.

## Step 2bw: the first scalar access after a vector access was swallowed, and that was the hang

Step 2bv ended on one question: why the IDU presents the scalar `lw` and the data cache is never
asked to accept it.  A cycle-level probe answers it, and the answer is a defect in this fork's own
vector-ownership gate.

### The cycle

`DBG75` (`P5`) arms once and prints every cycle from then on, so the handshake is visible beat by
beat instead of on change:

```
16495000 P5 sel=0 dp=0 gck=1 | psel=1 pdp=1 piv=1 addr=2000 | dcinst=0 create=0 | st=1 bjug=0 ...
16635000 P5 sel=0 dp=0 gck=1 | psel=1 pdp=1 piv=1 addr=2000 | dcinst=0 create=1 | st=0 bjug=0 ...   <- beat 0 created
16645000 P5 sel=0 dp=0 gck=1 | psel=1 pdp=1 piv=1 addr=2000 | dcinst=1 create=0 | st=1 bjug=0 ...
16715000 P5 sel=0 dp=0 gck=1 | psel=1 pdp=1 piv=1 addr=2008 | dcinst=0 create=1 | st=0 bjug=0 ...   <- beat 1 created
16755000 P5 sel=0 dp=0 gck=1 | psel=1 pdp=1 piv=1 addr=2008 | dcinst=0 create=0 | st=0 bjug=0 ...
16765000 P5 sel=0 dp=0 gck=1 | psel=1 pdp=1 piv=1 addr=2008 | dcinst=0 create=0 | st=0 bjug=0 lsug=1
16775000 P5 sel=1 dp=1 gck=1 | psel=1 pdp=1 piv=1 addr=2000 | dcinst=0 create=0 | st=0 bjug=0 ...   <- lw t3,0(a1) ISSUES
16785000 P5 sel=0 dp=0 gck=0 | psel=0 pdp=0 piv=0 addr=0000 | dcinst=1 create=0 | st=1 bjug=0 ...   <- AG empty
16805000 P5 sel=0 dp=0 gck=1 | psel=1 pdp=0 piv=0 addr=2004 | dcinst=0 create=0 | st=1 bjug=1 ...   <- stuck for the rest of the run
```

Read line by line:

* the vector store's two beats are created normally (`create=1` with `addr=2000` and `addr=2008`);
* the scalar `lw t3, 0(a1)` is issued by the IDU -- `sel=1 dp=1 gck=1`, address `0x2000`, `pdp=1` --
  and **the cache is still not asked to create an access** (`create=0`);
* one cycle later the AG is empty, and from `0x2004` on, the pipe shows the *next* `lw` with
  `sel=dp=0` and `bjug=1`: the IDU is holding it, not the LSU.

`addr=2004` is the IDU's EX1 datapath address (`ag_pipe_addr` follows `ag_addr`), which is also the
`lw t3, 4(a1)` at `0x54` of Step 2bv's instruction map -- the second scalar load, waiting behind the
first one's missing data.

### Why the access is never created

Two different gates decide "this presentation is an access":

```verilog
assign ag_dc_inst_vld    = ag_pipe_inst_vld && !ag_self_stall && !vsplit_no_inst && !ag_dc_pipe_mask
                           && (!(vsplit_busy || vec_rb) || vlsu_beat_req);      // :1886
assign ag_dc_inst_vld_dp = ag_pipe_dp_sel && !vsplit_no_inst
                           && (!vector_beat_only || vlsu_beat_req);              // :1925
wire   vector_beat_only  = vec_acc_vld || vlsu_vs_start || vlsu_owns_ex1;       // :1740
```

`ag_dc_inst_vld_dp` is the one the cache uses as `ag_dc_create_vld`.  In the cycle above it is 0 while
`ag_pipe_dp_sel = 1`, so `vector_beat_only` must be 1, and the only term that can be is the sticky
`vec_acc_vld`: `vlsu_vs_start` is a one-cycle pulse long gone and `vlsu_owns_ex1` is the core's
"EX1 holds a *vector* access", false for a scalar load.

`vec_acc_vld` clears in the same cycle it should:

```verilog
else if (rtu_yy_xx_flush
         || (vsplit_done && !vsplit_busy && !ag_req_buffer_vld)
         || (ag_inst_vld && !(ag_func[11] | ag_func[10])))     // <- a scalar is in the slot
    vec_acc_vld <= 1'b0;
```

but a register updates at the end of the cycle, so the flag is **still 1 in the very cycle the scalar
instruction is presented**.  The pair of gates then produces the worst combination: the cache is told
the access is valid (`ag_dc_inst_vld` uses `vsplit_busy || vec_rb`, both 0) while it is never created,
and the AG's own completion path (`ag_pipe_cmplt_req`, `!ag_stall` only) fires as well.  The load
retires without ever being executed, `t3` gets no value from it, and the `bne t3, t4` behind it parks
an entry in the branch unit -- which is exactly the `iu_idu_bju_global_full` that Step 2bu measured as
the IDU's stall.

### The change (patch: `rvv/regress/patches/r2b_scalar_after_vector.patch`)

```verilog
wire vec_acc_scalar_now = ag_inst_vld && !vlsu_owns_ex1 && !ag_req_buffer_vld;
wire vector_beat_only   = vec_acc_vld && !vec_acc_scalar_now
                          || vlsu_vs_start || vlsu_owns_ex1;
```

The gate has two jobs, and only one of them needs the sticky flag: holding a *replayed* beat to
`vlsu_beat_req` (a cycle with `ag_inst_vld = 0` and the walk's buffer entry re-running), and letting
a vector instruction's own presentation through.  A scalar instruction in the slot is proof the pipe
holds no vector access, so the sticky flag must not gate it.  `!ag_req_buffer_vld` is what keeps that
from over-reaching: while the walk's entry is still valid the presented address comes from the buffer
(`ag_pipe_addr_offset = ag_req_buffer_vld_rep2 ? ag_req_buffer_src1_data : ...`, `:1074`), and
creating that cycle as the scalar's access would mix the buffer's address with the instruction's
function bits.  In the measured cycle the entry was already gone (`rbv=0`), and the sequencer's
`rvv_lsu_seq_busy | _pend` term in `lsu_idu_full` is what keeps a scalar instruction from being
dispatched while a walk is still running.

At switch 0 `vec_acc_vld` can never be set (`vlsu_vs_start` and `vlsu_owns_ex1` are both 0), so
`vector_beat_only` is 0 for every scalar access exactly as before -- this is not a behaviour change
for the scalar core.

### What it buys: the tree's own R2b passes with the switch on

```
before (Step 2bv):  R2B dst 2000: 12 23 34 45 | R2B dst 2010: 00 00 00 00
                    R2B sig 3000: 0000 ...       200 us, RVV_R2B_FAIL
after:              R2B dst 2000: 12 23 34 45 | R2B dst 2010: 00 00 00 00   (untouched by the program)
                    R2B sig 3000: 5a5a ...       RVV_R2b_PASS
```

`sig 3000 = 5a5a` is written only after all four `lw`/`bne` pairs pass, so the scalar side now reads
back what the vector store wrote: the first scalar load after a vector access runs.

The acceptance program from Step 2bs is unchanged by this and still passes:

```
~/rvv_tmp/r2/inst.pat   RVV_R2b_PASS   dst 2000 = 12 23 34 45   dst 2010 = 56 67 78 89
                                       sig 3000 = 5a5a
```

and the switch-0 gate is `RVV_R2_PASS` + `RVV_R3_PASS` with `run_unit.sh` unchanged
(`/tmp/smoke_g8`, `/tmp/unit_g9`).

### What this does and does not close

It closes the tree's own R2b confusion: with the switch on, a program that mixes scalar and vector
memory operations on one address space now runs to its own pass signature.  It does **not** close the
audit that this investigation owes:

* the trap path -- the sequencer's `trap`/`vl_upval` are still not in the architectural exception
  path;
* the store's three completion events -- the vector store still retires while its beats are being
  created (`vse32.v` retired at 16.595 us, its beats created at 16.635 and 16.715 us), which is only
  safe while the store buffer holds the data;
* `stb_xx_idle` stays 0 after the last entry drains (Step 2bv), so `ag_xx_no_op`/`lsu_cp0_fence_ack`
  are still not an exact in-flight count;
* the cross-RF-beat alignment buffer for `vstart`/base combinations with different memory and RF beat
  boundaries;
* the scalar FP regression proof (`FLD/FSD/FLW/FSW` at switch 0 and 1), given the ownership gate is
  written as `ag_func[11] | ag_func[10]` and bit 10 is also `FFLS`.

### Addendum: two of the audit lines, measured on the passing run

The three lines above were written while the machine was deadlocked, so two of them are re-measured
here on the run that passes.

**`stb_xx_idle` is not stuck.**  It is 1 again 330 cycles after the last entry drained
(`17145000 ... stbidle=1 stbvld=0000`, `DBG73`), and on the passing run the core ends in its `j pass`
spin loop at `pc=0x90` with `stbidle=1`.  The `stb_xx_idle=0` of Step 2bv was the *deadlock's*
signature, not a second defect: an entry was still allocated when the machine stopped, so the store
buffer's own merge/burst state machine was still running and had nothing to do.

**The vector store's data is taken before it is reported done.**  Cross-referencing `DBG68` (`P8`)
with `DBG73`'s create pulse on the passing run:

| time | event |
| --- | --- |
| 14.285 / 14.305 us | `create=1` twice -- `vle32.v` beats 0 and 1 |
| 16.465 us | `done=1 seqdone=1 cmplt=1` -- the load is done, after both beats |
| 16.635 / 16.715 us | `create=1` twice -- `vse32.v` beats 0 and 1 |
| 16.755 us | `done=1 seqdone=1 cmplt=1` -- the store is done, after both beats |
| 16.775 us | the first scalar `lw` is issued **and created** (this is the Step 2bw fix) |

So `rvv_mem_done` for the store follows both of its beats into the cache, and `DATA_TAKEN` holds at
that granularity.  What remains open about the store is not the ordering of *its* beats but the two
later phases: nothing here distinguishes "the STB accepted the bytes" from "they reached memory", and
a flush or trap arriving mid-walk is not covered by any of this.  `retire_pc` read as "the PC of the
retiring instruction" would have made the store look retired at 16.595 us; it is the retire stage's
head pointer (`rtu_hpcp_retire_inst_vld` is a level, `rtu_hpcp_retire_pc` is
`dp_retire_ex2_cur_pc`), and the head can only pass an instruction once `done` has been seen, which
is what the table above shows.

### FENCE: the two windows `ag_xx_no_op` still does not cover

`lsu_cp0_fence_ack` is `lsu_fence_quiet & lsu_fence_quiet_q`, with

```verilog
wire lsu_fence_quiet = lfb_xx_idle & icc_xx_idle & stb_xx_idle & vb_xx_idle
                     & dc_xx_no_op & ag_xx_no_op & biu_lsu_no_op;      // aq_lsu_top.v:2393
assign ag_xx_no_op = !vsplit_on;                                       // aq_lsu_ag.v:2120
```

`ag_xx_no_op = !vsplit_busy` is the walker's own notion of "not walking", and a vector access is in
the LSU before and after that window:

| window | what is in the AG | covered by `!vsplit_busy` |
| --- | --- | --- |
| the IDU has handed the access over, the sequencer has not fired | `vec_acc_vld=1`, `ag_req_buffer_vld=1`, `vsplit_busy=0` | **no** |
| the walk is running, beats going out | `vsplit_busy=1` | yes |
| the last beat is acked, the buffer entry has not popped | `vec_last_acked=1` | yes (busy is still 1) |
| after the pop, before `vec_acc_vld` falls | `vec_acc_vld=1` | **no** |

The first row is not a corner case: on this program the store is dispatched at 16.485 us and its
first beat is created at 16.635 us -- 150 cycles in which a fence would have been acknowledged with
the store's data still in the VRF.  There is a fourth window the LSU cannot see at all: the
sequencer's captured-but-not-yet-started request (`rvv_lsu_seq_pend`), which lives in `aq_core`, not
in the LSU.

`ag_xx_no_op` is only used for `lsu_rtu_no_op` and `lsu_fence_quiet`, and both uses are "nothing is
in flight", so tightening it can only delay a fence or a no-op indication:

```verilog
assign ag_xx_no_op = !vsplit_on && !ag_req_buffer_vld && !vec_acc_vld;
```

and the core-side window closes with the ack itself:

```verilog
assign lsu_cp0_fence_ack_g = lsu_cp0_fence_ack
                             & !(rvv_mem_via_lsu & (rvv_lsu_seq_busy | rvv_lsu_seq_pend));
```

**Neither of those two lines is in the tree.**  They are the proposed change, not a verified one: the
tests in this repository contain no fence between a vector store and a later access, so there is
nothing here that would fail without them or pass with them, and a change to a fence ack that cannot
be shown to matter is exactly what this investigation has been refusing to commit.  What a test for
them has to look like: `vse32.v` followed by `fence` and then a scalar `sw`/`lw` to the same line,
with the fence's acknowledgement cycle compared against the store's last beat's create pulse, at
switch 1.

## Step 2bx: a plain `fence` is a no-op in this core, so the ack the last step wanted to fix is dead code

Step 2bw's addendum proposed tightening `lsu_cp0_fence_ack` for the FENCE audit item, with a test to
make it observable.  Building that test first was the right order: it shows the item was aimed at the
wrong signal.

### The programs

Three programs, generated by hand-assembled words (`rvv/regress/programs/mk_fence*.py`, with
`dis_fence.py` decoding the result back to mnemonics to check the encoders):

| program | shape | result |
| --- | --- | --- |
| `mk_fence.py` | vl=8, `vle32` / `vadd.vi` / `vse32` / **`fence`** / 8 read-back checks | FAIL, `sig 3000 = 0056` |
| `mk_fence2.py` | the same with vl=4 (= VLMAX) and the 4 checks that are in range | **`RVV_R2b_PASS`, `sig 3000 = 5a5a`** |
| `mk_fence3.py` | scalar only: one `sw`, a **`fence`**, one `lw` that must see it | runs to the end, and `P4` never prints |

So a `fence` between a vector store and the scalar read-back of the same line costs nothing and breaks
nothing.  The vl=8 program's failure is my own arithmetic: with VLEN = 128 and e32, VLMAX is 4, so
`vsetvli vl=8` clamps VL to 4, the last four checks read a destination region that was never written,
and the program takes its `fail` branch.  (Its signature ends at `0x0056` rather than the fail
program's `0x0bad`, and two accesses to address `0` appear at 22.435/22.445 us before the signature
store; that is a separate anomaly -- accesses that are not in the program -- and it is left for its own
step rather than folded into this one.)

### The measurement, and why the first probe was wrong

`lsu_cp0_fence_ack` looked like the fence's acknowledgement, so `DBG76` first latched its rising
edges.  It fired eight times, at 12.245, 12.405, 12.565 ... us -- during the scalar `sw` prologue,
long before any fence.  The signal is a **level** (`lsu_fence_quiet & lsu_fence_quiet_q`): it says
"the LSU is quiet, a fence may be acknowledged", and it is high in every idle window.

What identifies a fence is the consumer, so the probe was rewritten to watch the cp0's own fence
state machine (`VCORE.x_aq_cp0_top.fence_top_cur_state`).  On the scalar-only program with one `fence`
in the middle it **never leaves state 0**.  Reading the state machine's entry condition explains why:

```verilog
// aq_cp0_fence_inst.v:110
assign fence_inst_vld = iui_special_fencei
                     // || iui_special_fence      <- commented out
                     || iui_special_sfence
                     || iui_special_sync
                     || iui_special_synci
                     || special_dcacheop_req
                     || special_icacheop_req;
```

A plain `fence` never starts the machine.  And the machine is the only consumer of the ack we were
about to change:

```verilog
FNC_FENC:
  if (iui_special_sync || iui_special_synci)   fence_next_state = lsu_cp0_sync_ack  ? FNC_CMPLT : FNC_FENC;
  else                                          fence_next_state = lsu_cp0_fence_ack ? FNC_CMPLT : FNC_FENC;
```

`FNC_FENC` is entered only from `FNC_IDLE`'s last `else`, i.e. by `sync`/`synci` (fencei and the cache
operations go to their own states, and `fence` never arrives), and those two take the first branch.
**`lsu_cp0_fence_ack` has no reachable consumer in this core**, so `ag_xx_no_op` inside it does not
matter, and the change proposed in the previous step would have been a change to dead logic that no
test could ever have distinguished.  It stays out of the tree, now for a better reason than "not
verified yet".

### What the FENCE audit item becomes

* A plain `fence` is a **no-op** in this core: `iui_special_fence` is generated
  (`aq_cp0_iui.v:821`) and consumed nowhere -- the only use is the commented-out line above.  Ordering
  between a vector store and a later access therefore rests on retire order and the store buffer, not
  on `fence`.  For the RVA22/RVWMO targets this fork is aiming at, that is a gap of its own and bigger
  than the ack timing it replaces.
* `sync` and `synci` are the instructions that actually wait, and they wait on
  `lsu_cp0_sync_ack`:

  ```verilog
  assign lsu_cp0_sync_ack = lfb_xx_idle & icc_xx_idle & stb_xx_idle & vb_xx_idle & biu_lsu_no_op;
  ```

  -- the four queues and the bus, with no term for the AG, the DC stage, or the RVV sequencer.  Step
  2bw's two proposed windows apply here instead of where they were written:

  ```verilog
  assign lsu_cp0_sync_ack = lfb_xx_idle & icc_xx_idle & stb_xx_idle & vb_xx_idle & biu_lsu_no_op
                            & dc_xx_no_op & (!ag_req_buffer_vld) & (!vec_acc_vld);
  ```

  and the core-side `rvv_lsu_seq_pend | _busy` window still has to be closed at the consumer.

  Those two lines are **not in the tree** either: the program that could distinguish them is a
  `sync`-after-vector-store test, which does not exist yet, and this step's job was to find out which
  signal such a test has to watch.  Now it is known: `fence_top_cur_state` for `sync`, and
  `rvv_lsu_seq_busy`/`_pend` at the moment `lsu_cp0_sync_ack` is taken.

## Step 2by: the vl=8 program's signature is a real anomaly, and it needs the vector store

Step 2bx left the vl=8 program's ending unexplained: the signature word holds `0x0056` instead of
either the pass value or the fail program's `0x0bad`.  Two controls now bound it.

### It is not the taken branch

`programs/mk_branch.py` is the same shape with no vector memory instruction at all:

```
four scalar sw   -> 0x2000 = 12 00 23 34 45
li t3,0 / li t4,1 / bne -> taken  (a branch nothing can avoid)
  (not reached)   lui t4,0xf / sw t4,0(a2)
lag:
  lui t4,0x6 / addi t4,t4,-0x5a6 / sw t4,0(a2)
```

```
R2B dst 2000: 12 23 34 45
R2B sig 3000: 5a5a 0000 0000 0000
```

The two instructions after a taken branch reach `t4` and the store writes what they computed.  (The
program carries a `vsetvli` only because the testbench waits for VS to go Dirty before it dumps
memory; nothing in it executes a vector memory instruction.)  So a taken branch into a `lui`/`addi`/
`sw` block is fine on its own.

### It is not the RVV unit claiming EX1 either

`DBG68` on the failing run shows the ownership bit at zero for the whole window, and the IDU issuing
exactly one LSU instruction in it:

```
21935000 P8 ... | commit=1 lsusel=1 owns=0 lsufull=0 ...
22175000 P8 ... | commit=1 lsusel=1 owns=0 lsufull=0 ...      <- lw t3,16(a1)
22435000 P8 ... | commit=1 lsusel=1 owns=0 lsufull=0 ...      <- the store
22515000 P8 ... | commit=1 lsusel=0 owns=0 lsufull=1 istall=1 ...
```

### What the trace does say

With `DBG72`, the accesses that are real (`vld=1 dp=1`) in the failing window are:

| time | address | pc printed |
| --- | --- | --- |
| 21.935 | `0x200c` | `0x098` |
| 22.175 | `0x2010` | `0x0a4` |
| 22.525 | `0x3000` | `0x0e4` |

`0x98` is the fourth check's `lw t3,12(a1)`, `0xa4` is the fifth check's `bne`, `0xe4` is the *fail*
program's `sw t4,0(a2)` -- and `0xdc`/`0xe0` before it are `lui t4,0x1` and `addi t4,t4,-0x453`.
The store runs, at the right address, with `t4 = 0x56`: the value the last check put there, not
`0x0bad`.  Every other line in that window with `addr=0000` also carries `vld=0`, i.e. it is the
pipe's stale address register, the same reading error Step 2bv had to correct.  So the anomaly is not
"spurious accesses to address 0": it is that **the two ALU results that the fail block computes never
reach `t4`**, while the store behind them still executes with the old value.

Taken together: the shape needs *both* a preceding vector store and a taken branch.  With the vector
store but no taken branch (`mk_fence2.py`, vl=4) the program passes; with a taken branch but no
vector store (`mk_branch.py`) it passes.

### The next probe has to watch the store data and the writeback

The two candidates are (a) the `lui`/`addi` writebacks are dropped in the IU after a changeflow that
follows a vector access, and (b) the store's own data path captured `t4` before those writebacks
were visible.  They are distinguishable in one cycle-level trace: `DC.dc_st_data` at the store's
create, plus the IU's writeback valid/register for those two instructions.  That trace is the next
step; this one's conclusion is only that the anomaly is real, reproducible, and requires the vector
store -- and that the two readings which would have explained it away (spurious address-0 accesses,
RVV owning EX1) are both wrong.


## Step 2bz: a taken branch loses the first two instructions of its target, and it is not the shared-LSU path

Step 2by ended with two candidate explanations for the vl=8 program's signature: the two ALU
instructions of the fail block either never issue, or their writebacks are lost.  A marker store
decides the first question, and a control decides whether the shared-LSU work is involved.

### A marker at the top of the block never lands

`programs/mk_fence_mark.py` puts a marker at the top of the fail block:

```
fail (0xdc):  addi t4, x0, -0x56      # 0xffff_ffaa
              sw   t4, 4(a2)          # marker -> 0x3004
              lui  t4, 0x1
              addi t4, t4, -0x453     # 0x0bad
              sw   t4, 0(a2)          # signature
```

```
R2B sig 3000: 0bad 0000 0000 0000        <- the signature store ran, with the fail value
                                          bytes 4..7 are zero: the marker store never landed
```

So the block's third instruction onwards runs and its first two effects are absent.  A nop between the
ALU result and its store (`mk_fence_gap.py`) changes nothing, so it is not a forwarding window.

Two readings fit that evidence and this step does **not** separate them: the machine starts executing
at the block's third instruction, or it executes the first two and then discards them (a flush that
takes the instructions it was flushing for with it).  Both are "two instructions of the program are
silently lost", and both are visible only because the marker store left no trace.

### My own probe reading was wrong, again

`DBG78` printed `rtu_ifu_chgflw_pc`, which I read as the branch target.  It is not:

```verilog
// aq_rtu_retire.v:1028-1037
  if (retire_exit_debug)        retire_chgflw_pc = dtu_rtu_dpc;
  else if (retire_trap_chgflw_vld) retire_chgflw_pc = cp0_rtu_trap_pc;
  else                          retire_chgflw_pc = dp_retire_ex2_next_pc;   // pc + 4
```

The values it prints (`0x0a4`, `0x0a8`, `0x0ac`, then `0x0e4`) are `pc + 4` of whatever is retiring,
so the "the target is 0x0e4, eight bytes too high" conclusion this step first drew is **withdrawn**.
The branch target for a taken branch is produced by the branch unit, not here, and the next probe has
to watch that (`iu_ifu_chgflw_pc`) together with the flush handshake.

### It is not the shared-LSU path

The same program against a **switch-off** build (the vector unit back on `x_rvv_mem`, so the vector
store's data goes somewhere else entirely) still loses its way: `dst 2000 = 00 00 00 00` and
`sig 3000 = 0000 ...`, with the redirect value `0x00d8` where the branch's next PC would be `0x00d8`
for a branch at `0x00d4` -- i.e. the block is entered off its first instruction here too, and the
signature is never written at all.

So this is **pre-existing**: a taken branch whose target block is entered while a vector memory
operation is in flight loses the first two instructions of that block, in the vector unit's own
memory configuration as well as in the shared-LSU one.  It is not a regression of Steps 2bq..2bw, and
it is older than all of them.

### Why this matters more than the signature it was found through

* Any program with a vector memory instruction followed by a taken branch can silently skip two
  instructions of its target.  The RVV smoke programs pass because their branches are in the
  prologue before the vector instructions, and because a skipped instruction there would usually be a
  comparison that then passes by accident.
* It is the same class of defect as Step 2bw's swallowed scalar access (an architecturally required
  instruction not executing) and it must be closed before the trap path or any ordering work is
  trusted: a trap return is itself a changeflow.

Next: `iu_ifu_chgflw_pc` (the branch unit's own target) and the flush/redirect handshake at the cycle
the branch resolves, on this program, with the switch off first -- the configuration in which the
defect is oldest and least entangled with the vector work.

## Step 2ca: the vl=8 program asked for four elements, and a two-beat store is fine

Steps 2by and 2bz both rest on one number: the vl=8 program's store was assumed to
be four beats covering 0x2000..0x201f, so the zeros at 0x2010 looked like two lost
beats.  That assumption is wrong, and it takes the "second beat" defect with it.

### `vl` clamps at four, and the program checked elements that never existed

VLEN here is 128 and the program asks for e32/m1 (`vsetvli zero,t0,e32,m1,ta,ma`
with `t0 = 8`), so VLMAX is `VLEN/SEW` = 4.  A vsetvli never returns more than
VLMAX, so `vl` became 4 and the store covers elements 0..3 -- sixteen bytes, two
beats.  The program then compared elements 4..7, which by the architecture are still
zero, and took its fail branch.  The signature was reporting the program's own
mistake.

Measured, not inferred (`+RVV_DBG80`, on the core's own `cp0_idu_vl`/`cp0_idu_vsew`):

```
17145000 P4 via=1 seqbusy=1 seqpend=0 vb=1 vst=5 vl=4 sew=2
17235000 P4 via=1 seqbusy=1 seqpend=0 vb=1 vst=1 vl=4 sew=2     <- S_REQ   beat 0
17245000 P4 via=1 seqbusy=1 seqpend=0 vb=1 vst=2 vl=4 sew=2     <- S_ELEM  beat 0
17275000 P4 via=1 seqbusy=1 seqpend=0 vb=1 vst=3 vl=4 sew=2     <- S_HOLD  beat 0
17305000 P4 via=1 seqbusy=1 seqpend=0 vb=1 vst=4 vl=4 sew=2     <- S_NEXT  beat 0
17315000 P4 via=1 seqbusy=1 seqpend=0 vb=1 vst=1 vl=4 sew=2     <- S_REQ   beat 1
...  two beats, then idle, and `dst 2000 = 12 23 34 45`, `dst 2010 = 00 ...`
```

So the shared LSU walked exactly two beats and the sequencer's `sew` was 2 (e32).
`programs/mk_fence.py`, `mk_fence_mark.py`, `mk_fence_gap.py` and `mk_fence2.py` are
all invalid tests of a beat boundary; only the last one, which asked for four
elements and got four, was ever meaningful.  Nothing in Steps 2by/2bz is evidence
about beats, and the "second beat is lost" P0 is closed as a bad test.

### A two-beat store, unclamped, moves sixteen bytes correctly

`programs/mk_v8b.py` asks the same question with nothing to clamp: e8/m1 with an AVL
of 16 gives `vl = 16` (VLMAX = 16), `vle8.v`/`vse8.v` move sixteen bytes = two
doubleword beats, and the program compares all sixteen bytes back as four words.

```
R2B src 1000: 01 05 09 0d | 02 03 04 06      <- the seeding stores, byte lanes
R2B dst 2000: 02 06 0a 0e                    <- 0x2000/04/08/0c = 02, 06, 0a, 0e
R2B sig 3000: 5a5a 0000 0000 0000            <- all four word compares passed
```

Two beats in, two beats out, wrong bytes nowhere.  With the vl=4 acceptance program
still passing (`RVV_R2b_PASS`, `dst 2000 = 12 23 34 45`, `dst 2010 = 56 67 78 89`),
the beat ladder has no known defect left, and the cross-RF-beat alignment buffer is
the remaining beat-level item rather than a repair.

### The lost pair of instructions is real, and now has two witnesses

The one genuine anomaly the vl=8 program exposed survives, and a clean program makes
it independent of the fail branch's reason for being taken:

* `mk_fence_mark.py`: the target block is `addi t4,x0,-0x56`, `sw t4,4(a2)` (marker),
  `lui`, `addi`, `sw` (signature).  The marker store leaves 0x3004 at zero while the
  signature lands -- the block's first two instructions have no effect.
* `programs/mk_brskip.py`: the same vector traffic, then a compare that is wrong on
  purpose, into a block that is `lui t4,0x0056`, `addi`, `sw t4,4(a2)` (marker),
  `lui`, `addi`, `sw` (signature).  Result: `sig 3000: 0bad 0000 0bad 0000` -- the
  marker store *does* run, and it stores 0x0bad, the value `t4` held when the branch
  was taken.  So the two instructions that vanish are the `lui`/`addi` that would
  have set `t4` to 0x0056, and the third instruction executes with the register the
  branch left behind.

That is the same rule as the first program (the block begins at its third
instruction), and it also rules out "the store was dropped": the store ran.

What is still open is only *where* the two instructions go.  `iu_ifu_tar_pc` (the
branch unit's target) versus the retiring PCs would separate "target + 8" from
"fetch/IB drops the first two", but three probes in a row (`DBG77`, `DBG79`,
`DBG81`) printed nothing at all, and the reason is the probe style rather than the
DUT: a signature that includes a bus which is undriven in some cycles (store data,
the IFU target) compares as unknown for ever, so the `!=` trigger never fires.
`DBG80`, built only from always-driven signals, printed on the first run.  The trace
to write is therefore a trigger on `rtu_hpcp_retire_pc` alone with the target in the
*payload*, and `DBG79` is removed from the tree rather than left as dead
instrumentation.

### Two new leads, measured but not diagnosed

* `vsetvli rd, rs1, e32, m1, ta, ma` with `rd != x0` stalls the machine: two
  programs that only wanted `vl` in a register never reached the next instruction,
  while the same program with `rd = x0` passes.  `aq_rvv_cp0_vset_exec` produces
  `rd_value` and `aq_cp0_top.v:845` routes it to `special_iui_vsetvl_wdata`, so the
  gap is in the IDU-side writeback routing for the vset read, not in the vset exec.
* e8/m4 (`vtype` immediate 0xC2) crawls rather than hangs: the run had retired only
  up to pc 0x34 when the testbench's window closed, where the e32/m1 program
  finishes in a fraction of it.  Not investigated.

### The probe that works, and the first trace it gives

The rule from above, applied: trigger on `rtu_hpcp_retire_pc` alone and put the
branch unit's target in the payload.  It prints, and on `mk_brskip.py` (whose target
block sits at 0x80) it gives:

```
17215000 P5 ret=0070 tarvld=0 tar=0084 chg=0 chgpc=0074
19305000 P5 ret=0074 tarvld=0 tar=0086 chg=0 chgpc=0078
19445000 P5 ret=0084 tarvld=0 tar=0088 chg=0 chgpc=0088
19545000 P5 ret=0088 tarvld=0 tar=008e chg=0 chgpc=008c
19605000 P5 ret=008c tarvld=0 tar=0092 chg=0 chgpc=0090
19685000 P5 ret=0090 tarvld=0 tar=0096 chg=0 chgpc=0094
19765000 P5 ret=0094 tarvld=0 tar=0096 chg=0 chgpc=0094
```

Two things are worth reading here and one is not:

* The first PC that shows up inside the block is 0x84, not 0x80, so the block does
  not take effect from its first instruction (0x80 is `lui t4,0x0056`, 0x88 is the
  marker store, 0x94 the signature store -- and both stores did happen).
* `chg` is zero at every one of these, and `iu_ifu_tar_pc_vld` is zero: the branch
  unit's target port is *not* what redirects this branch, so a taken branch is
  redirected elsewhere (`ifu_iu_chgflw_*` / the RTU's changeflow) and the next probe
  has to look there, not at this port.
* What is *not* readable here: `ret` skips 0x78 and 0x7c -- including the branch
  itself -- so the trace is lossy at retire granularity.  The next step is a
  per-cycle dump around the branch instead of change detection, and these values
  should not be used to argue "+4" versus "+8".

### A per-cycle window: no redirect port pulses at all

`+RVV_DBG82` prints one line per cycle (no comparisons in the gate, so nothing can be
unknown) once the retiring PC reaches the compare at 0x70, for 1200 cycles.  The
transition, in full:

```
n=1    ret=0070 fl=0 chgv=0 chgp=0074 tar=0084 ifc=0 ifp=0000
n=209  ret=0074 fl=0 chgv=0 chgp=0078 tar=0086 ifc=0 ifp=0000
n=223  ret=0084 fl=0 chgv=0 chgp=0088 tar=0088 ifc=0 ifp=0000
n=233  ret=0088 fl=0 chgv=0 chgp=008c tar=008e ifc=0 ifp=0000
n=239  ret=008c fl=0 chgv=0 chgp=0090 tar=0092 ifc=0 ifp=0000
n=247  ret=0090 fl=0 chgv=0 chgp=0094 tar=0096 ifc=0 ifp=0000
n=255  ret=0094 fl=0 chgv=0 chgp=0094 tar=0096 ifc=0 ifp=0000
```

Three facts, and they contradict each other in a useful way:

* Over the whole window `rtu_yy_xx_flush`, `rtu_ifu_chgflw_vld`, `ifu_iu_chgflw_vld`
  and `iu_ifu_tar_pc_vld` are all zero -- not one pulse.  Whatever redirects the front
  end to the block does it without any of the ports this testbench knows about, so a
  taken branch here is not the RTU changeflow path and not the branch unit's target
  port.
* `iu_ifu_tar_pc` never shows the block's own address 0x80; it shows 0x84, 0x86, 0x88,
  0x8e ... -- values that track the *sequential* stream, one word further on.
* The retiring PC list is still not faithful: 0x78 and 0x7c (the `lui`/`addi` of the
  compare constant and the branch itself) never appear, yet the branch was taken.  So
  this probe cannot decide where the two instructions go either; what it does decide
  is that the redirect is invisible on the three ports above, which is why the next
  probe has to sit on the IDU's accepted-instruction side (the PC of what the front
  end hands over) and on the instruction buffer, not on any changeflow port.

## Step 2cb: the lost pair is not lost, it is never fetched -- the branch target is computed from an advanced PC

Step 2ca left one question: the branch target block begins at its third instruction and
no changeflow port pulses.  This step answers both halves.

### The instructions never reach the decoder

`+RVV_DBG83` prints the instruction parcel the IFU hands the decoder
(`ifu_idu_id_inst`, 16 bits, so a 32-bit word shows as two duplicated halves) across
the branch in `mk_brskip.py`, whose block is `lui/addi/sw(marker)/...` at 0x7c:

```
205 x a5ae8e93   <- 0x070, the pass path, held while the front end stalls
  1 x 01d62223   <- 0x084 = sw  x29,4(x12)   the marker store -- the *third* word of the block
  1 x 00001eb7   <- 0x088
  1 x bade8e93   <- 0x08c
  1 x 01d62023   <- 0x090 = sw  x29,0(x12)   the signature store
191 x 0000006f   <- 0x094 = j .
```

`0x7c` (`00000eb7`, `lui x29,0`) and `0x80` (`056e8e93`, `addi x29,x29,0x56`) are never
handed over.  Nothing is dropped after decode: they are never fetched.

### The target itself is wrong, by a varying amount

`+RVV_DBG82` now arms before the branch and carries `iu_ifu_tar_pc_vld`, which is the
port that fired:

```
mk_brskip.py      branch 0x68, immediate +20 -> target 0x7c   iu_ifu_tar_pc = 0x84   (+8)
mk_drift.py e8/m1 branch 0xe8, immediate  +8 -> target 0xf0   iu_ifu_tar_pc = 0xf4   (+4)
```

### The drift is measurable, and only a vector *store* produces it

`mk_drift.py` measures it architecturally instead of by probe: an always-taken branch
jumps over a landing pad of sixteen `addi t4,t4,1`, and the value left at 0x3004 is
`16 - skipped`.

| program in front of the branch | 0x3004 |
| ------------------------------ | ------ |
| nothing (`mk_drift_novec.py`)  | 0x0010 -> 16 executed, nothing skipped |
| `vle8.v` only (`mk_drift_load.py`) | 0x0010 -> nothing skipped |
| `vle8.v` + `vse8.v` (`mk_drift.py`) | 0x000f -> one instruction skipped |

and the scalar straight-line control (`mk_br2.py`, no vector memory at all) lands its
block correctly (`0x3004 = 0x0056`).  So a taken branch is fine on this core until a
vector store is in front of it, and then the target is `pc + immediate + k*4` with
`k` = 1 or 2.

### Where that comes from

`+RVV_DBG84` watches the IU's own PC counter (`bju_pcgen_pc`) next to the retiring PC
and the completion pulse, on `mk_drift.py`:

```
n=592 pc=00e0 cmp=1 ret=00dc   <- vse8.v completes (it sat in EX1 for ~20 cycles)
n=593 pc=00e4 cmp=1 ret=00e0   <- addi t4,x0,0 completes
n=596 pc=00e8 cmp=1 ret=00e8   <- beq completes; pcgen_pc still names the branch
n=597 pc=00ec cmp=1 ret=00e8   <- the *fall-through* jal, squashed, never retires
n=611 pc=00f4 cmp=1 ret=00ec   <- the first padded instruction executed is 0xf4
```

The redirect takes effect with `bju_pcgen_pc` already past the branch -- 0xec when the
branch was at 0xe8 -- and the target is formed as

```verilog
// aq_iu_bju.v
assign bju_ag_cur_pc[39:0] = bju_pcgen_pc[39:0];          // live, not the branch's own PC
assign iu_ifu_tar_pc[63:0] = bju_entry_vld ? bju_not_pred_pc_flop[63:0] : ... bju_next_pc[63:0];
assign bju_not_pred_pc[63:0] = bju_bht_pred[1] ? bju_inc_pc_ext[63:0] : bju_ag_tar_pc[63:0];
assign bju_ag_tar_pc[63:0] = ag_bju_pc[63:0];             // ag = bju_ag_cur_pc + own offset
```

`bju_pcgen_pc` advances on `rtu_iu_ex1_cmplt`, and the redirect (`bju_tar_pc_vld`)
arrives one or two cycles later, so the base of the addition has moved on by one or
two instructions.  A vector store is what stretches that window: it holds EX1 for its
beats, so the branch resolution and the PC advance fall out of step in a way an
ordinary instruction never does.

That also explains why the failing count varies (8 bytes in `mk_brskip.py`, 4 in
`mk_drift.py`): it is the number of instructions completed between the branch and its
redirect, not a constant.

### What is already ruled out

* Not a decode drop and not a lost writeback (DBG83: the words never arrive).
* Not the branch unit's target port being unused (it pulses; `iu_ifu_tar_pc_vld = 1`).
* Not scalar: `mk_br2.py` lands correctly, and the no-vector and load-only drift
  programs skip nothing.
* Not VLMAX, not a missing beat (Step 2ca).

### The fix this points at, and how it will be verified

The redirect must be based on the branch's own PC, not on whatever `bju_pcgen_pc`
holds when the pulse comes out -- either by latching the target in the cycle the
branch resolves, or by feeding the adder `rtu_iu_ex2_cur_pc`/`bju_bht_cur_pc` (the
existing "the branch's own PC" notion) instead of the live counter.  Verification is
the drift program itself: `0x3004` must read `0x0010` for every variant, with the
three regression controls (vl=4 acceptance `RVV_R2b_PASS`, the switch-off smoke gate,
and the scalar `mk_br2.py`) unchanged.

### The first fix candidate does nothing, and it says where the redirect really comes from

The obvious change -- latch `bju_next_pc` while the branch is the EX1 instruction and
redirect to that instead of to the live adder result -- was built and run, and changed
nothing:

| program | before | with the latch |
| ------- | ------ | -------------- |
| `mk_drift.py` (load + store) | 0x000f | 0x000f |
| `mk_brskip.py` marker | 0bad | 0bad |
| `mk_drift_novec.py` | 0x0010 | 0x0010 |
| `mk_drift_load.py` | 0x0010 | 0x0010 |
| `mk_br2.py` (scalar) | 0x0056 | 0x0056 |
| vl=4 acceptance | `RVV_R2b_PASS` | `RVV_R2b_PASS` |

So it was reverted: an unproven change does not stay in the tree.  What the run says is
worth more than the patch would have been.  Going back to the `+RVV_DBG82` cycle that
actually redirects,

```
19295000 P6 n=250 ret=0070 fl=0 chgv=0 chgp=0084 tarv=1 tar=0084 ifc=0 ifp=0084
19315000 P6 n=252 ret=0074 fl=1 chgv=0 chgp=0078 ...
```

`rtu_ifu_chgflw_pc` carries the *same* wrong value as `iu_ifu_tar_pc` (0x84 for a target
of 0x7c) and `rtu_yy_xx_flush` pulses one cycle later.  `rtu_ifu_chgflw_pc` is
`dp_retire_ex2_next_pc` (`aq_rtu_retire.v:1028-1037`), so the redirect that lands the
block is the **RTU changeflow**, not the branch unit's target port -- which is why
feeding the branch unit a latched target could not move anything.

That moves the next probe to the DP's own next-PC: `dp_retire_ex2_next_pc`,
`dp_retire_ex2_cur_pc`, and the branch immediate / `inst_split` inputs it uses, on the
cycle `rtu_ifu_chgflw_vld` is high.  The wrong amount (+8 in `mk_brskip.py`, +4 in
`mk_drift.py`) is again consistent with "the PC the DP adds to is already past the
branch", but that has to be shown on those signals rather than assumed.

### The RTU changeflow reading was wrong too, and a second candidate changes nothing

`+RVV_DBG85` prints both next-PC sources at the cycle `rtu_ifu_chgflw_vld` is high:
`rtu_ifu_chgflw_pc`, `dp_ex2_next_pc`, `bju_not_pred_pc_flop`, `bju_not_pred_pc`,
`bju_pcgen_pc`, the entry flags, and `rtu_iu_ex2_cur_pc`.  It printed **nothing** --
`rtu_ifu_chgflw_vld` never asserts in these programs at all, in either the drift or the
brskip run.  So the previous paragraph's conclusion ("the RTU changeflow lands the
block") is falsified by measurement: `rtu_ifu_chgflw_pc` merely carried a coincidentally
identical value while `rtu_yy_xx_flush` pulsed once.  The redirect has to be the IFU's
own path (`pcgen_delay_chgflw_*`, fed by `iu_ifu_tar_pc_vld` or by the predictor), and
the flush is the IDU telling the front end that the fetched instructions are dead.

A second candidate was built on that: capture `bju_next_pc` on the branch's *first* EX1
cycle and freeze it (the first attempt re-captured every cycle of the occupancy, which
includes the cycles after `rtu_iu_ex1_cmplt`, so it stored the same wrong value).  It
also changes nothing:

| program | before | candidate 2 |
| ------- | ------ | ----------- |
| `mk_drift.py` | 0x000f | 0x000f |
| `mk_brskip.py` | 0bad | 0bad |
| `mk_drift_load.py` / `_novec.py` | 0x0010 | 0x0010 |
| `mk_br2.py` | 0x0056 | 0x0056 |
| vl=4 acceptance | `RVV_R2b_PASS` | `RVV_R2b_PASS` |

Reverted as well, so the tree again carries no unproven change.

Two candidate explanations remain, and they are separable by one probe each:

* `iu_ifu_tar_pc` is not the source that moves the fetch here -- `pcgen` also accepts
  `pred_pcgen_chgflw_*` (the predictor) and `pcgen_pred_flush_vld`, so the block's first
  two instructions may be fetched on the predicted path and then killed by a prediction
  flush rather than never fetched.  DBG83 cannot see the difference; a probe of
  `pcgen_ifpc`, `pcgen_pred_flush_vld` and `ipack_pcgen_reissue` can.
* The entry path: `bju_entry_vld_set = bju_depend_lsu`, so a branch whose operand comes
  from a load waits in the BJU entry and its redirect value is
  `bju_not_pred_pc_flop` -- which neither candidate touched.  `mk_brskip.py`'s branch
  compares against a loaded register, so it is that case; `mk_drift.py`'s
  `beq x0,x0` is not.

### The fetch does start at the right address -- and that is why three target fixes did nothing

`+RVV_DBG86` watches the IFU's own fetch PC (`pcgen_ifpc`) with the three ways it can be
moved: the delayed changeflow (`dcv`), the branch changeflow (`bcv`) and the predictor
(`prdv`).  On `mk_drift.py` around the branch at 0xe8 (target 0xf0):

```
n=721 ifpc=00f0 dcv=1 bcv=1 pfl=0 tarv=0 prdv=1 tpc=00e8 ret=00e0
n=722 ifpc=00ec dcv=0 bcv=0 pfl=0 tarv=0 prdv=0 tpc=00ec ret=00e4
n=723 ifpc=00f0 dcv=0 bcv=0 pfl=0 tarv=0 prdv=0 tpc=00ec ret=00e8
n=726 ifpc=00f4 dcv=0 bcv=0 pfl=0 tarv=0 prdv=0 tpc=00f6 ret=00ec
n=731 ifpc=00f8 ...                                             ret=00ec
```

The fetch PC reaches **0xf0, the correct target**, and it is the *predictor* that put it
there (`prdv=1`, `tarv=0`).  So the branch target was never the problem: the address is
right, the fetch happens, and the instruction is then lost between the fetch and the
decoder -- the fetch pointer simply moves on to 0xf4, one instruction later, and
`pcgen_pred_flush_vld` is zero throughout.

That accounts for all three negative results at once: patching `iu_ifu_tar_pc`, whether
by latching at every EX1 cycle or by freezing the first capture, cannot matter because
the redirect that moves the fetch here is `pred_pcgen_chgflw_*`, and when `iu_ifu_tar_pc_vld`
does assert the value it carries is not what the front end used.

What remains is the ordering between that predictor redirect and the flush the IDU/RTU
sends afterwards (`rtu_yy_xx_flush` pulses one cycle after the redirect, seen in DBG82):
the fetch to 0xf0 is in flight when the flush arrives, is dropped, and the refetch
resumes from 0xf4 rather than from the target.  The same race with two instructions in
flight gives `mk_brskip.py`'s +8.  The next probe is that handshake: `ipack_pcgen_reissue`,
`icache_pcgen_*` and the IB write/valid around the flush, and the repair site is then the
flush/redirect ordering, not the target arithmetic.

### The I-Buf is cancelled four cycles late, and the cancel does not rewind the fetch

`+RVV_DBG87` prints what the I-Buf is told to create (`ibuf_create0/1/2_en` and their
parcels), the I-Buf changeflow (`pcgen_ibuf_chgflw_vld`), the predictor/IDU redirect, and
the delivery to the decoder, on `mk_drift.py` across the branch at 0xe8:

```
n=721 c0=1/006f c1=1/0000 iiv=1 ibc=0 fl=0 ivld=1     <- the wrong-path `jal` parcels enter
n=725 c0=0 ...          iiv=0 ibc=1 fl=0 ivld=1     <- the I-Buf is cancelled, 4 cycles late
n=726 ...                                ivld=0     <- delivery stops
n=738 c0=0/8e93 ...      iiv=1 ibc=0 fl=0 ivld=1     <- the landing pad flows again, from its *second* word
```

and `pcgen_ibuf_chgflw_vld = rtu_ifu_chgflw_vld || iu_ifu_tar_pc_vld`
(`aq_ifu_pcgen.v:304`), while `pcgen_ctrl_chgflw_vld` and `pcgen_icache_chgflw_vld` on the
lines above also include the predictor's changeflow.  So the sequence across a taken
branch behind a vector store is:

1. the predictor redirects the fetch to the correct target (DBG86: `ifpc = 0xf0`);
2. the wrong-path parcels are still being written into the I-Buf for a few cycles;
3. the IDU's own redirect (`iu_ifu_tar_pc_vld`) finally arrives, and *that* is what
   cancels the I-Buf -- the predictor's redirect alone does not;
4. the cancel throws away what had been fetched at the target, and the refetch resumes
   from the fetch pointer, which has already advanced past it.

One instruction is lost with one in flight (`mk_drift.py`, +4) and two with two
(`mk_brskip.py`, +8) -- which is the "k*4" measured in Step 2cb, now with a cause that is
an ordering problem rather than an arithmetic one.  Nothing in the target path is wrong,
which is why all three target-side patches changed nothing.

The next probe (and the repair site) is the refetch side of step 4: which parcels the
I-Buf holds for 0xf0..0xf7 after the cancel, whether `icache_pcgen_grant` re-fetches 0xf0
or continues at 0xf4, and whether the cancel should carry the target with it (the
`pcgen_ibuf_chgflw_vld` expression is the first place to look, since it is the only
changeflow term that does not include `pred_pcgen_chgflw_vld`).

### One line names the wrong value: the AG adder's base PC

`+RVV_DBG88` fires on `iu_ifu_tar_pc_vld` and prints the branch unit's whole verdict.  On
`mk_drift.py` it fires exactly once, at the redirect that costs the instruction:

```
n=1 tar=00f4 npred=00f4 agt=00f4 inc=00f0 pcg=00ec pred=00 tkn=1 ne=1 ee=0 rg=0 ev=0 ep=0 ex1=1
```

Reading right to left:

* `ex1=1`, `ev=0`, `ep=0` -- the redirect is the no-entry, EX1 path;
* `pred=00`, `tkn=1`, `ne=1` -- the branch was predicted not-taken and was taken, so this
  is a **real** mispredict, not a spurious redirect;
* `pcg=00ec` -- `bju_pcgen_pc` is already one instruction past the branch at 0xe8;
* `agt=00f4` -- the AG adder produced 0xf4 from that base and the immediate;
* `inc=00f0` -- `pc + 4` of the *same* stale base is 0xf0, which happens to be the correct
  target: 0xe8 + 8.

So the only thing wrong is the base of the branch-target addition: it is `bju_pcgen_pc`,
a counter that has already advanced, instead of the branch's own PC.  `pred[1]=0` selects
`ag_tar_pc` (`bju_not_pred_pc`, `aq_iu_bju.v:633`), so the stale value goes straight to
`iu_ifu_tar_pc` and from there to `pcgen_ifpc`.

Why the two earlier patches could not help is now also clear: they latched
`bju_next_pc`, which is *already* the wrong number at every cycle they could see; the
capture has to happen while the counter still names the branch, and that window is what
the next probe must locate (`idu_iu_ex1_bju_br_sel` together with `bju_pcgen_pc` over the
branch's EX1 occupancy).  Alternatively the adder can be fed the branch's own PC from the
DP side, which is where the instruction's PC is pipelined, rather than the live counter.

### Third candidate: capturing at the completion edge also does nothing

The reading above says the target must be captured while the counter still names the
branch, and `bju_pcgen_pc` advances on `rtu_iu_ex1_cmplt`, so the completion edge is the
last moment at which `bju_next_pc` is the branch's own target.  A third candidate latched
exactly that, for conditional branches only, and redirected to it:

| program | before | candidate 3 |
| ------- | ------ | ----------- |
| `mk_drift.py` | 0x000f | 0x000f |
| `mk_brskip.py` | 0bad | 0bad |
| `mk_br2.py` | 0x0056 | 0x0056 |
| vl=4 acceptance | `RVV_PASS` | `RVV_R2b_PASS` |

No change, so it is reverted too.  The value still reaching `iu_ifu_tar_pc` is the live
`bju_next_pc`, which means the latch never presents: either `rtu_iu_ex1_cmplt` does not
assert while the branch is the EX1 instruction, or `bju_cond_sel_ex1` does not, or the
mux's earlier terms (`bju_entry_vld`, `bju_ras_mispred_vld`) are the ones that are high --
and DBG88's line said `ev=0`, `rg=0`, so it is one of the two capture conditions.

The next build therefore carries the probe *with* the patch rather than after it: the two
capture conditions and the latch itself, printed per cycle across the branch, so the fix
can be fitted to the cycle that actually exists instead of the one the RTL reading
suggests.  The measurement to expect is a single cycle in which `pcg` still reads the
branch's 0xe8 and `cmplt` is high; if no such cycle exists, the base has to come from the
DP side (`iu_rtu_ex1_cur_pc` / `rtu_iu_ex2_cur_pc`), where the instruction's own PC is
pipelined by construction.

## Step 2ce: the branch target was computed from a PC counter that had already advanced

The three candidates of 2cb/2cc/2cd all tried to capture `bju_next_pc` and all changed nothing.
The reason is that the value was never the problem: the **base** was.  This step measures the
cycle the redirect is issued in, instead of reading it off the RTL.

### Measurement

`+RVV_DBG90` keeps a 16-deep rolling window of `bju_pcgen_pc`, `ag_bju_pc`, `bju_next_pc`,
`bju_inc_pc_ext`, `bju_not_ex1_tar_pc`, `ifu_iu_chgflw_pc` plus the flag byte
`{rtu_iu_ex1_cmplt, rtu_iu_ex1_inst_split, idu_iu_ex1_bju_sel, bju_cond_sel_ex1,
bju_tar_pc_vld, bju_not_ex1_chgflw, bju_entry_vld, ifu_iu_chgflw_vld}`, and dumps it on
`iu_ifu_tar_pc_vld`.  `PC90L` prints the same fields live, with `dep`, `depcmpl`, `nodepd`,
`dpsel` and `rtu_iu_ex2_cur_pc` added.  A fixed window does not work here: arming on
`bju_pcgen_pc` alone lands on the first pass through the block, which an IFU changeflow to PC 0
(`ifu_chg=1 ifu_pc=0000`) cuts short before the branch.

`mk_br2.py` -- correct, marker 0x0056.  The redirect cycle *is* the completion cycle:

```
[1150..1154] pcg=0020 ex2=001c cmpl=0 sel=0 cond=0 tarv=0
[1155]       pcg=0020 ex2=001c cmpl=1 sel=1 cond=1 tarv=1   <- base 0x20 = the branch
[1156]       pcg=0034 ex2=0020
```

`mk_drift.py` -- broken, landing area 0x000f.  Completion and judgement are two cycles apart:

```
[1974] pcg=00e8 ex2=00e4 cmpl=0 sel=0 cond=0 tarv=0
[1975] pcg=00e8 ex2=00e8 cmpl=0 sel=0 cond=0 tarv=0   EX1 and EX2 both hold the branch
[1976] pcg=00e8 ex2=00e8 cmpl=1 sel=0 cond=0 tarv=0   counter advances, branch not yet judged
[1977] pcg=00ec ex2=00e8 cmpl=1 sel=1 cond=1 tarv=1   base 0xec -> target 0xf4, wanted 0xf0
[1978] pcg=00f4 ex2=00ec                            stuck on the wrong block
```

`bju_pcgen_pc` advances on `rtu_iu_ex1_cmplt && !rtu_iu_ex1_inst_split`
(`aq_iu_bju.v:696`).  When EX2 stalls, the branch keeps EX1 for an extra cycle, the counter
advances as soon as completion is signalled, and `bju_cond_sel_ex1` / `bju_tar_pc_vld` only rise
in the following cycle.  The AG adder therefore takes PC+len as the base and lands one
instruction past the true target.  In both cases the branch's own PC is the counter's value in
the cycle *before* the redirect, which is what the fix uses.

This also means the same skew reaches every other consumer of the counter:
`iu_rtu_ex1_cur_pc` (811), `iu_cp0_ex1_cur_pc` (828) and `iu_lsu_ex1_cur_pc` (833) are all
`bju_pcgen_pc`, so `mtval` / `EPC` for an instruction in that window would be PC+len as well.
That is why this is worth fixing in the branch unit rather than in the target mux.

### Fix

`aq_iu_bju.v`, one expression plus a one-deep history of the counter:

    reg [39:0] bju_pcgen_pc_q;                       // on forever_cpuclk
    bju_pcgen_pc_q <= bju_pcgen_pc;

    assign bju_ag_cur_pc = (bju_cond_sel_ex1 && !bju_entry_vld && bju_tar_pc_vld)
                         ? bju_pcgen_pc_q : bju_pcgen_pc;

The override is disabled on the unconditional and entry paths, so `bju_pc_cmp_fail`
(`jalr x1`), which reads `bju_ag_tar_pc` and feeds back through `bju_ras_mispred_vld`, cannot
form a loop; `bju_ag_cur_pc` has a single consumer, the AG.  `iu_rtu_ex1_bju_data` (809) and the
counter's own update (696) see the corrected base, so both the redirect and the
`rtu_iu_ex1_cmplt` advance agree.

### A/B, switch on, every number with the binary hash it came from

| case | base `8b51f66c` | fix `14245b06` |
| --- | --- | --- |
| `dr_2` | `0x000f` | **`0x0010`** |
| `brskip` | `0bad` | `0bad` |
| `br2` | `0x0056` | `0x0056` |
| `v8b` | `5a5a` | `5a5a` |
| `r2` (vl=4) | `RVV_R2b_PASS` | `RVV_R2b_PASS` |
| `gap` | `5a5a` | `5a5a` |
| `fgap` | `0x0056` | `0x0056` |
| `fence` | `0x0056` | `0x0056` |
| `fence2` | `5a5a` | `5a5a` |
| `branch` | `5a5a` | `5a5a` |
| `dr_cd_ld` | `0x0010` | `0x0010` |
| `dr_novec` | `0x0010` | `0x0010` |
| `r2t`, `vl_all8`, `vl_c2`, `vl_d0`, `fmark`, `dr_st` | unchanged | unchanged |

`+RVV_R2_SMOKE` and `+RVV_R3_SMOKE` fail identically on both binaries (`out0/out1 = 0`,
`RVV_R3_FAIL beat=0 expected=00000003ffffffff`); that is a pre-existing state of the
`r2case` program set, not a regression of this change.

Method note: the first baseline table of this step was wrong.  It reported `0x0010` for the
*unpatched* build because each case directory still held the previous experiment's binary and
`cp` was not checked.  Every result above names the md5 of the binary that produced it, and
`ab.sh` copies to a hash-named file per case.  Treat any earlier table without a hash as
unverified.

### Still open: `mk_brskip.py`

`brskip` still loses the first instruction of the taken block (its store reads back the `0bad`
sentinel while the block's third instruction runs).  Its branch is a `bne` against a **load**
result, so it takes the `bju_depend_lsu` / `bju_depend_lsu_cmplt` path (424-480) instead of the
`bju_ex1_inst_no_depd` path this step fixed.  That is a second, separate mechanism and it is the
next target; the two should not be folded into one patch.

## Step 2cf: `brskip` redirects through the RAS, not through the branch target

First look at `mk_brskip.py` after 2ce, with `+RVV_DBG90` on the switch-on binary that carries
the 2ce fix.  The whole run contains exactly **one** `iu_ifu_tar_pc_vld`, and it is not a
conditional-branch mispredict:

```
[0..14] pcg=0070 nxt=0074 flags=00000010   (evld=1, cmpl=0)
[15]    pcg=0070 nxt=0074 flags=10000010   (cmpl=1 -- PC 0x70 completes)
LIVE    pcg=0074 agpc=0088 inc=0078 tarv=1 brsel=0 sel=0 cond=0 dep=0 depcmpl=0 nodepd=0
```

`tarv=1` with `sel=0 cond=0 brsel=0` means `bju_tar_pc_vld` comes from `bju_ras_mispred_vld`
only, so `iu_ifu_tar_pc` selects `bju_src0_flop` (`aq_iu_bju.v:806`) and the AG output on
`agpc` is irrelevant to the mux.  The taken `bne` that `mk_brskip.py` builds never produces a
redirect of its own in this run.

Two consequences:

1. The 2ce fix cannot help here, and did not: `brskip` reads `0bad` before and after it.
2. The one-cycle skew of 2ce is present again -- completion at `pcg=0x0070`, redirect at
   `pcg=0x0074` -- but on a path that is *inherently* registered
   (`bju_ras_pc_mispred_set -> bju_ras_mispred_vld`, lines 676-687), so the fix pattern does
   not transfer.  The RAS redirect's own base is `bju_src0_flop`, which is the captured source
   register, not the counter.

Next measurement, not yet taken: print `bju_src0_flop`, `ifu_iu_ex1_pc_pred`,
`bju_pc_cmp_fail`, `bju_ras_mispred_vld` and `bju_inst_jalr` in the live line, to decide whether
the RAS target itself is wrong or whether the correct target is being computed and then lost in
the I-Buf (the 2ca observation that a wrong-path packet is still written into the I-Buf and
canceled by `pcgen_ibuf_chgflw_vld`).  Do not patch the RAS before that line exists.

## Step 2cg: correction -- `brskip` redirects on the entry (dependent-branch) path, not the RAS

2cf attributed `mk_brskip.py`'s single redirect to `bju_ras_mispred_vld` because the live line
showed `sel=0 cond=0 brsel=0 tarv=1`.  That was wrong: `sel`/`cond`/`brsel` are all EX1-side
signals, and the redirect's own inputs were not in the line.  Adding them (`PC90R`) gives, in
the redirect cycle:

```
PC90R ras src0f=0302 predpc=0000 agtar=0088 npred=0088 | jalr=0 cmpfail=0 rasvld=0 rasset=0 | epop=1 evld=1
```

`jalr=0`, `cmpfail=0`, `rasvld=0` -- the RAS is not involved.  `evld=1` and `epop=1` identify
the redirect as `bju_bht_mispred_entry`, the saved-branch (entry) path for a branch whose
operand comes from the LSU.  `iu_ifu_tar_pc` therefore selects `bju_not_pred_pc_flop`
(`aq_iu_bju.v:805`), i.e. a value flopped when the branch entered the entry, not the live
counter.  So:

- The 2ce mechanism (live counter as AG base) cannot cause this one, and the entry path is
  already immune to it by construction -- which is also why the 2ce override is disabled when
  `bju_entry_vld`, and why `brskip` reads `0bad` both before and after that fix.
- `agtar=npred=0x0088` was computed at entry time from the counter as it stood then, so the
  target itself is a candidate for being correct.  The lost instruction is then not a BJU
  target error.

Next: attribute the loss on the fetch side.  The 2ca probe already showed a wrong-path `jal`
packet still being written into the I-Buf and canceled by `pcgen_ibuf_chgflw_vld`
(`aq_ifu_pcgen.v:304`), so the question is whether the *entry* redirect re-fetches the target
block's first instruction or resumes from a I-Buf entry that the entry-pop branch already
consumed.  Concretely, trace `pcgen_ifpc`, `ibuf_create*` and `ipack_ibuf_inst_vld` across the
`epop` cycle, and check whether the first packet after the redirect carries the target PC or the
one after it.

Lesson for this branch of the investigation: `tarv`/`sel`/`cond` alone do not identify which of
the four `iu_ifu_tar_pc` sources fired (`entry`, `ras`, `next_pc`, and the entry-pop `not_pred`
flop).  Always print the source signals with the redirect.

## Step 2ch: `brskip` lands 0x84 instead of 0x7c -- the entry save captures a stale counter

2cg stopped at "the target is a candidate for being correct".  It is not.  The `.pat` files
settle it without another simulation, because `data.pat` holds **zero** at 0x3000 and 0x3004, so
both `0bad` words in the signature were written by the program.

The block, decoded from `inst.pat` (file bytes are little-endian per word):

```
0x064  li   reg, 0x0bad      <- compare operand, just before the branch
0x068  bne  t3, reg, +0x14   -> 0x07c   (imm decoded from 0x01de1a63 = 0x14)
0x070  li   reg, 0x5a5a      (pass path, never taken)
0x07c  lui  reg, 0           \
0x080  addi reg, reg, 0x056   >  builds 0x056
0x084  sw   reg, 4(a2)        -> 0x3004 = 0x056   expected
0x088  lui  reg, 0           \
0x08c  addi reg, reg, 0xbad   >  builds 0xbad
0x090  sw   reg, 0(a2)        -> 0x3000 = 0xbad
0x094  jal  x0, 0
```

Observed: `0x3000 = 0bad` and `0x3004 = 0bad`.  0x3000 = 0bad is the 0x090 store, so the stream
reaches 0x090.  0x3004 = 0bad can only be the 0x084 store writing the **stale** `0bad` left in
that register by the 0x064 compare setup, which is what happens if the stream starts at 0x084
with 0x07c/0x080 skipped.  So the redirect landed at **0x084**, two instructions past the block
start at 0x07c.

That is the measured value directly: the `PC90` window reads `npf=0084 imm=000a` (imm x2 = 0x14)
constant across all sixteen cycles before the redirect, with the live counter at `0x0070`.
0x70 + 0x14 = 0x84, i.e. `bju_not_pred_pc_flop` was captured with **0x70 as the base instead of
the branch's 0x68** -- two counter advances too late, not one, so the one-deep `pcgen_pc_q` trick
of 2ce does not reach this case either.

Where it is captured (`aq_iu_bju.v:505-512`):

```verilog
if (bju_depend_lsu && !bju_entry_vld && idu_iu_ex1_bju_sel || ifu_iu_warm_up) begin
  bju_not_pred_pc_flop[63:0] <= bju_not_pred_pc[63:0];   // base = live bju_pcgen_pc
  bju_branch_imm_flop[11:0]  <= bju_src2_raw[12:1];
```

`bju_not_pred_pc = bju_bht_pred[1] ? bju_inc_pc_ext : bju_ag_tar_pc`, and `bju_ag_tar_pc` is the
AG output from the live `bju_ag_cur_pc`.  The imm is right (0x14); only the base is late.  The
entry path therefore shares the 2ce root cause, but it samples the counter *after* it has moved,
so the fix belongs at the sampling point, not in the mux.

Next measurement (not taken): a rolling window of `bju_depend_lsu`, `idu_iu_ex1_bju_sel`,
`bju_entry_vld`, `bju_pcgen_pc` and `bju_not_pred_pc` dumped on the **rising edge of
`bju_entry_vld`**, to find the cycle in which the save actually fires and why the counter was
already two instructions ahead.  The candidate fixes are then either (a) capture at the branch's
own EX1 occupancy (the `idu_iu_ex1_bju_sel` cycle, where the counter still is 0x68), or (b) stop
`bju_pcgen_pc` advancing while the completing instruction is still the IDU's EX1 instruction --
the latter addresses the whole family at once, including the `mtval`/`EPC` exposure noted in 2ce.

## Step 2ci: the counter and the IDU's EX1 identification are two cycles apart in `brskip`

`PC90E` dumps the same window on the rising edge of `bju_entry_vld`, and it shows why capturing
the branch PC at the entry save is not a one-cycle problem:

```
[11] pcg=0060 f=10000000   cmpl=1
[12] pcg=0064 f=10000000   cmpl=1
[13] pcg=0068 f=10000000   cmpl=1            <- counter IS at the branch, sel=0
[14] pcg=006c f=10000000   cmpl=1
[15] pcg=0070 f=00110000   sel=1 cond=1      <- branch identified, counter two instructions on
     (entry_vld rises in the next cycle)
```

Flags are `{cmpl, splt, sel, cond, tarv, nechg, evld, ifuchg}`.

So `bju_pcgen_pc` walks 0x60 -> 0x64 -> 0x68 -> 0x6c -> 0x70 on four completions while
`bju_depend_lsu` / `idu_iu_ex1_bju_sel` only name the 0x68 branch at the end, i.e. the counter and
the IDU's EX1 identification are **two** cycles apart here (one cycle in `dr_2`).  Neither signal
alone is usable:

- at `[13]` the counter is right and `sel=0`, so nothing knows the instruction is the branch;
- at `[15]` `sel=1 cond=1` and the counter is 0x70, so the save at `aq_iu_bju.v:505` captures
  `bju_not_pred_pc` = 0x70 + 0x14 = 0x84.

That reproduces the measured `npf=0084 imm=000a` and the observed landing at 0x084 (2ch).  The
one-deep `pcgen_pc_q` of 2ce is therefore also insufficient: it would give 0x6c, still wrong.

Two candidate directions, both needing one more decision before code:

(a) **Capture at identification, with a saved PC per EX1 occupancy.**  Hold the counter value in
    a flop that is only loaded when the EX1 instruction is *new* (`sel` rising), and let the entry
    save take that.  This assumes the 0x68-cycle is reliably observable as an EX1 occupancy
    boundary, which the flags above do not yet prove.

(b) **Stop the counter from advancing past an unresolved dependent branch.**  `bju_pcgen_pc`
    advances on `rtu_iu_ex1_cmplt` (`:696`) regardless of whether the BJU has finished with that
    instruction.  A gate such as "do not advance while the completing instruction is a branch
    still waiting on `bju_depend_lsu_cmplt`" fixes the whole family -- the 2ce redirect base, this
    entry save, and the `iu_cp0_ex1_cur_pc` / `iu_lsu_ex1_cur_pc` values used for `mtval`/`EPC` --
    instead of patching each sampling point.

(b) is the better shape: it removes the skew rather than compensating for it twice with
different depths.  It is also the riskier change, because `bju_clk` is gated by `bju_clk_en`
(`:713`) and the counter feeds the AG, `iu_rtu_ex1_cur_pc`, `iu_lsu_ex1_cur_pc` and
`iu_cp0_ex1_cur_pc`, so it needs the full 18-case A/B plus both smoke gates before it is kept.

Before implementing either: confirm that `[13]`-style occupancy (`sel=0, cmpl=1, counter at the
branch`) is the norm for dependent branches and not an artifact of this program, by running
`PC90E` on `dr_cd_ld`, whose branch also consumes a load result and which currently *passes* at
0x0010.

## Step 2cj: the saved-branch entry path is not exercised by any passing case

The check 2ci asked for: `PC90E` on `dr_cd_ld`, which also branches on a load result and passes
(0x0010).  It produces **no** `bju_entry_vld` rising edge at all -- the whole run never enters the
saved-branch path.

So of the eighteen cases in the A/B set, the only one that reaches the entry save is `brskip`,
and that is the only one that fails on the branch-target side.  The path is effectively
uncovered: it needs a passing test of its own before any fix to it can be called verified,
otherwise a patch there is again a change no case can contradict.

Concretely, the set to add: a dependent branch (`bne` on a `lw` result) taken into a block whose
first two instructions are distinguishable, with the load issued far enough ahead that the branch
waits in EX1 -- `mk_brskip.py` is this shape, so the missing piece is a *sibling* that does not
mis-predict the BHT direction (so the entry path pops without a redirect) and one that does with
a longer wait.  Until those exist, `brskip` remains the only evidence and it is a failing one.

## Step 2ck: a passing entry-path case exists, and entering it is about the wait, not the gap

2cj's blocker was that no passing case reaches the saved-branch path.  `mk_brent.py` is that
case, with two knobs: the number of independent instructions between the load and the dependent
branch (`gap`), and whether a loop runs the branch first so the BHT has learned the direction
(`warm`).  It checks two things: the success marker at 0x3000 must read `0x5a5a`, and 0x3004 must
stay zero, which only holds if the taken block's **head** (`addi t0,t0,-1`) executed -- if the
head is skipped the loop cannot terminate.

All runs use `data.pat` copied from `brskip` (so 0x3000/0x3004 start at zero) and the switch-on
binary `Vtb_r436`; entry sets and redirects are counted from `PC90E` and `PC90`.

| case | gap | warm | signature | entry sets | redirects |
| --- | --- | --- | --- | --- | --- |
| `brent` | 0 | 1 | `5a5a 0000 0000 0000` | 2 | 2 |
| `brent2` | 3 | 0 | `5a5a 0000 0000 0000` | 0 | 1 |
| `brent3` | 2 | 0 | `5a5a 0000 0000 0000` | 0 | 1 |

Every variant passes its own check, and the harness still ends in `RVV_R2B_FAIL dest=00 ...`
because these programs do no vector store and the R2B comparison always expects a filled vector
destination -- the same reason `br2` is read by its signature word rather than by that assertion.

Two things follow.

`brent` is the guard 2cj asked for: it enters the entry path twice and the block head still runs.
So the entry save is not broken in general, and a repair does not have to invent its own coverage.

But it also shows that entry-ing is not driven by the gap.  `brent` enters with gap 0, and
`brent3` does not enter with gap 2 even though `brskip` enters at gap 2.  The difference is the
*wait*: `brskip`'s branch sits behind a vector store, and `brent`'s behind a loop-carried
re-execution, while a plain gap of two or three instructions lets the load come back before the
branch needs it.  In the passing `brent` the entry-set cycle has `pcg=0038`, i.e. the counter is
on the branch, and `npf=0048 imm=0008` is consistent with a base of 0x38; in `brskip` the same
cycle has the counter two instructions past the branch (2ci).  So the skew is a property of a
long wait, not of the path.

The minimal failing case is therefore still missing: it needs `brskip`'s wait (vector traffic
ahead of the branch) with `brent`'s compactness (no vector store in the checked block), so that
the landing address is observable through a marker instead of through vector data.  That is the
next program, and it is the last piece before an RTL change to the entry save can be falsified.

## Step 2cl: the knobs do not reproduce brskip's entry, only the warmed loop enters

`mk_brent.py` grew two more knobs to try to reproduce `brskip`'s wait: `vec` (vector traffic before
the branch) and `ld` (the dependent load reads the vector *destination* at 0x2000, as `brskip`
does).  Measurements, all switch-on `Vtb_r436`, `PC90E` counting entry sets:

| case | gap | warm | vec | ld | signature | entry sets | redirects |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `brent` | 0 | 1 | 0 | 0 | `5a5a ...` | 2 | 2 |
| `brent2` | 3 | 0 | 0 | 0 | `5a5a ...` | 0 | 1 |
| `brent3` | 2 | 0 | 0 | 0 | `5a5a ...` | 0 | 1 |
| `brent4` | 2 | 0 | 1 | 0 | `5a5a ...` | 0 | 1 |
| `brent5` | 2 | 0 | 1 | 1 | `5a5a ...` | 0 | 1 |

`brent5` is the closest shape to `brskip` available from this generator -- vector traffic, a
dependent load off the vector destination, two instructions of gap, a taken branch into a block
whose head is the loop decrement -- and it still does **not** enter the entry path: zero
`bju_entry_vld` rising edges, one ordinary redirect, and the marker lands correctly (0x5a5a, and
the vector destination is filled, so its `RVV_R2B_FAIL` is only the usual missing-compare
artifact).

Only the warmed variant enters, and when it does the entry-set cycle has the counter on the
branch (`pcg=0038`, 2ck), so it enters *without* the skew.  So the skew is not produced by any
combination of wait length, load target or gap that this generator can express; `brskip` remains
the only observed instance of an entry whose saved target is two instructions late.

That is the state of the blocker: the failure is real and its mechanism is measured (2ch, 2ci),
but there is no second, smaller instance to falsify a repair against, and the one instance that
exists is the one being repaired.  Building that instance is the next program (`brskip` itself,
reduced step by step -- drop the vector compare, drop the vector store, keep the entry), not an
RTL change.

## Step 2cm: the skipped block head is a second bug, reproduced in a scalar program

2ch/2ci read `brskip`'s loss as an entry-save base problem.  `mk_brdly.py` shows that reading was
too narrow: the same two-instruction loss reproduces with no entry at all.

The generator keeps `mk_brskip.py`'s prologue (vector traffic, then a load of the vector
destination, then the dependent branch) but replaces the target block with an accumulator, so one
signature word says how many of the block's head instructions ran:

```
FAIL+0x00 addi t2,t2,1     FAIL+0x04 addi t2,t2,2
FAIL+0x08 addi t2,t2,4     FAIL+0x0c addi t2,t2,8
FAIL+0x10 sw t2,4(a2)      -> 0x3004 = the bitmask, 15 when nothing is skipped
FAIL+0x14 li t1,0x5a5a ; sw t1,0(a2)   -> 0x3000 = 0x5a5a if the block was entered
```

Switch-on, both binaries, `R2B sig 3000:` word 3 is the bitmask:

| case | gap | vec | base `8b51f66c` | fix `14245b06` |
| --- | --- | --- | --- | --- |
| `bdly_nv` | 0 | 0 | `000f` | `000f` |
| `bdly_v` | 0 | 1 | `000c` | `000c` |
| `bdly2` | 2 | 1 | `000c` | `000c` |
| `bdly4` | 4 | 1 | `000c` | `000c` |

`0x000c` is bits 4 and 8, i.e. the first two head instructions (`+1`, `+2`) never ran.  So:

- the loss needs the **vector traffic** before the branch (`vec=0` reads `000f`);
- it does not depend on the gap between the load and the branch;
- it is **unaffected by the 2ce fix**, so it is a separate bug from the redirect base.

The retire stream agrees, from `+RVV_DBG81`, for `bdly_v` (branch at 0x58, target 0x60):

```
0024 0028 002c 0030 0034 0038 003a 003c 0040 0044 0048 004c 0050 0054 0058 | 0068 006c 0070 0074 0078 007c 0080
```

0x60 and 0x64 never retire.  Two independent measurements (accumulator bitmask and retired PCs)
give the same two instructions.

This also re-reads `brskip`: its landing at 0x084 (2ch) is two instructions past 0x07c, the same
amount, so the entry save's late base is at most *one* of the mechanisms at work and may be
neither -- the `npf=0084` value is only used when `bju_entry_vld`, and `bdly2/3/4` show the skip
happens without any entry set.  The 2ci characterisation of the counter/EX1 skew stands as a
measurement, but it is no longer the leading explanation for the lost instructions.

Open discrepancy to settle before any fix: `brent5` (2cl) has the same `vec=1, ld=1, gap=2` and
does **not** skip -- it terminates its loop, which requires the head to run.  Its block is a loop
head that is also the target of a backward branch, while `bdly`'s is straight-line code, so the
difference is probably I-Buf reuse of the block.  That contrast is the cheapest next probe: it
separates "fetch drops the head after a redirect" from "the I-Buf hands out the wrong entry".

## Step 2cn: only the first entry into the block loses its head

`mk_brdly.py` takes a third knob, `twice`, which runs the target block twice: once straight after
the redirect, then again after the block's own decrementing backward branch.  The accumulator is
not reset, so the signature word reports the sum of both passes:

| case | gap | vec | twice | signature word 3 |
| --- | --- | --- | --- | --- |
| `bdly_v` | 2 | 1 | 0 | `000c` = 12 |
| `bdly_tw` | 2 | 1 | 1 | `001b` = 27 |

27 = 12 + 15.  The first pass contributes 12 (bits 1 and 2 missing, as before) and the second
contributes the full 15, i.e. the block head ran completely when the block was re-entered through
a taken backward branch.  So the loss is not a property of the block, its alignment or its
contents; it belongs to the **first fetch of that block after the redirect**, and a later entry
to the same address is fine.

That narrows the mechanism to the redirect's own fetch path, which is consistent with 2cm's
requirement that vector traffic come first: the vector store is what leaves the fetch side in the
state where the post-redirect pair is dropped.

It does not yet explain `brent5` (2cl), whose single entry through a redirect does *not* skip even
though it has the same vec=1, ld=1, gap=2.  With the `twice` result in hand, one honest
possibility is that a skipped head there would have left the loop counter untouched and hung the
run, so "it passed" and "the head ran" are still the same statement -- meaning the difference is
in what precedes the branch (the loop's own earlier iteration, which primes the fetch side), not
in the block.  That is the next thing to measure, and it is the last piece of the picture before
the fetch path itself is instrumented.

## Step 2co: the redirect target itself is two instructions late, with no entry path

`+RVV_DBG93` prints the fetch side every cycle (`pcgen_ifpc`, `pcgen_fetch_pc`,
`pcgen_ibuf_chgflw_vld`, `ipack_ibuf_inst_vld` + packet, `ibuf_top_pop_entry_vld` /
`ibuf_top_vld_num`, beside `bju_pcgen_pc`, the retiring PC and `iu_ifu_tar_pc`), armed at retire
0x44 so the window covers the branch and the target block.  For `bdly_v` (gap 2, vec 1):

```
n=12..15 ifp=0058 ... pop=0 num=0 pcg=005c ret=0058 tarv=0
n=15     ifp=0058 ... pkv=1 pk=01de01de1a63      <- the bne packet
n=16     ifp=005c ichg=1 icpc=005c ibchg=1 ... pcg=005c ret=0058 tarv=1 tar=0070
n=17     ifp=0070 ichg=1 icpc=0070 ...           <- fetch resumes at 0x70
```

The layout for this build is `FAIL = 0x068` (from the generator), and the packet at `n=15` is
`0x01de1a63` = `bne t3,t4,+0x14`, so the branch is at `0x054` and its correct target is
`0x068`.  The redirect carries `iu_ifu_tar_pc = 0x070`, i.e. `0x068 + 8`: the adder's base was
`0x05c`, two instructions past the branch, not `0x054`.

That closes the question 2cn left open, with three independent measurements now agreeing:

| measurement | says |
| --- | --- |
| head-accumulator signature | `0x000c` -- the block's first two instructions did not run |
| retired PCs (`+RVV_DBG81`) | `... 0x54 0x58 | 0x68 0x6c ...` (gap-0 build: `0x58` then `0x68`) |
| `iu_ifu_tar_pc` (`+RVV_DBG93`) | `0x070` where the block starts at `0x068` |

and it also explains the two things 2cm/2cn recorded as constraints:

- the fetch is not at fault and nothing is "fetched and dropped": the IFU fetches exactly what it
  is told, from `0x070`;
- `vec=0` shows no loss because there the skew is absent or smaller, and `twice` re-enters through
  a backward branch whose target is computed from a quiet counter.

Most importantly, this is **not** the entry path (`epop=0`, `evld=0`), so 2ch/2ci's entry-save
reading is now fully superseded: the defect is the same live-counter base as 2ce, but with the
counter **two** instructions ahead rather than one, which is exactly why the one-deep
`bju_pcgen_pc_q` fix left `bdly_v`, `bdly2/3/4` and `brskip` unchanged and fixed only `dr_2`.

So 2ci option (b) is the right shape after all: stop `bju_pcgen_pc` advancing past an instruction
the BJU has not finished with, instead of compensating at each sampling point with a fixed depth.
`bdly_v` is the case to falsify it against -- it must read `0x000f` -- alongside `dr_2` at
`0x0010`, the 17 unchanged cases and `r2` `RVV_R2b_PASS`.

Tooling note for the next session: on this mount an edit does not reliably bump the mtime that
verilator compares, so `b.sh` silently no-ops after a `tb.v` change.  `touch smart_run/logical/tb/tb.v`
before building, and check `strings obj_dir/Vtb | grep <new probe name>` to confirm the probe is
really in the binary.

## Step 2cp: the counter advances on RTU completion while the IDU identification is two behind

`+RVV_DBG93` gained `bju_inst_cmplt` and `rtu_iu_ex1_cmplt`, so the counter's advance can be
attributed.  For `bdly_v` (branch at 0x054 -> 0x068), columns `ifp/pcg/ret/bju_cmplt/rtu_cmplt`:

```
 n=1  ifp=0054 pcg=004c ret=0048 bjc=0 ic=1
 n=2  ifp=0054 pcg=0050 ret=004c bjc=0 ic=1
 n=3  ifp=0054 pcg=0054 ret=0050 bjc=0 ic=1      <- EX1 PC is the branch, RTU says completed
 n=4  ifp=0054 pcg=0058 ret=0054 bjc=0 ic=0      <- counter moves on, branch not yet judged
 n=8  ifp=0058 pcg=0058 ret=0054 bjc=0 ic=1
 n=9  ifp=0058 pcg=005c ret=0058 bjc=0 ic=0
 n=16 ifp=005c pcg=005c ret=0058 bjc=1 ic=1  tarv=1 tar=0070
```

The branch reaches the counter's EX1 position at `n=3` and `rtu_iu_ex1_cmplt` is already high
there, but `bju_inst_cmplt` is low: the IDU has not told the BJU that the EX1 instruction is a
branch (`idu_iu_ex1_bju_sel = 0`), which is the same statement as 2ci's `sel=0` at the branch's own
PC.  It is identified -- and judged -- only at `n=16`, thirteen cycles later, when the counter
stands at `0x05c`.  The AG therefore takes `0x05c` as the base and emits `0x070`.

Between `n=4` and `n=15` the pipeline is stalled (`ret` frozen at `0x54` then `0x58`), which is the
vector store's back-pressure.  So the two sides disagree on what "the EX1 instruction" is: the
counter advances on the RTU completion handshake, while the IDU's EX1 controls -- and with them
`bju_cond_sel_ex1`, `bju_tar_pc_vld` and the BJU's judgement -- are held two instructions behind by
the vector stall.

That is the root cause of 2co's `0x070`, and it explains every observation collected so far:

- the skew depth varies (one instruction in `dr_2`, two here) because it is however far the IDU's
  EX1 view has been held back at that moment, not a fixed pipeline depth -- which is why a
  one-deep `bju_pcgen_pc_q` (2ce) worked for `dr_2` only;
- `vec=0` shows no loss because without the vector store there is no back-pressure to hold the IDU
  back;
- `twice` re-enters through a backward branch after the stall has drained, so the counter and the
  IDU agree again;
- `bju_pcgen_pc` also feeds `iu_rtu_ex1_cur_pc`, `iu_cp0_ex1_cur_pc` and `iu_lsu_ex1_cur_pc`, so an
  exception in this window would report a PC two instructions past the instruction that faulted.

So the repair is not in the target mux and not in the entry save: it is to make the counter and the
IDU's EX1 view advance under the same condition.  Candidates, in order of preference:

1. gate the `bju_pcgen_pc` update with the same hold that keeps the IDU's EX1 controls in place
   (the vector stall), so the counter cannot run ahead of the identification;
2. if no such signal reaches the BJU, derive one from arrival of `idu_iu_ex1_bju_sel` for the
   instruction that is being completed, which is what `rtu_iu_ex1_cmplt` should have implied.

Verification set unchanged: `bdly_v` must read `0x000f`, `dr_2` `0x0010`, the 17 other cases
unchanged, `r2` `RVV_R2b_PASS`.

Build note: the last two builds were made with `rvv_mem_via_lsu = 0`, so the vector program stopped
making progress (`sig 0000`, no probe lines at all).  Check the switch before reading a null result
as a finding, and use `rm -rf smart_run/vwork/obj_dir` when the mtime ordering has been disturbed;
a partial rebuild can print `BUILD_OK` with a stale or mixed model.

## Step 2cq: holding the counter on `bju_depend_lsu` changes nothing

2cp read `n=3` as "the branch is in EX1, RTU completes it, the BJU has not judged it because it
waits for the load", and proposed gating the counter on `!bju_depend_lsu`.  Built and measured,
switch on, against the 26 cases:

| case | base | with the `!bju_depend_lsu` gate |
| --- | --- | --- |
| `bdly_v` | `000c` | `000c` |
| `bdly2`, `bdly4` | `000c` | `000c` |
| `bdly_nv` | `000f` | `000f` |
| `bdly_tw` | `001b` | `001b` |
| `brskip` | `0bad` | `0bad` |
| `dr_2` | `0010` | `0010` |
| 18-case set (`br2` 0056, `v8b` 5a5a, `fence` 0056, `branch` 5a5a, `r2` 0222, ...) | -- | identical |

No case moved, so `bju_depend_lsu` is **not** high during the cycles where the counter runs ahead:
by then the branch's operand is no longer outstanding, and `bju_inst_cmplt` is low for a different
reason -- `idu_iu_ex1_bju_sel` is low, i.e. the IDU has not (yet) said the EX1 instruction is a
branch.

So 2cp's sentence "the BJU has not judged it because it waits for the load" was wrong in that
detail while the conclusion stood: the disagreement is between the counter and the IDU's EX1 view.
The patch is reverted, as the rule requires for a change no case can confirm.

What that rules in: the counter advances on `rtu_iu_ex1_cmplt` while the IDU still has not
identified the instruction, so the gate has to come from the IDU's own view of EX1.  The BJU
already receives `idu_iu_ex1_inst_vld` and `idu_iu_ex1_pipedown_vld`, which are exactly "there is
an EX1 instruction" and "it is flowing down"; requiring both is the next candidate and needs no
new port.

## Step 2cr: gating on the IDU's EX1 flags regresses the set

2cq's second candidate -- advance the counter only when
`rtu_iu_ex1_cmplt && !rtu_iu_ex1_inst_split && idu_iu_ex1_inst_vld && idu_iu_ex1_pipedown_vld`,
i.e. only when the IDU actually has an EX1 instruction and it is flowing down -- was built and
measured, switch on, binary `4bbb310e`:

| case | base | with the gate |
| --- | --- | --- |
| `dr_2` | `0010` | `0010` |
| `br2` | `0056` | `0056` |
| `v8b` | `5a5a` | `5a5a` |
| `r2` | `0222` | `0222` |
| `gap` | `5a5a` | **`0000`** |
| `fgap` | `0056` | **`fab0 ffff`** |
| `fence` | `0056` | **`5a5a`** |
| `branch` | `5a5a` | **`0000`** |

So the condition is too strict: `idu_iu_ex1_pipedown_vld` (or `inst_vld`) is not equivalent to "the
EX1 instruction left", and holding the counter on it breaks four cases that pass today.  Reverted.

Two candidates are now rejected with numbers, and both failed for the same reason: I guessed what
the IDU's EX1 advance indicator is from its name.  The next step is therefore to read how
`aq_idu` produces `pipedown_vld` and `inst_vld` and which condition actually marks an EX1 advance,
rather than to guess a third gate.  The measurement that matters is unchanged and still cheap:
`bdly_v` must read `0x000f` without moving any of the 18 cases or `r2`.

The root cause itself is not in doubt and needs no further work (2co, 2cp): the counter advances on
`rtu_iu_ex1_cmplt` while the IDU's EX1 identification is still held behind by the vector stall, so
the AG takes PC+len (here PC+8) as the branch's base.

## Step 2cs: the signal the counter needs is `ctrl_ex1_stall`, and the IDU does not export it

Reading the IDU (it is present, `C906_RTL_FACTORY/gen_rtl/idu/rtl`; the earlier "no IDU" note in
2cr was a mis-listing of `iu/rtl`) settles 2cr's question about the two flags:

```verilog
// aq_idu_id_ctrl.v:620-621
assign idu_iu_ex1_inst_vld     = ex1_inst_vld;
assign idu_iu_ex1_pipedown_vld = ex1_inst_vld && !ctrl_ex1_stall && rtu_idu_commit;
```

So `pipedown_vld` is "EX1 holds an instruction, it is not stalled, and the RTU commits it" -- it
includes `rtu_idu_commit`, i.e. retirement, which is far later than the end of EX1.  That explains
2cr exactly: gating the EX1 PC counter on it is too strict and broke `gap`, `fgap`, `fence` and
`branch`.

The condition the counter actually wants is the middle term, `ctrl_ex1_stall`: hold the counter
while EX1 is stalled, advance otherwise.  It is internal to `aq_idu_id_ctrl.v` and is **not**
exported -- the BJU's EX1-side inputs carry `inst_vld` and the commit-qualified `pipedown_vld`, not
the stall.

Also confirmed by reading `aq_idu_top.v`: the IDU has no per-instruction PC output at all (only
`idu_cp0_ex1_opcode`, the hpcp counters and `inst_type`).  So there is no way for the BJU to be told
the PC of the instruction it is judging; the counter is the only source, which is why holding it
correctly is the fix rather than replacing it.

Next change, mechanical and now unambiguous -- export the stall and use it:

1. `aq_idu_id_ctrl.v`: add an output `idu_iu_ex1_stall` assigned `ctrl_ex1_stall`.
2. `aq_idu_top.v`: thread it out (declare the output and the internal wire, connect the id_ctrl
   instance).
3. `aq_iu_top.v`: add the input and pass it into the BJU instance.
4. `aq_iu_bju.v`: `else if (rtu_iu_ex1_cmplt && !rtu_iu_ex1_inst_split && !idu_iu_ex1_stall)`.

Acceptance is unchanged and is the only thing that decides it: `bdly_v` -> `000f`, `dr_2` ->
`0010`, the 18-case set unchanged (`br2` 0056, `v8b` 5a5a, `gap` 5a5a, `fgap` 0056, `fence` 0056,
`branch` 5a5a, `r2` 0222), and `+RVV_R2_SMOKE` / `+RVV_R3_SMOKE` no worse than the identical
failure both current binaries show.

This is the first candidate in the whole line that is derived from the RTL rather than guessed from
a signal name, which is what 2cq/2cr cost two builds to learn.

## Step 2ct: the stall gate breaks ten cases, and the branch PC is not in the BJU at judge time

2cs's candidate -- export `ctrl_ex1_stall` from `aq_idu_id_ctrl.v` as `idu_iu_ex1_stall` (through
`aq_idu_top`, `aq_core`, `aq_iu_top`) and hold the counter with `!idu_iu_ex1_stall` -- was wired and
built (5 files, binary `fb6410e8`).  It regresses widely:

| case | base | with `!idu_iu_ex1_stall` |
| --- | --- | --- |
| `dr_2` | `0010` | **`000e`** |
| `brskip` | `0bad` | **`0000`** |
| `gap` | `5a5a` | **`0000`** |
| `fgap` | `0056` | **`fab0 ffff`** |
| `branch` | `5a5a` | **`0000`** |
| `fence` | `0056` | **`5a5a`** |
| `vl_d0` | `0056` | **`5a5a`** |
| `dr_cd_ld` | `0010` | **`0000`** |
| `dr_novec` | `0010` | **`0000`** |
| `dr_st` | `0000` | **`0bad 000e`** |
| `br2` `v8b` `r2` `r2t` `vl_all8` `vl_c2` `fmark` `fence2` | -- | unchanged |

`ctrl_ex1_stall` is `ctrl_ex1_eu_full || ctrl_ex1_issue_stall || ctrl_ex1_internal_stall`
(`:706`), i.e. every reason EX1 cannot accept the next instruction.  Holding the PC counter on all
of them desynchronises it from the instructions that are actually flowing, and since the same
counter also feeds `iu_rtu_ex1_cur_pc`, `iu_lsu_ex1_cur_pc` and `iu_cp0_ex1_cur_pc`, `dr_2` -- the
one case that was fixed -- regresses to `000e`.  Reverted with the other four files.

**And the counter cannot be held correctly, because the information is not there.**  The 16-deep
`PC90` window (from the known-good binary `14245b06`, so this is the unpatched RTL) for `bdly_v`,
flags `{cmpl, splt, sel, cond, tarv, nechg, evld, ifuchg}`:

```
[0] pcg=0048 flags=10000000   cmpl=1 sel=0
[1] pcg=004c flags=10000000
[2] pcg=0050 flags=10000000
[3] pcg=0054 flags=10000000   <- counter is ON the branch (0x054), sel=0
[4..7] pcg=0058 flags=00000000
[8] pcg=0058 flags=10000000
[9..15] pcg=005c flags=00000000
   redirect cycle: pcg=005c sel=1 cond=1 tarv=1
```

`idu_iu_ex1_bju_sel` is low for **every** cycle of the window, including the cycle where the counter
stands on the branch, and rises only once the counter is two instructions past it.  So at the moment
the BJU judges the branch there is no register anywhere in the IU holding that branch's PC: the
counter has moved and the identification carries no PC (2cs: the IDU has no per-instruction PC
output).  That is why all three gates failed -- there is nothing to gate *to*.

Conclusion, and it redirects the work: **this cannot be fixed inside the BJU.**  The defect is that
the vector store's back-pressure holds the IDU's EX1 view while the front-end PC keeps advancing, so
the two describe different instructions.  Three ways out, in increasing cost:

1. do not block decode behind the vector store -- let the store drain (STB accept) without holding
   EX1, which removes the disagreement rather than compensating for it;
2. stall the front-end coherently with the IDU so both sides stop together;
3. carry the PC with the instruction: the I-Buf/IPack already knows the fetch PC of every packet, so
   pass it through the IDU to the BJU as the judged instruction's PC, making the counter irrelevant
   for the target calculation.

(1) is the same boundary the store ACCEPTED/DRAINED split in the audit list is about, so it is the
natural next target rather than a detour.

## Step 2cu: the scalar FP load/store question, answered by measurement

The audit list's P0 was that the shared LSU's ownership gate is `idu_vls_present = ag_func[11] |
ag_func[10]` (`aq_lsu_ag.v:1651`), i.e. FVLS **or** FFLS, and that `FUNC_FLD`/`FUNC_FSD`
(`aq_idu_cfig.h:513`) also carry bit 10 -- so a plain `fld`/`fsd` could be taken for a vector beat and
be made to wait for a `vlsu_beat_req` that never comes.  Reading the OR cannot settle it, so two
generators were added and the forms were run against both switch states.

`programs/mk_fpls.py` puts all four scalar FP memory forms in one program
(`fld`,`fld` -> `fadd.d` -> `fsd` -> `flw` -> `fsw`, then read the words back);
`programs/mk_fpmin.py` runs one form per program with the same prologue, so its single marker word
says whether the program got past that access.

### Each form alone completes, with the switch off and on

Signature word 0x3000 = what the read-back load found, word 0x3004 = `0x5a5a` when the end was
reached.  Switch off is binary `5fc24d86`, switch on `1bae8fd8` (which carries the gate at `1'b1`):

| program | forms exercised | switch off | switch on |
| --- | --- | --- | --- |
| `fpm_fld` | `fld` | `0000 0000 5a5a 0000` | `0000 0000 5a5a 0000` |
| `fpm_fsd` | `fld`,`fsd` | same | same |
| `fpm_flw` | `flw` | same | same |
| `fpm_fsw` | `flw`,`fsw` | same | same |
| `fpm_fadd` | `fld`,`fld`,`fadd.d` | same | same |
| `fpm_faddsd` | + `fsd` | same | same |
| `fpm_faddsw` | + `flw`,`fsw` | same | same |

So for these forms the gate does not mis-own a scalar FP access: the FP loads are satisfied, both FP
stores land, and the numbers are identical with the vector sequencer owning the EX1 slot and not.
That does not make the OR correct -- it is a coincidence of `ag_func[10]` being harmless only while
`vlsu_beat_req` is held low by something else -- but it does mean the P0 has no behavioural repro in
these forms, which is what the audit asked to establish before restructuring the gate.

### The four forms together do not complete, and that predates the gate

`mk_fpls.py` in its `fwd` mode stops retiring right after its `fsw`: the retired stream ends
`... 0x68 (209 cycles) 0x6c 0x70 0x74 (204 cycles)` and then nothing until the harness deadline.  The
same program hangs on the three earlier binaries as well --

| binary | what it is | `mk_fpls.py` result |
| --- | --- | --- |
| `8b51f66c` (`Vtb_base`) | before this line's RTL repair | `0000 0000 0000 0000` |
| `14245b06` (`Vtb_fix428`) | the 2ce repair | `0000 0000 0000 0000` |
| `fb6410e8` (`Vtb_fix459`) | the rejected stall gate | `0000 0000 0000 0000` |
| `5fc24d86` | current tree, switch **off** | `0000 0000 0000 0000` |
| `1bae8fd8` | current tree, switch **on** | `0000 0000 0000 0000` |

-- so it is not caused by the ownership gate, by this line's repairs, or by the switch.

The reduction was pushed as far as it goes without a fresh build, and the last step did not land:

| program | difference from `mk_fpls.py` | result |
| --- | --- | --- |
| `fpm_st5` | same six FP accesses, operand stores ordered `0x30,0x04,0x00,0x0c,0x08` | completes |
| `fpm_last30` | operand store to `0x30` moved to just before the fence | completes |
| `fpm_ordA` / `fpm_ordB` | both store orders, **no FP access at all** | complete |
| `fprb_0` / `0x20` / `0x100` | `fpm_faddsw` with only the read-back address moved | complete |
| `fpls1` (`sep1`) | `mk_fpls` with a single read-back of `0x2400` | hangs |
| `fpls_sep` (`sep`) | read-backs moved off the FP-written words | hangs |

Since store order alone, address alone and FP traffic alone all pass, the failure needs the
combination, and `mk_fpls.py` is the reproducer to start from.  What the stall *looks* like is the
store-drain boundary the audit list already has: the `fadd.d` in front of it waits 209 cycles and the
`fsw` behind it 204, i.e. two long waits each followed by recovery, and then one access that never
completes -- the shape of a buffer entry that is taken but never released.  It is filed here with the
programs rather than chased further, because a `fence` behind stores does not retire either (below)
and the two symptoms belong to the same boundary.

### Side result: a FENCE behind FP stores does not retire

An earlier cut of `mk_fpls.py` had a second `FENCE_IORW` after the `fsd`/`fsw` pair.  It never
retired: the stream stopped at the fence with the `fsw` retired.  A `FENCE_IORW` behind *integer*
stores in the same program does retire.  That is one more instance for the ordering item, and it is
why the committed generator carries no trailing fence.

## Step 2cv: the skew is not a constant -- it is two instructions in `bdly_v` and one in `dr_2`

DBG94 (committed with this step) prints, once per cycle from `bdly_v`'s block onward: the branch
unit's PC counter, the front-end PC, `iu_ifu_tar_pc`, the retire PC, the three terms of
`ctrl_ex1_stall`, `lsu_idu_full`, `idu_rvv_lsu_owns_ex1`, the AG's `vlsu_beat_req` / `vec_acc_vld` /
`ag_req_buffer_vld` / `ag_req_buffer_pop_vld` and `rvv_lsu_seq_busy`.

`mk_brdly.py 0 1` (`bdly_v`), unpatched RTL, window around the redirect:

```
ret=004c  pcg=0054  tar=0058     <- counter is +8 from the retiring instruction here...
ret=0054  pcg=0058  tar=005c
ret=0058  pcg=005c  tar=005e
ret=005c  pcg=005c  tar=0070     <- redirect cycle: tar = pcg + imm = 0x5c + 0x14
ret=0070  pcg=0070  tar=0072
```

`ctrl_ex1_stall`'s three terms are all 0 in this window and `lsu_idu_full` is 0 as well
(`owns=0 beat=0 acc=0 rb=0 seqb=0` throughout), so the stall that holds the IDU back here is not one
of the named ones -- the vector store of the prologue has already finished.  What the numbers do say
is the size of the error, and it is checkable against the program:

* the branch is at 0x04c with `imm = (FAIL - f1) * 4 = 0x14`, so the target is 0x060;
* the recorded `tar` is 0x070, i.e. 0x10 too far;
* the archived signature for this case is `0x3004 = 0x000c`, which is bits 4 and 8 -- the block ran
  its third and fourth head instructions, i.e. it was *entered* at 0x068, 8 bytes past 0x060.

Both descriptions agree once the counter's own offset is taken out: at the redirect the counter (and
therefore `tar`) is 8 bytes ahead of the instruction it is supposed to describe, and 8 bytes is also
exactly how far into the block the fetch actually started.  So the skew at that instant is **two
instructions**, while `dr_2`'s is **one** -- which is why `8049fda`'s fixed one-instruction
compensation repairs `dr_2` and cannot repair this one.

That is the closing measurement for the branch line: the error is not an offset, it is however long
the instruction's wait was, measured in instructions.  A fixed compensation is provably insufficient
and no BJU-side gate can recover it (2ct), so the repair has to be one of:

1. remove the wait (the store ACCEPTED / DRAINED split, so the IDU is not held while the front-end
   keeps counting), or
2. stop the front-end coherently with the IDU, or
3. carry each instruction's own fetch PC from the I-Buf/IPack through the IDU to the BJU, which makes
   the counter irrelevant for the target.

## Step 2cw: 2cu was measuring the harness, not the CPU -- and scalar FP memory does not work

Two corrections, one of them to my own Step 2cu.

### The "stall" in 2cu was a marker outside the harness's print window

The harness prints only words 0x3000 and 0x3004 (`ram0..ram7.mem[0x300]`).  `mk_fpls.py`'s end marker
was written to 0x300c, so it could never appear, and `0x3000` legitimately reads zero for the low word
of a 3.0 double -- which together looked exactly like a hang.  Moving *only* the last store from
`12(a2)` to `4(a2)` and changing nothing else turns the same program into a pass:

| program | one change | result |
| --- | --- | --- |
| `fpls1` | -- | `0000 0000 0000 0000` |
| `fp_sig4` | last store `0xc(a2)` -> `4(a2)` | **`0000 0000 5a5a 0000`** |
| `fp_lwt3` | read-back register `t0` -> `t3` | `0010 0000 0000 0000` |

and it reproduces on demand (two runs each, identical).  The same artifact explains why moving that
store to 0xc made even the one-form programs look like they hung (`fpn0_5_c`, `fpm_faddsw_c`,
`fpm_flw_c` all "hang" with offset 0xc and pass with 0x4).  The retired-stream evidence that seemed
to support the stall (`ret` frozen at 0x74 for 204 lines) was the DBG93 probe's own 500-line cap.

So: **the four-form program completes**, and the trailing `FENCE_IORW` behind the two FP stores
**retires** as well (`fpls_markfence`: marker present).  The 2cu claim that the fence behind FP stores
does not retire is withdrawn; the open `fence` item is only the vector one (`vl_d0`/`fence` = `0056`).

Two rules for this harness, now written down: every observable must land in bytes 0x3000..0x3007, and
any "nothing happened" result has to be re-checked by moving the marker before it is believed.

### What the programs actually show: scalar FP memory round trip fails

With markers inside the window, three programs isolate the FP paths.  All three complete (markers
present) with the switch **off**, i.e. none of this is the vector sequencer's doing:

| program | what it does | expected | measured |
| --- | --- | --- | --- |
| `fpd_ldfwd` | `3.5f` at 0x2430 by an integer store, `flw`, `fsw` it to 0x3000 | `0x40600000` | `0x00000000` |
| `fpd_ldslow` | same, with 20 instructions of delay before the `flw` | `0x40600000` | `0x00000000` |
| `fpd_stslow` | `fld`+`fadd.d`, `fsd` 2.0 to 0x2410, 20 instructions, integer load of 0x2414 | `0x40000000` | `0x00000000` |
| `fpls` (`val`) | `fld`,`fld`,`fadd.d`,`fsd` -> 3.0 at 0x2410, read back low/high | `0x00000000`/`0x40080000` | `0x00000000`/`0x00000000` |

The delay rules out "the store had not drained yet": with 20 instructions in between, an FP store
still leaves nothing in memory, and an FP load still reads zero even though the operand reached
memory through an integer store and a fence.

`mk_fpreg.py` moves the constant through the FP register file instead of memory:
`li t1,0x40600000` -> `fmv.w.x f3,t1` -> then either `fsw f3,0(a2)` + `fmv.x.w t3,f3` -> `sw t3,4(a2)`
(`mem` mode) or only `fmv.x.w t3,f3` -> `sw t3,0(a2)` (`reg` mode).  Measured:

| mode | word 0x3000 | word 0x3004 |
| --- | --- | --- |
| `reg` (no FP memory access) | `0x40600000` | `0x00005a5a` |
| `mem` | `0x00000000` | `0x40600000` |

So the FP register file holds the constant and `fmv.w.x` / `fmv.x.w` move it both ways correctly, in
the right byte order; the `fsw` of that very register writes **nothing**.  The failure is therefore in
the FP memory data path only, and the two directions fail differently: stores put nothing in memory,
loads bring nothing back.

### Why: the FP register file is only wired to the VPU

`vidu/rtl/aq_vidu_top.v` takes its FP operand data out to the VPU and its FP writeback from it
(`vidu_vpu_vid_fp_inst_srcf0_data`..., `vpu_vidu_fp_wb_data`, `aq_core.v:1180-1244`, `:1587-1601`),
and there is no LSU <-> FP register-file port anywhere: `grep vidu_lsu\|lsu_vidu` finds nothing in
`aq_lsu_top.v` or in `aq_core.v`.  A scalar `fld`/`fsd` is issued to the ordinary LSU slot, whose data
ports belong to the integer register file, and nothing carries the value across to the FP registers.
That is a missing path, not a broken handshake: there is no signal to fix and no beat ordering that
would help, which is also why no switch state changes the result.

Reproducer set committed with this step: `programs/mk_fpls.py` (rewritten: `val`/`mark`, optional
trailing fence), `programs/mk_fpmin.py` (one form per program, plus the `nst`/`fpord`/`nst0` count and
order sweeps), `programs/mk_fpd.py`, `programs/mk_fpreg.py`.

### The ownership gate itself is already `vlsu_owns_ex1`, not `FVLS | FFLS`

The P0's premise was that `aq_lsu_ag.v` gates the access on `ag_func[11] | ag_func[10]`.  In this tree
it does not: `vector_beat_only = vec_acc_vld && !vec_acc_scalar_now || vlsu_vs_start ||
vlsu_owns_ex1` (`:1754-1756`), where `vlsu_owns_ex1` is the core's own "EX1 holds a vector access"
answer (`rvv_mem_via_lsu && the slot holds a vector access`), and the port comment at `:217-223`
records exactly the failure mode the audit described -- scalar FLD/FSD/FLW/FSW sharing bit 10 and
being held for a `vlsu_beat_req` that never came.  So that repair is already in, and it is consistent
with the A/B in 2cu: the scalar FP forms behave identically with the switch on and off.

Which leaves the FP memory path itself as the open defect, not its ownership.

## Step 2cx: the DC's float path is complete -- the data mover behind it is not

Following 2cw's finding (FP memory round trip fails both directions, FP register file fine) into the
LSU shows the DC side is not the missing part:

| where | what |
| --- | --- |
| `aq_lsu_dc.v:1477` | `ag_vfls = ag_ptw_func[FVLS] | ag_ptw_func[FFLS]` -- scalar float loads and stores *are* marked vfls, so the bit-10 collision works in the DC's favour |
| `:1516` | `dc_vfls = dc_vls | dc_fls` |
| `:1662` | `lsu_vlsu_dc_fld_req = dc_inst_vld & dc_fls & dc_ld_inst` -- the float-load request to the mover exists |
| `:1559` | `vlsu_create_wdata_en = dc_stage_vld & dc_vfls & ...` -- store data is fetched from the mover |
| `:1642` | `dc_data_grant = dc_stage_vld & dc_st_inst & dc_vfls & ...` |
| `:2261` | `data_vld = dc_ld_data_vld & !dc_vfls & ...` -- and the integer write-back path deliberately excludes vfls |

So a scalar `fld` result is not written to the integer register file, by design: it is supposed to
leave through `lsu_vlsu_data`/`data_grant` and be written into the FP register file by the mover on the
other side.  That mover is the VPU: `vlsu_lsu_wdata = rvv_mem_via_lsu ? rvv_seq_st_wdata :
vpu_vlsu_wdata` (`aq_core.v:2824`), the VPU living in `gen_rtl/vdsp/rtl/aq_vpu_top.v` with the vlsu
handshake on its ports (`:31`, `:74`, `:80`), and the VIDU's FP register file talking only to that VPU
(`vpu_vidu_fp_wb_data`, `vidu_vpu_vid_fp_inst_srcf*_data`).

Which gives two possibilities, and they are distinguishable:

1. the VPU still serves float accesses and something else blocks them;
2. the VPU is inert in this fork -- it is the 0.7.1 vector engine that the R2b sequencer replaced, and
   the vector tests already show it does nothing: on this tree's switch-off build `vl_d0` reads
   `0000 0000 0000 0000` where the switch-on build reads `0056 0000 0000 0000`, i.e. no vector access
   completes with the VPU as the mover.

The measurements in 2cw lean to (2): with the switch on, the R2b sequencer accepts only
`idu_rvv_lsu_owns_ex1` accesses, so a scalar float access is owned by nobody; with it off, the VPU is
the owner but does not serve.  Either way the answer for F/D is the same, and it is not a handshake to
debug but a mover to provide.

### What that means for the target

Scalar FP load/store cannot pass until something moves data between memory and the FP register file.
Two ways, and they should be decided explicitly rather than discovered later:

* extend the R2b sequencer to `FFLS` as well: one element of SEW 32/64, `nf=0`, reading and writing
  the FP register file through the port the vidu already exposes, on the same beat handshake that now
  serves vector.  This is the option that keeps one mover in the design.
* or restore a working VPU-side client for float accesses.

Next measurement, before either: DBG95 on `dc_vfls`, `lsu_vlsu_dc_fld_req`, `dc_data_grant`,
`vlsu_buf_stall` and `vlsu_lsu_wdata` through one `fsw`, which settles (1) against (2) directly -- if
the grant rises and the wdata stays zero the VPU is the gap; if the grant never rises, the DC never
asks because it does not believe the access is vfls.

## Step 2cy: two probe attempts on the float path, both with the wrong gate

DBG95 was meant to settle 2cx's question -- does the DC ask the mover for a scalar float store, and
does store data come back -- and it did not, twice, for reasons worth writing down before a third try.

**First cut, gated on `dc_vfls`.**  It printed every cycle of the run, from the first instruction on,
with `vfls=1 fls=1 st=1 svld=0` and a `func` field that changed per cycle while `0x70c`, `0x60401`,
`0x0030a`, `0x00302`, `0x02021`, `0x00000` came and went.  Those signals follow the pipeline's
function field, so they are not stage-qualified: out of context `dc_vfls` says nothing.  Measured on
the `fpreg` program: 71 lines, none of them during a valid stage.

**Second cut, gated on `dc_inst_vld && ag_vfls`.**  Zero lines over the whole program.  That is not
evidence either: `ag_vfls` is a combinational function of the AG's pipe (`ag_ptw_func[FVLS] |
ag_ptw_func[FFLS]`, `aq_lsu_dc.v:1477`) while `dc_inst_vld` is the DC's own stage signal, and the DC's
instruction-valid input from the AG is `ag_dc_inst_vld` / `ag_dc_inst_vld_dp` / `ag_dc_inst_vld_gate`
(`aq_lsu_dc.v:325-327`), not `dc_inst_vld`.  Requiring an AG pipe value and a DC stage signal in the
same cycle is asking for an intersection that may not exist.

Both probes are removed rather than committed, so the tree does not carry a gate that will read as
"no float access ever reaches the DC" to the next person.

### The third attempt should split the two sides

The AG and the DC are on opposite sides of a stage boundary, so the probe has to be two probes:

* **AG side**, gated on `ag_dc_inst_vld_dp || ag_dc_inst_vld`, printing `ag_pipe_func`,
  `vector_beat_only`, `vec_acc_vld`, `vec_acc_scalar_now`, `ag_req_buffer_vld` and `vlsu_beat_req`.
  That answers "is the float access issued at all, and is it held for a beat request it will never
  get" -- the 2cq..2ct question, but for FFLS instead of FVLS.
* **DC side**, gated on `ag_dc_inst_vld`, printing `dc_fls`, `dc_st_inst`, `dc_data_grant`,
  `lsu_vlsu_dc_fld_req`, `vlsu_buf_stall` and `vlsu_lsu_wdata`.  That answers "did the DC ask the
  mover, and did anything come back".

Only the second probe can distinguish 2cx's cases (1) and (2).  The architecture evidence in 2cx
stands on its own meanwhile: the DC's float path is complete and the integer write-back path excludes
vfls on purpose, so a scalar `fld` has nowhere to put its data until a mover exists.

## Step 2cz: retraction -- my generators encoded the FP stores as integer stores

Every FP-store result in 2cu, 2cw and 2cx is void: `mk_fpls.py`, `mk_fpmin.py`, `mk_fpd.py` and
`mk_fpreg.py` built `fsw`/`fsd` with opcode `0x23` (STORE) instead of `0x27` (STORE-FP), so each of
them was an integer `sw`/`sd` of whatever integer register carries the same number.  The FP loads were
encoded correctly (`0x07`), which is why their data looked fine while the "stores" wrote zeros.

The measurement that caught it: DBG98 prints `idu_lsu_ex1_func` for every access, and a program whose
only memory access is `fsw f3,0(a2)` reported **`func=0x309` = `FUNC_SW`**.  `aq_idu_id_decd.v:1640`
decodes `fsw` to `FUNC_FSW` = `0x709`, so the decode was right and the *instruction* was wrong: bit 10
(`0x400`) is exactly the FFLD/FFLS flag, and `0x309` has it clear.

After fixing the opcode the same probe reports, for one program (`mk_fpmin.py fsw`, operands by
integer stores, then `flw` and `fsw`):

```
n=1..3  func=00309  sw        (operand stores)
n=4     func=00708  FUNC_FLW  <- the float load, decoded as a float load
n=5     func=00709  FUNC_FSW  <- the float store, decoded as a float store
n=6     func=0030a  lw
n=7     func=00309  sw
```

So the IDU decodes both directions correctly, `EU_FLSU_SEL == EU_LSU_SEL == 5` routes them into the
LSU slot as the AG's `vlsu_owns_ex1` port comment describes, and 2cx's "the FP register file only
talks to the VPU, so a mover is missing" is **withdrawn**: nothing of the sort is needed to explain
what I measured, because I never measured a real `fsd`.

### What the corrected programs actually say

| program | content | result |
| --- | --- | --- |
| `g_fld` | `fld` | completes |
| `g_flw` | `flw` | completes |
| `g_fadd` | `fld`,`fld`,`fadd.d` | completes |
| `g_faddsd` | the above + `fsd` | completes |
| `g_mem` (`mk_fpreg.py mem`) | `fmv.w.x f3,t1` -> `fsw f3,0(a2)` -> `fmv.x.w` | 0x3000 = 0x3004 = **0x40600000**, i.e. the FP store wrote the right value |
| `g_fsd` | `fld` then `fsd` | stalls |
| `g_fsw` | `flw` then `fsw` | stalls |
| `h_dep` | `fld f0,0(a0)` then `fsd f0,0x10(a0)` back to back | stalls |
| `h_slow` | the same with 20 instructions between them | **completes**, marker present |

So scalar FP memory is not missing: both directions work.  What fails is one specific hazard -- a
`fsd`/`fsw` that uses the value of the `fld`/`flw` immediately in front of it never completes, and the
same pair with a twenty-instruction gap is fine.  `g_addsd` completing is the control that says it is
about the *dependency*, not about FP stores in general.

### The DC's view of the stall

DBG96/97/98 (now committed) on `g_fsw` show the stall with `dc_stage_vld=1`, `dc_st_inst=0`,
`dc_vls=0`, `dc_vfls=0`, `dc_ld_data_vld=0`, no `dc_data_grant` and no `vlsu_buf_stall`, held for the
rest of the run while the retire PC stays at 0x54.  A valid access that is neither a store nor a vls
access is a **load** whose data never arrives -- which fits the hazard above: the load behind the
float store is not forwarded, and the store it waits on does not finish.  `aq_lsu_dc.v:1630` says the
store-to-load forwarding path is disabled for vfls (`dc_fwd_lsu = da_xx_fwd_vld & !dc_vfls & ...`), so
the next probe should follow that: for `h_dep`, does the `fsd` create a STB entry, and does it ever
retire from it.

Next steps for this item, replacing 2cx's: (1) does the float store's STB entry drain; (2) is the
consumer of the FP value the store waits for the FP register file or the load; (3) only then decide
whether `dc_fwd_lsu` should include vfls.

## Step 2da: the store-data port was keyed on the mode, not on ownership -- fixed

With the FP encodings corrected (2cz) the switch comparison finally stands up, and it shows a real
regression that 2cu could not see because its stores were integer stores:

| program | switch off | switch on (before the fix) |
| --- | --- | --- |
| `g_fld`, `g_flw`, `g_fadd` | complete | complete |
| `g_mem` (`fmv.w.x` -> `fsw`) | 0x3000 = 0x3004 = `0x40600000` | **stalls** |
| `h_slow` (delayed `fld`,`fsd`) | completes | **stalls** |
| `g_faddsd` | completes | **stalls** |
| `g_fsd`, `g_fsw`, `g_faddsw`, `h_dep` | stall | stall |

So a real `fsd` was fine with the vector sequencer out of the way and broken with it in, while the
dependent-store stall is switch-independent and belongs to a different item.

The cause is one mux in `aq_core.v`: the LSU's store-data source was chosen by the *mode*,

```
assign vlsu_lsu_data_vld = rvv_mem_via_lsu ? rvv_seq_st_vld   : vpu_vlsu_data_vld;
assign vlsu_lsu_wdata    = rvv_mem_via_lsu ? rvv_seq_st_wdata : vpu_vlsu_wdata;
```

and the port's other user is the *scalar float store*: a real `fsd` decodes to `FUNC_FSD`
(`idu_lsu_ex1_func = 0x709` measured for `fsw`), so `dc_vfls` is 1 and the DC takes its store data from
`vlsu_lsu_*` (`vlsu_create_wdata_en`, `dc_data_grant`).  With the switch on that source was the
sequencer's, which is not serving this access, so the data never arrived and the store never retired --
the same `vlsu_lsu_src2_reg` / `_depd` problem too, since the VPU-side source read is replaced as well.

The fix keys those five muxes on ownership rather than on the mode:

```
wire rvv_owns_lsu_wdata = rvv_mem_via_lsu & (idu_rvv_lsu_owns_ex1 | rvv_lsu_seq_busy);
```

`idu_rvv_lsu_owns_ex1` is the IDU's own "EX1 holds a vector access" (the same signal the AG's
`vlsu_owns_ex1` port already uses for the request side), and `rvv_lsu_seq_busy` keeps the sequencer's
data source for the rest of a walk, after EX1 has moved on.

### Verified

Switch on, binary `bd1fd97f`:

| program | before | after |
| --- | --- | --- |
| `g_mem` | stalls | 0x3000 = 0x3004 = `0x40600000` |
| `h_slow` | stalls | completes |
| `g_faddsd` | stalls | completes |
| `g_fld`, `g_flw`, `g_fadd` | complete | complete |
| `g_fsd`, `g_fsw`, `g_faddsw`, `h_dep` | stall | stall (switch-independent item) |

and the eighteen-case set is unmoved: `dr_2` `0010`, `brskip` `0bad`, `br2` `0056`, `v8b` `5a5a`, `r2`
`5a5a`/`0222`, `r2t` `5a5a`, `vl_d0` `0056`, `gap` `5a5a`, `fgap` `0056`, `fmark` `0bad`, `fence`
`0056`, `fence2` `5a5a`, `branch` `5a5a`, `dr_cd_ld` `0010`, `dr_novec` `0010`, `dr_st` `0000`,
`vl_all8`/`vl_c2` `0000` -- identical to the `1bae8fd8` baseline from 2cw.

### What is left on this item

The dependent-store stall (`h_dep`: `fld` then `fsd` of the same register back to back; `g_fsd`,
`g_fsw`, `g_faddsw`) happens with the switch off as well, so it is not the sequencer.  The DC's view in
2cz -- a valid stage with `st=0`, `vls=0`, `vfls=0` and no data -- says the next access behind it is a
load that never receives its data, and `dc_fwd_lsu = da_xx_fwd_vld & !dc_vfls & ...`
(`aq_lsu_dc.v:1630`) excludes float accesses from store-to-load forwarding.  That line, and whether a
float store's STB entry drains at all, is the next question.

## Step 2db: the dependent float store stalls with the DC waiting on the mover, not on its own decode

`h_dep` (`fld f0,0(a0)` then `fsd f0,0x10(a0)` back to back) still hangs after 2da, and so does
`h2_noload`, which is the same pair with **no load after it** -- so it is the float store itself that
never retires, not a following access.  `h_slow` (the same pair with twenty instructions in between)
completes, so it is specifically the dependence on the load in front of it.

DBG99 (committed) prints, gated on the DC's `ag_dc_inst_vld`, the store's data handshake.  For
`h2_noload`, in the cycle that holds the float store:

```
W99 ret=0030 | st=0 vfls=1 depd=0 grant=0 | dvld=0 wd=0 sreg=00 | vpudvld=0 vpuwd=0 vpudepd=1 vpusrc=00
```

* `vfls=1` -- the access is recognised as a float access;
* `st=0` -- and yet the DC does not classify it as a store.  `dc_st_inst = !dc_func[3] & dc_func[0]`
  (`aq_lsu_dc.v:1519`), and the float function codes (`FUNC_FLD/FLW/FSD/FSW` = `0x70c/0x708/0x70d/0x709`)
  all have bit 3 set, so this answers 0 for every scalar float access;
* `grant=0`, `dvld=0`, `wd=0` -- the mover is never asked for the value and never presents it;
* `vpudepd=1` -- the VPU side does flag a source dependency on that register.

The obvious candidate -- add the float-store term to `dc_st_inst` (the direction of a float access is
`func[0]` itself, so `| (dc_fls & dc_func[0])` is enough and touches no vector access) -- was built and
measured (`8ae193a7`) and **changed nothing**: `h2_noload`, `h_dep`, `g_fsd`, `g_fsw`, `g_faddsw` still
stall, `h_slow`, `g_fld`, `g_flw`, `g_fadd`, `g_faddsd`, `g_mem` unchanged.  It is reverted, per the
rule that no unproven change goes into the tree.  What it does say is that the classification is not the
blocker: something upstream never lets the store get far enough for that bit to matter.

So the next target is the VPU side of the port.  `vpu_vlsu_src2_depd=1` with `vpu_vlsu_data_vld`
staying 0 for the whole stall means the mover is aware of the dependency and never answers it; the
question to answer next is whether it is ever *asked* (a read of the FP register file issued at a moment
when the `fld` in front has not written back, with no retry), which is a probe on the VPU's FP source
read / `vidu_vpu_vid_fp_inst_srcf*` handshake rather than on the LSU.

## Step 2dc: the stuck access is the float *load*, and the mover never starts a segment

DBGA (committed) adds the mover's side to DBG99: the VLSU store-segment FSM
(`x_aq_vpu_top.x_aq_vlsu_top.x_aq_vlsu_lsu_if.sseg_cur_state`), the DC's
`lsu_vlsu_dc_fld_req` / `dc_data_grant`, and the data port.  For `h2_noload`
(`fld f0,0(a0)` then `fsd f0,0x10(a0)`, nothing after):

```
n=1  ret=0028 | vfls=0 st=1 | sseg=0 | dvl=0 depd=1     <- integer store
n=2  ret=002c | vfls=0 st=1 | sseg=0 | dvl=0 depd=1     <- integer store
n=3  ret=0030 | vfls=1 st=0 | sseg=0 | dvl=0 depd=1     <- the stuck access
n=4  ret=0040 | vfls=0 st=1 | sseg=0 | dvl=0 depd=1     <- marker store, much later
```

which corrects 2db: `vfls=1` with `st=0` is a **float load**, not the store.  So the access held in
the DC for the whole stall is the `fld`, its `dc_ld_data_vld` never rises, `lsu_vlsu_dc_fld_req` is 0
(the DC is not asking for it), and the mover's segment FSM stays in state 0 (idle) throughout.  The
store behind it therefore never gets its turn.

Note that `g_fld` (a `fld` with no dependent store behind it) completes, and `h_slow` (`fld`, twenty
instructions, `fsd`) completes.  What does not complete is a float load with a float store of the same
register immediately behind it.  Both go through the one FLSU/LSU slot (`EU_FLSU_SEL == EU_LSU_SEL`),
so the shape of the failure is a deadlock in that slot: the store cannot be issued until the load's
value is in the FP register file, and the load's data never arrives while the store is in the pipe.

Also worth recording: `dc_data_grant` and `lsu_vlsu_dc_fld_req` are 0 even for the *integer* stores in
this window, and `sseg` is 0 throughout, so those two signals are not the ones the scalar float path
would light up; a float load's data delivery must be visible somewhere else (`lsu_vlsu_data`,
`vlsu_dtu_*`) and that is where the next probe belongs.

Next steps, in order:

1. follows the load's data: `lsu_vlsu_data_vld` / `vlsu_dtu_data_vld` / `vidu_vpu_fp_wb_data` in the
   same window, to see whether the data is produced at all or produced and dropped;
2. only then look at the slot: does the dependent float store hold the FLSU slot in a way that blocks
   the load's writeback (the deadlock hypothesis above);
3. `dc_fwd_lsu` (`aq_lsu_dc.v:1630`) excluding vfls is still on the list, but it is about a later
   *load* behind a float store, which this program does not have.

## Step 2dd: the working and the failing float pair, side by side

DBGB (committed) prints the DA-stage data hand-off (`lsu_vlsu_data_vld`, `lsu_vlsu_data`) next to what
the mover does with it (`vlsu_dtu_data_vld`, `_gate`) and the segment FSM.  Two runs on the same build
(`2b06b861`), the load-only program and the pair that hangs:

`g_fld` -- `fld f0,0(a0)` from a double of 1.0, nothing dependent behind it, **completes**:

```
n=5  ret=0048 | dvld=0 data=0                  | vfls=1 st=0 | dtu=0 dtu_g=0 | sseg=0
n=6  ret=004c | dvld=1 data=3ff0000000000000   | vfls=0 st=0 | dtu=0 dtu_g=0 | sseg=0
```

`h2_noload` -- `fld f0,0(a0)` (memory is zero there) then `fsd f0,0x10(a0)`, **hangs**:

```
n=3  ret=0030 | dvld=0 data=0                  | vfls=1 st=0 | dtu=0 dtu_g=0 | sseg=0
n=4  ret=0034 | dvld=1 data=0000000000000000   | vfls=1 st=1 | dtu=0 dtu_g=0 | sseg=0
n=5  ret=0040 | dvld=0 data=0                  | vfls=0 st=1 | dtu=0 dtu_g=0 | sseg=0   ... 2.3us later
```

What this settles and what it does not:

* the load's data *is* presented in both cases (`dvld=1`), with the value the memory holds (`1.0` in
  one, `0` in the other because that program never writes 0x2400), so the load itself is not starved;
* `vlsu_dtu_data_vld` and its gate are 0 in **every** cycle of both runs, so the FP register-file
  write-back does not go through that signal -- it has to be `vpu_vidu_fp_wb_data` or the vidu's own
  write port, which is where the next probe goes;
* in the failing program a float store is in the DC (`vfls=1 st=1` at `ret=0034`), and after that the
  pipeline freezes for about 2300 cycles before the next retire -- so the store is the access that
  never gets through, and 2db's reading of the stuck access is right for that cycle even though 2dc
  found the load holding the stage just before it;
* `sseg` is 0 throughout in both, so the VLSU store-segment FSM never even starts for a scalar float
  store: the mover's store side is not entered at all.

So the remaining question is narrow: for a scalar float store, who is supposed to read the FP register
file and present the value, and does anything ever ask?  `vpu_vlsu_src2_depd` says 1 for the whole
window while `vpu_vlsu_data_vld` stays 0, which is consistent with "the read is never issued", not with
"issued and lost".  Next probe: `vpu_vidu_fp_wb_data`, the vidu FP read port and the VPU's srcf2
handshake (`vidu_vpu_vid_fp_inst_srcf2_data`) through the store, alongside `vlsu_lsu_data_vld`'s
consumer.

## Step 2de: F0 -- the FSD delayed-source exemption was the whole hang (fixed)

Two corrections to my own reading, then the fix.

* `sseg=0` is **normal** for a scalar float store.  `sseg_start_type = !lsu_dc_nf[2] && |lsu_dc_nf[1:0]`
  and `sseg_merge_start = lsu_dc_create && lsu_dc_sseg_first && sseg_start_type`
  (`aq_vlsu_lsu_if.v:657-661`): that FSM serves segmented *vector* accesses only, so 2dd's "the mover's
  store side is never entered" was reading a signal that is not on this path at all.
* The remaining defect was not a missing mover but an issue rule: `ctrl_dis_srcf2_raw_except` in
  `aq_vidu_vid_ctrl_fp.v` exempted an FP *store* from the srcv2 RAW stall --
  `|| dp_ctrl_dis_fp_inst_store && !(...VLSU && CNT==1b1)` -- so an `fsd` was allowed to issue while
  its producer's value was still not in the FP register file, on the assumption that something forwards
  it into the store data.  Nothing does on this path, so the store waited for data that no unit was
  going to send.

F0 disables that second exception (the forward-port exception above it is untouched), so the store
waits for its source instead of issuing early.

### Measured, both switch states

| program | before F0 | after F0, switch on (`73224788`) | after F0, switch off (`4d81d26a`) |
| --- | --- | --- | --- |
| `h_dep` (`fld` then dependent `fsd`) | stalls | `5a5a` marker, completes | completes |
| `h2_noload` (same, nothing after) | stalls | completes | completes |
| `g_fsd`, `g_fsw`, `g_faddsw` | stall | complete | complete |
| `h_slow`, `g_fld`, `g_flw`, `g_fadd`, `g_faddsd` | complete | complete | complete |
| `g_mem` (`fmv.w.x` -> `fsw`) | `0x40600000` both words | unchanged | unchanged |

and the eighteen-case set is unmoved with the switch on (`73224788`): `dr_2` `0010`, `brskip` `0bad`,
`br2` `0056`, `v8b` `5a5a`, `r2` `5a5a`/`0222`, `r2t` `5a5a`, `vl_d0` `0056`, `gap` `5a5a`, `fgap`
`0056`, `fmark` `0bad`, `fence` `0056`, `fence2` `5a5a`, `branch` `5a5a`, `dr_cd_ld` `0010`,
`dr_novec` `0010`, `dr_st` `0000`, `vl_all8`/`vl_c2` `0000`.  With the switch off the integer cases are
also unchanged (`br2` `0056`, `gap` `5a5a`, `branch` `5a5a`, `dr_novec` `0010`).

So scalar FP load *and* store now work in both configurations, including the back-to-back RAW case, and
`ld`/`sd`-class integer traffic is untouched.

### The agreed direction for the rest of the FP item

Standalone **Scalar FP LSU adapter**: reuse the shared LSU's transaction interface (address, cache,
memory request) while reading and writing the existing VIDU FPR.  The RVV sequencer stays independent
and the legacy 0.7.1 VPU/VLSU is not restored.  Staged plan, as agreed:

| step | file | change |
| --- | --- | --- |
| F0 | `aq_vidu_vid_ctrl_fp.v` | disable the FSD delayed-source RAW exemption -- **done, verified above** |
| F1 | `aq_core.v` | restore scalar FP forwarding/stall ownership at the LSU interface |
| F2 | `aq_vidu_vid_dp_fp.v` | export explicit FP-store operand valid/data/ready |
| F3 | new `aq_fp_lsu_adapter.v` | single-outstanding FP store data buffer |
| F4 | `aq_lsu_dc.v` | accept store data by transaction owner |
| F5 | FP writeback arbiter | migrate the FLD/FLW response, keep the WBT contract |
| F6 | RF backend | allow legacy FPR / future Unified Math RF to swap behind one interface |
| F7 | legacy VLSU | delete the VTB/SSEG resources no longer used |

F0/F1 are the cheap ones and F0 is now done.  Regression list to grow alongside (all under both
`rvv_mem_via_lsu` settings): `fld`->`fsd`, `flw`->`fsw` (32-bit moves and NaN-boxing), `fmv.d.x`->
`fsd`, `fadd.d`->`fsd`, `fmadd.d`->`fsd`, `fld`->`fadd.d`, `fld f0`->`fsd f0` (f0 is not a zero
register), two writes to one FPR then `fsd`, `vse`->`fld`->`fsd`->`vle` (scalar/vector ownership),
FP store page fault, flush during `FLD`, and FS=Off taking an illegal instruction.

## 2df. FP regression list, first batch: five of the six sequences pass identically under both settings

`gen_rtl/rvv/regress/programs/mk_fpseq.py` builds one program per sequence.  Every program writes its
own operands with integer stores, runs the sequence, copies the two words at `0x2410` into the
signature (`0x3000` = the word at `0x2414`, `0x3004` = the word at `0x2410`), and parks in `jal x0, 0`.
Each program is run against the F0 build in both ownership modes: `4d81d26a` is `rvv_mem_via_lsu = 0`,
`73224788` (`Vtb_fixF0`) is `1`.

| case | sequence | expected `0x3000` / `0x3004` | off `4d81d26a` | on `73224788` |
| --- | --- | --- | --- | --- |
| `flwfsw` | `flw f3` of `3.5f` then `fsd f3` | `ffffffff` / `40600000` | same | same |
| `fmvdx` | `fmv.d.x f4, t1` (`0x12345678`) then `fsd f4` | `00000000` / `12345678` | same | same |
| `fadd` | `fld`, `fadd.d`, `fsd` | `40000000` / `00000000` | same | same |
| `f0case` | `fld f0` then `fsd f0` | `3ff00000` / `00000000` | same | same |
| `twowrites` | `fld f0` from `0x2400` (1.0), `fld f0` from `0x2408` (2.0), `fsd f0` | `40000000` / `00000000` | same | same |
| `fmadd` | `fld`, `fld`, `fmadd.d` (1.0*2.0+1.0), `fsd` | `40080000` / `00000000` | same | same |
| `fmadd2` | the same with `deadbeef`/`cafebabe` seeded at `0x2410` first | `40080000` / `00000000` | same | same |
| `fsw32` | `flw` of `3.5f` then `fsw` | `00000000` / `40600000` | same | same |

The fifth row reads `0x3000 = 0x40000000`, which is the high word of `2.0` and not the `3ff00000`
of `1.0`: the later producer wins, so the second `fld` is not lost behind the first.  `fmadd2`
seeds `0x2410` with `deadbeef`/`cafebabe` first, so it also proves that the double store writes
both halves and not just the word its upper lane happens to touch.  `fsw32` is the 32-bit case:
`fsw` of a `flw` value leaves `0x2414` untouched and writes exactly `40600000` into `0x2410`.  The first row is the NaN-boxing
check: `flw` of `3.5f` stores `ffffffff_40600000`, so the upper 32 bits are all ones and not the
stale low half that sat at `0x2434`.  `f0case` rules out any confusion of `f0` with a zero register:
`fsd f0` after `fld f0` writes `1.0`, not zero.

Together with the F0 result (`cec151b`: the 18-case integer baseline plus `g_fld`/`g_fsd`/`g_flw`/
`g_fsw`/`g_fadd*` are unchanged under both settings) these eight close the "scalar FP load/store
must not regress" item of the P0 list, and the switch makes no difference to any of them.

One false alarm is worth recording: the first `fmadd` run read `40000000` in the low word of
`0x2410`, which looked like a store that had written the wrong half.  The cause was the program:
it stored `0x40000000` into both halves of `0x2408`, so the `fld` fed `2.0000000596` into the
`fmadd` and the result was not exactly `3.0`.  With the low half cleared the same program gives
`40080000` / `00000000`.  Programs that seed doubles have to clear both halves.

## 2dg. A negative result: this harness cannot observe an exception, so the illegal-instruction cases stay unproven

The same skeleton (`skeleton()` in `mk_fpseq.py`) was reused to look at the trap path.  It sets
`mtvec` to a handler that stores `mcause` into `0x3000` and `mepc` into `0x3004`, and the fall-through
path stores `0xbad0` into `0x3000` instead, so "trapped" and "did not trap" can never be confused.

| case | body | off | on |
| --- | --- | --- | --- |
| `fsonly` | FS=3, `fld`/`fadd.d`/`fsd` | `bad0` / `40000000` | same |
| `fsoffint` | FS=Off, integer work only | `bad0` / `00000000` | same |
| `fstap` | FS=Off, `fld`/`fadd.d`/`fsd` | `0000` / `00000000` | same |
| `rmbad` | FS=3, `fadd.d` with the reserved rounding mode `101` | `0000` / `00000000` | same |
| `trapok` | FS=3, `csrr t0, 0xfff` (unimplemented CSR) | `bad0` / `00000000` | same |
| `zerobad` | FS=3, the all-zero instruction | `0000` / `00000000` | same |

`fsonly` and `fsoffint` show the skeleton itself is sound: with FS=3 the FP sequence runs and leaves
`2.0` behind, and with FS=Off purely integer work still reaches the fall-through store.  The three
rows that read `0` are therefore not "the program did the wrong thing", they are "nothing after the
faulting instruction was ever written".

But the all-zero instruction is certainly illegal, and it also reads `0`: no handler ran.  So this
testbench never delivers an exception to software, and the `fstap`/`rmbad`/`trapok` rows say nothing
about the RTL.  They are recorded as *not observable here*, not as failures.

The static plumbing does exist and was checked instead: `idu/rtl/aq_idu_id_decd.v:940` sets
`fp_fs_illegal = (cp0_idu_fs[1:0] == 2'b00)`, `:943-949` fold it together with the reserved rounding
modes into `decd_fp_illegal`, and `:956-965` include `decd_fp_illegal && decd_sel[2]` in
`x_decd_illegal`, which `:357` writes into `decd_dp_inst_data[IDU_ILLEGAL]`.  So the decode-side rule
that FS=Off is illegal is present; what is missing is a way to observe the resulting trap at runtime.
Any future trap work (including the `vsetvli rd != x0` and `mtval`/`vstart` items) needs either a
tb-side probe on the trap signals or a handler-visible harness first, otherwise it will keep
producing this same uninformative `0`.

## 2dh. The scalar/vector ownership mix works: a vector store, a scalar float load, a scalar float store and a vector load in one program

`mk_fpseq.py` also builds the mix family (`mixv`, `mixl`, `mix`, plus the bring-up shapes `mixbase`,
`mixbasealu`, `mix2400`) so the scalar FP path and the vector path can be exercised on the same bytes.
Every one of them carries a `0xbad` marker in `0x3000` when the program reaches its end, so a missing
marker means the sequence never finished.

Switch on (`73224788`):

| case | sequence | `0x3000` / `0x3004` expected | got |
| --- | --- | --- | --- |
| `mixbase` | `vle8` 0x1000 -> `vse8` 0x2000 (the bring-up shape) | `0bad` / `04030201` | `0bad` / `04030201` |
| `mixbasealu` | the same with `vadd.vi` between them | `0bad` / `05040302` | `0bad` / `05040302` |
| `mix2400` | the same copy inside the 0x2400 region | `0bad` / `04030201` | `0bad` / `04030201` |
| `mixv` | `vle8` 0x2400 -> `vse8` 0x2408, then `lb` of the store's target | `0bad` / `00000015` | `0bad` / `00000015` |
| `mixl` | the same through `vadd.vi v8, v8, 1` | `0bad` / `00000016` | `0bad` / `00000016` |
| `mix` | `vse8` -> `fld` -> `fsd` -> `vle8` -> `vse8`, all on the same bytes | `15151515` / `15151515` | `15151515` / `15151515` |

`mix` is the case the P0 list asked for: the vector store's bytes are read by a scalar float load, the
scalar float store's bytes are read back by a vector load, and both halves of the doubleword agree with
the seed.  So on the shared-LSU path a scalar FP access and a vector access can be interleaved through
memory without losing either side, at least for aligned `e8` traffic of one beat.

Switch off (`4d81d26a`) every one of these reads `0000` / `00000000`, including the `0xbad` marker:
with `rvv_mem_via_lsu = 0` the first vector memory instruction never retires, which is the same state
`vl_d0` documented (`0000` off, `0056` on).

Two generator mistakes cost most of the time in this step and are recorded so they are not repeated:

* Vector unit-stride loads and stores keep `bits 31:26 = 000000` (only `nf`, `mew` and `mop` live
  there) and put the width in `funct3`; writing `0b000110 << 26` for a store, as if it were the load's
  `funct6`, produces an instruction the core never retires, which looks exactly like a hang.  The
  bring-up helpers in `mk_brskip.py` (`vle8`, `vse8`, `vadd_vi`) are the reference to copy.
* `vse8(vs3, rs1)` has no immediate field: `vse8(8, a0 + 8)` encodes `rs1 = x18`, not "a0 plus 8".
  Every address needs its own base register (`a3`, `a4`, `a5` here).

`mixf` (a float pair with no vector instruction at all) is not usable as a case: the harness asserts
that a `vsetvli` retired, so any program without one ends with "RVV smoke missed immediate vset Dirty
retirement" and prints no signature.  Every case therefore keeps a `vsetvli`.

## 2di. The trap harness: 2dg's "cannot observe an exception" was one wrong register field in the skeleton's own mtvec write

The 2dg negative result is retracted.  The skeleton it measured with hand-encoded its mtvec write as
`0x30529073` under the comment `csrw mtvec, t3`.  That word decodes as `csrrw x0, mtvec, t0`:
funct3 and rd are right, but rs1 is 5 (`t0`), not 28 (`t3`), and `t0` held the `vsetvli` AVL 16 at
that point -- so the program executed `csrw mtvec, t0` and vectored every trap to `0x10`, into its
own body.  The handler at its proper address never ran; the old handler also parked (`jal x0, 0`)
instead of returning, so it could not have told a returned trap from a hang either.  "This testbench
never delivers an exception to software" was the property of one hand-typed constant, not of the RTL.

`skeleton()` is rewritten around that:

* every CSR instruction is built by the same encoder as the rest of the program (`csrr`/`csrw`
  helpers over `MSTATUS`/`MTVEC`/`MEPC`/`MCAUSE`/`MTVAL`); nothing is hand-hexed any more;
* the preamble stores a `0xbad0` sentinel into `0x3000`, the `mstatus` readback into `0x3004` and
  the `mtvec` readback into `0x3008`, so the setup is self-checking before the body runs;
* the handler records `mcause`/`mepc`/`mtval` into `0x3000`/`0x3004`/`0x3008`, does `mepc += 4` and
  `mret`, so a faulting instruction is skipped once and the program continues;
* every completing path stores a `0x7ac0` end marker into `0x300C`, so "trapped and returned" and
  "hung" cannot be confused again;
* `ecall` is the positive control; `zerobad1`, `zero2gap`, `fldbad` and `fsdbad` are added next to
  the six 2dg kinds so every multi-trap failure has a single-trap control.

The tb's signature line is widened from four to eight groups to cover `0x3000`-`0x300F` (additive:
no check reads those bytes; both gates re-run green on the widened line, below).

### Measured: the trap delivery path is precise

The eleven kinds read bit-identically with the switch off (`e49a4ab9`) and on (`c0b25e81`), both
built from HEAD `88a67b0` with this step's `tb.v`; the patterns are this step's `mk_fpseq.py`
output, run with `+RVV_R2B_SMOKE`.  The body starts at `0x68` in every kind (four independent
single-trap `mepc`s agree on it).  Signature words:

| kind | body at `0x68` | `0x3000` | `0x3004` | `0x3008` | `0x300C` |
| --- | --- | --- | --- | --- | --- |
| `ecall` | `ecall` | `000b` mcause | `0068` mepc | `0000 0000` mtval | `7ac0` |
| `rmbad` | `fadd.d` rm=`101` | `0002` | `0068` | `0200 5153` mtval | `7ac0` |
| `zerobad1` | one all-zero word | `0002` | `0068` | `0000 0000` | `7ac0` |
| `fldbad` | FS=Off `fld` | `0002` | `0068` | `0005 3007` mtval | `7ac0` |
| `fsdbad` | FS=Off `fsd` | `0002` | `0068` | `0025 3827` mtval | `7ac0` |
| `zero2gap` | zero, nop, zero | `0002` | `0070` | `0000 0000` | `7ac0` |
| `fstap` | FS=Off `fld`/`fadd.d`/`fsd` | `0002` | `006c` | `0200 0153` mtval | **`0084`** |
| `zerobad` | zero, zero | `0002` | `006c` | `0000 0000` | **`0000`** |
| `fsonly` | FS=3, legal FP | `bad0` | `7f00` mstatus rb | `0084` mtvec rb | `7ac0` |
| `fsoffint` | FS=Off, integer only | `bad0` | `1f00` mstatus rb | `007c` mtvec rb | `7ac0` |
| `trapok` | `csrr t0, 0xfff` | `bad0` | `7f00` mstatus rb | `007c` mtvec rb | `7ac0` |

*(Five rows above -- `fstap`, `zerobad`, `fsonly`, `fsoffint`, `trapok` -- are the buggy-generator
readings; the 2dk erratum re-measures them on the fixed generator, and that table is the operative
reference.)*

`ecall` proves the whole loop: trap taken, `mcause` 11, `mepc` the ecall's own pc, handler run,
`mret` returned, end marker stored.  `fldbad` and `fsdbad` prove the FS=Off rule that 2dg could only
check statically: each traps alone, with `mtval` the exact faulting instruction word (`0x00053007`,
`0x00253827`).  `rmbad`'s `mtval` `0x02005153` is the `fadd.d`-with-reserved-rm word itself.  The
`mstatus` readback read `0x7f00`/`0x1f00` against writes of `0x6200`/`0x200`, read here as FS and
VS taking their written values with `vsetvli` dirtying VS `01 -> 11`; MPP reads `11` and bit 8
reads `1` after reset (T-Head reset defaults, noted, not chased).  *(Corrected in 2dk, below:
`0x7f00`/`0x1f00` were `old | written` -- the generator's own `csrw` built CSRRS.  The fixed
generator reads `0x6600`/`0x0600` back: the written word exact, plus `0x400`, the VS dirtying.
The mechanism reading was right; the arithmetic was not.)*

### Two findings

1. **A trap taken on the instruction at an `mret` landing site (`mepc+4`) derails the execution
   after the following return.**  In `zerobad` the second all-zero word sits exactly at the first
   trap's landing site: both traps are recorded (the record holds the second, `mepc 0x6c`), and then
   nothing after the second `mret` commits -- no end marker, `0x300C` stays `0`.  In `fstap` the
   `fsd` sits at the second landing site: the `fadd` trap is recorded (`mepc 0x6c`, `mtval
   0x02000153`) but the expected third trap is not, and `0x300C` holds `0x84` -- the stale `t3` from
   the preamble's mtvec setup (`fsonly`'s mtvec readback proves that value is the handler address) --
   so the end-marker `sw` committed while its `li` never took effect.  `zero2gap` is the control: a
   legal word at the landing site, both traps recorded, the second at `mepc 0x70` not at any landing
   site, and the marker lands.  The trap *delivery* stays precise in every run -- `mcause`, `mepc`,
   `mtval` exact each time; what breaks is fetch/execute after a return into a trapping instruction.
   That is the "first instruction(s) at a jump target are lost" family of `brskip` (2bs), reproduced
   on a jump whose target comes from a CSR (`mepc`) rather than from the instruction stream, and it
   is the first directly reproducible instance of the failure mode the precise-exception/restart
   work (the `rvv_lsu_seq_trap` path in `r2b_shared_lsu.md`) has to handle.  The `mstart`/`vstart`
   restart work now has a measurement to be held to, instead of the 2dg zero.

   *(Retracted in 2dk, below: the landing sites were computed by the generator's own `csrw`, which
   built CSRRS -- `mepc|(mepc+4)`.  Every instruction at the wrong site committed as it should;
   the post-fix `fstap` runs three consecutive traps with exact landings.)*
2. **`csrr` of the unimplemented CSR `0xfff` does not trap.**  `trapok` completes with the sentinel
   intact.  The spec makes an unimplemented CSR an illegal instruction; the CP0 decodes only the
   CSRs it implements (in the `12'hf*` range those are the machine-info CSRs `12'hf11`-`12'hf14`,
   `12'hfc0`-`12'hfc1` and the debug CSRs `12'hfe0`-`12'hfe2`, `cp0/rtl/aq_cp0_regs.v`) and has no
   `12'hfff` and no unimplemented-CSR trap path.  A strictness deviation; logged, not fixed --
   nothing in the current worklist depends on it.

### Nothing else moved

With the widened signature line the eighteen-case set reproduces its recorded table under the
switch-on build (`c0b25e81`): `dr_2` `0010`, `brskip` `0bad`, `br2` `0056`, `v8b` `5a5a`, `r2`
`5a5a`/`0222` with `RVV_R2b_PASS` and the second check word `0012`, `r2t` `5a5a`, `vl_d0` `0056`,
`gap` `5a5a`, `fgap` `0056`, `fmark` `0bad`, `fence` `0056`, `fence2` `5a5a`, `branch` `5a5a`,
`dr_cd_ld` `0010`, `dr_novec` `0010`, `dr_st` `0000`, `vl_all8`/`vl_c2` `0000`.  That table is and
always was a switch-on measurement: on a switch-off build the integer cases reproduce their values
(`br2` `0056`, `gap` `5a5a`, `branch` `5a5a`, `dr_novec` `0010`) and the vector-dependent cases do
not complete their vector work, which is exactly what 2dh records for the switch-off state.  The
rebuild is bit-deterministic: reverting the switch and rebuilding reproduces `e49a4ab9` exactly, and
the R2 and R3 gates are green on it (`RVV_R2_PASS`, `RVV_R3_PASS`).

Harness invariants for whoever extends this: the observable window is `0x3000`-`0x300F` and the sig
line prints all of it; a "nothing happened" signature must be re-checked by moving the marker before
it is believed; a probe must hang off an always-driven signal.

## 2dk. Erratum: the 2di harness's `csrw` built CSRRS -- the readback was OR-ed, the "landing-site derailment" is retracted

2dg's bug was one wrong register field in the skeleton's mtvec write.  2di's rewrite fixed that
and carried in the symmetric bug, one field over: the encoder's `csrw()` built funct3 2, so every
skeleton "csrw" was CSRRS -- a read-OR-write.  Nothing hand-hexed this time; the encoder itself
was wrong.  Three writes were affected:

* `mstatus` (preamble): only ever set bits, so it worked -- but the 2di readbacks `0x7f00`/`0x1f00`
  were `old | written`, not the written word (the readback paragraph above is corrected).
* `mtvec` (preamble): mtvec resets to 0, so OR equals write; unaffected in effect.
* `mepc` (handler return): computed `mepc | (mepc+4)`, which is `mepc+4` only while bit 2 of
  `mepc` is clear.  The single-trap kinds trap at `0x68` and `zero2gap` at `0x70` -- both landed
  by luck, which is why 2di read them as correct.  `fstap`/`zerobad`'s second trap sits at
  `0x6c`: `0x6c | 0x70 = 0x7c`, and the `mret` jumped to `0x7c` -- the end-marker store holding
  the stale `t3` -- skipping the `fsd` trap and the marker `lui`/`addi` entirely.

funct3 is 1 now, and an encoder self-test runs on every generation, pinning the three words:

```
csrw(0x305, 28) == 0x305e1073    # csrrw x0, mtvec, t3    (the mtvec patch word)
csrw(0x341, 5)  == 0x34129073    # csrrw x0, mepc, t0     (the handler's return write)
csrr(5, 0x341)  == 0x341022f3    # csrrs x5, mepc, x0     (the handler's mepc read)
```

Regeneration moved exactly three words per kind -- mstatus, mtvec, handler `mepc` -- one hex
digit each (`a -> 9`, `2 -> 1`: funct3 bit 2 dropping), verified byte-level across all eleven
kinds.  The FP and mix families emit no CSR instructions and the eighteen-case recipes do not
use `mk_fpseq.py`, so nothing outside the eleven kinds moved.  No RTL change; re-run on the
committed binaries without rebuilding (`dbe0a1e5` on / `bafc6ab8` off), bit-identical across
switch states:

| kind | `0x3000` | `0x3004` | `0x3008` | `0x300C` | change from 2di |
| --- | --- | --- | --- | --- | --- |
| `fstap` | `0002` | `0070` | `0025 3827` mtval | `7ac0` | third trap (`fsd`@`0x70`) recorded; marker lands |
| `zerobad` | `0002` | `006c` | `0000 0000` | `7ac0` | record unchanged; marker now lands |
| `fsonly` | `bad0` | `6600` mstatus rb | `0084` mtvec rb | `7ac0` | `7f00 -> 6600` |
| `fsoffint` | `bad0` | `0600` mstatus rb | `007c` mtvec rb | `7ac0` | `1f00 -> 0600` |
| `trapok` | `bad0` | `6600` mstatus rb | `007c` mtvec rb | `7ac0` | `7f00 -> 6600` |

The other six kinds (`ecall`, `rmbad`, `zerobad1`, `fldbad`, `fsdbad`, `zero2gap`) are
bit-identical to the 2di table -- exactly what the arithmetic predicts, since at every other trap
PC in the set `mepc+4 == mepc|(mepc+4)`.

Finding 1 of 2di is retracted.  There is no landing-site derailment: MRET and the IFU trap
redirect land every return exactly, and the corrected `fstap` is the measurement anchor for the
precise-exception/restart work -- three consecutive traps (`fld`@`0x68` -> `fadd.d`@`0x6c` ->
`fsd`@`0x70`), every `mret` landing on its `mepc+4`, on both switch states.  Finding 2 (the
unimplemented-CSR `0xfff` no-trap) stands: it is a CP0 property, not a harness artifact.

The mstatus correction carries its own new measurement: `fsonly`/`trapok` write `0x6200` and read
`0x6600` back, `fsoffint` writes `0x0200` and reads `0x0600` -- the written word lands exactly,
plus `0x400`: `vsetvli` dirties `mstatus.VS` Clean->Dirty before the readback.  2di hypothesized
exactly this and could not separate it from the OR; the hypothesis is now directly measured.

## 2dl. P0-3: true store acceptance and per-reply load identity, landed unmoved -- the fence family's "store-ordered hole" is retracted, its pinned programs fail by construction

Worklist item 1 is in: five RTL files, the seq unit TB, and the smoke tb's probes.  The store
half exports true acceptance from the existing DC/STB; the load half gives every reply an
explicit identity.  No new STB, no new MSHR, and no `store_ordered` -- that was probe-only, "add
if the fence family still fails", and the retraction below removes the failure it would have
diagnosed.

* `aq_lsu_dc.v` exports `dc_vlsu_st_accepted = dc_stb_req & dc_vls` (:1493).  `dc_stb_req` is the
  DC's own request-to-STB event: entry created or merged, address/data/byte-enable complete,
  `!dc_expt_vld` keeps an excepting store out (the trap path owns it), `!dc_reply` makes a replay
  re-request instead of double-pulsing, and the STB takes the request the same cycle
  (`stb_create_vld`, aq_lsu_stb.v:548).  `& dc_vls` scopes it to vector walks.  The da stage
  latches the create's beat tag (`da_stage_tag[7:0]`, :623, latch :2471) and exports it as
  `lsu_vlsu_data_tag[7:0]` (:2530) -- a load reply now names its beat.
* `aq_rvv_lsu_seq.v`: S_HOLD advances on the sticky `st_accepted_r`, set by `stage_mine &&
  st_accepted`, cleared at reset (:266), flush (:274), fire (:325) and S_NEXT (:386) -- the trap
  branch does not clear it, so an excepting store cannot strand the sticky; `stage_mine` (busy &&
  stage_tag == beat_no) is what keeps a lingering old-access request from re-setting it after
  S_NEXT.  The load half captures `(lsu_data, lsu_data_tag)` on every delivery edge into
  `beat_data_r`/`beat_idx_r` and consumes on tag match; `deliv_cnt` and `trial_ok` are gone from
  the RTL.  Single-outstanding keeps the da-time tag valid on both reply roads; multi-outstanding
  must thread the tag through the LFB entry (noted at the dc latch).
* `aq_lsu_top.v` threads both ports; `aq_core.v` wires them to the seq (`.lsu_data_tag`,
  `.st_accepted`).
* `tb_aq_rvv_lsu_seq.v` models the new contract: `st_accepted = accept_q`, `accept_q <= take`
  (one cycle after the take, while the stage is still busy and tag-matched), `n_acc` == beats for
  stores, `lsu_data_tag` driven from the stage tag.
* `smart_run/logical/tb/tb.v`: the six probes that reached for `deliv_cnt`/`st_ack` read the
  named signals; the S8 (dbg58) set gains an ACCEPT line (`rvv_seq_st_accepted`) and DELIV
  prints the reply's tag.

Builds: `0b1d73ac` off, `53fbc033` on (b.sh, bit-deterministic).  Unit regression: 71 passed,
0 failed, the rewritten seq TB included.  Measured on the new binaries:

* Off-gate: 18/18 rows sig-identical to `bafc6ab8` (the P0-2 off baseline).
* On-gate: 18/18 rows sig-identical to `dbe0a1e5` (the P0-2 on baseline).  Nothing moved at all.
* `bdly_v` on sw1: `5a5a 0000 000f` -- the P0-2 anchor, unmoved.
* The eleven trap kinds: bit-identical to the 2dk table, both binaries, both switch states.
* R2/R3 on sw1: `RVV_R2_FAIL out0=0 out1=0`, `RVV_R3_FAIL beat=0 got=0 expected=3ffffffff` --
  identical to the P0-2 binaries (item 2's work; the 2dj status note stands).  The load-response
  identity did not move them: the `deliv_cnt` mis-attribution was not what breaks R2/R3.
* R2/R3 on sw0 (`0b1d73ac`): `RVV_R2_PASS` and `RVV_R3_PASS` -- green, as on `bafc6ab8`.

### The fence family: item 1's "remaining half" retracted

2dj read the fence family's post-P0-2 `0bad` as "keep failing the read-back -- the store-ordered
hole itself, item 1's remaining half".  That reading is wrong, and this step's A/B vehicle was
miscalibrated with it.  All three generators share one flaw, which `mk_fence2.py`'s own
docstring had already documented: under VLEN=128 and e32/m1, `vsetvli` AVL=8 clamps vl to 4, the
store covers 0x2000..0x200f (two beats), and checks 5-8 of the eight read back 0x2010..0x201f,
which no instruction ever writes.  `fence`≡`vl_d0` is that program; `fgap` is it plus two nops;
`fmark` adds its fail-label marker.  They fail by construction on any RTL that honors the vl the
core itself computed: only the pre-P0-2 store drift ever wrote 0x2010..0x201f, and that corrupted
the signature instead of passing the checks.

The S8 walk of the pinned `fence` on `53fbc033` shows the shape: two tagged DELIVs, two
TAKE->ACCEPT pairs at 0x2000/0x2008, `vl=4` at CP0.  Two probes (committed:
`programs/fence4chk.py`, `programs/fence_m2.py`) close the question:

| probe | program | `dbe0a1e5` (P0-2) | `53fbc033` (P0-3) |
| --- | --- | --- | --- |
| `fence4chk` | `mk_fence.py` with only the four in-range checks | `5a5a` + `RVV_R2b_PASS` | `5a5a` + `RVV_R2b_PASS` |
| `fence_m2` | `mk_fence.py`, one immediate: vsetvli vtype `0x0d0`→`0x0d1` (e32,m2), all eight checks in range | `5a5a` + `RVV_R2b_PASS` | `5a5a` + `RVV_R2b_PASS` |

`fence_m2` is the original intent -- vl=8 for real, four 8-byte beats -- and its S8 walk on
`53fbc033` measures the ratified "FENCE must not drop in-flight AG/DC transactions": four tagged
DELIVs, four TAKE->ACCEPT pairs at 0x2000/0x2008/0x2010/0x2018, beats 2-3 taken and accepted
while the fence itself is the ex1 instruction (`inst=0ff0000f` on the TAKE lines), then all
eight read-backs pass.  The in-range read-backs pass on the P0-2 binary too: the hole this item
was cut to close never existed, and `fence2` had been its own control all along.  The pinned
rows keep their `0bad` values -- stable signatures of the by-construction failure, anchors not
bugs -- and correcting the generators (m2, or trimming the checks) is a case-set re-pin decision
for the next step, not a P0-3 gate.

## 2dm. R2/R3 at switch 1: two real bugs -- the sequencer's pend window and the stale v0 mask shadow, both fixed; the 2bu "cannot pass" verdict was a harness artifact

The old ON-path signatures -- `out0 = 0`, `beat 0 = 0` -- measured the harness, not the CPU.
Both programs' sources existed only as `x_rvv_mem` preloads and their checks read
`x_rvv_mem.mem[0x400+]`: a memory the LSU path never reads or writes.  Under the switch a
vector load reads system memory through the LFB/DC and a vector store writes it there, so the
checks compared a memory nothing writes against sources the DUT never saw.  2bu's "cannot pass
at switch 1 and the failure says nothing" is therefore retracted in both directions: the old
signatures said nothing because the harness said nothing, and with real sources and the right
check memory the two programs are exactly what they were cut to be -- a true ON-path health
check.  They found two real bugs immediately.

### The harness fix (tb.v)

`tb.v` now branches at runtime on the switch itself: `rvv_r2r3_via_lsu` (:1968) reads
`x_aq_core.rvv_mem_via_lsu` hierarchically, and when it is set and the run is not an r2b smoke
(`r2r3_sysmem`, :1999) the loader mirrors the source words into system memory through
`r2r3_sys_wr` (:1972) -- direct writes into the sixteen `RTL_MEM` byte-lane banks, the memory
the LSU path actually reads (R2 words :2002-2004, R3 words :2011-2015) -- and the checks read
the store region back through `r2r3_sys_lo/hi` (:1987/:1992; the R3 beats :2086-2091, the R2
0x2000 word :2099-2115).  With the switch clear the harness is exactly the old one, so the
OFF-state programs and their PASS lines do not move.  The r2b family never enters the new
paths: every r2b run carries `+RVV_R2B_SMOKE` (ab.sh:16), and the exclusion is load-bearing --
the r2b programs write their own sources with scalar stores, and preloading 0x1000 underneath
them could race those stores.

### What the calibrated probe measured (pre-fix, `vtb_sw1_ee387fab`)

* R2: `RVV_R2_FAIL out0=0000000200000001 out1=0000000400000003` -- exactly v1: the `vadd.vv`
  computed v1+0, so v2 sourced as zero.
* R3: beats 0-15 correct through the LSU path, then beat 16
  `RVV_R3_FAIL beat=16 got=00000006fffffffb expected=00000006fffffffa`: the
  `vmul.vv v3,v1,v2,v0.t` (rvv_r3.S:108) after `vle32.v v0, (a4)` (:107) kept the old v3 --
  the masked multiply ran with an all-inactive mask and wrote nothing.
* S8 timeline (`+RVV_DBG58`): vle v1 START 11.575us, DELIV 11.785/14.015; vle v2 START
  14.085us, DELIV 18.325/20.505; vse v3 START 20.575us with v3 already wrong; one stray DELIV
  replay of v2 beat 1 at 22.625us.

### Bug A (R2): compute issued inside the sequencer's capture-to-fire window

The sequencer captures an access the cycle the accept strobe arrives (`pend_vld <= 1'b1` at
:288-289) but the walk starts only on `fire = pend_vld && (state == S_IDLE) && !busy &&
ag_idle` (:165) -- capture and start are different cycles, and `rvv_lsu_seq_busy` is low for
the whole window between them (`req_pend` :119 exports the latch).  The vector dispatch gate
`idu_rvv_ready` (aq_core.v:2615) covered `!rvv_mem_busy`, which under the switch is
`rvv_lsu_seq_busy` alone (:2832) -- so the IDU (aq_idu_top.v:821) issued the `vadd` into the
second vle32.v's pend window and vadd sourced v2 before the walk's merged beats landed: v3 =
v1+0, the store read back v1.  The 0.7.1 memory unit has no such window -- it is busy the
cycle it is issued -- which is why the OFF path never showed this.

Fix: `idu_rvv_ready` gains `&& !(rvv_mem_via_lsu && rvv_lsu_seq_pend)` (:2616), at that assign
only.  The term does not go into `rvv_mem_busy` (:2832), whose other consumers are the RTU
bridge's `.busy`/`.no_op` (:2990/:2998) -- wiring the pend half there would have churned the
pinned fence signatures.  No deadlock is possible: the accept strobe comes from the LSU slot
(`rvv_lsu_ex1_vec && rvv_vec_score_ok`), whose own gate `lsu_idu_full` already covers
`busy | pend` (:988), never from `idu_rvv_ready` -- the new term stalls vector dispatch, not
the capture.

### Bug B (R3 beat 16): a `vle32.v v0` through the sequencer never updated the mask shadow

The mask unit reads v0 from the 2x64-bit shadow, not the VRF.  The shadow's write mux takes
`ext_v0_*` while the engine is idle and the engine's own writeback while it is busy
(`v0_we = (state == 1'b1) ? (pop && !flush && (q0_wreg == 5'd0)) : ext_v0_we`,
aq_rvv_math_engine.v:377-379), and the `ext_v0_*` chain (`rvv_mem_v0_*` -> core_if) was driven
by the memory unit alone (aq_core.v:2695-2697 pre-fix) -- a block the switch never issues.  So
the sequencer's load-RMW wrote v0 in the VRF through the ext port, the shadow kept its stale
contents, the mask unit saw an all-inactive mask, and the `v0.t` multiply wrote nothing: old
v3 survived into beat 16.

Fix: a switch mux on the v0 chain.  The memory unit's drive moves to new `rvv_memu_v0_*` wires
(:2550-2552, ports :2695-2697), and `rvv_mem_v0_we/beat/data` (:2844-2850) select the
sequencer's RMW under the switch: `(rvv_seq_we && (rvv_seq_wr_reg == 5'd0))`,
`{1'b0, rvv_seq_wr_beat}`, `rvv_seq_wr_dw` -- the same per-beat 64-bit shape the memory unit
drives (`rf_v0_we = (vreg == 5'd0) && |rf_we`, aq_rvv_mem_unit.v:71), and the RMW's merged
doubleword, so lanes the access did not write keep what the shadow already holds.

### The fixes interlock

Fix B's shadow write lands only while the engine is idle, and Fix A is what guarantees it:
with compute held out of the pend window and the walk, the engine sits at `state==0` (`busy =
(state == 1'b1) || bs_busy`, aq_rvv_math_engine.v:441) while the sequencer owns the
instruction, so the mux's `ext_v0_*` half is live exactly when the RMW writes v0.  Neither fix
subsumes the other; they land as one changeset.

### Fixed and gated

`vtb_sw1_a57d13ec` (both fixes, switch on): `RVV_R2_PASS` -- the store reads `{11,22,33,44}`
incremented back from system memory -- and `RVV_R3_PASS`, all 20 beats including the four
behind the masked multiply, with VS Dirty.  Both programs also pass on the OFF build
(`vtb_sw0_28108820`), so the harness change is behavior-neutral at switch 0.  Builds, from
`gen_rtl/rvv/regress`: `python3 programs/sw.py on && ./b.sh` -> `BUILD_OK sw1 a57d13ec`;
`python3 programs/sw.py off && ./b.sh` -> `BUILD_OK sw0 28108820` (the tree carries the switch
off, aq_core.v:2736).

Acceptance, from `gen_rtl/rvv/regress`:

* `./run_unit.sh`: 71 passed, 0 failed.
* ON gate, `vtb_sw1_a57d13ec` vs `vtb_sw1_53fbc033` (`bash ab.sh <bin> <label>`, 18 cases):
  identical after the label column, and identical to the pinned post-P0-2 table -- no row
  moved.  `bdly_v` `5a5a 0000 000f` on both (the `000f` anchor holds).  The `r2` case keeps
  `RVV_R2b_PASS`.  The eleven trap kinds (`python3 programs/mk_fpseq.py <out> <kind>` +
  `+RVV_R2B_SMOKE`) bit-identical to the 2dk table.
* OFF gate, `vtb_sw0_28108820` vs `vtb_sw0_0b1d73ac`: `RVV_R2_PASS` + `RVV_R3_PASS` on the
  new binary; 18/18 rows identical; `bdly_v` all-zero on both (the switch-OFF reading,
  unchanged); the eleven 11/11 identical, bit-identical to 2dk.  The pend term is structurally
  inert at switch 0 (`!(1'b0 && ...)`), the v0 mux selects the memory unit's unchanged drive
  there, and the bit-identical off-gate is the measured confirmation.

No 18-case signature moved in either switch state, so the pinned table needed no row edit;
`r2b_caseset.md` records the re-verification.  The map's worklist item 2 (precise
exception/restart, the `bju_pcgen_pc_q` directed test first) is next; item 3 flips the default.


## 2dn. Item 2: the vec-mem handover window's pc -- two ON-path imprecisions fixed under the new pcqdly matrix; 42/43, and the miss is pre-existing Bug C

The map's item 2 began with its directed test.  `programs/mk_pcqdly.py` builds
the pcqdly family: every pc consumer -- `br` (a taken bne), `rvc` (a compressed
branch), `auipc`, `jal`, `jalr`, and `epc` (an illegal that must trap with its
own pc as mepc) -- placed at delay d (0/1/2/4/8 instructions) after a vec-mem
access, in vec shape v: 0 none, 1 a fenced `vle8.v/vadd.vi/vse8.v` trio, 2 the
same trio unfenced.  v=2 is the "2cb drift" shape -- the unfenced vse8's
LSU-arm completion runs late and drags the following folds onto it.  43 combos;
the generator self-tests its encoders and prints an `EXPECT` line whose words
are the golden sig, with every unmentioned word required zero.  Recipes,
checker and the full result table are pinned in `r2b_caseset.md` (pcqdly
section).

The matrix went red in exactly two ON-path places, both in the handover window
-- the stretch from the sequencer's accept strobe to its first walk cycle,
during which the EX1 slot is already back in the scalar stream -- plus one row
that root-caused to a pre-existing bug (Bug C, below).

### Bug A (2dn): every pc reader in the handover window sampled the pre-fold counter

At the handover release the vec op's own tick folds the pc counter and the
first post-handover consumer is selected -- same cycle, same edge.  Every
reader keyed on `bju_pcgen_pc` therefore sampled the vec op's own pc instead
of the consumer's:

* The AG base: a branch/jal selected in the release cycle computed its target
  off the vec op's own pc, one instruction early.
* The fold length: the RTU casez's LSU arm reads the AG's live request -- the
  WAITING inst's length, not the 4-byte vec op's.  With the waiting inst
  decoding 16-bit the counter folded +2 (epc d0-v2: `00c0 -> 00c2`), and the
  trap's mepc and the handler's walk climbed misaligned garbage.
* The links: a jal/jalr selected in the release cycle linked `counter+4`, one
  inst short of its own `pc+4` (observed on the d0-v2 jal link).
* The RTU's `cur_pc` (mepc's source): an illegal arriving at the boundary
  latched the vec op's pc as mepc.

The cheap candidate was falsified first: B1, holding the IDU's dispatch
through the window, changed nothing -- the four d0-v2 failures were
byte-identical with it, so EX1 is not dispatch-held there.  The fix observes
the window instead of trying to stretch it:

* `aq_rvv_lsu_seq.v`: a `handover` output, `pend_vld || (busy && !busy_q)`
  (`busy_q` new, one cycle behind `busy`) -- the strobe-to-fire stretch (fire
  is the access's own tick, so `pend_vld` spans it) plus the first walk cycle.
* `aq_core.v`: `rvv_lsu_ex1_arrival = rvv_mem_via_lsu && rvv_lsu_seq_handover`
  into the iu -- switch-qualified, so the native path never sees it.
* `aq_iu_bju.v`: `rvv_lsu_arrival_win = rvv_lsu_ex1_arrival && !bju_entry_vld`
  (:608; with a resident bju entry its latched fields are authoritative).
  Inside the window the 32-bit inc is forced (`bju_inc_pc_ext_63_1` :631 --
  vec encodings are 4-byte), which makes `bju_inc_pc_ext` the post-fold pc;
  `bju_ag_cur_pc` takes that as the AG base (:496); the wb link becomes the
  window adder -- post-fold pc plus the consumer's own length
  (`bju_inc_pc_63_1_wb` :637); and `iu_rtu_ex1_cur_pc` presents `bju_next_pc`
  on the boundary's completion pulse (:872), the pc the counter takes at the
  same edge.

### Bug B (2dn): the cp0 packet stamped from a counter the VPU straggler had not caught up

`epc d0 v2` failed differently: the trap tick fired on time, but the
`vadd.vi`'s VEC-arm fold landed 8 cycles later -- after the trap's redirect --
on the post-redirect counter, shifting every handler stamp +4: the handler's
`csrw` flush then targeted `0x100` instead of `0xfc` and skipped the `mret`.
The vadd-class unit op outlives the handover that released the scalar stream;
any cp0 packet behind it (trap tick, csr op, flush) is younger, and its
completion must wait for the straggler to fold first -- then the counter is
caught up and the packet's own raw stamp is correct with no window override
(measured after the fix: the tick one cycle after the vadd's fold stamps `0xc4`
straight from the counter).

Fix, three pieces:

* `aq_core.v`: `rvv_cp0_unit_wait = rvv_mem_via_lsu && (rvv_unit_busy ||
  rvv_unit_inst_done)` -- switch-qualified.
* `aq_cp0_iui.v`: `iui_inst_issue_stall` gains `rvv_cp0_unit_wait &&
  idu_cp0_ex1_sel` (:773).  The select qualification is load-bearing: the
  stall holds the IDU's shared EX1 dispatch point, and the unqualified form
  parked the whole scalar stream behind the unit busy, undoing the handover --
  measured on `vtb_sw1_b5a4858a`: `br d0v2`'s link read `000f -> 000c`,
  `epc d8v2`'s marker corrupted, the ab-18 set regressed.  Retracted
  candidate.
* The expt gate, same file: `cp0_rtu_ex1_expt_vld = iui_expt_vld &&
  idu_cp0_ex1_dp_sel && !rvv_cp0_unit_wait` (:887).  The expt mux ORs the
  output in unqualified (`aq_rtu_expt_mux.v:63`) and the cp0 dp arm is a level
  held through EX1 residency, so every EX2 refresh during the wait would
  re-carry the exception -- the straggler's completion, one cycle after its
  arm, would trap with the pre-wait stamp.  Gating the valid to the released
  packet leaves the exception on the packet's own token.

### Bug C (pre-existing, open as 2do): the same-cycle arm reads a counter that owes an earlier fold

`br d=1 v=2` is the matrix's one red row, and it is not 2dn's.  The hang, the
all-zero sig and the `dest=01` watchdog fill reproduce identically on the
pre-2dn ON goldens (`vtb_sw1_bbe7297f`, `vtb_sw1_53fbc033`), and the DBG88
branch-unit verdict is byte-identical on `53fbc033` and 2dn's `ca994ac2`:

    PC n=1 tar=00bc npred=00bc agt=00bc inc=00b0 pcg=00ac pred=00 tkn=1 ne=1 ...

d=1 puts one delay tick between the unfenced vse8 and the bne (bne@0xb0,
offset +0x10, tgt=0xc0).  The vse8's late LSU-arm completion serializes the
tick's fold onto the bne's resolve cycle, and the counter reads the tick's pc
(`pcg=00ac`) where the bne's own pc is `inc=00b0`.  The 2dj-era same-cycle arm
of `bju_ag_cur_pc` (`rtu_iu_ex1_cmplt ? bju_pcgen_pc : bju_pcgen_pc_q`,
:497-501) takes `bju_pcgen_pc` = 0xac; the AG adds +0x10 and fetch parks at
0xbc = tgt-4 = the park `jal`, which spins (bju-arm fold every 9 cycles,
counter 0xc0), the fall-through marker/sw flushed in the taken shadow, the
watchdog fires, all-zero.  Sig 0x3004 reads 0, not the fall-through marker
0xb1: the redirect fired to tgt-4 -- a merely-lost redirect would have fallen
through and landed 0xb1.  The d=0 contrast passes because the arrival window
is still open at the resolve and the 2dn arm serves `bju_inc_pc_ext` = the
bne's own pc:

    PC n=1 tar=00bc npred=00bc agt=00bc inc=00ac pcg=00a8 pred=00 tkn=1 ne=1 ...

In both shapes `inc` is the bne's own pc -- the correct base exists in
hardware -- but a blanket inc swap would regress the normal same-cycle read
(there the counter already holds the branch's own pc and `inc` is pc+4).  2do
needs a discriminator -- whether the counter's pending fold at the resolve is
the branch's own tick or an earlier one -- or a dispatch-time pc capture into
the bju entry.  Queued as its own commit, ahead of item 3.

### The OFF readings: the stock path cannot run the unfenced vse8-then-branch shape at all

The same family at OFF fails at every measured d (0, 1, 2) on both OFF builds
(`vtb_sw0_28108820`, `vtb_sw0_999073e9`): all-zero, watchdog.  The fold trace
(999073e9, d=0, `+RVV_DBG92/93`) shows a different mode from Bug C: no branch
verdict is ever reached (`bcmp=0` through the trace); the counter walks to the
vadd's window (0xa4), then fetch and counter go to 0x0000 with a persistent
mepc=0xa0 -- the vle8's pc: a trap-to-mtvec=0 loop (the br flavor never
initializes mtvec), re-executing the program from pc 0 forever.  The family is
in no pinned gate and OFF did not move on it (the two OFF builds read
identically), but the comparison is worth pinning: the fork's ON path passes
this shape at d=0/2/4/8 and misses only d=1 -- strictly better on its own
family.

### Ledger (measured, expected -- do not chase)

The post-fix epc d0v2 trace carries folds a naive read might flag: the vload
folds the counter twice (P92 n~289 and n~337), the trap tick lands at n~339
and the vadd's VEC arm at n~347 -- all four are the flow the wait now
enforces, validated against the passing sig.  The pre-fix flow's straggler
folded onto the post-redirect counter (0xd8 -> 0xdc); that +4 shift IS Bug B,
not a separate defect.  Also pre-existing and benign: the mepc write landing
on the same edge as the following mret's completion latch; the mid-hold EX2
refreshes carrying the held packet's cp0-arm-qualified flags; the held
csr-write x VEC-arm overlap (never exercised by the set); and the two len
signals (the casez mux's fold-length select vs the wb link select -- they
legitimately differ).

### Fixed and gated

Builds, from `gen_rtl/rvv/regress`: `python3 programs/sw.py on && ./b.sh` ->
`BUILD_OK sw1 ca994ac2`; `python3 programs/sw.py off && ./b.sh` -> `BUILD_OK
sw0 999073e9`.  The tree carries the switch off (aq_core.v:2740).

Acceptance, from `gen_rtl/rvv/regress`:

* `./run_unit.sh`: 71 passed, 0 failed (`tb_aq_rvv_lsu_seq` instantiates by
  named port; the new `handover` output lands unconnected).
* ON, `vtb_sw1_ca994ac2`: pcqdly matrix 42/43 (the table in `r2b_caseset.md`;
  the one FAIL is Bug C above); `bash ab.sh <bin> <label>` 18/18 identical to
  the pinned post-P0-2 table; the eleven trap kinds bit-identical to the 2dk
  table; `run_core_smoke.sh` R2/R3 green.
* OFF, `vtb_sw0_999073e9`: 18/18 identical to the `28108820` OFF record after
  the label column -- the two binaries differ only by 2dn's changes, and at
  switch 0 every ON-path term is dead (`rvv_mem_via_lsu = 0` forces
  `rvv_lsu_ex1_arrival` and `rvv_cp0_unit_wait` to 0, so the bju window muxes,
  the cp0 stall term and the expt gate all select their old arms); `r2` keeps
  `0bad 0000 0222`, `r2t` and `bdly_v` all-zero (the documented OFF readings);
  the eleven kinds bit-identical to 2dk and to `28108820`'s.
* Smoke across the three bins (`vtb_sw1_ca994ac2`, `vtb_sw0_999073e9`,
  `vtb_sw0_28108820`): R2 and R3 green on all three -- 6/6.

`tb.v` gains the three printers that root-caused both bugs -- DBG92 (the
handover window and the EX1 completion fabric), DBG93 (the trap-ack fabric:
mepc, its source, the retire trap request, the IFU changeflow) and DBG94 (the
mret/chgflw fabric) -- all plusarg-gated with 800-print caps, so no pinned run
changes.  No 18-case signature moved in either switch state; the map's
worklist carries Bug C as 2do, then item 3 flips the default.

## 2do. Bug C: the deficit window's same-cycle branch base -- one seq export, one bju correction, 43/43

2dn left Bug C with a precise question: at the resolve, is the counter's
pending fold the branch's own tick or an earlier one?  The br d=1 v=2 decode
answered it: neither.  The counter does not merely owe a fold -- it has
already SPENT a slot it never received.  The unfenced vse8's release fold
(consumed n=282, `00a4 -> 00a8`) lands while the program-older vadd still
owes its VEC-arm completion, and the casez's LSU arm reads the +4 of the
slot at the counter -- the VADD's slot, not the vse8's own.  From that edge
the counter runs one vec-len (4) below the EX1 stream's true unretired pc;
the vadd's eventual fold (n=292, `vcmp`) is the self-heal, 7 cycles after the
bne resolves.  The tick's fold at n=284 (inside 2dn's window, forced +4,
correct for the 32-bit addi) brings the counter to the TICK's pc (0xac), so
the bne's same-cycle read at n=285 is its own pc minus 4 -- and the 2dj-era
arm serves it straight: target 0xbc = tgt-4 = the park jal, spin, all-zero,
watchdog.  The base the bne needed exists nowhere in the bju that cycle: not
`pcg` (0xac), not the win's `bju_inc_pc_ext` (the window is closed), and a
blanket inc swap regresses the normal read (2dn's closing note).  The missing
discriminator is not in the bju at all -- it is in the sequencer, which knows
the release happened while the engine was busy.

### The bracket (measured on the seq's own state)

The seq's `S_WAITENG` state is the deficit's exact bracket, with one
refinement: `drift = (state == S_WAITENG) && !eng_idle`.  The reasoning:

* The RTU dp's casez puts the vec arm (`7'b??????1`) FIRST -- a pending VEC
  completion always beats the release fold's LSU arm -- so the release fold
  can never jump a pending VEC fold: the deficit can only open while the
  straggler is still IN the engine (`eng_idle = 0`), which is exactly when
  the seq enters S_WAITENG (the accept transition: `state <= eng_idle ?
  S_REQ : S_WAITENG`).
* In-order issue makes the engine's op program-older than the released
  access -- no false positive from a younger engine op.
* The `!eng_idle` term drops the flag the cycle the straggler completes; the
  state itself lags that edge by one cycle.  Measured on the rvc probe: a
  bare state test would still read high one cycle past the heal (the rvc
  bne's EX1 sat at st=5 with the fold already landed) and over-correct a
  healed counter by +4.

Owed while the flag is live is exactly {0, 4}: the engine completes one op
at a time and the casez's priority closes the pending-pulse hole, so two
queued VPU ops (owed 8) cannot open the bracket twice.  That shape is
unreachable in the pinned case set -- residual, below.

### The rvc overfold: two rows passed for the wrong reason

The pre-fix rvc v=2 rows (d=1 probe, d=2 matrix) pass -- by accident, and
the accident is load-bearing for the correction's shape.  In the rvc flavor
the delay tick is a 2-byte `c.addi`; its completion lands in the SECOND cycle
of 2dn's window, where the forced 32-bit inc folds it +4 instead of +2: a
permanent +2 overfold until the next redirect (measured: `00a8 -> 00ac` for
a 2-byte inst; the align `c.nop` then folds correctly outside the window,
counter 0xae at the bne = true 0xb0 - 4 + 2).  The pre-fix bne jumped to
0xbe -- two bytes into the park jal -- where the halfword happens to decode
as a benign `c.addi` nop that falls into the tail and stores the exact
EXPECT words.  The correction must therefore be `owed(4) - overfold(2)` --
which is the 16-bit inc -- not a blanket +4: a blanket +4 would send these
rows to 0xc2 and break two passing rows.

The overfold is detectable in the bju: a completion in the window's second
or later cycle (`win && win_q` -- the first cycle is the release's own,
whose forced +4 is the vec op's own correct len; epc d0-v2's waiting-illegal
read is 2dn's fixed case) that completes (`cmplt && !split`) a 16-bit inst
(`!rtu_iu_ex1_inst_len`) latches `rvv_lsu_win_overfold_q`.  A new window
re-arms it.  The correction legs are the two raw inc adders, byte-domain:

    drift && !overfold : {bju_inc_pc_ext_63_1_32bit[38:0], 1'b0}   // pcg + 4
    drift &&  overfold : {bju_inc_pc_ext_63_1_16bit[38:0], 1'b0}   // pcg + 2

### The chgflw void (measured: S_WAITENG outlives the reader's redirect)

The straggler's completion can land well after the reader's own redirect
(the rvc pre-fix trace: st=5, `vcmp=0` through the bne's redirect and 3
cycles past it).  Without a kill, the still-high drift flag would correct a
post-redirect reader against the FRESH counter -- a +4 corruption of clean
state.  `rvv_lsu_drift_void_q` registers one edge behind
`ifu_iu_chgflw_vld || bju_not_ex1_chgflw`: the reader whose own redirect it
is completes in the chgflw cycle itself and keeps its correction; every
later reader reads uncorrected.  Both redirect sources void the deficit
(either resets the counter); a new release window re-arms the latch.

### The fix (4 files, the 2dn routing mirrored)

* `aq_rvv_lsu_seq.v`: a `drift` output -- the bracket above, port-commented.
* `aq_core.v`: `rvv_lsu_seq_drift` wire; `.drift(...)` on the seq instance;
  `.rvv_lsu_ex1_drift(rvv_mem_via_lsu && rvv_lsu_seq_drift)` on the iu_top
  instance -- switch-qualified, so the native path never sees it.
* `aq_iu_top.v`: port + wire + pass-through to the bju.
* `aq_iu_bju.v`: the `rvv_lsu_ex1_drift` input; the two-latch block
  (`rvv_lsu_arrival_win_q`, `rvv_lsu_win_overfold_q`, `rvv_lsu_drift_void_q`,
  house-style `always @(posedge bju_clk or negedge cpurst_b)`); and the
  one sub-branch of `bju_ag_cur_pc`'s completion arm that changes:

      rtu_iu_ex1_cmplt ? (rvv_lsu_drift_eff
                            ? (rvv_lsu_win_overfold_q ? <16-bit leg>
                                                      : <32-bit leg>)
                            : bju_pcgen_pc)
                       : bju_pcgen_pc_q

  Everything else in the AG path -- the win arm, the counter fold
  (`bju_next_pc`), the casez read, the wb links, `iu_rtu_ex1_cur_pc`, the
  other :855-905 readers -- is untouched.  The counter itself keeps its
  deficit and self-heals at the straggler's fold; only the same-cycle
  cond-branch base is corrected.

### The mid-build miss, kept as a trap marker

The first cut served the raw `_63_1_32bit[39:0]` -- but the `_63_1` family
is HALFWORD-domain (the counter's `[41:1]` with the low pc bit shifted out);
the byte pc is the low 39 bits shifted up, the same reconstruction
`bju_inc_pc_ext` applies.  Symptom, caught by the quick-check guards before
any pinned gate: base 0x58 = 0xb0>>1, redirect 0x68 into the PAD, br d1v2
rescued only by a full re-run (mask 0xe), both rvc rows all-zero.  The
comment at the mux now states the domain explicitly.

### Residuals (unreachable in the pinned set, documented)

Owed 8 (two queued VPU ops) while the flag is live; a 16-bit completion
folding in the window's FIRST cycle (the release's own cycle -- impossible
by the casez's one-completion-per-cycle grant, and the waiting-illegal read
there is 2dn's fixed case); the held-EX1 arm, the not-taken fall-through,
the auipc/jal/jalr links and the epc paths reading a drifted counter in the
crack (no pinned case reaches them in the d=1 crack); the counter's own -4
persisting to the self-heal for every non-branch reader.  The straggler's
late fold onto a post-redirect counter stays as 2dn's ledger entry.

### Fixed and gated

Builds, from `gen_rtl/rvv/regress`: `python3 programs/sw.py on && ./b.sh` ->
`BUILD_OK sw1 d3b74e11`; `python3 programs/sw.py off && ./b.sh` -> `BUILD_OK
sw0 999073e9` -- the SAME image as 2dn's OFF build, byte for byte (full md5
`999073e9b434231c93a0cec068ee3ee5`, verified against the pinned per-case
`vt_999073e9` copies).  With `rvv_mem_via_lsu = 0` every 2do term is
constant-dead -- the seq's combinational `drift`, the aq_core/iu_top routing,
and in the bju the three latches plus the drift sub-branch (the mux reduces
to its pre-2do form) -- and Verilator's constant folding and dead-code
elimination strip all of it: the OFF binary carries no byte of 2do.  The
tree carries the switch off (aq_core.v:2742).

Acceptance, from `gen_rtl/rvv/regress`:

* `./run_unit.sh`: 71 passed, 0 failed (`tb_aq_rvv_lsu_seq` instantiates by
  named port; the new `drift` output lands unconnected).
* ON, `vtb_sw1_d3b74e11`: pcqdly matrix 43/43 (the one FAIL row of the 2dn
  baseline -- br d=1 v=2 -- now `5a5a 0000 000f`, and the P93 trace shows
  the bne's counter folding 0xac -> 0xc0 first-try, not via the park jal;
  the rvc v=2 rows pass through the corrected 0xc0 path -- their pre-fix
  pass was the 0xbe accident); `bash ab.sh <bin> <label>` 18/18 identical
  to the pinned post-P0-2 table; the eleven trap kinds bit-identical to the
  2dk table; `run_core_smoke.sh` R2/R3 green.
* OFF, the byte-identical `vtb_sw0_999073e9`: every pinned OFF record
  carries over verbatim -- the 18/18 vs the `28108820` record, the eleven
  kinds vs 2dk, smoke R2/R3 -- and fresh reruns reproduce the pinned OFF
  lines exactly (`ab_run_999073e9_2do_off.txt`, kinds 11/11); the OFF
  pcqdly spot checks (br d0/d1/d2 x v2, br d1v1) still read the documented
  pre-existing all-zero trap mode -- OFF did not move on the family, and
  the fenced v=1 shape reads the same at OFF as it did on 2dn's tree (a
  new reading of an unchanged binary, not a regression).

No pinned signature moved in either switch state; the map's worklist
carries item 3 next -- the default-ON flip.

## 2dp. Item 3: rvv_mem_via_lsu is the default -- the flip is one line, and both states' binaries are already-pinned ones

The map's item 3.  Since 2dm the ON path carried every gate (R2/R3 green,
ab-18/kinds/unit/smoke, and after 2do the pcqdly matrix at 43/43); the
2bs-era bar for the flip -- "R2/R3 fail with the switch on" -- was 2dm's
harness artifact plus two real bugs, all fixed and gated.  The OFF path
never moved across the whole sequence: its binary was byte-identical from
2dn through 2do (`999073e9`), and every pinned OFF record (18-case, kinds,
smoke) reproduces on it.

The flip: aq_core.v:2742 `1'b0` -> `1'b1`, and `sw.py` inverts with it --
the committed default is ON, plain `assign rvv_mem_via_lsu = 1'b1;`;
`programs/sw.py off` now marks the STOCK 0.7.1 VPU path as the local
experiment (`1'b0; // LOCAL EXPERIMENT`) and `sw.py on` restores the
default.  `b.sh`'s sw-label grep needed nothing: it matches the assign
text, comment aside.

The evidence is binary identity, both directions, from the flipped tree:

* Default (ON) build: `BUILD_OK sw1 d3b74e11` -- byte-identical to the 2do
  ON bin whose acceptance is the full 2do table (pcqdly 43/43, ab-18 18/18
  vs the pinned ON record, kinds 11/11, unit 71/71, smoke R2/R3 green).
  Only a comment word separates this tree from the one that bin was built
  from, and comments never reach the image.
* Off-experiment build (`sw.py off`): `BUILD_OK sw0 999073e9` -- the same
  byte-identical OFF binary a third build in a row (2dn's, 2do's, this
  one): the pinned OFF records carry verbatim.

The sub-item the map attaches to item 3 stays open and is next on the P1
list: the unaligned RF/memory beats for real-memory R2/R3 variants.  Then
P2, the FP list F1-F7.

## 2dq. F1: the LSU's FP store-data forward, restored under the ownership key

The map's F-plan opened with F0 (2de: the FSD delayed-source RAW exemption)
and names F1 as "restore scalar FP forwarding/stall ownership at the LSU
interface" in `aq_core.v`.  With 2dp's default-ON flip the zeroing became
the default build's behavior, so F1 is the first P2 step on the committed
path.

### What 2da left mode-keyed, and why it matters now

2da (`bcef13a`) found the store-data port's five muxes keyed on the mode
and re-keyed them on ownership (`rvv_owns_lsu_wdata`), but the port's
*forwarding* triple stayed mode-keyed -- it dates from the original R2b
cut (`e1cae1f`), which zeroed it with the rationale "no later VPU
instruction to forward from":

    assign vlsu_lsu_fwd_vld      = rvv_mem_via_lsu ? 1'b0             : vpu_vlsu_fwd_vld;
    assign vlsu_lsu_fwd_data     = rvv_mem_via_lsu ? 64'b0            : vpu_vlsu_fwd_data;
    assign vlsu_lsu_fwd_dest_reg = rvv_mem_via_lsu ? 5'b0             : vpu_vlsu_fwd_dest_reg;

The 2da comment above the muxes says the forwarding goes away "while the
sequencer owns the port" -- the code did not match it.  The asymmetry is
not cosmetic:

* the issue side still lets an FP store go when its producer sits on the
  FP forward port (`ctrl_dis_srcf2_raw_except` term 1 in
  `aq_vidu_vid_ctrl_fp.v`, kept by F0 -- only the delayed-source/store
  term was removed);
* a store that issues that way arrives at the DC with `dc_src2_depd` set --
  2da had already re-keyed the *stall* half of the pair
  (`vlsu_lsu_src2_depd`, ownership) -- while the *release* half, the
  forward the DC captures (`dc_fwd_fpu` in `aq_lsu_dc.v`) and the STB
  entry's late capture (`stb_fwd_vld` in `aq_lsu_stb_entry.v`), was
  zeroed on the default build.  The mover's FPR reread after the write
  was the only data source left.  F0's stall kept every measured case
  correct without the forward, which is why nothing pinned ever lit the
  gap.

### The fix

Three lines, the 2da key applied to the last three mode-keyed muxes:

    assign vlsu_lsu_fwd_vld      = rvv_owns_lsu_wdata ? 1'b0             : vpu_vlsu_fwd_vld;
    assign vlsu_lsu_fwd_data     = rvv_owns_lsu_wdata ? 64'b0            : vpu_vlsu_fwd_data;
    assign vlsu_lsu_fwd_dest_reg = rvv_owns_lsu_wdata ? 5'b0             : vpu_vlsu_fwd_dest_reg;

While the sequencer owns the port there is no VPU register file to forward
from, exactly as the comment always said; for every other access -- the
scalar float store -- the forward is the stock path's, the same wiring the
switch-off build has always had.  At switch 0 the key
(`rvv_mem_via_lsu & ...`) is constant 0 and the muxes fold to the
`vpu_vlsu_fwd_*` side, so the OFF image is unchanged.

### Measured

Baseline first, pre-F1, on the pinned default bin `vtb_sw1_d3b74e11`: the
2df FP family and the 2dh mix family (`programs/mk_fpseq.py`, 8 + 6 modes)
read 14/14, every signature equal to the pinned tables.  (One measurement
note for whoever reruns this: the smoke line prints halfwords
little-endian, so the pinned `fmvdx` word `0x12345678` at 0x3004 reads
`5678 1234` in the line -- the value matched the pinned table all along;
the first cut of the runner had that halfword pair assembled unswapped.)

Behavior did not move: the F1 build reads the same 14/14 with every
signature bit-identical to the baseline.

Liveness of the restored port was measured on a transient probe build --
F1 plus two `$test$plusargs("DBGF1")`-gated probes (`aq_lsu_dc.v` on the
port/DC qualifiers, `aq_lsu_stb_entry.v` on `stb_fwd_vld`), the repo's DBG
convention, removed before the commit build, so the commit image is a
different md5.  With `+DBGF1`:

* The STB late capture fires in five of the fourteen -- `flwfsw`, `f0case`,
  `twowrites`, `fsw32`, `mix` -- `stb_fwd_vld` releasing an entry created
  with `depd=1`, with the exact architectural values: the NaN-boxed
  `ffffffff40600000` (`flwfsw`, `fsw32`), the later-producer-wins
  `4000000000000000` (`twowrites`), the mix chain's `1515151515151515`
  (`mix`), `3ff0000000000000` (`f0case`).  In each of the five the same
  cycle shows the target store still at the DC awaiting its mover read
  (`dc_src2_depd=1`, `dc_wdata_vld=0`), the port presenting the producer's
  result with the register matching -- and the DC-side arm (`dc_fwd_fpu`,
  which needs `dc_wdata_vld`) quiet: the STB late capture is the path that
  fires.
* The port is live in the other FP modes too, presenting the load response
  or the compute result (`fadd`'s `4000...`, `fmadd`'s/`fmadd2`'s
  `4008...`, `fmvdx`'s `12345678`) -- in those runs the presentations
  coincided with seeding integer stores at the DC (no register match,
  uncaptured, correctly so); the target stores' producers had retired
  before the stores reached the LSU, and the mover read delivered.
* The mix-only modes (`mixbase`, `mixbasealu`, `mix2400`, `mixv`, `mixl`)
  show no presentation at all -- their scalar stores have no in-flight FP
  producer.

The mechanism, from the RTL, consistent with every line above: a store
that issues with its producer on the forward port arrives at the DC with
`dc_src2_depd` armed, and can create its STB entry before its data is
ready (`dc_stb_src2_depd = !dc_st_wdata_ready` in `aq_lsu_dc.v:1901`).
The entry's depd bit has exactly two clears in `aq_lsu_stb_entry.v`: the
create-path re-sample (the mover's read resolving -- with the forward
zeroed this was the only live release on the default build) and
`stb_fwd_vld` (the forward -- restored by F1).  Both releases deliver the
same value -- the FPR already holds the producer's result by the time the
mover rereads it -- which is why every signature is identical and the
pre-F1 build never failed a case; the difference is that the stock release
is back, and with it the capture path the issue side has always assumed.

The commit build, `vtb_sw1_f35d621c` (default ON), carries every gate:

* FP family + mix family: 14/14, and the label-stripped `got` columns diff
  empty against the pre-F1 baseline on `vtb_sw1_d3b74e11` -- every
  signature bit-identical, as both releases deliver the same value.
* ab-18: 18/18, every row identical to the pinned ON record
  (`ab_run_ca994ac2_on.txt`).
* The eleven trap kinds: 11/11, bit-identical to the 2dk table.
* pcqdly matrix: 43/43, every row PASS (`2dq_matrix_f35d621c.txt`).
* `run_unit.sh`: 71 passed, 0 failed, 0 skipped.
* `run_core_smoke.sh`: R2/R3 green (`RVV_R2_PASS`, `RVV_R3_PASS`, rc=0).

The OFF side, unchanged as designed: `sw.py off` on the F1 tree builds
`BUILD_OK sw0 999073e9` -- full md5 `999073e9b434231c93a0cec068ee3ee5`,
`cmp`-byte-identical to the pinned OFF binary, the fourth build in a row
(2dn's, 2do's, 2dp's, this one); at switch 0 the ownership key is constant
0 and the re-keyed muxes fold to the stock side, so F1 carries no byte into
the OFF image.  Fresh reruns on it reproduce the pinned OFF lines exactly:
ab-18 18/18 identical to the pinned OFF record
(`ab_run_999073e9_2dq_off.txt`), kinds 11/11 identical to the 2dk table.
`sw.py on` restores the default; the tree's diff is F1 alone.

### The regression list, and what stays open

The map's F-plan regression list: the ten harnessable shapes were already
covered by the committed family before this step -- `f0case` is the
back-to-back `fld`->`fsd` RAW, `flwfsw`/`fsw32` the 32-bit moves and
NaN-boxing, `fmvdx`/`fadd`/`fmadd`/`fmadd2`/`twowrites` the
producer-in-flight shapes, the mix modes scalar/vector ownership.  F1 adds
no generator and moves no case; the list's coverage is unchanged and every
row reruns green on the F1 build.  The two unharnessable ones stay
documented residuals as before: FP store page fault, flush during `FLD`.
The `h_dep`/`g_fsd`/`h2_noload` family of the old notes is not
reproducible from committed generators -- no generator emits those shapes,
and `mk_fpseq.py`'s family covers the measured ones.

Next on the F-plan: F2 -- `aq_vidu_vid_dp_fp.v`, export explicit FP-store
operand valid/data/ready.

## 2dr. F2: the FP store's operand export (vld/data/reg/rdy), dangling until F3

The map's F-plan stages the scalar FP LSU adapter as new RTL (F3,
`aq_fp_lsu_adapter.v`) consuming the dispatching FP store's data operand
at the `aq_core` level; before that RTL can exist the operand must cross
the vidu boundary explicitly.  F2 is that crossing.  `aq_vidu_vid_dp_fp.v`
gains four outputs, routed through `aq_vidu_top` to `aq_core` and left
dangling there until F3 lands:

    assign vidu_fp_st_operand_vld        = vidu_vpu_vid_fp_inst_vld
                                           && dp_ctrl_dis_fp_inst_store;
    assign vidu_fp_st_operand_data[63:0] = dp_dis_fp_inst_srcf2_data[63:0];
    assign vidu_fp_st_operand_reg[4:0]   = dp_fp_srcf2_reg[4:0];
    assign vidu_fp_st_operand_rdy        = dp_dis_fp_inst_srcf2_rdy;

The map asked for valid/data/ready; `reg` rides along because the LSU
side keys its depd and forward captures on a register number the way
`lsu_src2_reg` keys the RVV mover's and `dest_reg` keys the STB's --
F3 and F4 create that contract, so the FPR identity must cross with the
value.  The names are producer-semantic (`vidu_fp_st_operand_*`, not
`vidu_vpu_*`): the consumer is not the vpu but the future adapter at
`aq_core`, and the ports slot alphabetically at every level.  `data` is
the srcf2 presentation -- FPR port 2 with the vpu forward mux -- `rdy`
its final-ness bit, and the store decode is `EU_VLSU_SEL &&
FUNC_STORE_SEL` (`dp_fp:295`), so the export fires only on FSD/FSW-class
dispatches.

### The probe finding: the window valid is a level, the pipedown valid is the event

The first draft keyed `vld` on `vidu_vpu_vid_fp_inst_dp_vld` -- "the
same ctrl pipedown valid the VIQ keys operand capture on" -- and the
transient `+DBGF2` probe build (`vtb_sw1_8ce3c8a2`) refuted that key
for a capture consumer.  That signal is the ctrl window's *level*
(`ctrl_fp:193-195`, output `:336`):

    assign ctrl_pipedown_inst_vld    = ctrl_dis_fp_inst_vld && !ctrl_dis_fp_stall;
    assign ctrl_pipedown_inst_dp_vld = ctrl_dis_fp_inst_dp_vld;

so a held FP store re-presents its operand every cycle: the probe
printed 4 firings for `flwfsw` and `f0case`, 7 for `twowrites`, 212 for
`mix`, and the held-cycle prints carried the stale FPR read with
`rdy=0` -- `twowrites`' held cycles showed the first `fld`'s 1.0 while
the second was still in flight.  A single-outstanding buffer keyed here
would latch stale data.  The re-presentation is by design on the vpu
side: `vid_f_dp_sel` (`aq_vpu_viq_dp.v:607`, capture `:759`) is keyed
on the window valid precisely so the VIQ keeps re-sampling the operand
until the real dispatch.

The stall-qualified sibling is the event.  `vidu_vpu_vid_fp_inst_vld`
(`ctrl_fp:335`) is the window valid ANDed with `!ctrl_dis_fp_stall`,
where `ctrl_dis_fp_stall = vpu_vidu_vex1_fp_stall ||
ctrl_dis_fp_dep_stall` (`:224-225`) -- both the VPU back-pressure and
the FPR dep stall are in its key.  Re-keyed on it, the second probe
build (`vtb_sw1_3c468c36`) printed exactly one firing per store in all
nine store-bearing modes (`flwfsw fmvdx fadd f0case twowrites fmadd
fmadd2 fsw32 mix`), every firing `rdy=1`, the data byte-identical to
the first probe's dispatch-cycle print (mechanical cross-check, 9/9
SAME), zero firings in the five store-free modes, and every mode's data
reconciling with its own run's signature (`mix`: `1515151515151515`
against sig `1515 1515 1515 1515`; `flwfsw`: `ffffffff40600000`
against `ffff ffff 0000 4060`).

`vld` implying `rdy` is structural: the dep-stall term holds a store
until its operand is final (after F0), and `vld` requires the stall
clear, so a firing is always a final operand -- the probe confirms it
on every firing.  `rdy` stays in the export as the contract bit F3's
buffer holds: the interface's statement of the invariant, not a case
the consumer handles.  One nuance the probe surfaced for F3/F4:
`fsw32` prints `data=ffffffff40600000` -- the full 64-bit FPR content
including the NaN-box upper bits -- while only the low word reaches
memory.  The export carries the register content; the store's size
comes from the transaction (FUNC), never from `data`.

### Both images stay the pinned bytes

The chain dangles at `aq_core` this step and Verilator's DCE strips it
in both switch states -- measured, not assumed.  The commit build is
`BUILD_OK sw1 f35d621c`, `cmp`-identical to the 2dq ON image (full md5
`f35d621ca810e4515bcef5b2f37ae023`); the bytes being identical, 2dq's
ON gate table transfers (FP/mix 14/14, ab-18 18/18 vs the pinned ON
record, kinds 11/11, pcqdly 43/43, unit 71/71, smoke R2/R3).  Fresh
reruns on the rebuilt artifact this step: FP/mix 14/14
(`F1FP_DONE 2dr_f2_on`), smoke rc=0 with `RVV_R2_PASS`/`RVV_R3_PASS`.
OFF did not move: `sw.py off` rebuilds `BUILD_OK sw0 999073e9`, full
md5 `999073e9b434231c93a0cec068ee3ee5`, `cmp`-verified byte-identical
to the pinned OFF binary -- the fifth build in a row of the same bytes
(2dn's, 2do's, 2dp's, 2dq's, this one); fresh kinds 11/11
(`KINDS_DONE 2dr_off`) and ab-18 18/18 label-stripped-norm identical to
the pinned OFF record; `sw.py on` restored, the ON rebuild
`cmp`-identical again.  The two probe builds (`vtb_sw1_8ce3c8a2`,
`vtb_sw1_3c468c36`, both `+DBGF2`) were transient per the repo's
`$test$plusargs` DBG convention (2dq's `+DBGF1`); the probe block was
removed before the commit build.

No new generator and no case moved: the map's F-plan regression list
keeps its coverage -- the nine store-bearing modes are exactly the
committed `mk_fpseq.py` family's stores, the fresh FP gate reruns every
row green on the F2 tree, and the FP store page fault and
flush-during-`FLD` rows stay documented residuals.

Next on the F-plan: F3 -- new `aq_fp_lsu_adapter.v`, the
single-outstanding FP store data buffer consuming these four signals:
`vld` as the one-cycle capture event, `data`/`reg` into the buffer,
`rdy` as the held contract.

## 2ds. F3: the FP LSU adapter, its operand queue and the twofsd pressure case; the payload tap is deferred to 2dt to keep the pinned bytes

The map's F-plan F3: new `lsu/rtl/aq_fp_lsu_adapter.v`, the operand
queue between the F2 export and F4's DC wiring.  The module is a
four-slot in-order FIFO keyed on the export: `vidu_fp_st_operand_vld`
fills a slot with the operand and its FPR index (2dr's one-cycle
pipedown event, one fill per store; `rdy=1` is structural -- the
contract bit, not a gate), `fp_lsu_data_grant` consumes the head (2dt
ties it to the DC's capture conjunction, so both sides count the same
event), `rtu_yy_xx_flush` drops everything unconsumed, and the outputs
`fp_lsu_data_vld/wdata/src2_reg` are 2dt's wiring point, dangling this
step with the grant tied low.  Depth four: every queued operand belongs
to a distinct fls entry whose wdata the DC has not captured, and the
LSU pipe holds at most three of those (the EX1 slot, the AG and the DC
stage), so the queue cannot overflow and the head is always the oldest
store's operand -- the invariant F4's in-order capture relies on.
Flush can only ever drop squashed stores' operands: a store whose
operand is still queued has not created its STB entry (`dc_st_reply`
needs `dc_wdata_vld_final`, aq_lsu_dc.v:1772) and has not completed,
and no store older than the trap can still be uncaptured or it could
not have retired.

### The probe: the queue mechanics measured with the payload live

The transient `+DBGF3` probe build (`vtb_sw1_d610f53a`, plusargs-gated
probe block in `aq_core.v` replacing the tied-low grant with a driven
cadence, removed before the commit build) printed every fill, grant and
take.  All nine store-bearing modes ran green and the counts close
exactly -- `fills == takes` in every mode, no stuck entry at park: the
eight single-store modes fill once and take once (the cadence ticking
`present=0` grants on the empty queue in the longer-running ones, which
take nothing; `twowrites` six of them).  `twofsd` is the pressure case,
and its trace is the step's liveness evidence:

    [12615000] F3FILL reg=3 data=0000000011111110 rdy=1
    [12725000] F3FILL reg=4 data=0000000022222220 rdy=1
    [12725000] F3TAKE reg=3 data=0000000011111110
    [12735000] F3TAKE reg=4 data=0000000022222220
    [12775000] F3FILL reg=5 data=0000000033333330 rdy=1
    [12785000] F3TAKE reg=5 data=0000000033333330
    [12855000] F3FILL reg=6 data=0000000044444440 rdy=1
    [12865000] F3TAKE reg=6 data=0000000044444440

four fills, four grants (all `present=1`), four takes, every take the
oldest fill's reg and data unchanged, `rdy=1` on every fill -- and the
`[12725000]` cycle is the concurrent fill+take: the queue accepted
reg=4 while presenting reg=3.  The only two entries ever concurrently
live are reg=3 and reg=4 in that cycle: peak occupancy 2 against the
depth-four bound.

### twofsd: the pressure case, and the trap in its preamble

`mk_fpseq.py` grows the family's pressure case.  Four `fmv.d.x` make
all four store operands final before the first FSD issues, the four
`fsd`s then leave dispatch back-to-back -- nothing between them -- and
every stored word is read back through the STB and xored against its
expectation, each check iteration accumulating into `a1` (the stored
word, then the word above it, which must be zero); the signature is
self-describing: 0x3000/0x3004 carry the first store's words in the
family positions, 0x3008 the accumulated mismatch (0 = every word
matched) and 0x300C the number of stores checked (4), so a wrong word,
a lost store or a skipped check all show --
`0000 0000 1110 1111 0000 0000 0004 0000`, green on both switch
settings.  The mode is additive: no committed case moved, the dispatch
grows one entry, the runner's table one row.

The trap for whoever extends the family: the family preamble must dirty
VS -- the `addi t0, x0, 16` + `vsetvli` pair after the mstatus write --
because the TB's `vset_dirty_seen` watcher gates the signature dump on
the VS Initial->Dirty transition; without it the TB fatals at
tb.v:2149-2150 before printing anything.  `twofsd` is the first family
member whose preamble carries the pair, and the decode walk pinned
every instruction end-to-end (preamble, the four li+fmv.d.x, the four
back-to-back fsd, the four check iterations, the family tail, the
park).

### The payload tap: the first read that cannot keep the pinned bytes

The first commit-build attempt -- the adapter wired exactly as designed,
its data input on the F2 export -- moved the ON image: `BUILD_OK sw1
d32d5776`.  The investigation pinned the mechanism before anything was
accepted.  The adapter itself optimizes away completely (zero `fp_lsu`
references anywhere in the generated model), but the operand bits flow
through one combinational expression -- the dp's srcf2 forward mux --
that the FP-inst srcf2 bus and the export's data port both mirror
(aq_vidu_vid_dp_fp.v:369 and :393), and its only architectural reader
is the VIQ0 ex1 capture: in the 2dr model the elaborator inlines the
expression into that one reader -- the model is grep-clean for both
aliases, no field, no name, no reset.  A second reader -- the adapter,
on either mirror -- makes the elaborator materialize the expression
instead: exactly one new 64-bit root-struct field (kept under the
first-declared alias, the export wire's name), exactly one new
`VL_RAND_RESET_Q(64)` for it (the reset file's entire diff: 9755 ->
9756 resets, two diff lines), the mux write and the VIQ read redirected
to the field -- and no later pass undoes the materialization after the
adapter's dead logic is removed.  Reading the srcf2 bus directly
instead of the export port builds the byte-identical `d32d5776`:
either mirror is the same second reader.  The binaries' string tables
differ only in codegen noise (switch-table renumbering, code-fragment
shifts) -- no signal name reaches the image; the shift is the field's
storage, its reset call, and the codegen relaid around them.

The fix keeps the step honest: the 2ds instantiation ties the payload
input to `64'b0` -- the payload is dead this step anyway (the grant is
tied low, the outputs dangle, the legacy vpu_vlsu path serves every
store) -- and 2dt wires it live together with the DC, under the fresh
pin F4 takes regardless.  The `vld`/`reg`/`rdy` reads are
footprint-free: their dp-side chains have no second live consumer and
die with the adapter's dead logic (the all-live build carried exactly
one model trace -- the payload field).  With the payload tied off both
pins returned to the pinned bytes.

### Both images stay the pinned bytes

The commit build is `BUILD_OK sw1 f35d621c` (default ON), full md5
`f35d621ca810e4515bcef5b2f37ae023`, `cmp`-identical to the 2dq/2dr ON
image -- the third step in a row delivering the same ON bytes -- so the
transferred gate table holds (FP/mix 15/15, ab-18 18/18, kinds 11/11,
pcqdly 43/43, unit 71/71, smoke R2/R3); fresh this step: FP/mix 15/15
(`F1FP_DONE 2ds_f3_on`, twofsd green with its pinned sig),
`run_core_smoke.sh` rc=0 (`RVV_R2_PASS`, `RVV_R3_PASS`), `run_unit.sh`
71 passed / 0 failed / 0 skipped (fresh: the step adds an RTL file).
OFF did not move: `sw.py off` on the F3 tree rebuilds `BUILD_OK sw0
999073e9`, full md5 `999073e9b434231c93a0cec068ee3ee5`, `cmp`-verified
byte-identical to the pinned OFF binary -- the sixth build in a row of
the same bytes (2dn's, 2do's, 2dp's, 2dq's, 2dr's, this one).  Fresh on
it: the FP family 9/9, twofsd's first switch-off run reading its
pinned sig (`F1FP_DONE 2ds_f3_off`; the runner's six mix rows read
all-zero -- 2dh's documented switch-off non-completers, the mix table
being and always was a switch-on measurement, not an F3 gate); kinds
11/11 (`KINDS_DONE 2ds_off`); ab-18 18/18, the label-normalized diff
empty against the 2dq OFF record.  `sw.py on` restored; the tree's
diff is F3 alone.

### The regression list, and what stays open

The map's F-plan regression list grows a row the plan's enumeration did
not have: `twofsd`, the queue-depth shape -- four FSDs dispatched
against a consumer that has not taken the first.  The mode is additive
to `mk_fpseq.py`, runs under both switch settings (the FP family 9/9
on the OFF pin, 15/15 with the mix modes on ON), and its sig joins the
family's pinned table in the runner.  Everything else is unchanged: no
committed case moved, every row green on both pins.  The two
unharnessable rows stay documented residuals as before: FP store page
fault, flush during `FLD`.

Next on the F-plan: F4 (2dt) -- `aq_lsu_dc.v` accepts store data by
transaction owner (`dc_fls`), the adapter's outputs wire into the DC's
fls capture, the payload tap goes live with them under the fresh pin F4
takes anyway, and the grant keys on the DC's own capture conjunction.

## 2dt. F4: the DC takes store data by transaction owner; the payload tap and the grant go live, and the OFF pin re-pins once for the allocated state

The map's F-plan F4: `aq_lsu_dc.v` accepts store data by transaction
owner.  The DC gains three inputs -- `fp_lsu_data_vld`,
`fp_lsu_src2_reg[4:0]`, `fp_lsu_wdata[63:0]` -- and one output,
`lsu_fp_data_grant`; `aq_lsu_top.v` passes the four through;
`aq_core.v` connects the adapter's outputs to the LSU -- the vld behind
the switch gate `fp_lsu_data_vld_gated = rvv_mem_via_lsu &
fp_lsu_data_vld`, the reg and the wdata straight through -- and the
grant back to the adapter, so the queue's head is consumed exactly when
the DC captures it.  The capture conjunction is

    assign fp_create_wdata_en = dc_stage_vld & dc_st_inst & dc_fls &
                                 !dc_wdata_vld & fp_lsu_data_vld;

`dc_st_inst & dc_fls`, not `dc_vfls`: the FFLS decode covers FLW/FLD
too, so `dc_fls` alone would let a float load sitting in the stage
consume a younger store's adapter head.  The grant is the conjunction
itself (`lsu_fp_data_grant = fp_create_wdata_en`): the adapter pops its
head only when the data was actually captured, both sides counting the
same event -- the tie 2ds promised.  `vlsu_create_wdata_en` gains `&
!fp_create_wdata_en` -- one owner per capture.

### The capture: final data, the same-cycle STB create, the presenter held off

The adapter fills at the store's dispatch (2dr's one-cycle pipedown),
so its data is already final: the capture writes `{1'b0,
fp_lsu_src2_reg}` into `dc_src2_reg` -- clearing `dc_src2_depd` rather
than copying a depd qualifier -- and `fp_lsu_wdata` into
`dc_st_data_reg`.  It joins the final/ready terms and the muxes so a
same-cycle STB create sees final, ready data: `dc_wdata_vld_final` and
`dc_st_wdata_ready` gain `| fp_create_wdata_en`, `dc_st_wdata`'s mux
gains the `fp_create_wdata_en ? fp_lsu_wdata` arm -- without the ready
term the STB stamps `dc_stb_src2_depd` on data no refresh will ever
update and the store hangs, without the final term the reply drops a
cycle (`dc_st_reply` reads `dc_wdata_vld_final`).  No
`dc_vlsu_data_shift` write: its only reader is `dc_vls`-gated, inert
for the fls stores this path serves.  The F1 presenter keeps its place
-- `fp_create_wdata_en` holds off its capture through the priority
chain, and its identical-value presentation is still granted and
dropped by `dc_data_grant`.  The raw switch never enters the LSU: no
`lsu/rtl` module holds it, the AG only sees per-transaction
derivatives, and the aq_core gate is the only switch term on the path.

### The OFF pin: the move is structural, measured, then re-pinned

The first OFF build on the F4 tree moved the pin for the first time
since 2dn: `BUILD_OK sw0 42e46c58`, after six builds in a row of
`999073e9` (2dn's, 2do's, 2dp's, 2dq's, 2dr's, 2ds's).  Nothing was
accepted until the delta was measured: a 2ds-OFF reference model -- the
`7d7c198` tree, switch off, built in a worktree, whose binaries embed
one absolute source path so the raw bytes differ from the main tree's
by that string alone and sed-normalized generated models are the valid
reference -- against the `42e46c58` model: 98 generated files, 24
differing, every delta one of three measured kinds.

The adapter's state allocates.  The queue's registers (`q0`-`q3`,
`cnt`) and the adapter's internal variables survive as declarations
whose only model references are their own `VL_RAND_RESET` lines --
`q0` appears in the model exactly once, in its reset -- zero live
logic: the grant, the consume, the fill and the muxes all fold away
exactly as designed.  The payload materializes:
`vidu_fp_st_operand_data` becomes a root-struct field with one
`VL_RAND_RESET_Q(64)`, written from the dp's srcf2 expression and read
exactly once, by the VIQ0 ex1 capture (`ex1_srcv2 =
vidu_fp_st_operand_data`) -- the identical value chain the 2ds build
inlined, so the field is semantically inert.  Everything else is
renumbering: the DC's DFG temp set is the same 24 temps as the
reference's, renumbered +1 from index 16 on -- the F4 text created a
transient temp during DFG processing (the fp-capture chain, symbolic
before the gate folded) that a later pass eliminated, leaving stale
numbering -- and the lfb alias references and the
`ha183790c`/`hfe20aad3` partitions shift in the same cascade.
`fp_lsu_data_vld_gated` folds away cleanly, `rvv_mem_via_lsu` leaves
no variable in the OFF model (only a `$write` format string), and the
baseline already carried `rvv_owns_lsu_wdata` as an allocated variable
-- allocation without logic is not new to the OFF model.

The root cause is structural, not a fold miss.  Verilator drops new
module state only when the whole cell early-DCEs on structurally-unread
outputs -- 2ds's situation: outputs dangling, grant tied low, zero
`fp_lsu` references anywhere in the model.  2dt reads the adapter's
outputs in `aq_core.v` (the gate assign and the `lsu_top` port
connections), so the cell can no longer early-DCE whatever the
switch's value; the late const-prop/gate folds still kill every logic
path -- all fp arms dead, the capture conjunction constant 0, the
grant gone -- but the allocations and the `VL_RAND_RESET` lines
remain, and the payload's second reader forces the materialization the
2ds investigation measured.  No RTL restructure inside the
runtime-switch methodology holds `999073e9`: the reads are the wiring
itself.  The remedy is 2dn's -- the last time structure moved the OFF
image (`28108820` -> `999073e9`), the new binary was accepted with a
full behavioral re-proof -- so 2dt re-pins OFF to `42e46c58` and takes
the full fresh OFF gate suite below.  The byte-streak was a property
that held while changes folded cleanly; it was never an absolute.

### Both pins move: every gate fresh, both suites green

Builds, from `gen_rtl/rvv/regress`: `python3 programs/sw.py on &&
JOBS=8 ./b.sh` -> `BUILD_OK sw1 3ce367dc`, full md5
`3ce367dc263366b511b38d229cef7d89` -- the fresh ON pin, the payload
materialization plus the adapter's own state, three consecutive builds
of the same bytes across the step; `python3 programs/sw.py off &&
JOBS=8 ./b.sh` -> `BUILD_OK sw0 42e46c58`, full md5
`42e46c58cb77c7a1ec9bd1b74ea81509` -- the re-pin, likewise three
consecutive, the last of each after the comment-only rewrites below.
The tree is left ON.  Both pins moved, so nothing transfers: every
gate ran fresh, on both.

Acceptance, from `gen_rtl/rvv/regress` and the session's runners:

* ON, `vtb_sw1_3ce367dc`: FP/mix 15/15 (`F1FP_DONE 2dt_f4_on`),
  twofsd green with its pinned sig -- the first gate evidence for the
  live path: 2ds's probe measured queue mechanics under a driven
  cadence, this is the store data flowing adapter -> DC -> STB ->
  memory and back through the readback checks, so the "same final
  operand" assumption is proven, not presumed; kinds 11/11
  (`KINDS_DONE 2dt_f4_on`); ab-18 18/18, the label-normalized diff
  empty against the `f35d621c` ON record; the pcqdly matrix 43/43
  (the 2dq runner re-pinned), per-combo identical to the 2dq table;
  `run_unit.sh` 71 passed / 0 failed / 0 skipped; `run_core_smoke.sh`
  rc=0 (`RVV_R2_PASS`, `RVV_R3_PASS`).
* OFF, `vtb_sw0_42e46c58`: the FP family 9/9, twofsd reading its
  pinned sig on the re-pinned binary (`F1FP_DONE 2dt_f4_off`; the
  runner's six mix rows read all-zero -- 2dh's documented switch-off
  non-completers, the mix table being and always was a switch-on
  measurement, not an F4 gate); kinds 11/11 (`KINDS_DONE 2dt_f4_off`);
  ab-18 18/18, the label-normalized diff empty against the `999073e9`
  OFF record -- the re-pin's core proof: the allocated state and the
  materialized payload change no behavior; `run_core_smoke.sh` rc=0
  (`RVV_R2_PASS`, `RVV_R3_PASS`).

The step's own comments were rewritten where the measurement
falsified them: the aq_core.v adapter-instance note and the DC's
grant note had promised the OFF build would drop the adapter entirely
and keep the bytes; both now carry the structural story above, and
the pins held through the rewrite.  No committed case moved and no
generator changed this step -- F4 is wiring; the case set, the
runners and the pinned tables are 2ds's.  The documented residuals
stay as they were: FP store page fault, flush during `FLD`.

Next on the F-plan: F5 (2du) -- the FP writeback arbiter migrates the
FLD/FLW response onto the FP forward port, keeping the WBT contract.

## 2du. F5: the FP writeback arbiter presents the FLD/FLW response; the raw VPU ports become legacy_fp_*, and both pins re-pin for the live presenter

The map's F-plan F5, the fifth P2 step: the scalar FP load's
response migrates onto the FP writeback ports through a new
presenter, `aq_fp_ld_wb_arb`, keeping the WBT contract.  The legacy
chain that used to present it is lsu_if -> VTB -> rbus:
`if_vlsu_fls_wb_vld` (aq_vlsu_lsu_if.v:1122) wires straight through
to the result bus (aq_vlsu_vtb.v:1631-1633) as the rbus's
top-priority source sel[5] (aq_vpu_fwd_wb_rbus.v:414), and the rbus
derives the whole presentation from that one request cycle: fwd and
the WBT slot wb1 combinationally, the registered FPR write and the
`lsu_lsu_fwd` mirror one cycle later (:459-517).  F5 gates the
func[10] arm out of the VPU's `lsu_vlsu_data_vld` at the aq_core
instance -- under the switch the pulse never reaches the legacy
chain, off the gate is a pass-through -- so the presenter carries
the whole response instead, and F7 can delete the VTB/SSEG
resources behind it.

### The presenter: this side holds because only it can

The legacy VPU's FPR write is a register capture one cycle after
its own combinational forward (`fpr_wb_vld <= |fpr_wb_sel`, :487):
once the forward has fired the write is committed and cannot be
retracted.  The LSU's response is push-only -- `lsu_vlsu_data_vld`
is a DA-stage pulse (aq_lsu_dc.v:2566) with no ready -- so when a
compute result and a load response contend for the one FPR write
port, the load side is the only one that can wait.  The presenter
does exactly that: it presents only in cycles the legacy side
presents nothing, so the exclusivity is by construction, not by
grant, and the legacy registered write is idle in exactly the
cycles this side's registered write fires.

The timing is the rbus's own.  An empty skid under an idle legacy
forward presents in the DA cycle itself -- the same 0-cycle latency
the legacy chain had -- and wb1 is the presented {vld, reg}, so the
VIDU's WBT contract is the legacy one: the VLSU-type entry created
at dispatch clears on the presentation cycle, and the register
reads clean in that same cycle (aq_vidu_vid_wbt_entry.v).  The
registered half carries the identical value one cycle later, for
the FPR write and the `vlsu_lsu_fwd` mirror the DC's `dc_fwd_fpu`
and the STB's `stb_fwd_vld` capture.

Depth is four slots.  Only same-cycle contention with a legacy
presentation fills the skid -- a second FLD to a pending register
is WAW-stalled at dispatch (aq_vidu_vid_ctrl_fp.v:325-332), so each
entry is an independent load whose response arrived during a
legacy-present cycle -- and `hold_busy` freezes FP dispatch from
the first held response, through the same `vpu_vidu_vex1_fp_stall`
the rbus stalls on.  The structural ceiling is eleven in flight
(two in the create window, eight LFB, one DC); the fifth concurrent
held response is a `$fatal` tripwire, the aq_rvv_vpu_rtu_arb
remedy -- loud in every future sim, not a silent drop -- and a
second tripwire asserts the exclusivity the merge relies on: dead
as written, there so a future edit that breaks the construction
dies loudly instead of double-driving the merged forward.  No
flush: a held response is a committed load's data -- the load has
been to memory and back, and the value must land in the FPR
whatever flushed behind it; the rbus's `fpr_wb` registers are
equally unflushed.  The switch stays in aq_core.v: `resp_vld`
arrives pre-gated, so with the switch off every arm here is dead.

### The wiring: the gate, the renames, the merge, the mirror

At the `aq_vpu_top` instance the func[10] arm leaves the VPU's
response bundle: `.lsu_vlsu_data_vld (rvv_mem_via_lsu ?
(lsu_vlsu_data_vld & ~lsu_vlsu_func[10]) : lsu_vlsu_data_vld)` --
the scalar float load's response pulse stays out of the legacy
chain under the switch, what is left for the VTB to drain is the
vector response, and with the switch off the gate is a
pass-through.  The presentation ports at the same instance are
renamed raw -- `legacy_fp_fwd_*`, `legacy_fp_wb_*`,
`legacy_fp_wb1_*`, `legacy_fp_vex1_stall`, the rtu ports' 2dq
pattern -- so the merge point is explicit.  The instance itself
sits in aq_core: `resp_vld` is the pre-gated conjunction
`rvv_mem_via_lsu & lsu_vlsu_data_vld & lsu_vlsu_func[10] &
!lsu_vlsu_expt_vld` (the FLS bit per aq_vlsu_lsu_if.v:490, the
same-cycle exception suppression per :1122), and its outputs merge
onto the presentation nets: `vpu_vidu_fp_fwd_*` and
`vpu_vidu_fp_wb_*` take the presenter's arms, the WBT's wb1 derives
from the presented forward exactly as the rbus used to derive it
from its own, and `vpu_vidu_vex1_fp_stall` ORs `hold_busy` in.

The registered write joins the LSU-side forward under the same
ownership key: `vlsu_lsu_fwd_vld = rvv_owns_lsu_wdata ? 1'b0 :
(fp_ld_arb_wb_vld | vpu_vlsu_fwd_vld)`, with the data and reg
muxes keyed the same way -- the presenter's T+1 is exclusive with
the rbus's mirror by construction, and the scalar float store's
operand capture (`dc_fwd_fpu`, `stb_fwd_vld`) reads the FLD result
here, not from the VPU.  The filelist gains the module; it is
switch-free, in lsu/rtl.

The unit bench, `tb_aq_fp_ld_wb_arb`, drives the contract cycle by
cycle with hand-computed expectations: pass-through (fwd in the
pulse cycle, the registered wb one later), hold-then-present in
arrival order, the four-slot fill/drain including the enqueue that
shares the head's dequeue cycle at a full skid (the accept arm
that keeps the fifth response from tripping), back-to-back
pass-throughs, and a held response across a six-cycle contention
streak; the overflow tripwire is deliberately not driven -- it is
the safety net.  `run_unit.sh`'s cross-directory fallback compiles
it against lsu/rtl: 71 -> 72.  The case set is pinned and grows
additively: mk_fpseq's `ldpress` is the F5 pressure case -- two
independent fadd.d chains interleaved with eight independent FLDs
(adjacent DC hits), so the load responses and the VPU's registered
writebacks land in the same window and the presenter has to steer
around the rbus, not through it.  Every stored word is read back
and checked; the sig is `0000 4020 0000 0000 0000 0000 0010 0000`
(f8's final 8.0 at the family position, zero mismatch, sixteen
words checked), and the expectation is mode-independent: the
legacy path and the presenter must agree.

### The OFF pin: measured on clean models, then re-pinned

Both pins moved on the first builds: ON `3ce367dc` -> `703adf34`,
OFF `42e46c58` -> `bdaa7f72`.  Nothing was accepted until the OFF
delta was measured -- and the measurement itself had to be done
twice.  The first reference tarball was contaminated: `b.sh` never
cleans obj_dir, and intermediate F5 development builds had left a
stale partition behind --
`Vtb___024root__DepSet_ha183790c__7__Slow.cpp`, the then-current
arb's rand-reset DepSet, a file the arb-free 2dt design never
emits -- so the `ls`-glob tarball captured the stale 99th file
into both models' tarballs, and the "arb-free" reference
extraction held exactly one arb-mentioning file, the stale
partition's `VL_RAND_RESET` of q0..q3/cnt/wb_*_r.  The binaries
were never in doubt -- the fresh `Vtb.mk` lists only fresh objects
-- but the model diff was.  Both models were then rebuilt from
wiped obj_dirs: the stashed 2dt tree, switch off, reproduced
`BUILD_OK sw0 42e46c58` bit-exact -- 98 files, zero arb mentions
-- and the F5 tree reproduced `BUILD_OK sw0 bdaa7f72` -- 98 files,
13 arb-mentioning files, 80 arb lines.  The clean models share
their 98-file name set exactly; 31 files differ in content.

Every delta is one of three measured kinds (raw +5435/-4945
lines, +1333/-843 unexplained after digit-and-whitespace
normalization, the cancelled remainder renumbering and exact
re-emission -- the 2dt cascade kind).  The presenter lives: all 80
arb lines are new, the reference has zero -- the skid and the
registered half allocate (q0..q3, cnt, wb_vld_r/wb_data_r/
wb_reg_r: declarations, `VL_RAND_RESET`s, syms and scope entries),
the tripwires' `$fatal` strings and `VL_STOP_MT` sites, and the
folded logic's expression remnants.  The renames:
`vpu_vidu_wbt_fp_wbN_vld` disappears from the model (8 kinds, 25
lines) and the `legacy_fp_*` names appear (36 kinds, 105 lines --
the renamed reads plus the merge's new uses).  And the
forward-fanout re-emission: the merge rewires the consumer of the
VIDU WBT read-data trees, so the inlined `x_aq_vidu_vid_wbt_fp`
scope's `read_data_N` expressions are re-emitted around the new
mux -- 432 added, 356 deleted normalized lines -- with fdsu
(94/102), fcnvt (15/13), vpu (57/158) and the MDU divider's
hoisted function locals (`__Vfunc_...qclr...`, the `vlSelfRef.`
prefix move and the re-emitted masks, 30/30) shifting in the same
cascade.  The FPU and MDU RTL are untouched -- the git diff is
aq_core.v, the filelist line and the new module -- so this is
codegen movement around the rewired consumer, not logic change,
and the OFF suite's bit-identity below is the behavioral proof.

The root cause is 2dt's boundary, one step wider.  aq_core reads
the presenter's outputs -- the merge assigns, the wb1 derivation,
the fwd mirror, the stall -- so the cell cannot early-DCE whatever
the switch's value; with the switch off `resp_vld` is constant 0,
pass, enq, deq and accept all fold to 0, the skid holds reset and
the registered half stays clear, but the allocations remain and
the fanout re-emission is the wiring's own shadow.  The module
header predicted exactly this -- the 2ds lesson cited in place:
the ON pin moves regardless, the OFF pin is measured and, if it
moves, re-pinned -- so no comment needed rewriting.  The remedy is
2dn/2dt's: the OFF pin re-pins once, `42e46c58` -> `bdaa7f72`,
with the full fresh OFF gate suite below.

### Both pins move: every gate fresh, both suites green

Builds, from `gen_rtl/rvv/regress`: `python3 programs/sw.py on &&
JOBS=8 ./b.sh` -> `BUILD_OK sw1 703adf34`, full md5
`703adf34133efa9a3069eeeb7482ce83`; `python3 programs/sw.py off &&
JOBS=8 ./b.sh` -> `BUILD_OK sw0 bdaa7f72`, full md5
`bdaa7f728d49a0e7d430ddaec05fb507`.  The bit-reproduction proofs:
the stashed 2dt tree, switch off, rebuilt from a wiped obj_dir,
reproduced `42e46c58` exactly (full md5
`42e46c58cb77c7a1ec9bd1b74ea81509`), and both smoke builds below
reproduced their pin binaries byte-for-byte.  The tree is left ON.
Both pins moved, so nothing transfers: every gate ran fresh, on
both.

The session's runners were rebuilt from the pinned recipes and
validated before the full runs: twofsd's pinned sig reproduced on
the 2dt binaries, the kinds expectations verified line-for-line
against the r2b_caseset.md table, the pcqdly checker proven on
positive and negative controls, and ab-18's normalization
cross-checked against the recovered runner spec -- the label-strip
on raw records for the A/B form, the pinned six-group projection
untouched.

Acceptance, from `gen_rtl/rvv/regress` and the session's runners:

* ON, `vtb_sw1_703adf34`: FP/mix 16/16 (`F1FP_DONE 2du_f5_on`),
  ldpress green on its mode-independent sig, twofsd on its pinned
  sig -- the first gate evidence for the live presenter: the FLD
  responses and the VPU's registered writebacks landing in one
  window, steered around the rbus; kinds 11/11 (`KINDS_DONE
  2du_on`), bit-identical to the pinned table; ab-18 18/18, the
  label-normalized diff empty against both the `3ce367dc` ON
  record and the `f35d621c` ON record -- the 2ds-era record
  re-measured and re-matched, so the records themselves are proven
  stable; the pcqdly matrix 43/43 (`MATRIX_DONE 2du_on`),
  per-combo identical to the pinned table; `run_unit.sh` 72
  passed / 0 failed / 0 skipped; `run_core_smoke.sh` rc=0
  (`RVV_R2_PASS`, `RVV_R3_PASS`), the smoke binary byte-identical
  to the pin.
* OFF, `vtb_sw0_bdaa7f72`: FP/mix 16/16 (`F1FP_DONE 2du_f5_off`)
  -- the ten FP rows bit-identical to the ON run's, the family
  mode-independent, and the six mix rows reading all-zero, 2dh's
  documented switch-off non-completers (the mix table is a
  switch-on measurement, not an F5 gate); kinds 11/11
  (`KINDS_DONE 2du_off`); ab-18 18/18, the label-normalized diff
  empty against both the `42e46c58` OFF record and the `999073e9`
  OFF record -- the re-pin's core proof: the live presenter
  changes no behavior; `run_core_smoke.sh` rc=0 (`RVV_R2_PASS`,
  `RVV_R3_PASS`), the smoke binary byte-identical to the pin.

No committed case moved; the generator grows additively (ldpress),
and the pinned tables hold.  The documented residuals stay as they
were: FP store page fault, flush during `FLD`.

Next on the F-plan: F6 (2dv) -- the RF backend lets the legacy FPR
and a future Unified Math RF swap behind one interface.

## 2dv. F6: the RF backend interface over the legacy FPR; the wrapper inlines to nothing and both pins reproduce byte-for-byte

The map's F-plan F6, the sixth P2 step: "RF backend -- allow
legacy FPR / future Unified Math RF to swap behind one interface."
The port list IS the interface: a new aq_vidu_vid_rf_backend
(vidu/rtl) presents the legacy file's own 3R/1W contract -- the
three dispatch read addresses dp_gpr_fp_src0/1/2_reg with their
combinational operand data gpr_fp_dp_src0/1/2_data, the single
write port vpu_vidu_fp_wb_{data,reg,vld}, the clock-gating pins --
and the register file behind it is an implementation detail.  The
first implementation is the legacy file, unmodified and still in
place: aq_vidu_vid_gpr_fp (vidu/rtl/aq_vidu_vid_gpr_fp.v) -- 32
gated cells (aq_vidu_vid_gpr_reg_fp), a one-hot write decode
(aq_idu_expand_32 over the write reg, qualified by the vld), and
three combinational 32:1 read muxes.  A future Unified Math RF --
one physical file serving the scalar f0..f31 and the RVV math rows
-- replaces x_aq_vidu_vid_gpr_fp inside and nothing outside moves:
the VIDU's one instantiation site (aq_vidu_top.v), the dispatch
read addresses including the FSD store-data operand, and the
merged writeback that drives the write port (aq_core.v:3012-3014
-- the rbus's registered write and the F5 presenter's, exclusive
by construction) all speak this port list.

The contract the port list pins, cycle by cycle.  Reads are
combinational, in the dispatch cycle: a cell passes its own
same-cycle write data out (aq_vidu_vid_gpr_reg_fp.v:81,91), so a
read of a register written this cycle sees the new value -- the
write-through the dispatch RAW logic counts on.  The write is one
port, registered: the write lands at the posedge ending the vld
cycle, readable from the next cycle on.  f0 is an ordinary
register here (the case set pins "f0 is not a zero register"),
f31 the top of the file.  The cells are clock-gated
(gated_clk_cell), the write the only state change.  The wrapper is
switch-free (the rvv_mem_via_lsu switch lives in aq_core.v) and
logic-free by design: it adds a boundary, not a gate -- anything
it computed would be an unnamed contract change.  The site swap
was one word (the module and instance name at aq_vidu_top.v, the
connection list untouched, the port names identical); the filelist
gains the module; run_unit.sh's -y search gains vidu/rtl and
clk/rtl so the bench chain resolves (the backend -> the legacy
file -> the cells -> the gate cell).

The unit bench, tb_aq_vidu_vid_rf_backend, drives the interface
cycle by cycle with hand-computed expectations -- a useful
property of the file's design keeps it flat: the written register
reads identically in its write cycle (through the cell) and one
edge later (registered), so every step's expectation serves both
the pre-edge and post-edge check.  Twelve steps, 72 checks: f0
written and read back (f0 is not a zero register), write-through
and the registered half, the decode's edges (f17, f31), three
independent muxes in one cycle, vld=0 offering data and capturing
nothing, last-write-wins, the write never disturbing another
port's read, and the final state isolating every register.
run_unit.sh: 72 -> 73, 0 failed, 0 skipped.

### The finding: identity, measured at every level

Both builds reproduce the 2du pins byte-for-byte: ON BUILD_OK sw1
703adf34 (full md5 703adf34133efa9a3069eeeb7482ce83, cmp-identical
to the saved golden), OFF BUILD_OK sw0 bdaa7f72 (full md5
bdaa7f728d49a0e7d430ddaec05fb507, likewise).  The obj_dir was
wiped before each build -- the 2du contamination lesson -- so both
models are clean builds.  A byte-identical binary from a changed
tree is a claim that needs its mechanism, so the wrapper's
footprint was measured at every level:

* compiled: ver.d lists vidu/rtl/aq_vidu_vid_rf_backend.v -- the
  build read the new tree, not a cached model;
* model source: the wrapper appears only as the flattened
  identifier level --
  tb__DOT__...__x_aq_vidu_top__DOT__x_aq_vidu_vid_rf_backend__DOT__
  x_aq_vidu_vid_gpr_fp__DOT__... -- 586 lines in 10 files of the
  OFF model, the measured side, all the one form: the inliner
  renaming the FPR-chain variables through the added hierarchy;
* nothing else: pairing the fresh OFF model against the clean 2du
  OFF model (identical .h name sets, the same 86+11 partition
  shape, the DepSet hash ha183790c -> hfe20aad3 the only name
  change) and removing exactly that identifier level, the paired
  normalized diff is empty -- all 97 source files byte-identical;
* object code: zero backend strings in either binary (strings |
  grep -c rf_backend = 0) -- the identifier level has internal
  linkage and vanishes at compilation;
* binary: identical machine code, identical data, the pin's md5.

The convention then applies in its strongest form: cmp-identical
binary, the prior table transfers.  No pin moved, nothing to
re-pin, no model delta to classify beyond the identifier level.

### The gates: transfer by identity, the unit fresh

Both pins cmp-identical, so the 2du gate tables transfer wholesale
-- the identical bytes cannot gate differently: FP/mix 16/16
(incl. ldpress and twofsd), kinds 11/11, ab-18 18/18 against both
records per pin, the pcqdly matrix 43/43, and the smoke R2/R3, on
both pins.  The fresh evidence for the step is the unit suite: 73
passed / 0 failed / 0 skipped, the new bench the only place the
wrapper's hierarchy exists to be exercised -- under iverilog the
boundary is real (the bench compiles the backend against the
legacy file and the cells), under Verilator it inlines to nothing.
No new sim case: zero behavior change, and the pinned FP cases
already drive the FPR through every dispatch read and every merged
writeback.  The documented residuals stay as they were: FP store
page fault, flush during `FLD`.

Next on the F-plan: F7 (2dw) -- delete the legacy VLSU VTB/SSEG
resources no longer used.

## 2dw. F7: the segment forms trap at decode, the SSEG machinery leaves the tree, and both pins re-pin; the whole-register load names the F8 gap

The map's F-plan F7, the seventh and last P2 step: "legacy VLSU --
delete the VTB/SSEG resources no longer used."  The step is two halves
in one commit.  The decoder half closes the instruction-set side: a
unit-stride segment access -- nf != 0 on a vector load/store -- is
illegal now, one line in `aq_rvv_decd.v`'s load/store decode (:812-813)

    if (!f_whole_r)
        op_legal_r = op_legal_r && (nf == 3'b0);

-- with the whole-register accesses exempt through `f_whole_r` (lumop
01000: there nf is the register count of vl2re/vl4re/vl8re, not a
segment field) and the mask accesses already carrying their own nf==0
check.  The comment above the line is the rationale: the only vector
memory engine is the sequencer (`aq_rvv_lsu_seq`: one vd, no nf
handling), so a dispatched segment would silently execute as nf=0 and
drop every field past the first; the trap makes that a visible illegal
instead.

The deletion half removes what a dispatched segment would have needed.
The SSEG state machine and its plumbing leave the tree: the
`sseg_cur_state` FSM and the `sseg_fwd_data` forwarding path, the
create/merge/forward cluster, the entry typing (`entry_sseg_type`,
`dc_sseg_first`, `sseg_nf3_part`), the `aq_vlsu_data_trans.v` module
(git-rm, 201 lines), the sseg ports off `aq_vlsu_vtb_entry`, and the
port chains through `aq_core`, `aq_vpu_top`, `aq_vlsu_top`, `aq_lsu_top`,
`aq_lsu_dc`, `aq_lsu_ag`, the align buffers, and the VLSU's LSU
interface (`aq_vlsu_lsu_if.v`, 654 lines) -- seventeen `.v` files in
all (thirteen design files, the three decoder unit benches, `tb.v`),
+100/-1486, the tb probe losing its sseg field and the filelist the
module.  What survives is deliberate: the VTB's ordinary writeback.
The one sseg-named survivor is `sseg_wb_sel`, the one-hot "which entry
writes back" encode feeding `wb_sel` (`aq_vlsu_vtb.v:970-991`) -- live
logic that carries the prefix; and the `vlsu_sseg_vm_*` cluster in the
same file is pre-existing dead text (Verilator prunes it from both the
2dv and the 2dw models, zero occurrences each), left alone as out of
scope.

### The two cases: the trap, and its whole-register contrast

The chosen case shape is the pair, both runtime programs against the
existing binaries, additive to the generator and the runners (2du's
ldpress precedent): `segtrap` and `segwhole`, two new `mk_fpseq.py`
modes (41 and 52 words).

`segtrap` grows the kinds to twelve (`r2b_caseset.md`): the skeleton's
mstatus-0x200 branch (VS=Initial, the enabled state the skeleton's own
`vsetvli` at `mk_fpseq.py:377` executes under), then the one-instruction
body `vlseg2e8.v v8,(a0)` -- `0x22050407`, nf=1 -- so the trap lands at
mepc 0x68.  Both pins read

    0002 0000 0068 0000 0407 2205 7ac0 0000

-- mcause 2, mepc 0x68, mtval the faulting encoding, the marker.  The
row is switch-independent by construction: the trap fires at decode,
ahead of the LSU path the switch selects.  On pre-2dw binaries the kind
is not defined -- the encoding was legal there -- and the runner gates
it on the 2dw pins only.

`segwhole` grows FP/mix to seventeen: the legal contrast, `vl2r.v
v8,(a0)` -- `0x22850407`, nf=1 but `f_whole_r` -- over 32 seeded bytes
(0x2400-0x241F, the 01..20 pattern), spilling v8 to 0x2420 and v9 to
0x2430.  ON reads

    0bad 0000 0201 0403 0000 0000 0000 0000

-- v8's first word read back (0x04030201), v9's two words zero; OFF
reads all-zero, the documented switch-off vector non-completion (the
mix rows' precedent).  The v9 gap is not this step's: the same partial
row comes off the 2dv ON golden (`vtb_sw1_703adf34`), so the second
register never filled before the deletion either -- the sequencer's
one-vd, no-nf handling is the constraint, the trap comment's reason the
segment forms trap.  Filling v9 is the deferred F8 candidate (the VTB
entry mechanism plus the shadow traffic); when it lands, the row flips
to `0bad 0000 0201 0403 1211 1413 1615 1817`.  At decode the op is
untouched by the deletion, so the case doubles as the old/new A/B row.

### The finding: measured model forensics, both pins

Both pins moved, so both got the full measurement.  Build: ON BUILD_OK
sw1 c780897d, full md5 `c780897d082592ec05bb4918b1686706`; OFF BUILD_OK
sw0 174f9bf6, full md5 `174f9bf660e7d762c4ca4ef17a55b33e`.  Per-file
bucketing is blinded by a DepSet repartition -- content moves between
generated files, and the ON pair's reference is the 2dv-on wt2dv build
`bcf0e571`, the path-leak artifact -- so the classification is
corpus-level identifier accounting over the 97-file models, tree roots
normalized on the ON pair: moved code cancels, and only real deletion
and addition survive.

* ON pair (`bcf0e571` -> `c780897d`): sseg 340 -> 6, data_trans 133 -> 0.
* OFF pair (`bdaa7f72` -> `174f9bf6`): sseg 364 -> 6, data_trans 133 -> 0.
* The six survivors, on both pairs, are one signal:
  `...x_aq_vlsu_vtb__DOT__sseg_wb_sel`, unchanged 6 -> 6 -- the
  retained writeback select above.  Every other sseg leaf went: 24 of
  25 leaf names, the FSM (`sseg_cur_state`, 72 occurrences in the OFF
  reference), the forwarding path (`sseg_fwd_data`, 84), the
  create/merge cluster, the entry typing.
* The leftovers are scheduling, not logic: the 8-leaf
  `lfb_entry_bus_rdy_x` ready aggregation is now also evaluated in a
  second NBA sub-pass (`___nba_comb__TOP__212` beside `__171`: 34 -> 42
  occurrences of the same expression over the same leaves),
  `mmu_xxu_pa_vld` gains one occurrence, and the decoder/IDU private
  temporaries move by -1..-3 with unstable sign between the pairs --
  Verilator re-scheduling the rewired LSU interface, behavior-neutral
  by the batteries below.

### The gates: everything fresh, both pins

* ON, `vtb_sw1_c780897d`: FP/mix 17/17 (`F1FP_DONE 2dw_on`) -- the ten
  FP rows bit-identical to the family's, segwhole on its pinned partial
  row; kinds 12/12 (`KINDS_DONE 2dw_on`), segtrap on its row,
  bit-identical across the switch states; ab-18 18/18, the
  label-stripped rows identical to the `703adf34` ON record; the pcqdly
  matrix 43/43 (`matrix_2dw_on`); `run_unit.sh` 73 passed / 0 failed /
  0 skipped -- the decoder benches (`tb_aq_rvv_decd`,
  `tb_aq_rvv_mem_legal`, `tb_aq_rvv_mem_sem`) grew the segment
  expectations; `run_core_smoke.sh` rc=0 (`RVV_R2_PASS`, `RVV_R3_PASS`).
* OFF, `vtb_sw0_174f9bf6`: FP/mix 17/17 (`F1FP_DONE 2dw_off`) -- the
  ten FP rows bit-identical to the ON run's, the six mix rows and
  segwhole reading all-zero, the documented switch-off non-completers;
  kinds 12/12 (`KINDS_DONE 2dw_off`), segtrap on its row; ab-18 18/18,
  the label-stripped rows identical to the `bdaa7f72` OFF record
  (DIFF_EMPTY, zero NO-OUTPUT) -- the deletion changes no OFF behavior
  either; `run_core_smoke.sh` rc=0 (`RVV_R2_PASS`, `RVV_R3_PASS`).

No committed case moved; the generator grows additively (segtrap,
segwhole), the runners grow their rows (kinds eleven -> twelve, FP/mix
sixteen -> seventeen), and the pinned tables hold.  The documented
residuals stay as they were: FP store page fault, flush during `FLD`.

Next on the F-plan: nothing -- F0 through F7 are done and the P2 list
is closed.  What the work names for later is F8, the VTB entry
mechanism and the shadow traffic that fills v9, segwhole's measured
gap.

## 2dx. F8: the whole-register forms walk their full register count; the sequencer takes the form's own bound at its own EEW, EEW!=SEW traps at decode, and both pins re-pin

The map's F-plan F8, the follow-on 2dw's measurement named: fill the
register the whole-register load skipped.  The 2dw guess at the
mechanism -- "the VTB entry mechanism plus the shadow traffic" -- was
wrong; the entries and the traffic were fine, and the gap was one
number.  This step finds the number, feeds it to the sequencer at the
same strobe it captures everything else, traps the one corner the
number cannot cover, and pins the store side with a new case.

### The finding: the bound the sequencer captured

The walk's inputs came straight from cp0 -- the `aq_rvv_lsu_seq`
instance read `.sew (cp0_idu_vsew[1:0])`, `.vl (cp0_idu_vl)`,
`.vstart (cp0_idu_vstart)`, the same source the AG's splitter steps.
The whole-register forms ignore vtype by architecture -- no vl, no
vstart, no tail, nf the register count, the EEW in the encoding's
width field -- so cp0's vl is whatever the last `vset*` left behind:
`vl2r.v v8` after `vsetvli x0, 16, e8 m1` walks vl=16 at SEW=8,
sixteen bytes, one register, and v9 keeps its reset zeros --
segwhole's 2dw row, word for word.  Nothing else in the path knows a
register count: the merge already crosses registers (`vreg = vd +
off/16`, `aq_rvv_lsu_merge.v`), the beat handshake is
register-blind, and the AG's splitter steps the vl/vstart the
sequencer captured (`aq_lsu_ag.v:1636-1637`).  The bound is the whole
fix.

### The fix: one mux ahead of the instance, one trap at decode

`aq_core.v`, one block ahead of the instance (:3062-3091), the same
live re-decode shape as the store bit at :3059 -- the sequencer
captures its inputs on the start strobe, so the re-decode names the
walk's bound the same way it names the direction.  `rvv_mem_whole`
detects the forms (mop 00, lumop/sumop 01000, both opcodes; mop 00 is
part of the re-decode because on the strided and indexed forms
inst[24:20] is rs2/vs2, and a stride register x8 would otherwise read
as lumop 01000), and the three inputs mux:

    wire [7:0]  rvv_lsu_seq_vl_in     = rvv_mem_whole
                                        ? (rvv_whole_bytes >> rvv_mem_eew)
                                        : cp0_idu_vl;
    wire [1:0]  rvv_lsu_seq_sew_in    = rvv_mem_whole ? rvv_mem_eew
                                                      : cp0_idu_vsew[1:0];
    wire [6:0]  rvv_lsu_seq_vstart_in = rvv_mem_whole ? 7'd0
                                                      : cp0_idu_vstart;

with `rvv_whole_bytes = (nf+1) << 4` (VLEN=128) and the instance's
`.sew/.vl/.vstart` rewired to the `_in` wires.  The bound is
`(nf+1)*16` bytes expressed in EEW elements: `vl2r.v` e8 walks 32,
`vl1re16.v` e16 walks 8, `vl8re8.v` walks 128 -- the 8-bit counter's
ceiling holds, the LMUL8 precedent.  seq, merge, AG, DC, VTB:
untouched.

The corner the bound cannot cover: the walk runs at the form's own
EEW while the AG's splitter steps vtype's SEW, and the two beat
counts agree only while EEW == SEW.  Anything else leaves the
splitter short of its last beat, and the next vector access waits on
a walk that never ends.  Muxing the AG's `vlsu_lsu_vsew` instead is
not safe -- scalar traffic flows through EX1 during the walk and
clears `rvv_idu_ex1_inst`, so a real-time mux loses the form's EEW
mid-walk -- so the mismatch traps at decode, one line in
`aq_rvv_decd.v`'s whole branch (:795):

    op_legal_r = op_legal_r && (width[1:0] == rvv_vsew[1:0]);

The trap turns the would-hang corner into a visible illegal, the 2dw
segment-trap precedent, and it makes the invariant total: a legal
form's EEW equals the cp0 SEW the AG steps, in every state -- vill
(the whole forms are vtype-independent, so the vill merge exempts
them, and `rvv_vsew` holds the last good value, the one the matching
row ran under), the reserved vsew values, all of it -- so nothing
hangs.  The cost is stated plainly: the ISA's whole forms are legal
at any vtype, and this decoder now requires the matching SEW -- an
implementation constraint made visible, carried in the benches'
fork/overlay layers, not the generated oracles.

### The two rows: segwhole flips, segwholest is new

`segwhole`'s ON row flips to

    0bad 0000 0201 0403 1211 1413 1615 1817

-- v9's two words fill (0x3008 = 0x14131211, 0x300C = 0x18171615),
v8's word and the marker unchanged, OFF still all-zero (the
non-completer precedent).  2dw's forward-look row above had the v9
words' byte order transposed and v8's first word mistyped (`0102` for
`0201`); corrected in place to the measured row.

`segwholest` is new, the store-side mirror -- `mk_fpseq.py` mode,
segwhole's shape: the fill stays with the plain unit-stride `vle8`
(two loads, v8 and v9, decoupled from F8), then `vs2r.v v8` (nf=1,
sumop 01000) stores both registers, and scalar `lw` reads the target
back.  Seeds 0x21..0x40 at 0x2440-0x245F, target 0x2460.  ON reads

    0bad 0000 2221 2423 3231 3433 3635 3837

-- v8's word, v9's two words, the marker; OFF reads all-zero.
FP/mix grows to eighteen.

The decoder unit benches grow with the trap, all three in the
coverage layer over the untouched generated oracles (`gen_rvv_* --check`
PASS).  `tb_aq_rvv_decd`'s whole rows now run each under its matching
SEW -- the block opens on an e16 `setv` for the vl1re16/vill rows, an
e8 `setv` carries the vl2r/vl4re8/vs1r/vs2r rows, an e32 `setv`
ahead of the vs1r-width row (the 2dw width rule fires alone, not the
new trap), and the late `vl4re8 vd+nreg>32` illegal gains an e8
`setv` ahead of it so the trap stays out of its way -- with three new
rows: `vl2r.v`, `vs2r.v`, and `vl1re8` at SEW != EEW, the new
illegal.  `tb_aq_rvv_mem_legal`'s `legal_fork` grows the 2dx conjunct
(`width[1:0] == vsew[1:0]` on the whole keys; the 5120-key sweep pins
vsew=e32, so the whole keys that stay legal are the e32 loads
`vl1re32/vl2re32/vl4re32/vl8re32`, and every whole store traps).
`tb_aq_rvv_mem_sem`'s sweep gains the coverage line beside the 2dw
precedent (`key_fam == 4 && eew_l2 != sew_l2` => exp_ill).

### The gates: everything fresh, both pins

Build: ON BUILD_OK sw1 39c7449a, full md5
`39c7449a31a4b13069baf61bd069e3d7`; OFF BUILD_OK sw0 2e9015bd, full
md5 `2e9015bdc4a10fd800b2523dd45f85e4`.

* ON, `vtb_sw1_39c7449a`: FP/mix 18/18 (`F1FP_DONE 2dx_on`) -- the
  ten FP rows bit-identical to the family's, the six mix rows on
  their rows, segwhole on its flipped row, segwholest on its new row;
  kinds 12/12 (`KINDS_DONE 2dx_on`), segtrap on its row; ab-18 18/18,
  the label-stripped rows identical to the `c780897d` ON record; the
  pcqdly matrix 43/43 (`MATRIX_DONE 2dx_on`); `run_unit.sh` 73 passed
  / 0 failed / 0 skipped; `run_core_smoke.sh` rc=0 (`RVV_R2_PASS`,
  `RVV_R3_PASS`).
* OFF, `vtb_sw0_2e9015bd`: FP/mix 18/18 (`F1FP_DONE 2dx_off`) -- the
  ten FP rows bit-identical to the ON run's, the six mix rows and
  segwhole and segwholest reading all-zero, the documented switch-off
  non-completers; kinds 12/12 (`KINDS_DONE 2dx_off`), segtrap on its
  row; ab-18 18/18, the label-stripped rows identical to the
  `174f9bf6` OFF record (DIFF_EMPTY) -- the bound changes no OFF
  behavior; `run_core_smoke.sh` rc=0 (`RVV_R2_PASS`, `RVV_R3_PASS`).

No committed case moved; the generator grows additively (segwholest),
the runner grows its rows (FP/mix seventeen -> eighteen), and the
pinned tables hold.  The documented residuals stay as they were: FP
store page fault, flush during `FLD`.

Next on the F-plan: nothing -- F8, the one item 2dw named, is done,
and the P2 list and its follow-on are closed.

## 2dy. The post-2dx review: F8 re-marked datapath-done/semantics-open, the whole-form deviations recorded, and the M/A mainlines pinned

Doc-only: no RTL, no case, no build -- the pins stay `39c7449a` on /
`2e9015bd` off, every table above holds.  This step is the record of
the review between 2dx and the next code step.

F8's datapath is done (2dx above); its semantics are not.  Two spec
deviations, both on the 2dx pins' record, are now the open items:

* The store lock: whole-register stores execute only at SEW=8.  The
  2dx decode line (width[1:0] == rvv_vsew[1:0], `aq_rvv_decd.v:795`)
  meets the store's width==000 line, so `vs1r/vs2r/vs4r/vs8r` are
  e16/e32/e64 illegal.  The spec's whole forms consult no vtype: the
  Linux vector context save shape -- `vsetivli` e32 then `vs8r.v` --
  is rejected today.
* The vstart zero: the 2dx mux forces the whole walk's vstart to 0.
  The spec moves EVL = NFIELDS x VLEN/EEW elements from vstart to
  EVL-1, and nothing at vstart >= EVL; the implementation full-walks
  -- a restart after a mid-walk trap would re-execute completed
  elements, and vstart >= EVL writes instead of no-op.

The M1 acceptance, six rows, four red on the 2dx pins:

| row | spec | 2dx pins |
| --- | --- | --- |
| `vs8r.v` at e32 | 128 B written | illegal (red) |
| `vl2re8.v` at e64 | 32 B read | illegal (red) |
| `vl1re8.v` at VL=0 | 16 B read | 16 B read (green) |
| whole form at vill | accepted | accepted (green) |
| `vl2re8.v`, vstart=16 | second register only | both overwritten (red) |
| `vs2r.v`, vstart=32 | no memory write | full write (red) |

The direction is the review's diagnosis, now the map's M-plan: the
LSU has no memory descriptor of its own -- `vlsu_lsu_vsew` is cp0's
SEW, the sequencer walks cp0's vl/sew/vstart, and 2dx's whole-form
mux (`aq_core.v:3062-3091`) is the first per-opcode special case on
that road.  M0 latches one descriptor at dispatch (data/index EEW,
EVL/vstart/mask, base/stride/NFIELDS, instruction PC/epoch,
load/store/FOF) and drives the sequencer and the AG splitter from
it: the 2dx mux is its first deletion, the EEW!=SEW trap and the
vstart zero dissolve with it, mixed-EEW unit-stride (`vle8.v` at
e32 must read 4 B, not 16) is the same fix, and the
precise-exception restart (M4) needs the descriptor's vstart/EVL to
close.  The map pins the M0-M6 and A0-A6 mainlines, the P0-P4
priorities and the B0-B5 PPA baselines (B4 = b9f9508).

Next on the F-plan: superseded -- the M-plan and the A-plan are the
plan (`r2b_investigation_map.md`); M0's design sketch comes before
any RTL.

## 2dz. M0: the memory descriptor's one live leak closes; the sequencer exports its captured EEW and both pins re-pin

The sketch 2dy promised found the descriptor already in the tree, in
two halves, one wire short of the review's diagram.  The element half
is the sequencer's pend capture (pend_sew/vl/vstart/vd/store at the
IDU handover strobe, aq_rvv_lsu_seq.v:327-334, installed at fire), and
its vl and vstart already flow captured: seq_vl/seq_vstart feed the
LSU (aq_core.v:1954, :1959) and the AG's splitter steps them
(aq_lsu_ag.v:1636-1637).  The address half is the AG's request
buffer: vs_start latches src0/src2/func/pc/sew/lmul (aq_lsu_ag.v:1001)
and the beats run out of it (ag_pipe_*, :1139/:1155).  The one live
leak was SEW -- aq_core.v:2936 drove vlsu_lsu_vsew from cp0_idu_vsew,
the AG's request-buffer create read it live (ag_sew's vector arm,
:756, latched :1001), and from there the element lane mask (:688),
the vsplit (:1635), the wdata shift (:1804) and the DC (:1968) all ran
at vtype's size.  That one live read is the whole-form trap's one-line
reason (aq_rvv_decd.v:795) -- 2dy's cost, now one wire.

The fix is the leak's size.  Three files, +25/-5, zero behavior
change.  The sequencer grows one output -- seq_sew[1:0], assigned
pend_sew beside the seq_vl/seq_vstart exports (aq_rvv_lsu_seq.v:73,
:207) -- and aq_core routes it: one wire, one instance port, and the
:2936 assign becomes `vlsu_lsu_vsew = rvv_lsu_seq_sew`.  The timing
holds by construction: the AG reads the wire only while a vector
access is in flight (ag_vec_inflight, :756), the create strobe is the
seq's own fire, and at that cycle pend_sew holds this access --
captured at the handover, held through the walk (fire clears pend_vld,
not the pend data).  With nothing in flight the AG's scalar arm runs
and the value is don't-care.  The unit tb grows the port
(tb_aq_rvv_lsu_seq.v, +2).

The pins prove the zero in its strongest form: every row identical,
both sides, new and old binaries run fresh the same session.

* ON, `vtb_sw1_79def287` (full md5 79def287aaf93709eb61c418cb2cbc62):
  FP/mix 18/18 (`F1FP_DONE 2dz_on`) -- segwhole on its flipped row,
  segwholest on its new row; kinds 12/12 (`KINDS_DONE 2dz_on`); the
  pcqdly matrix 43/43 (`MATRIX_DONE 2dz_on`); ab-18 18/18, the
  label-stripped rows identical to the 2dx ON record; `run_unit.sh` 73
  passed / 0 failed / 0 skipped; `run_core_smoke.sh` rc=0
  (`RVV_R2_PASS`, `RVV_R3_PASS`).
* OFF, `vtb_sw0_f1f6d0eb` (full md5 f1f6d0ebc5be4ca3006e61f833c88e1b):
  FP/mix 18/18 (`F1FP_DONE 2dz_off`) -- the six mix rows and segwhole
  and segwholest reading all-zero, the documented non-completers;
  kinds 12/12 (`KINDS_DONE 2dz_off`); ab-18 18/18 identical to the 2dx
  OFF record (DIFF_EMPTY); `run_core_smoke.sh` rc=0 (`RVV_R2_PASS`,
  `RVV_R3_PASS`).

No case moves, no oracle moves, the generator is untouched; the
residuals stay (FP store page fault, flush during `FLD`).

Two reframings the step records.  The 2dx whole-form mux
(aq_core.v:3086-3099) is not deleted, in M0 or later: it is the
descriptor's capture decode, the one place the per-form entries live --
the whole forms' EEW/EVL/vstart today, M2's unit-stride/strided EEW
entry and M3's mask/index entries in the same block.  And the review's
named mem_desc module is not built: the descriptor is the pend capture
plus the AG's request buffer, and re-homing those registers in a new
module is a new path beside an old one -- churn without a behavior or
verification win.  A VLEN256 generator that wants an explicit
interface extracts at the pend_* seam; the map carries the note.

Next: M1 -- the two deletions (the trap, aq_rvv_decd.v:795; the
vstart zero, the mux's vstart arm at aq_core.v:3099) and the six-row
acceptance.  The mechanism the vstart rows need is in place and
commented: the walk starts at the captured vstart
(aq_rvv_lsu_seq.v:362), and `vl <= vstart` retires without a beat and
never touches memory (:368-369).

## 2e0. M1: the whole forms run at full semantics -- two deletions, three fixes, six rows green

The step the 2dy review ordered: `whole-register full semantics: the
EEW!=SEW trap and the vstart zero dissolve; the six rows green`.  Both
deletions land (the decd trap at aq_rvv_decd.v, the mux's vstart-zero
arm at aq_core.v:3105 -- `rvv_lsu_seq_vstart_in` is `cp0_idu_vstart`
unconditionally), and the acceptance needed three mechanisms fixed,
each measured before it was touched.

### The fixes, in the order they were found

**Fix 1 -- the entry's sew is captured at the access's own time, not the
walker's** (aq_lsu_ag.v).  `ag_req_buffer_sew` sat in the shared
capture block clocked by `ag_clk`, whose enable is `gateclk_sel ||
warm_up` -- dead during a vector create.  An arm-N fire whose `dp_sel`
was low never re-captured, so the entry's sew was whatever the vtype
write left: `vl2re8.v` at e64 inherited esew=3, sized its beats at 8
elements and never matched the sequencer's counting; a whole-store fire
saw the sew flip mid-flight.  The sew now lives in its own always block
on `ag_pipe_clk`, captured at `create_dp || warm_up || vlsu_vs_start`,
and `ag_pipe_clk_en` gained the `vlsu_vs_start` arm.

**Fix 2 -- `start` is a level, so a parked instruction re-fires the
walk** (aq_rvv_lsu_seq.v).  The vector instruction waits in EX1 for its
whole walk; every time the sequencer fell back to S_IDLE in that window
it re-accepted the level and re-fired (measured: 9 fires for one
vs2r.v, 2 for a vl1re8.v), and the re-fire's pend fields are garbage.
A `start_consumed` register latches at fire, clears when `start` drops
(and on reset/flush); the accept condition requires `!start_consumed`.
The user-approved consequence: fire counts go from race-dependent to
exactly one per instruction; no signature moves.

**Fix 3 -- the LFB's reply is anonymous; the beat's identity now rides
the entry** (aq_lsu_lfb_entry.v, aq_lsu_lfb.v, aq_lsu_top.v,
aq_lsu_dc.v).  A miss beat pipes down in the same cycle its LFB entry
is allocated, so when the refill data returns the DC stage may hold a
later access -- and `da_stage_tag` was latched unconditionally from the
*live* stage.  Measured (wholevstst): a vle8 walk sat frozen with its
beat's data in hand tagged one beat off (`hit=1` data delivered,
`beat_idx=1` against `beat_no=0`, never consumed).  The entry now
captures `dc_stage_tag` at create (re-captured on a same-doubleword
merge, exactly like `lfb_dc_a3`), carries it on the vldbus in the new
VLD_BTAG field, and `da_stage_tag` selects it under `lfb_data_sel` --
the RTL's own note at aq_lsu_dc.v:2501-2509 said the tag "must instead
carry the tag through the LFB entry"; now it does.  The scalar and hit
paths are untouched (they never look at the tag).

**Fix 4 -- a vector instruction was created as a scalar access in its
own dp-capture window** (aq_lsu_ag.v).  `idu_lsu_ex1_dp_sel` captures
the operands a cycle or more before `idu_lsu_ex1_sel` validates the
issue; in that window `rvv_lsu_ex1_vec` (sel-qualified) is still 0, so
`vlsu_owns_ex1` is 0, `vector_beat_only` is 0 -- and `ag_dc_inst_vld_dp`
never asked for `ag_pipe_inst_vld` at all.  Measured (wholevstst,
pc=0108/010c): vs2r.v at vstart=EVL was dp-captured in exactly that
window behind a fence, and a phantom vector *store* with the
instruction's raw function bits was created in the DC.  The sequencer
correctly ran no walk for the null case, so no beat ever owned the
phantom and `dc_st_reply` held forever (`dc_wakeup_imm`'s
`dc_st_inst & !dc_st_wdata_ready` makes the loop self-sustaining:
reply and wakeup both high, DCS<->REPLY for ever).  The same phantom
fires for loads too (wholevstld's malformed `pa=2420 bv=1` access) --
loads are fire-and-forget so they merely polluted the stage.  The gate
now includes `ag_pipe_inst_vld`: every legitimate create already
carries it (scalar presentation, the live vector slot, and the replayed
request-buffer entry), and nothing valid is lost.

### Acceptance

The six-row table, ON, `vtb_sw1_28f77078`:

| row | case | result |
| --- | ---- | ------ |
| 1 | vs8r.v at e32 writes 128 B | green since 2dx family (wholest8r `0201 0403 3e3d 403f 7e7d 807f`, bit-identical after the fixes) |
| 2 | vl2re8.v at e64 reads 32 B | green (wholee64ld `4241 4443 5251 5453 5655 5857`) |
| 3 | vl1re8.v at vl=0 reads nothing | green (wholev0 `6261 6463 6665 6867 6e6d 706f`) |
| 4 | whole at vill traps | pinned in the decd unit tb |
| 5 | vl2re8.v at vstart=16 loads v9 only | **green this step** (wholevstld `7271 7473 9291 9493 9695 9897` -- v8 keeps its seeds, v9 loads) |
| 6 | vs2r.v at vstart=32 stores nothing | **green this step** (wholevstst `b2b1 b4b3 cecd d0cf c2c1 c4c3` -- all three readback words are the seed's bytes) |

Row 6's pin is the measured correct signature, not the generator's
original docstring value: the docstring computed `0x300C` from a1+20
(`cccbcac9`) while `lw(t3, a1, 16)` reads a1+16, whose seed bytes are
c1-c4.  The comment is corrected in mk_fpseq.py; the machine was right
and the arithmetic in the comment was wrong.

The batteries, `vtb_sw1_28f77078` against `vtb_sw1_9c7a411f`
(pre-Fix-3/4, same Fix 1/2):

* fpseq 39 modes: 37 bit-identical, the two exceptions exactly the two
  repaired rows above; `wholest8r`/`wholee64ld`/`wholev0` bit-identical
  (the fixes did not move the green rows).
* pcqdly matrix: 43/43 PASS on both binaries, zero row diffs
  (reconstructed runner at /tmp/opencode/pcqdly/matrix/, recipes from
  r2b_caseset.md).
* trap kinds: 12/12 bit-identical modulo the tb.v line number in the
  `$fatal` banner (the testbench grew; the assert text is identical).
* ab-18: identical in both switch states (ON vs 9c7a411f, OFF
  `vtb_sw0_cca2f8a6` vs the 2dz pin `vtb_sw0_f1f6d0eb`).
* fpseq 39 modes under OFF: 39/39 identical to the OFF baseline --
  including the whole rows reading all-zero on both, the legacy VPU's
  non-completer reading, unchanged.
* `run_unit.sh` 73 passed / 0 failed / 0 skipped; `run_core_smoke.sh`
  rc=0 (`RVV_R2_PASS`, `RVV_R3_PASS`).

### What this closes and what it does not

M1 is done: the whole forms execute at their architectural EEW and
vstart, empty walks retire without touching memory, and a whole-form
vstart in mid-register walks only the tail.  The LFB's reply identity
is now structural, so the late-reply race cannot return -- the data
names its beat regardless of what the DC stage is doing.

Not in this step, still open: the D-cache remains globally disabled in
this environment (`cp0_lsu_dcache_en` resets to 0, no boot writes
MHCR), so vector misses never install a line -- correct but
re-miss-per-access; scalar and vector share that cost today and the
decision to enable the cache is a PPA/boot-software question, not an
M1 item.  The `vlsu_buf_stall` tie-off, the phantom-create window's
root cause inside the IDU's dp_sel/sel split, and the P0 residuals
(seq trap/vl_upval dangling, FP adapter full-drop, no flush/epoch) are
untouched.

## 2e1. M2: mixed-EEW unit-stride -- the memory forms run at the instruction's own EEW, and the four rows pin it

The step the M-plan's second row names: `vle8.v` at e32 reads 4 B, not 16.
After M0/M1 the whole forms already proved an EEW != SEW walk consistent
end to end, so M2 is not a mechanism, it is the removal of the SEW
assumption from the two places it survived: the sequencer's input mux and
the LSU func's width field.

### The two edits, and why they are one change

**`aq_core.v` -- the seq's sew is the instruction's EEW for every memory
form.**  `rvv_lsu_seq_sew_in` was `whole ? inst_eew : cp0_vsew`; it is now
`rvv_mem_eew` unconditionally.  inst[13:12] is the EEW code itself because
the legal width encodings (000/101/110/111) are injective in their low two
bits, and a reserved width traps in decode before the LSU sees it.  The
mux is not deleted, it is the descriptor's capture decode exactly as 2dz
framed it: the whole forms' EVL entry stays, and what changed is that the
sew no longer has a cp0 arm at all.

**`aq_idu_id_decd.v` / `aq_rvv_lsu_func` -- the func width is the same
EEW.**  `aq_rvv_lsu_func`'s input was vtype SEW (`x_vsew`, cp0's), so a
`vle8.v` at e32 reached the LSU claiming element_size = 4 bytes.  It is
now `vec_width[1:0]` -- the instruction's encoded width, same injective
low bits.  This matters beyond cosmetics because the DC's legacy element
tables (`aq_lsu_dc.v:2244` load re-spacing, `:2302` byte-mask expansion)
fire exactly when element_size != sew: they implement the 0.7.1 VPU's
SEW-slotted register layout, which this path does not implement.  With
func width == seq sew == the instruction's EEW on every vector access,
both tables take their default passthrough and the packed bytes flow
untouched to the sequencer's own lane-mask merge -- the same arrangement
the whole forms already ran green under.  The port is renamed `eew`; the
comment that called the vtype reading "the same by definition" was wrong
the day it was written (the decoder has always accepted EEW != SEW for the
unit forms, tb_aq_rvv_decd.v:592-625) and is corrected.

### What does not change

vl, vlmax and vstart stay cp0's element counts -- VLMAX is per-vtype-SEW
exactly as the spec writes it, and the clamp cases in the battery do not
move.  Indexed forms were not sized at all in this step (the first draft of
this paragraph had the split reversed): per the ISA and the decoder their
data is SEW/LMUL and their index operand is the instruction's width
(EMUL = LMUL x index_EEW/SEW); M3 (2e2) corrects the func/seq width split
and supplies the index.  The decoder's legality is untouched: EMUL =
LMUL x EEW/SEW was already the rule, so nothing newly traps and nothing
newly executes at decode time -- every behavior change is downstream of a
legal encoding that used to execute at the wrong size.

### Acceptance

The four rows, ON, `vtb_sw1_f5a760b0` -- each is a signature only the
EEW-sized machine can produce, and each was first run on the pre-M2 binary
(`vtb_sw1_28f77078`) as a negative control, where it produced the SEW-sized
reading instead:

| row | case | signature | what the pre-M2 machine said |
| --- | ---- | --------- | ---------------------------- |
| 1 | `eewld8`: vle8.v at e32, vl=4 | `2221 2423 1615 1817 1a19 1c1b` | 16 B read: `2625 2827 2a29 2c2b` in bytes 4..15 |
| 2 | `eewst8`: vse8.v at e32, vl=4 | `2221 2423 aaaa aaaa aaaa aaaa` | 16 B written over the aa seed |
| 3 | `eewld64`: vle64.v at e8, vl=4 | `2221 2423 2e2d 302f 3231 3433` | 4 B into v8 only, v9 untouched zeros |
| 4 | `eewvst`: vle8.v at e32, vstart=1 | `2211 2423 1615 1817 1a19 1c1b` | SEW-scaled: prefill kept at 1..3, data at 4..12 |

Row 1 is the M2 row's own claim read two ways: the footprint is 4 B
(bytes 4.. keep the register's pre-fill, not the source's next bytes) and
the elements are packed at EEW in order.  Row 3 is the crossing: EMUL =
m1 x 64/8 = m8, so the four doublewords span v8 and v9 -- the unit-stride
counterpart of wholee64ld, driven by the same machinery.  Row 4 is the
alignment half of the M2 row: element i sits at memory byte base+i and RF
byte i (EEW-scaled), vstart skips pre-start elements in both axes, and a
mid-doubleword first beat carries lanes `00001110`.  Row 4's pin `2211`
is the measured correct first halfword: elements 1..3 load into bytes
1..3, only byte 0 keeps the pre-fill -- the generator comment's first
draft expected byte 1 kept too, which misread vstart as a byte shift
rather than an element skip; the machine was right.

The batteries, `vtb_sw1_f5a760b0` against `vtb_sw1_28f77078` (pre-M2, the
M1 final):

* fpseq 43 modes: the 39 legacy modes bit-identical (sig + markers + rc),
  the four eew rows moving exactly onto their pins above.
* pcqdly matrix: 43/43 PASS, zero row diffs.
* trap kinds: 12/12 bit-identical.
* ab-18: bit-identical (label-stripped).
* `run_unit.sh` 73 passed / 0 failed / 0 skipped, `tb_aq_rvv_lsu_func`
  included (the port rename is behaviorally empty at EEW==SEW, which is
  what its vectors encode).
* `run_core_smoke.sh` rc=0 (`RVV_R2_PASS`, `RVV_R3_PASS`).

OFF, `vtb_sw0_5bd35b4f` (full md5 5bd35b4fc3eec5ea805faa129e09e8b7)
against the 2dz pin `vtb_sw0_f1f6d0eb`: fpseq 43/43 identical -- the 39
legacy modes and the four eew rows all reading their legacy non-completer
zeros on both binaries, unchanged -- and ab-18 identical.  The comparison
goes straight to the pin rather than to M1's `vtb_sw0_cca2f8a6`: that
binary was itself pin-identical on exactly these rows in 2e0, so the
pin comparison is the stronger statement and needs no middle link.

## 2e2. M3: mask, strided and indexed -- the element walk, independent EVL, and the index supply

The M-plan's third row: "mask / strided / index: independent EVL, the
index-supply contract".  The first row that is not a deletion of an old
assumption: none of the three forms has a legacy execution path in the
shared LSU (the AG's splitter was a unit-stride doubleword beat walk and
the sequencer counted contiguous doubleword beats), so M3 builds the path
the ways the M0 descriptor sketch named.  The three forms share one fact:
their element addresses are not a contiguous doubleword schedule --

  masked unit-stride   base + i*EEW, skipping masked-off element slots
  strided              base + i*stride, stride = x[rs2] (signed, 64-bit)
  indexed              base + zero_ext(index[i]), index vector vs2 at the
                       instruction's width, data at vtype SEW/LMUL

### The descriptor entries (aq_core.v, aq_idu_id_decd.v)

The per-form capture entries M0 said would grow in the 2dx mux block are
here.  `rvv_mem_data_eew` is `cp0_idu_vsew` for indexed and the
instruction's width (`inst[13:12]`, injective over the legal encodings)
otherwise; the seq's `sew` is this data width and still exports
`seq_sew` so the AG end runs at the same width.  The IDU's `aq_rvv_lsu_func`
takes the same data width (`.eew`), so `func[3:2]` and the DC's
element_size equal seq sew on every form -- indexed included, where the
first M2 note had the two widths swapped (now corrected in the 2e1 text:
indexed data is SEW/LMUL, the index operand is the instruction's width).
The decode also hands the sequencer `masked` (vm=0), `strided` (mop=10),
`indexed` (mop=01/11), the index EEW, vs2, and for strided the stride
value: the IDU routes `inst[24:20]` (rs2) through the scalar src1 read for
strided vector memory ops, which is the only free scalar operand path at
the LSU besides base src0.

`vlm.v` / `vsm.v` ride the unchanged beat walk: the core captures them as
mask-memory forms with `vl_eff = ceil(cp0 vl / 8)`, EEW=8 (width 000),
and vstart already in bytes -- exactly the ISA's byte-vector mask move,
with the destination/source register bytes mapping one-to-one to the mask
bit vector and the existing `rvv_mem_v0_we` shadow snoop keeping masked
arithmetic coherent.

### The element walk (aq_rvv_lsu_seq.v, aq_lsu_vsplit.v, aq_lsu_ag.v)

Any access with `masked | strided | indexed` takes the element-walk path:
one element slot per AG beat from vstart to vl-1.  `aq_lsu_vsplit` gains
`elem_mode`: n=1 per ack for each slot, `ele_idx` still counts the
absolute element so `last` and the beat-ack order are unchanged; base
re-install (`base_up`) and offset stepping (`offset_up`) are suppressed.
The sequencer computes the slot's byte offset from the instruction base
(masked unit: `ele*EEW`; strided: `ele*stride`, with the vstart offset
`vstart*stride` accumulated before the first slot -- negative strides are
two's-complement mod 2^64; indexed: the vs2 element) and drives it to the
AG as `seq_elem_offset`.  The AG's `ag_elem_mode` (start or vsplit busy)
overrides `ag_pipe_addr_offset` with that offset, keeps base = rs1,
suppresses the unit-stride low-address hint alignment, and selects the
single element's lanes (`vsew_elem_mask` at the access address low bits)
instead of the beat lane mask -- so each element is one scalar-like access
at its own address with the DC's byte enables and data shift (the address
low bits rotate loads into lane 0 and stores out of lane 0).

"Independent EVL" is the element schedule: the beat count and which slots
are active are decided by the sequencer's descriptor (mask bits, stride,
index), not by a contiguous `vl-vstart` byte range.  Masked-off slots are
still acknowledged to the splitter (so its absolute element index and
`last` stay aligned with the element positions) but request no beat: no
memory access, and for indexed no vs2 read.  That also keeps the AG's
element counter equal to the sequencer's slot counter through skipped
slots.

The RF side reuses `aq_rvv_lsu_rw` one element at a time.  A load merges
the delivered element (the DC returns it at lane 0, rotated by the
access address's low bits) into the RF doubleword at the element's slot
using rw's `beat_shift` (= the element's byte offset within the
doubleword) and a relative byte mask (low EEW bits); a store presents the
element right-justified from rw's `ele_data` and the DC rotates it to the
access's own lanes.  Register crossing comes for free from the element
index: e.g. `vlse64.v` at e32 is EMUL m2 and its four elements occupy
v8/v9; `vluxei64.v` at SEW=e32 has index EMUL m2 (v10/v11) while the
data is one register.

Mask bits: v0's bit for element i is bit i of the 128-bit mask register
(bits 0..63 in RF beat 0, 64..127 in beat 1); the sequencer reads v0
once at walk start through the same external RF port as two ordinary
64-bit beats (aux reads).  The index-supply contract: each active indexed
slot reads its vs2 element through that same port just before its data
beat (one reader owns the port order), extracts it at the index EEW
(right-justified, zero-extended to XLEN by the width), and only then
requests the data access; masked-off slots never touch vs2.  `vlm/vsm`
loads/stores of bits 0..2,15 (across both bytes of v0) and indexed
indices at e8/e16/e64 (including the m2 index group) pin both sides.

### The mask-register move, and the three identity fixes the bring-up measured

The masked/strided/indexed bring-up exposed pre-existing identity races
in the shared load-reply path, dormant until the D-cache is globally
disabled (`cp0_lsu_dcache_en` resets 0) and vector accesses came close
together:

1. **The DC's LFB entry could be re-created for a lingering stage access.**
   With cache disabled `dc_cache_hit=0`; after a load's LFB entry pops,
   `dc_reply` drops while the stage still holds the old access (REPLY
   returns to DCS), so `dc_lfb_create_en` (`!dc_reply & cache_miss &
   ld_amo_inst`) fires again and allocates a duplicate LFB entry for the
   same access.  The duplicate's data arrives long after the walk ended
   and is delivered with the entry's saved beat tag; because `beat_no`
   reset to 0 at every fire, the next access's beat 0 (also tag 0)
   consumed the previous access's 0x8005 doubleword (measured in maskm:
   vle8 beat 0 merged the vlm load's data).  The sequencer's beat tag is
   now monotonic across accesses (0..254, skipping 0xff -- the DC's
   warm-up sentinel), so an LFB reply names its beat across accesses; the
   capture also drops any pulse whose tag is not the beat in flight, so a
   late reply cannot overwrite a fresh capture.
2. **One beat could be created twice.**  `beat_req` stayed high the cycle
   after a create until `beat_created` latched, and the create pulse did
   not respect the vector acknowledgement stall (`ag_dc_inst_vld_dp`
   bypassed `ag_self_stall`).  Measured in eewld8: a phantom 0x2410
   access created in the ack cycle with the next beat's tag (stale
   offset), and two LFB entries for one beat in consecutive cycles.
   `beat_req` now drops when `stage_mine` is true, and the create pulse
   is gated by `!vlsu_vs_stall` (the seq's `lsu_stall`; scalar is always
   0 so nothing scalar moves).
3. **A scalar access could wear the sequencer's beat tag.**  The DC
   stage-tag latch took `dc_vlsu_beat_tag` on every `ag_dc_create_vld`,
   scalar creates included; while the sequencer was idle that was
   whatever beat number it last sent.  With monotonic tags, a scalar
   store stage tagged with the next vector beat's number answered
   `stage_mine` and suppressed the masked load's first create forever
   (measured in maskm).  Only `ag_dc_create_vld && ag_vls` latches the
   beat tag now; every non-vector (and warm-up) access gets 8'hff.
**`vlm.v` / `vsm.v` -- the mask-register move.**  They are byte moves of the mask register: their EEW is
   8 and their effective vector length is `ceil(vl/8)` bytes (vstart
   already in bytes), so the core's per-form capture maps them onto the
   ordinary beat walk with that vl and sew=0.

### Acceptance

Sixteen rows on ON `vtb_sw1_c4a9e32a` (full md5
c4a9e32a1d0c685a88ec8d4f60d1f27c).  Every pin is a signature only the
corrected machine produces; each row was also run on the pre-M3 binary
(`vtb_sw1_f5a760b0`) as a negative control -- the pre-M3 machine either
ignored the mask/stride/index or had no strided path at all:

| row | case | pin after 0bad 0000 | pre-M3 reading |
| --- | --- | ------------------- | --------------- |
| mask 1 | maskld: vle32.v at e32 vl=4 v0.t, mask 1001 | `2221 2423 aaaa aaaa 2e2d 302f` | `2221 2423 2625 2827 2e2d 302f` (vm ignored: all 4 loaded) |
| mask 2 | maskst: vse32.v at e32 vl=4 v0.t, mask 0101 | `2221 2423 aaaa aaaa 2a29 2c2b` | `2221 2423 2625 2827 2a29 2c2b` (all 4 stored) |
| mask 3 | maskm: vlm.v/vsm.v 2 bytes + masked vle8 (bits 0,2,15) | `8005 aaaa aa21 aa23 aaaa 30aa` | `8005 0000 2221 2423 2e2d 302f` (mask ignored) |
| strided 1 | strld: vlse32.v stride 8, base 0x2404 | `7788 5566 ff00 ddee def0 9abc` | all zero (no strided path; program never completed the signature) |
| strided 2 | strst: vsse32.v stride 8, base 0x2444 | `2221 2423 aaaa aaaa 2625 2827` | all zero |
| strided 3 | strneg: vlse32.v stride -8 | `beef dead def0 9abc ff00 ddee` | all zero |
| strided 4 | strvst: vlse32.v vstart=1, stride 8 | `aaaa aaaa ff00 ddee def0 9abc` | `aaaa aaaa 3344 1122 ff00 ddee` (contiguous unit walk) |
| strided 5 | strmask: masked vlse32.v, mask 0101 | `3344 1122 aaaa aaaa 5678 1234` | `3344 1122 7788 5566 bbcc 99aa` |
| strided 6 | str64x: vlse64.v at e32, EMUL m2 crosses v8/v9 | `0201 0403 0e0d 100f 1211 1413` | same (stride 8 == EEW: coincident with unit-stride; coverage row) |
| indexed 1 | idxld8: vluxei8.v at SEW=e32, index e8 | `3344 1122 bbcc 99aa 7788 5566` | `3344 1122 0000 0000 0000 0000` (vs2 ignored) |
| indexed 2 | idxld16: vluxei16.v at SEW=e32, index e16 | `3344 1122 bbcc 99aa 7788 5566` | `3344 1122 7788 5566 0000 0000` |
| indexed 3 | idxldo: vloxei8.v ordered (mop 11) | `3344 1122 bbcc 99aa 7788 5566` | `3344 1122 0000 0000 0000 0000` |
| indexed 4 | idxld64: vluxei64.v at SEW=e32, index EMUL m2 v10/v11 | `3344 1122 bbcc 99aa 7788 5566` | `3344 1122 7788 5566 bbcc 99aa` |
| indexed 5 | idxst8: vsuxei8.v at SEW=e32 | `2221 2423 2a29 2c2b 2625 2827` | `2221 2423 aaaa aaaa aaaa aaaa` |
| indexed 6 | idxmask: masked vluxei8.v, mask 0101 | `3344 1122 aaaa aaaa 7788 5566` | `3344 1122 aaaa aaaa aaaa aaaa` |
| indexed 7 | idxvst: vluxei8.v vstart=1 | `aaaa aaaa bbcc 99aa 7788 5566` | `33aa 1122 aaaa aaaa aaaa aaaa` |

Pins 1/3/4/5/7 are the ISA row's own examples: masked unit-stride skips
inactive elements and leaves them undisturbed (the source/pin rows show
the pre-fill kept), strided walks elements at `base+i*stride` (negative
stride included; vstart is an element skip in both the address and the
register), indexed gathers at `base+index[i]` with the index at its own
EEW while data stays at SEW (e8/e16/e64 index tested; e64 crosses an m2
index group), and the mask register move transfers `ceil(vl/8)` bytes
with bit 15 exercised across v0's two RF beats.

The batteries, `vtb_sw1_c4a9e32a` against `vtb_sw1_f5a760b0` (the M2
final):

* fpseq 59 modes: the 39 legacy modes bit-identical (sig + markers + rc),
  the 4 M2 eew pins OK, the 16 M3 rows exactly on their pins above.
* pcqdly matrix: 43/43 PASS, zero row diffs.
* trap kinds: 12/12 bit-identical.
* ab-18: bit-identical (label-stripped).
* `run_unit.sh` 73 passed / 0 failed / 0 skipped (the two unit benches
  whose ports grew are tied to the beat-walk defaults; their old checks
  stay green).
* `run_core_smoke.sh` rc=0 (`RVV_R2_PASS`, `RVV_R3_PASS`).

OFF, `vtb_sw0_97d15828` (full md5 97d15828d11c2926fc1f903f768038bb)
against the 2dz pin `vtb_sw0_f1f6d0eb`: fpseq 59/59 identical -- the 39
legacy modes, the 4 eew rows and the 16 M3 rows all read their legacy
non-completer all-zero signatures on both binaries -- and ab-18
identical.  (The comparison goes straight to the pin; M1's sw0 build was
itself pin-identical on the legacy rows.)

Not in this step: exception/precise restart (the seq's trap/vl_upval are
still dangling to the architectural path -- M4), FOF partial completion
and segments (M5), misaligned bases (the seq header's known limit; the
alignment rows here are element-in-beat alignment at EEW and vstart), and
the D-cache enable question (the duplicate-LFB identity is now held by
tags even with the cache disabled; enabling it is the PPA/boot item).

## 2e3. M4: precise exception / restart, FOF partial completion, and P0 FP FIFO/response safety

The M-plan's fourth row and the two remaining P0 items land together: the
vector fault packet is also what opens the scalar FP squash window, so both
halves share the trap/flush timing.  M4 turns the sequencer's dangling
`trap`/`vl_upval` pair into an architectural precise exception: the walk
freezes dispatch, the faulting instruction retires with the seq's cause,
faulting address, captured instruction PC and resume element, and no younger
instruction can enter EX1 behind it.  P0 closes the three structural holes
found by the FP audit: the adapter's silent full-drop, the writeback
arbiter's sim-only overflow check, and the missing squash/epoch for scalar
FP accesses around traps and flushes.

### M4: the walk owns the pipeline; the fault rides the LSU ex1 road

`rvv_lsu_freeze` (aq_core.v) is `rvv_mem_via_lsu && (seq_pend ||
seq_busy || seq_trap || trap_hold || fof_vl_we)` and is ORed into
`lsu_idu_global_full`.  An access still completes at its AG handover (the
2dj/2dn tenant), and the next instruction reaches IDU EX1 one cycle later;
the freeze holds that instruction in EX1 from the accept until the walk
finishes, its FOF vl update lands, or its trap is flushed.  `trap_hold`
holds the freeze from the registered `rvv_lsu_seq_trap` through the
architectural flush (`rtu_yy_xx_flush_fe || rtu_yy_xx_flush` releases it)
so the fault packet can retire before any handler fetch.  The IDU full
gate also keeps a vector memory instruction in EX1 while the scoreboard
is busy (see the R3 fix below).

The accepted access's instruction PC is the IDU EX1 PC at the accept
strobe; the sequencer captures it into `pend_pc` and then into `pc_r`
(exported as `inst_pc_out`).  On the fault edge the sequencer latches the
DA packet's cause/address (`expt_cause`/`expt_tval` = the LSU's
`lsu_vlsu_expt_vec`/`lsu_vlsu_expt_tval`, carried from the AG through the DC
and DA stages) into `trap_cause`/`trap_tval`; `vl_upval` is the faulting
element index and becomes the resume vstart.  The core presents the whole
packet through effective muxes in front of the RTU instance only
(`rvv_lsu_trap_pkt = rvv_mem_via_lsu && rvv_lsu_seq_trap`):
`iu_rtu_ex1_cur_pc_rtu` picks `rvv_lsu_seq_pc`; `lsu_rtu_ex1_cmplt`/`_dp`
are forced for the packet while `lsu_rtu_ex1_cmplt_for_pcgen` is forced 0
(the walk already folded the PC); `expt_vld` is forced 1 with the packet's
cause/tval; `vstart_vld` is forced 1 with `vl_upval[6:0]` and the existing
`retire_vstart_updt` writeback stores it into the vstart CSR; inst_len=1,
inst_split=0, tval2_vld=0, fs/vs_dirty=0, halt_info=0.  The raw LSU outputs
keep feeding the rest of the core unchanged.

Fault-only-first is a unit-stride load form (`rvv_mem_fof` = vector load
opcode, mop 00, lumop 10000).  The sequencer's fault handling now consumes
the fault itself: it clears the beat identity (`beat_ok_r`, `data_seen`,
`beat_created`, `st_accepted_r`) and advances the monotonic beat tag, drops
`busy` and returns to IDLE; when `fof_r && ele != 0` it instead pulses
`done`, writes the reduced `vl = ele` through the new CP0 vl write port
(`rvv_lsu_vl_we/data` gated by `rvv_mem_via_lsu`, through
`aq_rvv_cp0_vset_exec` into `aq_rvv_csr`'s new `csr_vl_we/data`, with the
outer vset priority keeping its own write first), and does not trap.  A
first-element fault (`ele == 0`) still traps with the captured cause/address
and `vstart = 0`.  `seq_abort = lsu_expt_vld && state != S_IDLE` is
combinational in the fault cycle and releases every walk resource without
waiting for the architectural flush: the RF rw engine flushes, the AG
clears its request buffer / duplicate valids / expt_ff / vec_last_acked /
vec_rb / vec_acc_vld, and the splitter flushes.

Four shared-path fixes came out of bringing the directed probes up:

1. The DA exception is now a pulse, not the held `da_expt_vld`.  Vector
   stores have no DA `inst_vld` writeback, so a faulting vector store left
   `lsu_vlsu_expt_vld` high forever and poisoned the next access; a
   registered `da_expt_pulse` (cleared by `rtu_yy_xx_async_flush`) makes
   `lsu_vlsu_expt_vld = da_expt_pulse & da_expt_vld`.  In the DC, a vector
   beat that arrives with an exception (or is a vector nop) owns no cache/
   LFB/STB transaction and `dc_next_state` returns straight to IDLE from
   DCS; without that a faulting vector store cycled DCS<->REPLY forever.
   `lfb_dc_vls` is also excluded from `dc_async_vld`; the LFB vector fault
   reaches the DA packet instead (`lfb_data_sel` picks cause 5/7 and the LFB
   mtval).
2. `ag_pipe_expt_vld` is gated by `(!ag_pipe_vls || vlsu_beat_req)`: between
   beats the request buffer keeps presenting the instruction's base (offset
   0) to the AG, so an unaligned restart base would raise a phantom
   exception, latch `ag_req_buffer_expt_ff` and nop every later beat.
3. The R3 drop: `lsu_idu_full` could accept a vector load into EX1 while a
   vector arithmetic write was still in the scoreboard; `rvv_lsu_seq_req`
   is gated by `rvv_vec_score_ok`, so the one-cycle accept strobe was
   consumed with no sequencer capture and the access was silently dropped.
   With the IDU frozen during the previous walk the old accidental overlap
   that hid this is gone.  `lsu_idu_full` now holds the slot while
   `rvv_mem_via_lsu && idu_rvv_lsu_owns_ex1 && rvv_mem_inst &&
   !rvv_vec_score_ok`.
4. The VPU-RTU bridge takes only the arithmetic engine's trap under ON:
   `rvv_mem_trap` is the dead 0.7.1 memory unit's illegal-instruction trap,
   so `trap_valid` includes it only when `!rvv_mem_via_lsu` (same for its
   cause/tval selection).  The ON memory faults ride the LSU ex1 road.

### P0: adapter full backpressure, depth-16 arbitration, and the squash tag

The scalar FP store operand adapter (`aq_fp_lsu_adapter.v`) exports the
`full` flag as a new output, wired in `aq_core.v` into
`vpu_vidu_vex1_fp_stall` alongside the legacy stall and the hold-busy stall.
A fifth store cannot dispatch while four operands wait; a fill arriving in
the full cycle the DC consumes the head is the one legal simultaneous case,
and a `fill & full & ~consume` tripwire stays as a loud safety net.  The
fill input is gated by `rvv_mem_via_lsu`: the OFF build's legacy VLSU
delivers its own operand and never drains the shared adapter, so un-gated
fills filled the queue and the new full stall hung the fifth legacy FSD
(measured as the OFF `ldpress` move) -- gating restores OFF bit-identity
and folds away under ON.

The FLD writeback arbiter (`aq_fp_ld_wb_arb.v`) replaces its four-slot
shift queue with a depth-16 circular FIFO (`mem[rd_ptr/wr_ptr]`, 5-bit
count).  The structural ceiling of held FLD responses is eleven (two in the
create window, eight LFB entries, one DC stage); the seventeenth enqueue
keeps the `$fatal` tripwire, now unreachable in the integrated hardware
rather than a simulation-only guard on the fifth.  The presentation timing
is unchanged: a pass-through on an empty skid under an idle legacy forward,
the head one cycle later, the registered `wb_vld_r` half still never
flushed (a held response is a committed load's data and must land in the
FPR whatever flushed behind it).

The squash-tag window replaces a full epoch: `lsu_fp_squash_set` is
`rtu_yy_xx_expt_vld | rvv_unit_trap_valid | (rvv_mem_via_lsu &&
rvv_lsu_seq_trap)`, a registered `lsu_fp_squash_window` is set from that
cycle and cleared only by the architectural BE flush `rtu_yy_xx_flush`, and
`lsu_fp_squash = window | set`.  Two choices are load-bearing and were
falsified during bring-up: the generic flush-FE term is not in the window
(a CSR/branch/mret flush FE does not squash the correct-path instruction
after it -- including it broke the post-CSR FLD in `csr_fld`), and the raw
vector DA pulse is not either (fault-only-first partial completion pulses
it without trapping); only the architectural trap pulses are terms, while
the commit-clear and M4's freeze keep younger instructions from issuing
before the registered window rises.  The current LSU exception pulse is
deliberately absent so a faulting unaligned access still reaches the DA
exception path with tag 0; the register catches later instructions.

The AG latches `ag_req_buffer_squashed` at request-buffer create and
exports `ag_dc_fp_squashed` (live window when the buffer is invalid); the
DC latches `dc_squashed` from the AG/PTW stage.  `dc_squash_now =
dc_squashed & dc_fls & ~dc_vls` is a scalar-FP-only drop: the DC takes the
squashed store/load straight back to IDLE with every side effect gated off
(`fp_create_wdata_en`, `vlsu_create_wdata_en`, LFB create/gates, STB
req/clr, cache/prefetch/DCA/AMR, DA data vld, pfb/amr/fld_req, etc.), so a
younger trapped FP access creates no LFB/STB and writes no FPR.  Older
committed (tag 0) accesses finish normally.  The RTU's `lsu_rtu_no_op` is
also qualified by `!fp_ld_arb_hold_busy & !fp_ld_arb_wb_vld` so FLUSH_WAIT
waits for a held committed FLD response to present and land in the FPR
before the handler starts.

### The thirteen new rows

Every M4 row is a new `mk_fpseq.py` mode; the battery runner compares the
R2B sig line and the 2000/2010 dst lines together.  The pre-M4 reading is
`vtb_sw1_c4a9e32a` (the 2e2 binary) as the negative control; `all zero`
means no completion signature and no dst marker.

| row | case | pin: sig 3000 / dst 2000 / dst 2010 | pre-M4 |
| --- | --- | --- | --- |
| faultldfirst | vector load element 0 denied (0x8000) | `0005 0000 00b8 0000 8000 0000 0000 0000` / `00 00 00 00` / `c0 00 00 00` | all zero |
| faultstr | strided load stride 0x400, element 3 at 0x8000 | `0005 0000 00c0 0000 8000 0000 0003 0000` / `00 00 00 00` / `c0 00 00 00` | all zero |
| faultstrst | strided store stride 0x400, element 3 at 0x8000 | `0007 0000 00c0 0000 8000 0000 0003 0000` / `00 00 00 00` / `c0 00 00 00` | all zero |
| faultmask | masked load active 0..2 across 0x7ff8; element 2 faults, vstart 2 | `0005 0000 0100 0000 8000 0000 0002 0000` / `00 00 00 00` / `c0 00 00 00` | all zero |
| faultidx | indexed load indices [0,4,8,4]; element 2 at 0x8000, vstart 2 | `0005 0000 0100 0000 8000 0000 0002 0000` / `00 00 00 00` / `c0 00 00 00` | all zero |
| faultrestart | strided load stride 1 faults misaligned at 0x7401 (cause 4, vstart 1); handler fixes base to 0x7403 and mrets to the same PC; element 1 resumes, both words load | `5678 1234 def0 9abc 0000 0000 7ac0 0000` / `00 00 00 00` / `04 01 01 c0` | all zero |
| fofld | FOF load from 0x7ff8: two elements load, the third faults silently, vl becomes 2, vstart 0 | `0002 0000 0000 0000 1111 1111 2222 2222` / `00 00 00 00` / `c0 00 00 00` | all zero |
| foffirst | FOF load from denied 0x8000: element 0 faults, trap cause 5, mtval 0x8000, vstart 0 | `0005 0000 00c0 0000 8000 0000 0000 0000` / `00 00 00 00` / `c0 00 00 00` | all zero |
| fpstfault | scalar FSD to denied 0x8000 traps cause 7; handler skips it and the following legal FSD stores/verifies | `0007 0000 8000 0000 0000 0000 0000 0000` / `00 00 00 00` / `c0 00 00 00` | same pin |
| fpfsdfull | eight back-to-back FSDs, every word verified; adapter fills/backpressures | `1010 1010 0000 0000 0000 0000 0010 0000` / `00 00 00 00` / `00 00 00 00` | same pin |
| fpldflush | FLD then CSR write flush then dependent FSD: the older committed FLD response still lands in FPR | `5678 1234 def0 9abc 0000 0000 7ac0 0000` / `00 00 00 00` / `00 00 00 00` | same pin |
| fpldtrap | FLD then ECALL: response pending in FLUSH_WAIT still lands in FPR, cause 11 recorded | `5678 1234 def0 9abc 0000 0000 7ac0 0000` / `00 00 00 00` / `0b 00 00 00` | same pin |
| fpsquash | older FLD, faulting FSD, younger FLD: handler skips both FP instructions (mepc+8); older FLD lands, the younger squashed FLD does not overwrite its marker | `5678 1234 4444 3333 5678 1234 7ac0 0000` / `07 00 00 00` / `00 00 00 00` | same pin |

The five P0 rows already pass on the pre-M4 binary: those shapes were
handled correctly by the legacy path, and the P0 work closes the structural
hazards (a fifth operand arriving at a full adapter, a >4-held burst in the
arbiter, a younger FP access issued after a trap) that the directed rows
probe through construction and the new unit benches, not through an old
wrong signature.

### Batteries

ON `vtb_sw1_af54e2d6` (full md5 af54e2d6e70e6d484d071cab879e96ff), against
the 2e2 pin `vtb_sw1_c4a9e32a` (full md5
c4a9e32a1d0c685a88ec8d4f60d1f27c):

* fpseq 72 modes: the 39 legacy modes bit-identical on sig, markers, dst and
  rc; the 4 M2 eew, 16 M3 and 13 M4/P0 rows all exactly on their pins
  (33 PIN-OK, 0 failures).
* pcqdly matrix: 43/43 PASS, zero row diffs.
* trap kinds: 12/12 bit-identical.
* ab-18: bit-identical (label-stripped).
* `run_unit.sh`: 74 passed / 0 failed / 0 skipped (the new
  `tb_aq_fp_lsu_adapter.v` plus the depth-16 deep-stress update to
  `tb_aq_fp_ld_wb_arb.v`; the port-grown benches tied off the new vl/fault
  ports).
* `run_core_smoke.sh` rc=0 (`RVV_R2_PASS`, `RVV_R3_PASS`).

Direct probe forms (the generators that directed the design before they
were folded into `mk_fpseq.py`: genprobe2's seven modes, genre restart,
genfof fof_ok/fof_first, the six CSR/FLD interleavings, the seven FLD/FSD
interleavings, the five branch/FLD modes and fp_split's unaligned split
store) all read the same pins or the legacy readings on this build; the six
CSR/FLD interleavings are bit-identical to their pre-2e3 records after the
window-term correction.

OFF `vtb_sw0_2ebb9f5a` (full md5 2ebb9f5a69c60f61221292a00946d465) against
the 2e2 pin `vtb_sw0_97d15828` (full md5
97d15828d11c2926fc1f903f768038bb): fpseq 59/59 identical (legacy + eew + M3
rows all read their non-completer signatures on both) and ab-18 identical.
The first OFF build (`31ef5318`) caught the un-gated adapter full stall as
an `ldpress` move; gating the fill by `rvv_mem_via_lsu` restored the OFF
gate and leaves the ON build byte-identical at `af54e2d6`.

Not in this step: M5 (segment forms / the remaining FOF shapes still behind
F7's decode trap), M6 (Linux vector context), the P1+ mainlines, and the
D-cache enable question.

## 2e4. M5: segment load/store forms (nf=2..8), fractional EMUL, indexed segments, and FOF segment loads

M5 closes the segment family that sat behind 2dw's temporary decoder trap.  The
ISA closure was established independently before RTL edits: RVV 1.0 sections
on unit-stride, strided, indexed and segment load/store plus fault-only-first
loads were checked against QEMU 10.0.13 (`-cpu rv64,v=true,vlen=128,elen=64`)
and against the project's generated operand/semantic tables.  The oracle/QEMU
sweep covers all 598 legal memory keys (45,672 of them with nf>0) and agrees
with the model on every key except the already-documented indexed-store
overlap class (QEMU rejects overlaps spike and this model accept).  The
architectural facts that drive the RTL:

* `vl` and `vstart` count whole segments, and architectural `vl` clamps to `VLMAX =
  LMUL*VLEN/SEW`, not `VLMAX/NFIELDS`; masking is per whole segment.
* For segment `i` and field `f` (data bytes `b = EEW/8`), the memory addresses
  are `base + (i*NFIELDS+f)*b` (unit), `base + i*stride + f*b` (strided) and
  `base + zext(index[i]) + f*b` (indexed); fields within a segment are
  unordered even for ordered indexed segments.
* Field groups start at successive field-group offsets: `f*EMUL` registers for
  integer EMUL, but for fractional EMUL each field starts in the **next**
  vector register using only the low `EMUL*VLEN` bits.  In RF data-EEW
  elements this is `f * max(VLMAX, elems_per_reg) + i`; the initial design
  sketch's `f*VLMAX+i` was wrong for fractional EMUL and was corrected in
  review before any RTL was written (QEMU e32/mf2 and e8/mf4 probes showed
  field 1 in low v9, not the high half of v8).
* Encoding legality remains the pre-existing decoder/oracle rule:
  `EMUL*NFIELDS <= 8`, vd aligned to EMUL (so each field group's start
  `vd+f*EMUL` is aligned, not alignment to `EMUL*NFIELDS`), the
  `ceil(EMUL)*NFIELDS` register span stays inside v0..v31, mask-load vd may
  not be v0, and a multi-field/segment indexed load destination may not
  overlap the index group.  Whole-register `nf` still counts registers.
* FOF segment loads are unit-stride load-only (`vlseg...ff`): a fault in
  segment 0 traps; a fault in a later segment trims `vl` to that segment
  index and completes without trap; the faulting segment's field subset is
  implementation-defined (this implementation commits the earlier fields of
  the faulting segment and redoes them on restart).

### RTL: field-in-tuple walk through the existing element walk

The decoder change is one deletion: `aq_rvv_decd.v` no longer forces
`nf==0` outside whole-register forms; the operand rules below it already
enforce the segment constraints.  `aq_core.v` adds the switched segment
classification (`nf!=0 && !whole && !maskmem`), reusing `rvv_lsu_ex1_vec`,
and exports the committed vtype's VLMAX (the same cp0 formula as
`aq_rvv_csr`'s `cur_vlmax`) to the sequencer.  No generated oracle or legal
table was edited.

`aq_rvv_lsu_seq.v` keeps one architectural tuple index `ele` and adds a
3-bit field index `fld`, raw `nf`, `VLMAX`, and effective field count
(`NFIELDS` only for segments; 1 otherwise, so whole-register `nf` cannot
leak into the walk).  Every segment uses the existing element walk, one
`(tuple, field)` slot per memory beat/ack:

* RF element coordinate: `rf_ele = fld * max(VLMAX, 16>>EEW_log2) + ele`
  (wide intermediate, legal result <=127); `rw` still receives `vd, rf_ele,
  EEW` and its existing `off = ele << sew`, `reg_off`, `bank` mapping crosses
  registers/banks.  `beat_shift`/`shift_b3` use the same RF slot, and the
  auxiliary index/mask reads keep the architectural `ele`.
* Memory offset presented to the AG: unit-stride `(ele*NFIELDS+fld)<<EEW`,
  strided `cur_off + (fld<<EEW)` with `cur_off` advanced by one stride only
  after the segment's last field, indexed `cur_off + (fld<<EEW)` with the vs2
  index read only at field 0 of an active tuple.  Unit stride folds into the
  same formula with effective NFIELDS; non-segment walks reduce exactly to
  the pre-M5 expressions.
* Flat slot accounting for the unchanged splitter: `seq_vl = vl*NFIELDS`
  and `seq_vstart = vstart*NFIELDS` (wide product, latched values stable for
  the whole walk); every flat slot including every masked-off field produces
  exactly one `seq_ack`, so `vsplit`'s elem-mode `ele_idx`/`vsplit_last`/last
  ack stay aligned.  Masked fields stay out of request/create/hold states.
* Architectural tuple semantics: `vl_upval`, trap `vstart`, and FOF
  `fof_vl_data` remain `ele` (the segment index), never a flat slot; a fault
  at field `f>0` of tuple `i` reports `tval` of that field's address,
  `vstart=i`, and restart re-executes from field 0 of tuple `i`; FOF trims
  `vl` to `ele` for faults in later segments and traps for `ele==0`.  The
  AG/vsplit/DC/rw modules needed no changes.

### Oracle benches and the one intentional re-pin

The hand-written fork overlays are gone: `tb_aq_rvv_mem_legal.v` compares
the decoder directly to the ISA table (`legal_fork = legal`), and
`tb_aq_rvv_mem_sem.v` drops its `nf!=0` force-reject.  `tb_aq_rvv_decd.v`
rewrites the old 2dw segment rows as positive legal rows and adds negative
cases for span>8, range wrap, vd misalignment to EMUL, masked vd=v0,
indexed segment-load overlap and disjoint index, plus FF segment load legal.
`tb_aq_rvv_lsu_seq.v` ties off the new segment ports for its existing
beat-walk checks.  Generated tables/oracles are untouched.

`mk_fpseq.py`'s `segtrap` row is the single intentional legacy-case re-pin.
2dw's `nf=1` e8 segment load (`0x22050407`) is legal now and no longer traps;
the row is kept as the decode-protection row but re-targeted to a reserved
segment encoding, `vlseg8e32.v v8,(a0)` at e8/m1 (`0xe2056407`, nf=7 => 8
fields, EEW=e32 => EMUL=4, so EMUL*NFIELDS=32>8 and span 32 registers).  It
still traps at decode on both switches with the new signature
`0002 0000 0068 0000 6407 e205 7ac0 0000`, replacing the 2dw pin
`0002 0000 0068 0000 0407 2205 7ac0 0000`.  All other eleven trap kinds and
all other 38 legacy fpseq programs keep their exact signatures.

### The 24 M5 rows

Each row is a new `mk_fpseq.py` mode; `sig 3000` is the four-word R2B dump and
`dst2010` the four low bytes of the words at 0x2010/14/18/1c (the completion
marker shows `c0`).  All expected values come from the ISA/QEMU semantics
above, not from measuring the candidate.

| row | case | sig 3000 | dst2010 |
| --- | --- | --- | --- |
| segld | vlseg3e32 e32/m1 vl=2 | `0201 0403 0605 0807 0a09 0c0b 0e0d 100f` | `c0 00 00 00` |
| segst | vsseg3e32 e32/m1 vl=2 | `1111 1111 3333 3333 2222 2222 6666 6666` | `c0 00 00 00` |
| seg64 | vlseg2e64 e32/m1 vl=4 (EMUL=2 v8/v9, v10/v11) | `0201 0403 2221 2423 0a09 0c0b 2a29 2c2b` | `c0 00 00 00` |
| seg64st | vsseg2e64 e32/m1 vl=4 | `0001 1111 0004 1111 0003 3333 0001 4444` | `c0 00 00 00` |
| segfrac | vlseg2e16 e16/mf2 vl=4 tu/mu | `0201 0605 0a09 0e0d aaaa aaaa 0403 0807` | `c0 00 00 00` |
| segfracst | vsseg2e16 e16/mf2 vl=4 | `0101 1111 0202 2222 0303 3333 0404 4444` | `c0 00 00 00` |
| segstr | vlsseg2e32/vssseg2e32 stride 16 vl=3 | `1211 1413 2625 2827 0605 0807 aaaa aaaa` | `c0 00 00 00` |
| segstrvst | vlsseg2e32 stride 16 vstart=1 | `aaaa aaaa 3231 3433 3635 3837 4645 4847` | `c0 00 00 00` |
| segidx | vluxseg2ei16 e32/m1 vl=4 indices [0,16,8,24] | `0201 0403 1211 1413 0605 0807 0e0d 100f` | `c0 00 00 00` |
| segidxo | vloxseg2ei16 ordered (mop 11) | `0201 0403 1211 1413 0605 0807 0e0d 100f` | `c0 00 00 00` |
| segidx64 | vluxseg2ei64 index EMUL=2 spans v10/v11 | `0201 0403 1211 1413 0605 0807 0e0d 100f` | `c0 00 00 00` |
| segfracidx | vluxseg2ei16 e32/mf2 vl=2 e16 index | `0201 0403 0a09 0c0b aaaa aaaa 0605 0807` | `c0 00 00 00` |
| segidxst | vsuxseg2ei16 e32/m1 vl=4 | `0201 0403 0a09 0c0b 0605 0807 1e1d 201f` | `c0 00 00 00` |
| segmask | vlseg3e32 v0.t mask 0x05 vl=4 | `0201 0403 aaaa aaaa 1a19 1c1b 0a09 0c0b` | `c0 00 00 00` |
| segmaskst | vsseg3e32 v0.t mask 0x05 vl=4 | `1111 1111 aaaa aaaa 3333 3333 bbbb bbbb` | `c0 00 00 00` |
| segvstart | vlseg2e32 vl=3 vstart=1, CSR readback 0 | `aaaa aaaa 2a29 2c2b 3635 3837 0000 0000` | `c0 00 00 00` |
| seg8f | vlseg8e32 nf=7 vl=2 tu/mu | `0201 0403 2221 2423 1e1d 201f aaaa aaaa` | `c0 00 00 00` |
| seg8fst | vsseg8e32 nf=7 vl=2 | `0000 1100 0007 1100 0000 2200 0007 2200` | `c0 00 00 00` |
| segfault | vlseg3e32 0x7ff0: trap tuple 1 field 1, cause 5 | `0005 0000 009c 0000 8000 0000 0001 0000` | `c0 00 00 00` |
| segfaultst | vsseg3e32 same boundary, cause 7 | `0007 0000 009c 0000 8000 0000 0001 0000` | `c0 00 00 00` |
| segrestart | rebased handler + mret same PC; vstart=1 restart | `1111 1111 0001 4000 0002 4000 0006 4000` | `05 00 01 c0` |
| segff | vlseg2e32ff no fault, vl remains 3 | `2221 2423 2a29 2c2b 3635 3837 0003 0000` | `c0 00 00 00` |
| segfftrim | vlseg2e32ff 0x7ff8: segment 1 faults, vl->1 | `1111 1111 2222 2222 0001 0000 0000 0000` | `c0 00 00 00` |
| segfftrap | vlseg2e32ff 0x7ffc: segment 0 fault traps, vstart 0 | `0005 0000 0078 0000 8000 0000 0000 0000` | `c0 00 00 00` |

`segfault`/`segfaultst` trap-handler words are mcause, mepc (the instruction's
own 0x9c PC), mtval 0x8000, vstart 1; `segfftrap` is the same shape at PC
0x78 with vstart 0.  `segrestart`'s dst bytes are cause 05, mtval low 00,
vstart 01, marker c0, while its sig checks the post-restart register words
(segment 0 field 0 preserved, segment 1/2 fields loaded from the rebased
target).

### Batteries

ON `vtb_sw1_c12e8589` (full md5 `c12e85897815d799338f4cdd898db4e9`) against
the 2e3 ON pin `vtb_sw1_af54e2d6`:

* fpseq 96 modes: 39 legacy programs identical on the old/new binaries
  (signature, markers, dst 2000/2010 and rc; `segtrap` carries the one
  intentional re-pin above, and its new program traps identically on both);
  the 4 M2, 16 M3 and 13 M4/P0 pins are PIN-OK; all 24 M5 rows are PIN-OK
  (57 pinned checks, 0 failures).
* pcqdly matrix: 43/43 PASS.
* trap kinds 12/12 green (11 bit-identical; `segtrap` re-pinned).
* ab-18: bit-identical (label-stripped).
* `run_unit.sh`: 74 passed / 0 failed / 0 skipped, including the updated
  decoder/memory-legal/memory-semantic benches and the generated `--check`s.
* `run_core_smoke.sh` rc=0 (`RVV_R2_PASS`, `RVV_R3_PASS`).

OFF `vtb_sw0_d056f623` (full md5 `d056f62379102e42d44292575380ac3f`) against
the 2e3 OFF pin `vtb_sw0_2ebb9f5a`: the 59-row OFF gate (39 legacy + 4 M2 + 16
M3) is bit-identical on sig/markers/dst/rc, and ab-18 is bit-identical.  M5
is an ON-path feature set; its new rows are not OFF gates, matching the
existing M4 test convention.  The tree is restored to
`assign rvv_mem_via_lsu = 1'b1;` after the OFF build.

Residual: `run_core_lint.sh` still trips the historical `lint_baseline.txt`
histogram drift (PINMISSING 8->12, SELRANGE 0->2, WIDTHEXPAND 171->195,
WIDTHTRUNC 21->40) on modules outside this step; the M5-touched
`aq_rvv_lsu_seq.v`/`aq_core.v` add no non-timescale warnings, and
`aq_rvv_decd.v`'s existing width notices are unchanged.  No baseline edit was
made in this step.

Not in this step: M6 (Linux vector context), the P1+ mainlines, and the
D-cache enable question.

## 2e5. M6: Linux vector context save/restore, the P0 review closures, and the D-cache duplicate-way fix

M6 closes the Linux RVV 1.0 context-switch shape on the `rvv_mem_via_lsu`
path and answers the five P0 risks raised in review.  The primary acceptance
is full architectural vector state save/restore: `vsetvli x0, 128` with
e8/m8 ta/ma, save `vstart`, `vtype`, `vl`, `vcsr` and `vlenb`, spill all 32
registers with four `vse8` groups into a 512-byte block (the Linux `vlenb`
pointer step), zero the registers, reload all 32 with four `vle8` groups,
restore in the Linux order `vsetvl x0, saved_vl, saved_vtype` -> `csrw
vstart` -> `csrw vcsr`, verify all 512 bytes and every CSR, and turn VS back
off.  `m6whole` pins the whole-register alternative (`vs8r.v`/`vl8r.v`,
nf=7 = eight 16-byte registers per instruction, e8/m8).  The generated
oracle/tables are untouched; every change is hand-written RTL/bench/test.

RTL (Linux context / F1-F7 fixes):

* `aq_rvv_vset_handoff.v`: the `vsetvli`/`vsetivli` AVL table now matches
  `vsetvl` in all four rs1=x0/rd=x0 combinations; `vsetivli` takes the uimm5
  AVL even though the rs1 field is zero; `vsetvli rd!=x0` reserves the old
  `vl` for its writeback before replacing it.
* `aq_cp0_iui.v`: the vset/vsetvli/vsetivli rd-writeback dp pulse covers the
  immediate forms, and `iui_inst_sel` is commit/internal-stall qualified so a
  held CSR/vset micro-op cannot repeat its side effects; the raw vsetvl
  flush/bypass path is inactive.
* `aq_rvv_cp0_vset_exec.v` / `aq_rvv_csr.v`: `vstart` software writes have
  their own data path (separate from the shared `csr_wdata` used by
  vxrm/vxsat/vcsr), and the authoritative `cp0_rtu_vstart_eq_0` comes from
  the single vset executor rather than the legacy duplicate.  `aq_cp0_top`/
  `aq_cp0_regs`/`aq_cp0_float_csr` carry the new ports; VS Dirty is set by any
  vset/CSR write/vl update (`aq_cp0_float_csr`/trap CSR path).
* `aq_rvv_lsu_seq.v`: `base_low[2:0]` forces element-walk when a naturally
  aligned base is not doubleword aligned (P0-4); a vector-owned exception is
  checked by both `da_vls` at the DC and `expt_tag == beat_no` in the seq
  (P0-1); FOF absorbs only synchronous memory causes 4/5/6/7/13/15 at a
  non-zero element -- debug-watchpoint cancel (cause 0) and non-memory faults
  keep trapping (P0-5); the 8-bit beat tag is widened to 11 bits (0..2046,
  sentinel 11'h7ff) so no single access can reuse a tag.  The legal bound
  EMUL*NFIELDS <= 8 gives vl*NFIELDS <= 8*VLEN/EEW = 128 slots at VLEN=128,
  EEW=8 (not 1024); the real cross-instruction reuse was the flush branch,
  fixed in 2e5b.  The tag flows through DC stage, LFB entry, DA and seq.
* `aq_lsu_dc.v` / `aq_lsu_top.v` / `aq_core.v`: the vector sequencer receives
  only `lsu_rvv_expt_vld` (DA pulse & `da_vls` & tag match); the raw
  `lsu_vlsu_expt_vld` remains for the legacy scalar-FP/VPU consumers.
  `lsu_vlsu_expt_tag` and `lsu_vlsu_data_tag` are [10:0] throughout; non-vector
  DC stage tags are `11'h7ff`.
* `aq_lsu_lfb.v` / `aq_lsu_lfb_entry.v`: the LFB entry's `lfb_entryx_vldbus`
  port was still declared [20:0] while M1 had put the beat tag in
  `VLD_BTAG_7:0` [28:21] (`VLD_WIDTH=29`).  Verilator's 32-bit internal
  fields accidentally preserved the upper bits, but hardware/synthesis
  would have zeroed every LFB-returned beat tag.  The port/wire are now
  [31:0]/`VLD_WIDTH=32`, with the 11-bit tag at [31:21].  The retag-on-merge
  path (`dc_hit_lfb_vreg_x`) is now qualified by `lfb_create_vls`: only a
  vector waiter may overwrite the entry's beat tag; a scalar/FP load to the
  same doubleword can no longer stamp the non-vector sentinel over a pending
  vector beat.
* `aq_lsu_ag.v` (P0-2 D-cache fix): `ag_dc_inst_vld` (which lets the DC state
  machine enter DCS) lacked the vector-ownership and ack-stall gates that
  `ag_dc_inst_vld_dp` (which latches the DC datapath fields) already had.  A
  vector store's EX1 slot presentation with no beat request could therefore
  enter DCS while `_dp` was 0: the stage kept the previous vector load beat's
  `dc_pa`/`dc_vls` and issued a phantom cache miss.  In `m6dcfwd` that
  repeated the same 64-byte line into four ways; the later scalar load saw
  all four tag ways hit and ORed their data (0x88888888 | 0x33333333 =
  0xbbbbbbbb).  Adding `(!vector_beat_only || vlsu_beat_req) &&
  !vlsu_vs_stall` to `ag_dc_inst_vld` makes `_vld => _dp`, so every DCS
  entry latches its own fields.  Measured: `vtb_sw1_f82c275e` failed
  `m6dcfwd` with sig word2 0xbbbbbbbb and four tag writes to line 0x2400
  (way 0001/0010/0100/1000); `vtb_sw1_4ec7a1fb` writes the line once and the
  sig is `0000 0000 7777 7777 8888 8888 7ac0 0000`.  This is a real RTL bug,
  not the earlier store-miss errata: a pure scalar sweep (`dcseq*`) was
  correct.

P0-4/P0-3 rows and RTL: `m6alignld` drives `vle32` at 0x2404, `vle16` at
0x2402 and `vle8` at 0x2401 (natural alignment, not 8-byte alignment) through
the element walk and verifies every spilled word; `m6alignst` stores `vse32`
at 0x2404 and verifies the 0x2400/0x2414 boundary words stay intact.  The
generator originally seeded only five words while checking the 0x2414 word
(an off-by-one producing s5=0xaaaaaaaa); the seed loop is now six words and
the row pins s5=0.  `m6misalign`/`m6misst` are positive controls for the
element-walk AG natural-alignment check: e32 load at 0x2401 -> cause 4,
mtval 0x2401, vstart 0; store at 0x2403 -> cause 6, mtval 0x2403, vstart 0;
mepc 0x58, dst2010 marker c0.

P0-2 D-cache rows: `m6dchit` sets MHCR.DE=1 (reads back 0x10a), misses then
hits the same vector line and verifies both spills; `m6dcfwd` runs the
scalar-store/vector-load/vector-store same-line coherence sequence and the
FP fld/fsd round-trip; `m6dcevict` stores a dirty vector line and forces it
out with five set/bank aliases (0x6400/0xa400/0xe400/0x12400/0x16400),
verifying the reload sees the new words (dst2010 5a 6b 7c 8d).  Fence/CMO/PTW
vector interactions remain outside this step; the D-cache is still disabled
by default in M6 context tests (MHCR.DE reset=0).

Rows (sig 3000 | dst2010):

```
m6ctx       0011 0000 00c3 0000 0000 0000 7ac0 0000 | 01 02 03 04
m6whole     0000 0000 00d0 0000 0000 0000 7ac0 0000 | 01 02 03 04
m6vsetx0    0080 0000 0010 0000 0005 0000 0005 0000 | c0 00 00 00
m6csr       0200 0000 0600 0000 0005 0000 0000 0000 | c0 00 00 00
m6vsoff     0002 0000 004c 0000 0407 0205 0003 0000 | c0 00 00 00
m6vsoffcsr  0002 0000 004c 0000 2ef3 c200 0003 0000 | c0 00 00 00
m6rocsr     0002 0000 0054 0000 9073 c222 0003 0000 | c0 00 00 00
m6holdcsr   0005 0000 008c 0000 8000 0000 0000 0000 | c0 00 00 00
m6csrrace   0000 0000 0002 0000 0005 0000 7ac0 0000 | 00 00 00 00
m6vsetvl    0002 0000 0044 0000 0407 0205 0000 0000 | c0 00 00 00
m6vill      0000 8000 0000 0000 0000 0000 7ac0 0000 | 00 00 00 00
m6alignld   0000 0000 2222 2222 5555 5555 7ac0 0000 | 22 33 44 55
m6alignst   0000 0000 6666 6666 9999 9999 7ac0 0000 | c0 00 00 00
m6misalign  0004 0000 0058 0000 2401 0000 0000 0000 | c0 00 00 00
m6misst     0006 0000 0058 0000 2403 0000 0000 0000 | c0 00 00 00
m6dchit     0000 0000 010a 0000 1111 1111 7ac0 0000 | 11 22 33 44
m6dcfwd     0000 0000 7777 7777 8888 8888 7ac0 0000 | 11 22 33 44
m6dcevict   0000 0000 0000 0000 0000 0000 7ac0 0000 | 5a 6b 7c 8d
```

Benches: `tb_aq_rvv_lsu_seq.v` adds the `base_low` element-walk test, the
mismatched-tag exception drop, FOF memory-cause partial completion (vl 4 ->
1) and cause-0 trap, and updates the tag widths/sentinel.  Existing
`tb_aq_rvv_vset_handoff.v`/`tb_aq_rvv_cp0_vset_exec.v`/`tb_aq_rvv_csr.v`
grow the vsetvli/vsetivli AVL table, simultaneous vstart/vxrm/vcsr write
separation and writeback cases.  `mk_fpseq.py` adds the 18 rows above (and
dispatches them), keeping the generated oracle files untouched.

Batteries on the final tree (11-bit tags, D-cache duplicate-way fix and all
P0 RTL + tests in):

ON `vtb_sw1_4ec7a1fb` (full md5 `4ec7a1fb70e8ce46be4c29087a3d920c`) against
the M5 ON pin `vtb_sw1_c12e8589`:

* fpseq 114 rows: 39 legacy bit-identical on sig/markers/dst2000/dst2010/rc;
  4 M2 + 16 M3 + 13 M4 + 24 M5 + 18 M6 = 75 feature pins all PIN-OK
  (0 failures).
* pcqdly matrix: 43/43 PASS.
* trap kinds: 12/12 identical on both switch states.
* ab-18: 17/18 bit-identical on both switch states; the one intentional
  re-pin is `vl_all8` (F2 target closure: AVL=8 at e32/m1 clamps to VLMAX=4).
  ON pin is now `0bad 0000 0004 0000 0000 0000 0000 0000` (was all-zero); OFF
  pin is `0000 0000 0004 0000 0000 0000 0000 0000` (was all-zero).
* `run_unit.sh`: 74 passed / 0 failed / 0 skipped (generated `--check`s
  included).
* `run_core_smoke.sh` rc=0 (`RVV_R2_PASS`, `RVV_R3_PASS`); OFF binary also
  passes R2/R3.

OFF `vtb_sw0_79e1d0bf` (full md5 `79e1d0bfbde70c91ef17066d4a272ef2`) against
the M5 OFF pin `vtb_sw0_d056f623`: the 59-row OFF gate (39 legacy + 4 M2 +
16 M3) is bit-identical on sig/markers/dst2000/dst2010/rc; ab-18 has only the
documented `vl_all8` re-pin above.  The tree is restored to
`assign rvv_mem_via_lsu = 1'b1;`.

Lint residual: `run_core_lint.sh` no longer trips SELRANGE (the LFB
`lfb_entryx_vldbus` port fix removed 0->2 SELRANGE); it still reports the
historical `lint_baseline.txt` drift on WIDTHEXPAND (171 -> 194) and
WIDTHTRUNC (21 -> 33), while PINMISSING improved 8 -> 6.  No baseline edit.
The M6-touched files add only the pre-existing `aq_cp0_top.v` missing-pin
notice and `aq_rvv_csr.v` width notices.

Residual / not in this step: D-cache fence/CMO/PTW vector interactions and
MMU page-fault/interrupt/bus-error vector rows are not added as directed rows
(the misaligned cause 4/6 rows and the existing trap kinds cover the
classifications exercised here); formal unbounded-latency tag wrap after 2047
beats across aborted walks is argued from the beat protocol (loads wait for
`beat_hit`/`rw_done` before advancing; duplicate LFB creates are gated by
`beat_created` and the AG phantom fix; the LFB retag is owner-gated).

## 2e5b. M6 review fixes: 512-byte verification, two contexts, standing assertions, and flush generation

The M6 review confirmed two test defects in the 2e5 rows and one real
generation hole:

* 5.1 The final compare in `m6ctx`/`m6whole` ended at 0x2480, so only 128 of
  the 512 restored bytes were checked (25% coverage).  Both rows now end at
  0x2600 and compare all 64 doublewords.  To fit, the R2B smoke window gained
  an opt-in `+RVV_R2B_LONG` arm in `smart_run/logical/tb/tb.v` (1 ms instead
  of 200 us) used only for the three context rows; the global 200 us gate of
  every other row is unchanged.
* 5.2 `_m6_verify` accumulates a 64-bit XOR/OR mismatch, but the signature
  store only wrote the low 32 bits (`sw s5`).  `_m6_fold_acc` now does
  `srli t3,s5,32; or s5,s5,t3` before the store in `m6ctx`/`m6whole`/
  `m6ctx_ab`, so a high-half mismatch cannot hide.
* 5.3 New `m6ctx_ab` row with two genuinely different contexts: A =
  VRF Pattern A, e32/m2, vl=5, vstart=3, vxrm=1, vxsat=1 (vtype 0xD1, vcsr
  3); B = Pattern B, e16/m4, vl=23, vstart=7, vxrm=2, vxsat=0 (vtype 0xCA,
  vcsr 4).  Both are saved with the Linux e8/m8 spill sequence, restored in
  Linux order, and each restored VRF is spilled and compared over all 512
  bytes against its own pattern; CSR readbacks of both contexts accumulate
  into the folded mismatch.  Pin:
  `0007 0000 00ca 0000 0000 0000 7ac0 0000 | dst2010=01 02 03 04` (B is the
  final restored context; dst2010 exposes spill A lanes 01/02/03/04).
* 6.1 The ordinary `flush` branch did not advance `beat_no`, so an aborted
  beat's outstanding tag equalled the next instruction's beat 0; a late LFB
  response could be consumed by the new walk (and an LFB entry is not
  writeback-killed on a normal flush; only async debug flush clears
  `wb_en`).  The `flush` branch now advances `beat_no` (0..2046, 11'h7ff
  slot skipped).  With the legal per-access bound of 128 beats, a following
  instruction starts on a fresh tag and cannot reach the old tag inside its
  own walk; the seq capture also requires `lsu_data_tag == beat_no` and
  `state != S_IDLE`.  `tb_aq_rvv_lsu_seq.v` gains a manual-delivery flush
  test: beat created -> flush -> next walk starts at T+1 -> injected T
  response ignored -> injected T+1 response completes the walk.
* Standing assertions (in the R2B-opt-in tb, always active without requiring
  `--assert`): `!$onehot0(dc_tag_hit)` is fatal (the D-cache failure's
  four-way hit), `ag_ptw_vld && !ag_ptw_vld_dp` is fatal (valid/datapath
  create consistency), and `dc_cur_state==IDLE && ag_ptw_vld &&
  !ag_dc_create_vld` is fatal (no IDLE transaction can enter without
  latching its fields).  Equivalent SVA lines are recorded in the tb
  comment.  The full battery (ON + OFF + matrix/kinds/ab/smoke) runs with
  these checks armed and none fires.
* Context test command now: `+RVV_R2B_SMOKE +RVV_R2B_LONG` for `m6ctx`,
  `m6whole`, `m6ctx_ab`; all other rows keep `+RVV_R2B_SMOKE`.

Final batteries on this tree:

* ON `vtb_sw1_1d9c5588` (full md5 `1d9c5588a1da731ec810d42d1a937e9c`)
  against M5 ON pin `vtb_sw1_c12e8589`: fpseq 115 rows = 39 legacy identical,
  76 feature pins PIN-OK (4 M2 + 16 M3 + 13 M4 + 24 M5 + 19 M6 incl.
  m6ctx_ab), 0 failures.
* pcqdly matrix 43/43; trap kinds 12/12 identical on ON and OFF; ab-18 only
  the documented `vl_all8` re-pin on both; unit 74/74 (unit bench now 8733
  checks); smoke R2/R3 PASS on both switches.
* OFF `vtb_sw0_010d3981` (full md5
  `010d39817e9d132e879390aeec8aba66`) against M5 OFF pin
  `vtb_sw0_d056f623`: 59-row OFF gate bit-identical; ab-18 only the
  documented `vl_all8` move.
* Lint residual unchanged by the review fixes: PINMISSING 8->6, SELRANGE 0,
  WIDTHEXPAND 171->194, WIDTHTRUNC 21->33; no baseline update (review item
  6.4 is recorded as a pre-ASIC-PPA audit task).

Remaining system-level work from the review is deliberately not folded into
this regression commit: parameterizing ordinary memory rows under a D-cache
enabled/disabled axis (6.2), full-system Sv39 page-fault/restart, interrupt
at non-zero element, debug trigger and AXI response error injection (6.3),
and a per-warning audit of the WIDTHEXPAND/WIDTHTRUNC drift (6.4).

## 2e6. M6 review follow-ups: D-cache coverage, full-system exceptions, and the lint audit

This step closes the three M6 review follow-ups on top of 2e5b: item 6.2
(parameterize normal-memory rows under a D-cache enabled/disabled axis and add
D-cache P0/P1 coverage), item 6.3 (full-system exceptions: S/U-mode Sv39,
mid-walk interrupts, FOF with a real DTU trigger, AXI response errors), and
item 6.4 (audit and fix the new lint width warnings before the ASIC PPA
baseline).  The generated oracle/tables are untouched; all edits are
hand-written RTL, testbench, generator, or documentation.

### D-cache coverage (6.2)

* `programs/mk_fpseq.py` now takes an optional third argument `dcon`: it
  prepends `addi t0,x0,2; csrw mhcr,t0` (MHCR.DE=1) to a non-trapping row.
  Trap rows with absolute EPC pins are not run in this mode because the
  prepended words shift their PCs.  On the final ON binary, 38 `dcon`
  variants -- 4 M2 EEW rows, 16 M3 mask/strided/indexed rows, and 18 M5
  segment rows -- are byte-identical in signature, markers, dst2000/dst2010
  and rc to their cache-OFF programs (`DCON-OK`), separating the software
  D-cache axis from the `rvv_mem_via_lsu` RTL switch.
* New directed rows cover the cache P0/P1 surface:
  * `m6dccross`: D-cache ON, S-mode bare + PMP entry 0 denying 0x8000 and
    entry 1 allowing the low 64KB; `e32/m2` vl=8 from 0x7ff8; elements 0,1
    load from cached page 0x7000, element 2 faults at 0x8000 with cause 5,
    mepc 0xe4, mtval 0x8000, vstart 2; the handler opens PMP and writes
    SATP=0 (flushing the stale UTLB denial, without which the restart loops
    on cause 5) and resumes, and the row cleans dirty lines with
    `dcache.call` before the TB samples SRAM.  Pin:
    `0005 0000 00e4 0000 8000 0000 0002 0000 | dst2010=c0 00 11 88`.
  * `m6sv39s` / `m6sv39u`: S-mode Sv39 3-level identity tables at
    0xA000/0xB000/0xC000 (leaves 0..7 valid cacheable PMA, leaf 8 invalid);
    `e32/m2` vl=8 from 0x7ff8 faults on page 8 with cause 13, mtval 0x8000,
    vstart 2; the M-mode handler writes the page-8 leaf PTE at 0xC040,
    executes `sfence.vma`, and returns to the same PC.  The S row runs with
    D-cache ON and a final `dcache.call`; the U row runs D-cache OFF (PTW and
    U-mode translation both exercised).  Pins:
    `000d 0000 01f0 0000 8000 0000 0002 0000 | dst2010=c0 00 11 88`
    (S) and `000d 0000 01e4 0000 8000 0000 0002 0000 | dst2010=c0 00 11 88`
    (U).
  * `m6dccmo`: four clean/invalidate phases with cache ON: MCOR=0x22
    clean-all, `dcache.call` clean-all, `dcache.ciall` clean+invalidate,
    and `dcache.iall` invalidate after a cache-bypassed overwrite; checks
    physical memory with cache OFF in clean phases and reloads through the
    cache in the invalidate phase.  Pin (no trap):
    `0000 0000 0000 0000 0000 0000 0000 0000 | dst2010=c0 00 1a 81`.
  * `m6dcfence`: cached line 0x2400 made dirty, four uncached store misses
    at 0x2500/2540/2580/25c0 feeding the STB, `FENCE_IORW` drains, then
    `dcache.call` cleans the dirty line; five physical lines verified with
    cache bypassed.  The TB `+RVV_FENCE_CHK` hook checks every completed
    CP0 fence (state `3'b101` = FNC_CMPLT) observes
    `lsu_fence_quiet && stb_xx_idle`; pin:
    `0000 0000 0000 0000 0000 0000 0000 0000 | dst2010=c0 00 1a 81`.
* `smart_run/logical/axi/axi_slave128.v` gains an opt-in deterministic
  pseudo-random timing mode (`+RVV_AXI_RAND`: fixed-seed LFSR, per-beat R
  latency 0..7 wait cycles, W-ready gaps, and B-response delay; with the
  plusarg absent every added delay is zero).  Eight D-cache/system rows
  (`m6dchit m6dcfwd m6dcevict m6dccross m6sv39s m6sv39u m6dcfence
  m6irqmid`) run under `+RVV_AXI_RAND` and keep their pinned signatures and
  dst (`RAND-OK`); `m6dcfence` combines `+RVV_FENCE_CHK +RVV_AXI_RAND`.

### Full-system exceptions (6.3)

* **Interrupt at a non-zero vector element.**  `aq_rvv_lsu_seq.v` gains an
  `int_pending` input (wired in `aq_core.v` to `|cp0_rtu_int_vld`).  A
  pending interrupt during an active walk raises `int_hit`, which joins
  `seq_abort` and aborts the walk at the next incomplete element: the beat
  in flight is cleared, `beat_no` advances so a late reply cannot match the
  resumed walk, and the normal trap packet is presented with
  `vl_upval = ele`.  RTU's pending-interrupt priority (`retire_int_inst`)
  carries the architectural interrupt vector while the trap packet supplies
  the captured vector PC and `vstart`; the handler returns to the same PC
  and the instruction resumes from `vstart`.  Row `m6irqmid` (`e32/m1` vl=4
  from 0x2400, TB `+RVV_IRQ_MID` forces `biu_cp0_me_int` once
  `ele>=2 && ele<vl_r`, releases on `rtu_hpcp_int_vld`) pins
  `000b 0000 0084 0000 0000 0000 0002 0000 | dst2010=c0 00 11 44`
  (mcause 11, mepc 0x84, mtval 0, vstart 2; all four elements present after
  resume, mismatch 0).  `tb_aq_rvv_lsu_seq.v` adds the corresponding
  irq-mid abort case (unit bench now 8,741 checks).
* **FOF with a real hardware debug trigger.**  `m6foftrig` /
  `m6foftrig0` (`e32/m1` vl=4 FOF load from 0x2400, mcontrol type 2, M=1,
  load=1, size=any, TCONTROL.MTE=1 at address 0x2408 / 0x2400) exposed two
  integration issues:
  * `aq_lsu_ag.v`: a vector beat could be created while the DTU address
    check was stalled (`ag_dc_inst_vld_dp` did not include `!dt_stall`), so
    the cancel arrived after the beat had already loaded and the trap was
    attributed to the following instruction with `vstart` lost.  The DP
    create is now gated for vector beats (`!vector_beat_only ||
    (vlsu_beat_req && !dt_stall)`).  The AG also reports a vector beat to
    the DTU as a 128-bit access (`ag_dtu_mem_access_size = 3'b100`), so the
    test trigger uses size=any (0); a 32-bit-size trigger never matches a
    vector beat.
  * `ag_pipe_expt_vec` now maps a DTU cancel (`ag_pipe_dt_cancel`) to
    breakpoint cause 3 instead of falling through to cause 0.  On cancel the
    trap packet reaches the sequencer with the beat's tag and vstart.
  The FOF filter treats cause 3 as non-memory and traps rather than
  trimming `vl`.  Pins:
  `m6foftrig` (trigger beat 1) =
  `0003 0000 00a8 0000 0000 0000 0002 0000 | dst2010=c0 00 00 00`
  (mcause 3, mepc 0xa8, mtval 0, vstart 2; elements 0,1 completed, beat 1
  cancelled); `m6foftrig0` (trigger beat 0) =
  `0003 0000 00a8 0000 0000 0000 0000 0000 | dst2010=c0 00 00 00`
  (vstart 0).  The vector trigger trap reports mtval 0 (breakpoint mtval
  is allowed to be zero; the scalar trigger path reports the address).
* **AXI load/store response errors.**  `m6axild` / `m6axivld` load from
  0x1f020000 (axi2ahb -> AHB err_gen SLVERR): the scalar load delivers an
  asynchronous access fault at the next instruction (cause 5, mepc 0x60,
  mtval 0x1f020000; handler skip=0 resumes it), and the vector load traps
  cause 5 at the vector instruction (mepc 0x90, mtval 0x1f020000, vstart 0;
  the handler jumps to a fixed continuation to avoid an async LFB loop).
  Pins:
  `m6axild = 0005 0000 0060 0000 0000 1f02 0000 0000 | dst2010=c0 00 00 00`
  and `m6axivld = 0005 0000 0090 0000 0000 1f02 0000 0000 | dst2010=c0 00 00 00`.
  The store rows (`m6axist`, `m6axivst`) drove the same window and pinned
  the observed no-trap sentinel `bad0 0000 0000 0000 0000 0000 0000 0000 |
  dst2010=c0 00 00 00` at the time of this test: although
  `smart_run/logical/axi/axi2ahb.v` produces
  `pad_biu_bresp = {ahb_tea,1'b0}`, `aq_biu_write_channel.v` then had no
  consumer for `pad_biu_bresp` (the port appears only as a commented force),
  so store response errors were not architecturally reported.
  **Closed in 2e34**: `aq_biu_write_channel` now consumes the B response and
  delivers imprecise store/AMO access faults (mcause 7) through the LSU
  asynchronous mailbox; the rows re-pin to
  `m6axist  = 0007 0000 0068 0000 0000 1f02 0000 0000 | dst2010=c0 00 00 00`
  `m6axivst = 0007 0000 00a0 0000 0000 1f02 0000 0000 | dst2010=c0 00 00 00`
  (mepc is the imprecise retiring pc; the handlers resume at a fixed
  continuation).  See the README 2e34 section.

### Lint audit (6.4)

The 2e5b residual width drift was audited rather than absorbed into the
baseline:

* `aq_lsu_vsplit.v`: the 8-bit `room_ele` subtraction/compare was widened to
  match the 24-bit integer (`{24'b0, vl} - {24'b0, ele_idx}`), removing the
  `aq_lsu_vsplit.v` WIDTHEXPAND/WIDTHTRUNC notices.
* `smart_run/logical/tb/tb.v`: the debug-probe signature concatenations now
  carry explicit width casts, the state comparisons use 4-bit constants
  matching the 4-bit sequencer state, `dbg76_last_create` is 64-bit,
  `d90_wp` index arithmetic and `r3_beat` address slicing are width-clean;
  the opt-in hooks (`+RVV_FENCE_CHK`, `+RVV_DBG_DTU`, `+RVV_IRQ_MID`) are
  lint-clean.
* `run_core_lint.sh`: PASS, 0 errors, 233 non-timescale warnings, none above
  `lint_baseline.txt`; the histogram is
  `CASEINCOMPLETE 2, CMPCONST 3, IMPLICIT 15, MULTIDRIVEN 13, PINMISSING 6,
  UNSIGNED 5, WIDTHEXPAND 168, WIDTHTRUNC 21`
  (`TIMESCALEMOD 98` is excluded by the gate).  `lint_baseline.txt` was not
  edited.

### Final gates

* ON `vtb_sw1_cd8a9489` (full md5 `cd8a94894437b472665271da3d8cd4ab`) against
  M5 ON pin `vtb_sw1_c12e8589`: fpseq 127 rows -- 39 legacy rows with 0
  moves (38 IDENTICAL + `segtrap` at its established M5 re-pin) and 88
  feature pins PIN-OK (4 M2 + 16 M3 + 13 M4 + 24 M5 + 31 M6, including the
  12 new M6 rows), plus 38 `dcon` rows DCON-OK and 8 random-AXI rows
  RAND-OK; 0 pin failures.
* OFF `vtb_sw0_4c2853d9` (full md5 `4c2853d98310c57d1cb523ce5994969b`)
  against M5 OFF pin `vtb_sw0_010d3981`: 59-row OFF gate (39 legacy + 4 M2
  + 16 M3) with 0 legacy moves and 0 pin failures.
* pcqdly matrix 43/43 PASS; trap kinds 12/12 identical on ON and OFF;
  ab-18 17/18 bit-identical on both switches with only the documented
  `vl_all8` re-pin (ON `0bad 0000 0004...`, OFF `0000 0000 0004...`);
  `run_unit.sh` 74 passed / 0 failed / 0 skipped; `run_core_smoke.sh`
  `RVV_R2_PASS` + `RVV_R3_PASS` on both switches; lint PASS as above.
* The tree is restored to `assign rvv_mem_via_lsu = 1'b1;` after the OFF
  build.

## 2e7. M6 review round 2: interrupt commit boundaries, true S-mode exception handlers, and XFAIL store errors

This step closes the second review round on top of 2e6: the P0 element-commit
vs interrupt race, the P1 AXI store-error gap (classified XFAIL), and true
S-mode exception/interrupt handling.  Generated oracle/tables are untouched.

### P0: interrupt acceptance at architectural element commit boundaries

Static review found a real gap in the 2e6 `int_pending` abort: the old
`int_hit = busy && int_pending && state != S_IDLE` could fire in `S_ELEM`,
`S_HOLD`, `S_NEXT`, `S_AUX_*` or `S_PREP*`.  Loads write VRF (`we`) one cycle
before `S_NEXT` updates `ele`; stores are accepted by the STB in `S_HOLD` one
or more cycles before `S_NEXT` advances `ele`/`fld`.  Aborting there left
`vl_upval = ele` pointing at an already-committed element/tuple, so a restart
would replay committed loads/stores (including allowed indexed source/
destination overlap and non-replayable targets).

* `aq_rvv_lsu_seq.v`: `int_boundary` accepts a level `int_pending` only at
  `S_REQ` of a beat walk (`ele` already advanced by `n_b`) or at `S_SLOT`
  with `fld == 0` of an element walk (before a masked/strided/indexed element
  or a segment tuple).  All in-flight states defer the pending interrupt
  until that boundary.  `beat_req` is gated by `!int_hit`, `seq_abort`
  releases AG/vsplit/rw, and the interrupt branch clears beat state,
  advances `beat_no`, and presents the trap packet with `vl_upval = ele`.
  RTU's pending-interrupt priority supplies the architectural mcause while
  the trap packet supplies the vector PC/vstart.
* `tb_aq_rvv_lsu_seq.v`: a per-cycle interrupt sweep injects a level
  `int_pending` starting at every cycle offset of a walk, for beat load/store
  and FOF (`e32/m1` vl4, plus engine-interlock `S_WAITENG`), strided load/
  store and strided `vstart=1`, masked load/store, indexed load/store,
  segment load/store (`nf=1`, two fields), combined masked segment load/store
  (`nf=2`, three fields), indexed segment load, and segment FOF load.  For
  every injection it asserts: trap occurs only from a boundary state; the
  trap's `vl_upval` equals the exact committed element count (or tuple count
  for segments, with field count divisible by NFIELDS); no RF write or store
  accept continues after abort; busy drops and the trap clears; and the union
  of baseline walks visits every sequencer state `0..10`.  The bench passes
  12,061 checks (previously 8,741; the older trace/FOF/flush tests remain).
* System rows (`+RVV_IRQ_MID`; the TB hook now waits for a non-zero MSCRATCH
  arm written just before the target vector instruction, so setup vector
  accesses never consume injection).  The M-mode handler records
  `mcause/mepc/mtval` and folds `mcause[63]` into bit 31 of the vstart word,
  so every pin carries `8000` in the high half of word 3 (checking the
  interrupt-valid bit, not only the low cause code).

| row | what it exercises | sig 3000 | dst2010 |
|---|---|---|---|
| `m6irqmid` | strided element-walk load, vstart 2 | `000b 0000 009c 0000 0000 0000 0002 8000` | `c0 00 11 44` |
| `m6irqmask` | masked load (`vle32` vm=0, v0 bits 0..3) | `000b 0000 00b8 0000 0000 0000 0002 8000` | `c0 00 11 44` |
| `m6irqidx` | indexed load with allowed `vd==vs2==v8` overlap (`vluxei32`) | `000b 0000 00dc 0000 0000 0000 0002 8000` | `c0 00 11 44` |
| `m6irqseg` | segment load (`vlseg2e32`, four tuples) | `000b 0000 00c4 0000 0000 0000 0002 8000` | `c0 00 11 88` |
| `m6irqfo` | FOF load (`vle32ff` e32/m2 vl8) | `000b 0000 00c4 0000 0000 0000 0002 8000` | `c0 00 11 88` |
| `m6irqstore` | strided store; handler reloads v8 and restores vstart; memory keeps old committed elements and new resumed elements | `000b 0000 0100 0000 0000 0000 0002 8000` | `c0 00 11 88` |

`m6irqstore`'s expected word is computed from the recorded resume vstart
(`old[i]` if `i<vstart`, else `new[i]`) with a branchless select, so replaying
a committed store or skipping an uncommitted store fails the mismatch.
`m6irqidx` uses `vle32` initially to place indices `[0,4,8,12]` in v8 and
loads with `vluxei32 v8,(a0),v8`: elements 0,1 overwrite v8[0],v8[1] before
the interrupt, and resume at vstart 2 must read untouched v8[2],v8[3].

### P1: true S-mode exception and interrupt verification

The 2e6 Sv39 rows entered S/U mode but returned faults through an M-mode
handler.  The following rows now run a true S-mode `stvec` handler (M setup
only writes PMP, page tables, `medeleg`/`mideleg`, `stvec`, `satp`, mstatus):

| row | verification | sig 3000 | dst2010 |
|---|---|---|---|
| `m6sspfload` | S-mode delegated load page fault on page 8 (`medeleg` bit 13); S handler maps leaf, `sfence.vma`, `sret`; resume from vstart 2 completes vector load | `000d 0000 01e8 0000 8000 0000 0002 0000` | `c0 00 11 44` |
| `m6ssv39u` | U-mode vector load page fault delegated to S-mode handler (`SPP=0`, SUM=1, U leaf flags 0xDF), map/sfence/`sret` resumes U-mode | `000d 0000 01e8 0000 8000 0000 0002 0000` | `c0 00 11 44` |
| `m6sstore` | S-mode vector store page fault cause 15 (`medeleg` bit 15), vstart 2; map/sfence/`sret` resumes; memory check confirms all four words | `000f 0000 0230 0000 8000 0000 0002 0000` | `c0 00 11 44` |
| `m6snonid` | S-mode non-identity mapping VA page 9 -> PA page 8 vector load; data seeded only at PA 0x8000 proves translation | `0000 0000 0000 0000 0000 0000 0000 0000` | `c0 00 11 44` |
| `m6sa0` | S-mode PTE A=0 load page fault (13); handler skips; PTE word remains 0x208F (no hardware A update) | `000d 0000 01e4 0000 8000 0000 6700 0000` | `c0 00 8f 00` |
| `m6sd0` | S-mode PTE A=1 D=0 store page fault (15); handler skips; PTE remains 0x204F, memory unchanged | `000f 0000 01ec 0000 8000 0000 6700 0000` | `c0 00 4f aa` |
| `m6sro` | S-mode read-only PTE (W=0) store page fault (15); PTE remains 0x20CB, memory unchanged | `000f 0000 01ec 0000 8000 0000 6700 0000` | `c0 00 cb aa` |
| `m6ssum` | S-mode access to U=1 page with SUM=0 faults 13; S handler sets SUM=1, `sret` resumes load | `000d 0000 01f8 0000 8000 0000 6700 0000` | `c0 00 11 44` |
| `m6sasid` | ASID1/ASID2 isolation, `sfence.vma x0,asid1` drops non-global page 9 but preserves global page 10, `sfence.vma x0,x0` drops it too | `1111 1111 1111 1111 2222 2222 1111 1111` | `c0 00 11 22` |
| `m6stimer` | S-mode hardware CLINT STIP: M writes STIMECMP0=0 at `0x400400D000`, `mideleg` bit 5, stvec S handler; S enables SIE/STIE, takes `scause=5` with bit63 encoded in word3 | `0005 0000 00c0 0000 0000 0000 6720 8000` | `c0 55 00 00` |

(Rows `m6sa0`/`m6sd0`/`m6sro` word3 is sstatus on the S trap = 0x6700; the
`m6sa0`/`m6sd0`/`m6sro` handler records `sepc` of the faulting scalar access
and skips it by 4.)  The C906 quirks confirmed by these tests: PTW/JTLB
enforce A/D in hardware-visible flags but have no PTE writeback; ASID-only
sfence clears matching non-global entries while preserving G; `satp` writes
flush the uTLB but not the JTLB; `sfence.vma` from S requires TVM=0; in this RTL the S-mode U-page
page-fault check also applies SUM to instruction fetch, so the U-mode rows
set SUM=1 for the S-mode handler to fetch from U=1 pages; PMA cacheable bits
live in PTE[62:59] (`0x78000000` upper word, with bit 63 So=0).

### P1: AXI store response error -- XFAIL (RESOLVED in 2e34)

`m6axist` and `m6axivst` remain pinned to the observed `bad0` no-trap
sentinel, but are now explicitly classified **XFAIL**, not normal PASS, in
the regression runner (`summary: ... xfail=2 m6axist,m6axivst`) and docs.
`axi2ahb.v` does generate `pad_biu_bresp = {ahb_tea,1'b0}`, while
`aq_biu_write_channel.v` has no consumer for `pad_biu_bresp`; the store
never faults and no precise PC/cause/restart state exists.  Follow-up work
needed before store-error signoff: BRESP error feedback into the core,
store-buffer request/ownership plumbing, precise PC/cause/vector-vstart
reporting, and committed-vs-uncommitted store boundary semantics.  This does
not block first Linux bring-up but remains a final exception-architecture
gap.

**2e34 resolution.**  The imprecise-feedback option of the follow-up list is
implemented: `aq_biu_write_channel` keeps a per-slot AW-address array,
detects SLVERR/DECERR B responses (`bresp[1]`) for still-valid write-table
entries and pulses `biu_lsu_wb_err_vld`/`biu_lsu_wb_err_addr` up through
`aq_biu_top` -> `openC906` -> `aq_top` -> `aq_core` -> `aq_lsu_top` into
`aq_lsu_dc`, which merges store errors into the asynchronous exception
mailbox (a coincident load error wins, matching the retire cause mux).  The
RTU takes them as imprecise store/AMO access faults (mcause 7) with the
faulting write address in mtval.  `aq_rtu_retire`'s asynchronous-ack gate
was also corrected: it no longer acks (and silently drops) a mailbox error
when an interrupt or pending debug breakpoint outranks the async exception
in the taken-trap mux.  Vector stores report through the same imprecise
path; there are no vstart semantics for an asynchronous error.  The rows
re-pin to `0007 ... 1f02 ...` signatures and are normal PASS, not XFAIL.

### Final gates (2e7)

* ON `vtb_sw1_0590fe94` (full md5 `0590fe941285a22ef64810fd0514767f`)
  against 2e6 ON `vtb_sw1_cd8a9489`: 142 fpseq rows -- 39 legacy bit-identical
  (0 moves), 85 prior feature rows bit-identical, 16 new/changed rows PIN-OK,
  2 store rows XFAIL; 38 `dcon` rows DCON-OK and 8 random-AXI rows RAND-OK;
  0 failures.
* OFF `vtb_sw0_d725a845` (full md5 `d725a845a0180d0acb9f568747690788`) against 2e6 OFF
  `vtb_sw0_4c2853d9`: 59-row gate bit-identical (0 moves, 0 pin failures).
* pcqdly matrix 43/43 PASS; trap kinds 12/12 identical ON and OFF; ab-18
  bit-identical vs 2e6 on both switches (the documented `vl_all8` M5 re-pin
  is unchanged); unit 74/74 (seq bench 12,061 checks); smoke R2/R3 PASS both;
  lint PASS (0 errors, 233 warnings, none above unchanged baseline).

## 2e8. Unified Math A0: shared per-operand descriptor and tagged writeback protocol

This opens mainline A with the A0 contract.  The collector and math engine no
longer pass loose `{reg,beat,fp}` vectors and `req_use` bits; both sides carry
one descriptor per operand and a tagged writeback record.  A0 is
behavior-neutral: the arithmetic datapath, beat sequencer, queue order and
all existing architectural behavior are unchanged.

### Shared record layout (`aq_rvv_op_desc.vh`)

`RVV_OP_W = 15`, `RVV_OP_DESC(use,fp,reg,beat,eew,emul)` = `{use,eew,emul,beat,fp,reg}`:

| bits | field | meaning |
|---|---|---|
| 4:0 | reg | VRF/FPR architectural register id |
| 5 | is_fp | 0 VRF, 1 FPR (shared Math RF rows) |
| 7:6 | beat | 64-bit beat within the register |
| 10:8 | emul | per-operand EMUL, ISA `vlmul` encoding (000/001/010/011 = m1/m2/m4/m8, 101/110/111 = mf8/mf4/mf2, 100 invalid); reserved in A0, filled by A1 |
| 13:11 | eew | per-operand EEW (000/001/010/011 = 8/16/32/64 bits, bit 2 reserved 0); reserved in A0, filled by A1 |
| 14 | use | operand consumed; clear = complete on entry with zero data and no RF read |

`RVV_WB_DESC(fp,reg,beat,eew,emul)` reuses the layout for the destination and
forces `use=1`.  The header is listed in `C906_asic_rtl.fl` next to
`aq_rvv_cfig.h`; RTL includes are wrapped in `ifndef RVV_OP_DESC_VH` so the
Verilator filelist preprocessor uses the definitions once (the same convention
as `RVV_VLEN`/`aq_rvv_cfig.h`), while Icarus unit builds resolve `-I rvv/rtl`.

### Collector / engine protocol

* `aq_rvv_op_collector.v` request/output/writeback ports carry full
  descriptors (`req_desc_a/b/c`, `op_desc_a/b/c`, `wb_tag`, `wb_desc`).  The
  descriptor is latched and returned unchanged, so the eew/emul fields
  round-trip even though A0 ignores them internally (A1 assigns them
  meaning below).  A clear `use` bit marks
  the operand done with zero data so it costs no RF read.
* Tagged writeback forwarding matches physical RF coordinates only
  (`wb_desc` `reg`/`is_fp`/`beat`), ignoring eew/emul and `use`.  A writeback
  with `wb_tag == slot_tag` is the consumer's own result (e.g. `vd==vs2`) and
  is suppressed, so it cannot feed back onto its source operands.  Forwarding
  covers pending, captured and complete operands plus same-cycle output
  forwarding.  `wb_match` takes every input as an explicit function argument
  so Icarus re-evaluates when `wb_valid` changes with unchanged tag/descriptor.
* `aq_rvv_math_engine.v` queue entries now carry `{tag, desc_a, desc_b,
  desc_c, wdesc, active, mshift}`; `use` is resolved when a beat is queued
  (vs2 always; vs1 skipped for scalar forms; old vd skipped only when all eight
  elements are active; compare-mask/MAC always read it).  Beat tags increment
  on every push and reset on reset/flush; the two-entry queue and issue order
  are unchanged.  The engine exports `wb_valid/wb_tag/wb_desc/wb_data` from
  the popped head (`wb_tag = col_op_tag`, `wb_desc = q0_wdesc`, `wb_data =
  write_data`) and feeds them back into the collector.  The RF write map and
  v0 write-snoop check now use the destination descriptor's `is_fp` bit.
* `aq_rvv_dispatch.v` leaves the new engine `wb_*` outputs open (the one-uop
  dispatch shell has no consumer yet).

### Tests

* `tb_aq_rvv_op_desc.v` locks widths, field positions and both packing
  macros over 512 encodings.
* `tb_aq_rvv_op_collector.v` (90 requests) covers descriptor round-trip with
  non-zero eew/emul, different-tag forwarding, FPR/VRF independence,
  own-tag suppression, same-cycle forwarding/withdrawal, and unused-operand
  no-read behavior.
* `tb_aq_rvv_math_engine.v` adds `vd==vs2` full-beat and tail-beat checks
  for the tagged writeback record and the non-forwarded source values.

### Final gates (2e8)

* ON `vtb_sw1_5d3054c0` (full md5 `5d3054c061f5fc387d06334515955687`)
  against 2e7 ON `vtb_sw1_0590fe94`: the 188-row battery is bit-identical to
  2e7 -- 142 fpseq rows (39 legacy + 103 feature rows including 16 PIN-OK and
  2 XFAIL), 38 `dcon` rows DCON-OK and 8 random-AXI rows RAND-OK; 0 moves,
  0 pin failures.
* OFF `vtb_sw0_b9b9c039` (full md5 `b9b9c039ccf7a828436461260605e056`)
  against 2e7 OFF `vtb_sw0_d725a845`: 59-row gate bit-identical (0 moves,
  0 pin failures).
* pcqdly matrix 43/43 PASS; trap kinds 12/12 identical ON and OFF; ab-18
  identical on both switches (0 unexpected failures, 0 re-pins); `run_unit.sh`
  75 passed / 0 failed / 0 skipped; smoke R2/R3 PASS both switches; lint PASS
  (0 errors, 233 warnings, none above unchanged baseline).  Tree restored to
  `assign rvv_mem_via_lsu = 1'b1;`.

## 2e9. Unified Math A1: per-operand EEW/EMUL metadata, mixed-EEW beat sequencing, destination-beat buffering

A1 opens the mixed-EEW gearbox metadata path.  It is behavior-neutral in the
integrated core: the executed instruction subset is still same-width and the
e8/m1 metadata encoding (0/0) preserves the A0 descriptor/writeback contract
(`wb_desc` for an e8/m1 beat is still `RVV_WB_DESC(1'b0,5'd8,nb[1:0],3'd0,3'd0)`).

### Absolute EEW/EMUL encoding

The descriptor's per-operand `eew`/`emul` fields are absolute operand widths,
not overrides relative to the instruction SEW/LMUL:

* EEW `[2:0]`: `000/001/010/011` = 8/16/32/64 bits; bit 2 is reserved 0.
* EMUL `[2:0]`: ISA `vlmul` encoding -- `000/001/010/011` = m1/m2/m4/m8,
  `101/110/111` = mf8/mf4/mf2, `100` reserved.  Signed log2 `l` maps to
  `l >= 0 ? l : l + 8`; the decoder's encoders collapse out-of-range values to
  the deterministic 8b/m1 encodings so reserved fields are never emitted.

### Decoder metadata (`aq_rvv_decd.v`)

`vec_dst_{eew,emul}`, `vec_s0_{eew,emul}`, `vec_s1_{eew,emul}` export the
per-role metadata (dst = vd, s0 = vs2, s1 = vs1; store data uses the s1 slot,
reduction accumulator uses vs1).  The outputs are gated by
`md_vld = vld_r && (cls_r != C_VSET)`, so non-vector and vset/vsetvl/vsetivli
decode to 0/0.  Every role starts at SEW/LMUL and the family rules apply:
widening destination `+1/+1` (`f_widen_r || f_fp_widen_r || f_fp_cvt_w_r`);
widening/narrowing source 0 `+1/+1` (`f_widen_w_r || f_narrow_r ||
f_fp_widen_w_r || f_fp_narrow_r`); extension source 0 `-ext`;
reductions destination/accumulator m1 and widened by `red_widen/fp_redw` while
vs2 stays SEW/LMUL; whole-register load/store width and `nreg` count, mask
load/store 8b/m1, indexed data SEW/LMUL with vs2 index width/`i_log2`,
unit-stride/strided data width/`d_log2`; `vrgatherei16` vs1 EEW=16 with
`i_log2`; `vmv<nr>r.v` destination/vs2 `nreg`; single-register roles force
EMUL m1 while keeping EEW.  All decoder instantiations (IDU, p2g top, legal and
semantic benches) connect the new ports explicitly or open.

### Metadata path and engine descriptors

`aq_rvv_uop_map.v` passes the six metadata fields straight through as
`uop_vd_{eew,emul}`, `uop_vs2_{eew,emul}`, `uop_vs1_{eew,emul}` without
touching the mapping table.  `aq_rvv_dispatch.v` latches them on uop start
(reset to 0; flush does not clear, matching existing op/vd state).
`aq_rvv_math_engine.v` latches them at engine start (reset to 0, not cleared on
flush) and fills the beat descriptors from the beat sequencer's per-operand
beat positions: `new_desc_a` uses vs2 metadata with `use=1`; `new_desc_b` uses
vs1 metadata with `use=!scalar_en`; `new_desc_c` uses vd metadata with
`use=is_cmp | mac_needs_c | !(&bs_active)` and, for compares, the mask
destination coordinates; `new_wdesc` uses vd metadata.  The queue packing,
`wb_desc = q0_wdesc`, v0 write beat and RF write map consume the descriptor
beat fields unchanged.

### Mixed-EEW beat sequencing (`aq_rvv_beat_seq.v`)

The sequencer now takes explicit `{vd,vs2,vs1}_{eew,emul}` inputs and emits
per-operand `{vd,vs2,vs1}_beat[1:0]`.  The destination EEW drives the element
base/ecount, total beats, first beat, v0 mask window and compare-mask
destination shift.  For destination beat `b`, an operand beat is
`b << (o_eew - d_eew)` or `b >> (d_eew - o_eew)`; the operand beat addresses
architectural register offset `beat >> 1` and beat-within-register
`beat & 1` (VLEN=128, DLEN=64).  Fractional EMUL (encoding bit 2 set) forces
register 0/bank 0/beat 0.  The legacy whole-instruction `vsew/vlmul` inputs
remain for port compatibility but are unused: callers pass each role's
metadata, and same-width callers supply `eew=vsew`, `emul=vlmul` (0/0 means
e8/m1, not "use vsew/vlmul").

### Destination-beat buffering (`aq_rvv_beat_conv.v`)

The converter now has a four-slot destination-beat FIFO (`f_data/f_mask/f_cnt`)
with a combinational pop-shift/push path: `free_slots = 4 - f_cnt + pop`; WIDEN
needs two free slots, SAME and the second NARROW beat need one; the first
NARROW beat is always accepted (when no partial beat is held) into the
`n_have/hold_data/hold_mask/n_sew` partial register.  `src_ready` accounts
for a simultaneous destination pop; `dst_valid/dst_data/dst_mask` are
registered from the next FIFO head; flush
clears the FIFO, partial NARROW beat and outputs.  The existing
single-transaction directed timing is preserved.  `aq_rvv_beat_conv` remains a
standalone block in A1 (the behavior-neutral engine lane still reads/executes/
writes one beat per issue and all executed instructions are same-width); A3
wires it into the integrated mixed-width stream.

### Tests

* `tb_aq_rvv_beat_conv.v` adds `check_widen_b2b`, `check_narrow_flow`,
  `check_narrow_fifo` and 500-cycle per-mode random streaming with a reference
  destination-beat queue (valid, head data/mask, overflow and drain checks).
* `tb_aq_rvv_decd.v` adds `chk_md` and directed metadata checks for non-vector
  and vset forms, same-width e8/e32/e64, widening `vwadd.vv/.wv`, `vfwadd`,
  narrowing `vnsrl`, `vzext/vsext` vf2/vf4/vf8, reductions, single-register
  roles, `vmv4r`, `vrgatherei16`, memory unit/strided/indexed loads/stores,
  whole-register `vl4re32/vs8r` and mask `vlm/vsm`.
* `tb_aq_rvv_beat_seq.v` adds mixed-EEW cases: widen e32->e64, narrow
  e64->e32, fractional source EMUL, destination-EEW body/v0 mask window,
  fractional destination EMUL and explicit per-operand beat outputs.
* `tb_aq_rvv_math_engine.v` adds `check_wb_meta_same` (e8/m2 and e32/m1
  `wb_desc` metadata and results), `check_md_mixed` (vd e16/m1 with e8/m1
  sources, vl=8 over two beats) and `check_wb_compare_md` (e8 compare mask
  writeback descriptor and mask result).
* `tb_aq_rvv_dispatch.v` drives non-zero metadata and checks the latched
  registers and engine inputs; `tb_aq_rvv_uop_map.v` checks metadata
  pass-through on every mapped case.

### Final gates (2e9)

* ON `vtb_sw1_0dc3582d` (md5 0dc3582dd0ad60686073f75363b1c84d) vs 2e8 ON
  `vtb_sw1_5d3054c0`: 188-row battery bit-identical (39 legacy IDENTICAL,
  85 SAME-OK, 16 PIN-OK, 2 XFAIL-OK `m6axist`/`m6axivst`, 38 DCON-OK, 8
  RAND-OK; 0 legacy moves, 0 pin failures, 0 DIFF).
* OFF `vtb_sw0_8ce21aff` (md5 8ce21affc8243d925704501a28d13eea) vs 2e8 OFF
  `vtb_sw0_b9b9c039`: 59-row battery bit-identical (0 moves/failures).
* `tb_aq_rvv_beat_conv` (buffered directed + random stream stress),
  `tb_aq_rvv_beat_seq`, `tb_aq_rvv_decd` (metadata cases), including the
  existing PASS lines for beat_seq, beat_conv (P2d), math_engine (P2g-2c),
  dispatch (P2g-3a), uop_map (P2g-3b) and decd directed tests, all PASS in
  `run_unit.sh`: 75 passed / 0 failed / 0 skipped.
* pcqdly matrix 43/43 PASS; trap kinds 12/12 identical ON and OFF; ab-18
  identical on both switches (0 unexpected failures, 0 re-pins); smoke R2/R3
  PASS both switches; lint PASS (0 errors, 229 warnings, none above unchanged
  baseline).  Tree restored to `assign rvv_mem_via_lsu = 1'b1;`.

## 2e10. Unified Math A2: shared 128-bit raw product kernel

A2 replaces the direct `aq_rvv_int_mdu` -> `aq_rvv_mul64` hookup with a
shared raw 128-bit product kernel.  It is behavior-neutral in the integrated
core: the integer MDU keeps its exact latencies and handshakes, and the
second kernel client is tied off until A3-A5 connect widening/FP significand
consumers.

### Kernel (`aq_rvv_prod_kernel.v`)

`aq_rvv_prod_kernel` owns the single `aq_rvv_mul64` tile pair and exposes a
two-client valid/ready request/response interface around the full 128-bit
`prod`:

| mode | raw operation | latency | product layout |
|---|---|---|---|
| 0 | 64x64 integer (independent signed_a/signed_b) | 2 edges | 128-bit integer product |
| 1 | FP64 significand (unsigned) | 2 edges | 128-bit significand product |
| 2 | two independent 32x32 integer elements | 1 edge | two 64-bit slots |
| 3 | four independent 16x16 integer elements | 1 edge | four 32-bit slots |
| 4 | eight independent 8x8 integer elements | 1 edge | eight 16-bit slots |
| 5 | two FP32 significands (unsigned) | 1 edge | tile per half |
| 6 | two FP16 significands (unsigned) | 1 edge | both in tile0 low 64 |

The request fields `req_mode`, `req_signed_a/b`, `req_a/b`, `req_tag` and
`req_flushable` are captured on the accepting edge; the response returns the
full raw `resp_prod` with `resp_mode`/`resp_tag` echo and does not extract or
saturate fields.  Client 0 (integer MDU) has strict priority; `c0_req_ready`
does not depend on `c0_req_valid`, while `c1_req_ready` may depend on
`c0_req_valid`.  Only the owner's `resp_valid` is asserted; the payload is
shared and qualified by that valid.

Response timing follows the raw multiplier: packed modes 2..6 present
`resp_valid` after the next edge, modes 0/1 after the second edge.  The
response is held in `hold_r/hold_prod_r` with stable `resp_prod/mode/tag`
under backpressure; a new request may be accepted on the same edge a
response is taken (same-client or cross-client refill), and acceptance is
also gated by `mul_start_ready`.  `flush` blocks new requests; a flushable
in-flight or held transaction is cancelled (`kill`, masking `resp_valid`
combinationally and clearing the active slot), while a non-flushable
transaction drains to its normal response across the flush and `mul64` is
not cleared for it (`mul_flush = flush & (~active_r | flushable_r)`).

### Integer MDU client and integration

`aq_rvv_int_mdu` gains the raw-product client port group (`prod_req_valid`,
`prod_req_ready`, `prod_req_mode`, `prod_req_signed_a/b`, `prod_req_a/b`,
`prod_resp_valid`, `prod_resp_ready`, `prod_resp_prod`).  A multiply request
is launched when a multiply op is accepted (`~op_div`), the engine's
`req_ready` is qualified by `prod_req_ready`, and `prod_resp_ready` is
`busy_r & ~op_r[3]`.  The full 128-bit product is captured into the existing
SEW low/high field extraction, MAC adder and response register unchanged; the
packed 2-edge / e64 3-edge multiply latency, 5/9/17/33-edge div latency,
single-outstanding ownership, response hold and flush behavior are preserved.
The divider path is untouched.

`aq_rvv_shared_mdu` instantiates the kernel with its `kern_flush` and client
0 wired to `aq_rvv_int_mdu` (`flushable=1` for vector-owned MDU work); the
math engine's local `EXTERNAL_MDU=0` generate path instantiates the same
kernel beside its `aq_rvv_int_mdu`.  In both places client 1 is tied off
(`valid=0`) until A3-A5 route widening/FP significand products into it.
`aq_rvv_p2g_top` and core external ports are unchanged.

### Tests

New `tb_aq_rvv_prod_kernel.v` covers all seven raw modes with both clients
and directed/random signedness, the ready/priority convention, owner-only
response routing, exact 1/2-edge response latency, response hold under
backpressure, same-client and cross-client same-cycle refill, flush kill of
in-flight and held flushable requests, drain of a non-flushable request
across flush, mode/tag echo and recovery after flush.  `tb_aq_rvv_int_mdu.v`
now wires the kernel client and retains its full all-ops/all-SEW suite;
`tb_aq_rvv_shared_mdu.v` and the engine/dispatch benches continue to pass.

### Final gates (2e10)

* ON `vtb_sw1_a90be2ed` (md5 a90be2ed09ada03a041b05ca6c7b7bb8) vs 2e9 ON
  `vtb_sw1_0dc3582d`: 188-row battery bit-identical (39 legacy IDENTICAL,
  85 SAME-OK, 16 PIN-OK, 2 XFAIL-OK `m6axist`/`m6axivst`, 38 DCON-OK, 8
  RAND-OK; 0 legacy moves, 0 pin failures, 0 DIFF).
* OFF `vtb_sw0_02cfc5e5` (md5 02cfc5e514db42cd0b7ac6e41529348a) vs 2e9 OFF
  `vtb_sw0_8ce21aff`: 59-row battery bit-identical (0 moves/failures/DIFF).
* `run_unit.sh`: 76 passed / 0 failed / 0 skipped (new
  `tb_aq_rvv_prod_kernel` plus existing PASS lines for beat_seq, beat_conv
  (P2d), math_engine (P2g-2c), dispatch (P2g-3a), uop_map (P2g-3b), decd and
  the other tests all PASS).
* pcqdly matrix 43/43 PASS; trap kinds 12/12 identical ON and OFF (24/24
  identical); ab-18 identical on both switches (0 unexpected failures, 0
  re-pins); smoke R2/R3 PASS both switches; lint PASS (0 errors, 229
  warnings, none above unchanged baseline).  Tree restored to
  `assign rvv_mem_via_lsu = 1'b1;`.

## 2e11. Unified Math A3: integrated mixed-width stream, widen/narrow/vsmul/round/sat

A3 turns the A1 mixed-EEW metadata and the A2 shared product kernel into an
executed mixed-width stream.  The existing same-width instruction set is
behavior-neutral: the A0 descriptor/writeback contract (`RVV_OP_W=15`), A1
per-role metadata/beat contract and A2 product-kernel/client contract are
unchanged, and the ON battery is bit-identical to 2e10.

### Seven-bit uop and decode tables

* `aq_rvv_cfig.h` keeps the legacy `RVV_ALU_*`/`RVV_MDU_*` numeric values
  0..53 and their original declaration widths, and adds
  `RVV_OP_CFG_W=7` with new 7-bit codes: widening add/sub 64..71,
  vsmul/vwsll/vzext/vsext 72..75, narrowing shifts/clips 76..79 and
  widening multiply/MAC 80..86.  RTL compares the 7-bit op against 7-bit
  local aliases of the legacy macros so the generated-table padding stays
  exercised without adding width warnings.
* `rvv_int_isa.tbl` adds the A3 rows: rounding multiply `vsmul.vv/vx`;
  `vwadd[u]/vwsub[u]` `.vv/.vx` and `.wv/.wx`; `vwsll.vv/.vx/.vi`;
  `vzext/vsext.vf2/.vf4/.vf8`; `vwmul[u,su]` and
  `vwmacc[u,su,us]` `.vv/.vx` forms; `vnsrl/vnsra/vnclip[u]`
  `.wv/.wx/.wi` (52 new executable encodings, 160 total).
* `gen_rvv_isa.py` widens the editor/encoding/table uop field to 7 bits
  (`sel` is now `[7:0]` `{supported, uop_op}`), handles `.wv/.wx/.wi`
  form suffixes and exact `.vfN` spellings, and adds a `vs1` guard whose
  selector is read out of the assembled encoding (not copied by hand) so
  the vzext/vsext selectors 2..7 can share OPMVV funct6 0x12.  The generated
  table takes `vs1[4:0]` and emits selector-qualified rows; the golden
  array is 22 bits (`form[21:19]`, `funct6[18:13]`, `vm`, 5-bit predicate
  value, `uop_op[6:0]`).
* `gen_rvv_sem.py` handles `.wv/.wx/.wi` (narrowing stays NARROW, widening
  add/sub `.wv/.wx` becomes WIDEN_W with a 2*SEW vs2 and SEW vs1), corrects
  the UNMODELED family-code default/port comment to 6, and strips the
  `llvm-mc -disassemble` section directive before line alignment.  The
  regenerated `rvv_int_isa.enc`, `rvv_vec_sem.enc`, `aq_rvv_isa_tbl.v` and
  `aq_rvv_sem.v` are generated outputs.
* `aq_rvv_decd.v` adds funct6 0x35 to both the unsigned5 `imm_zero_r` list
  and the unsigned5 `imm_kind_r` list so `vwsll.vi`'s immediate is
  zero-extended at SEW32 (the 2*SEW shift needs six bits).  Its existing
  A3 metadata (widening dst/vs2, narrowing vs2, extension source, `f_dste`,
  `f_acc`) was already in place.

### Mixed-width stream (`aq_rvv_beat_conv.v`, `aq_rvv_math_engine.v`)

* `aq_rvv_beat_conv` parameterizes `FIFO_DEPTH` (default 4, engine instances
  use 8) and WIDEN takes `wfactor` (0=2x, 1=4x, 2=8x).  `widen_beat` now
  accepts source/destination EEW and phase, so vf4/vf8 phases expand from a
  single 64-bit source beat; the four-slot default and A1 backpressure
  timing are unchanged.  NARROW still packs two 2*SEW source beats into the
  low SEW halves.
* The engine serializes A3 instructions through one beat queue entry (legacy
  same-width ops keep the 2-entry prefetch).  For widening ALU ops it
  instantiates two WIDEN converters (vs2 and vs1), feeds each source beat
  only when its group FIFO is empty, consumes one destination beat per
  beat, and discards earlier phases when `vstart` starts mid-group.  The
  destination EEW (`vd_eew`) drives lane width, merge and writeback masks;
  `vd_eew - vs2_eew`/`vd_eew - vs1_eew` select the converter ratio, which
  covers plain `vwadd/vwsub`, `.w` forms (vs2 direct, vs1 widened),
  `vzext/vsext` (factor up to 8) and `vwsll`.
* Narrowing prefetches the second 2*SEW source beat with one extra
  collector request (same register, beat 1) before the main A/B/C request;
  the lane runs the vnsrl/vnsra/vnclip[u] semantics on each wide half-beat
  (shared barrel shifter + existing rounding incrementer, signed/unsigned
  clip and per-element saturation), and a third converter instance in
  NARROW mode packs the two low-SEW halves into the destination beat.
* `vsmul` issues two ordinary `aq_rvv_int_mdu` multiply requests (low
  and signed-high halves) through a small state machine; the lane's
  `VSMUL` op assembles the signed 2*SEW product per element, rounds by
  `vxrm` and clips to signed SEW with `sat_v`.
* Widening multiply/MAC uses the same shared 128-bit raw product kernel:
  `aq_rvv_int_mdu` accepts four new 4-bit request codes 12..15 (u*u, s*s,
  s*u, u*s), base SEW in `req_sew[1:0]` and destination phase in
  `req_sew[2]`, returning the low or high 64-bit half of the packed raw
  product.  Pure widening multiply writes that beat directly; widening MAC
  adds it to the old 2*SEW vd in the lane.  `mdu_req_op[3:0]`,
  `aq_rvv_dispatch` and `aq_rvv_p2g_top` external ports are unchanged;
  `aq_rvv_shared_mdu` needs no change because the codes travel through the
  existing four-bit vector op path.
* Engine exception/interlock handling otherwise stays the same: A3 opcodes
  are in range, `is_cmp` remains compare-mask only, `mac_needs_c` covers the
  new widening MAC family, narrow saturation commits only active elements
  (`vxsat_set` stays one sticky event with done).  The lane adds 7-bit op
  aliases, widen add/sub/vwsll/extension pass-throughs, narrow shift/clip
  and vsmul with qemu-measured semantics; `tb_aq_rvv_math_engine.v` checks
  unmasked, vxrm variants, tail/mask/vstart commit, four-beat widening
  multiply, widening MAC sign roles, all vf2/vf4/vf8 extensions, flush
  recovery and a fresh instruction after flush.

### Tests

* `tb_aq_rvv_isa_tbl.v` updated for the 8-bit `sel`, 22-bit golden, vs1
  selector sweep/gating and A3 op range; `tb_aq_rvv_sem.v` checks family 7
  WIDEN_W and the reserved vlmul=100 rule.
* `tb_aq_rvv_int_mdu.v` adds `do_wide` for ops 12..15 at e8/e16/e32, both
  phases, directed extremes and random operands.
* `tb_aq_rvv_lane.v` adds directed A3 WADD/VWSLL/VSMUL/VNSRA/VNCLIP[U]
  checks including saturation masks.
* `tb_aq_rvv_beat_conv.v` adds a second 8-slot instance with factor-4/8
  directed cases and full-FIFO backpressure.
* `tb_aq_rvv_math_engine.v` adds directed qemu-10-measured vectors for
  vwadd/vwaddu/vwsub/vwsubu `.vv/.vx/.wv/.wx`, vwsll `.vv/.vx/.vi`,
  vzext/vsext vf2/vf4/vf8, vsmul (e8 vxrm rnu/rod, scalar, e16, e64),
  vwmulu/vwmul/vwmulsu and all vwmacc variants `.vv/.vx` (including a
  16-element four-beat case), vnsrl/vnsra/vnclip[u] at e8/e16/e32 with
  `.wv/.wx/.wi`, masked/tail/vstart/vxsat commit and vstart phase discard.
* `tb_aq_rvv_uop_map.v`, `tb_aq_rvv_decd.v` (sweep vs1=6 legal selector),
  `tb_aq_rvv_p2g_top.v`/`tb_aq_rvv_p2g_core_if.v` (trap guard moved from
  now-supported `vwsll.vx` to legal unimplemented `vrgather.vx`; p2g top
  adds end-to-end `vwsll.vi` at e8 and e32 with imm31) and the dispatch /
  metadata benches preserve their PASS lines.

### Final gates (2e11)

* ON `vtb_sw1_140a11f1` (md5 140a11f1ce116268d031499dd77eafe5) vs 2e10 ON
  `vtb_sw1_a90be2ed`: 188-row battery bit-identical (39 legacy IDENTICAL,
  85 SAME-OK, 16 PIN-OK, 2 XFAIL-OK `m6axist`/`m6axivst`, 38 DCON-OK, 8
  RAND-OK; 0 legacy moves, 0 pin failures, 0 DIFF).
* OFF `vtb_sw0_4dc612b6` (md5 4dc612b69f9b5201cf6f4c4832378fa4) vs 2e10 OFF
  `vtb_sw0_02cfc5e5`: 59-row gate bit-identical (0 moves/failures/DIFF).
* pcqdly matrix 43/43 PASS.
* `run_unit.sh`: 76 passed / 0 failed / 0 skipped (all five generator
  `--check` gates PASS; new A3 vectors in the existing benches).
* trap kinds 24/24 identical (12 ON + 12 OFF); ab-18 identical on both
  switches (0 unexpected failures, 0 re-pins); smoke R2/R3 PASS both
  switches; lint PASS (0 errors, 141 warnings, none above unchanged
  baseline).  Tree restored to `assign rvv_mem_via_lsu = 1'b1;`.

## 2e12. A3 full-core differential validation: 24 FPSEQ rows against QEMU

This step closes the A3 review gap that unit benches cannot: the A3 mixed-
width instructions now execute in full-core programs and their signatures are
compared against an independent implementation (`qemu-riscv64`).  No RTL
model or generated decode/table artifact changed in this step.

### Programs and independent reference

* `programs/mk_fpseq.py` adds the 24-row A3 suite (`A3_MODES`), each writing a
  16-byte signature at `0x3000`:
  * `a3vwadd a3vwaddw a3vwaddx a3vwaddwx`: `vwadd[u]/vwsub[u]`
    `.vv/.vx/.wv/.wx` at e32/m2, destination m4 groups v8..v11, 2-beat
    sources; scalar e32 value negative for signed/unsigned distinction.
  * `a3vwsll`: `.vv/.vx/.vi` at e16/m2 (vector shift lanes include 0, 15,
    16, 31) plus e32/m1 `.vv` with shifts 32 and 63 and 2-register e64/m2
    destination, exercising the unsigned5 immediate and 6-bit shift mask.
  * `a3ext a3ext8`: `vzext/vsext.vf2` at e16/m1, vf4 at e32/m1, and vf8 at
    e64/m1 from e8/mf2,mf4,mf8 fractional sources; `a3ext8` adds vzext/vsext
    vf4 at e32/m8 (LMUL=8 destination v8..v15, source v14..v15 for the zext
    high-part overlap, and v16..v23 / v24..v25 for the separate vsext form).
  * `a3narrow a3narrowx a3narrowni`: `vnsrl/vnsra/vnclipu/vnclip` `.wv`
    (vector shift lanes include >= SEW), `.wx` (scalar shift 19) and `.wi`
    (imm 19); `a3narrowni` also runs legal `vnsrl.wi v8,v8,19` overlapping
    the lowest-numbered part of source group v8/v9.
  * `a3frac`: e16/mf2 `vwadd.vv` (dest e32/m1), e8/mf2 `vnsrl.wi` (source
    e16/m1), legal narrowing overlap and legal widening high-part overlap
    `vwadd.vv v8, v10/v11, v12/v13` at e32/m2.
  * `a3maxgrp a3lmul8`: max legal EMUL=8 groups (`vwadd` e32/m4 -> v8..v15,
    `vwmulu` e8/m4 -> v8..v15, `vnsrl` e16/m4 from source v16..v23) and e8/m8
    vl128 `vsmul.vv` over v8..v31.
  * `a3vsmul a3vsmulx a3vsmul64`: `vsmul.vv` e8 under all four vxrm modes
    with vcsr (vxrm/vxsat) folded into each slot hash; `vsmul.vx` e8/e16
    saturation, vxsat clear, sticky write=1 keeping 1 on a non-saturating
    op, and vxrm rne; e64/e32 vv/vx saturation and rounding.
  * `a3wmul a3wmulx a3wmacc a3wmaccx`: all `vwmul[u,su]` and `vwmacc[u,su,us]`
    `.vv/.vx` forms, signed roles, negative e8 scalar (0x81) so signed vs
    unsigned operands differ, chained MACs and 2-register destinations.
  * `a3interleave`: scalar `mul/mulh` (RISC-V M), scalar FP `fadd.d/fmul.d`
    with `fmv.d.x`/`fmv.x.d` bit moves, and RVV `vwmulu`/`vwmaccu`/`vsmul`
    interleaved with data dependencies; hashes cover vector results,
    scalar results and FP results.
  * `a3ctx`: save v8..v10 bytes + vtype/vl/vstart/vcsr, run a different B
    context (reloaded vectors, e16/m1, vxrm=2, vxsat=1, vsmul), restore A
    via vle8 + `vsetvl` with saved vtype/vl + vstart/vcsr, continue A's
    vsmul, then hash the A result+csr, restored CSR readback, B result and
    restored source bytes.
  * `a3irq`: `+RVV_IRQ_ARITH` hook (see below) forces machine external
    interrupt while `vsmul` e8/m2 vl32 is in the engine; handler records
    mcause/vstart and mret resumes at the spill code.  Slots 0..2 hash the
    result, post-handler `vwmulu`, and source regs; slot3 = mcause[63] at
    bit31 | cause low nibble<<8 | vstart = `0x80000b00`.
  * `a3flush`: illegal word `0x00000000` immediately after in-flight
    `vsmul` e8/m2 vl32; trap handler records cause/mepc/mtval/vstart, skips
    the word and returns.  The older vsmul and post-trap `vwmulu`/source
    hashes in slots 0..2 must equal the QEMU uninterrupted arithmetic;
    slot3 = cause<<16 | vstart = `0x00020000`.
* `qemu/run_a3_qemu.py` builds each generated `.pat` into a user-mode ELF at
  `0x1000` with data at `0x2400` and signature at `0x3000`; it NOPs the
  `csrw mstatus,t0` enable (qemu user ignores VS/FS), runs
  `qemu-riscv64 -cpu rv64,v=true,zvbb=true,vlen=128,elen=64,vext_spec=v1.0`,
  and writes the 16-byte signature out via a `write(1,0x3000,16)` syscall.
  Privileged `a3irq`/`a3flush` rows NOP privileged CSR instructions/mret and
  park loops (plus the faulting word for `a3flush`); words 0..2 must match
  QEMU and word3 is checked against the architectural status constants.
  `qemu/a3_ref_pins.txt` pins all 24 expected signatures; `run_all.sh` runs
  the QEMU-pin check, and `run_a3_qemu.py --bin <vtb>` additionally executes
  the full-core simulator and compares all 16 bytes.  The runner copies
  `smart_run/tests/cases/ISA/ISA_VECTOR/RVV_R2/data.pat` (the rows self-seed
  memory but the TB still loads data.pat) and passes `+RVV_IRQ_ARITH` for
  `a3irq`.
* `smart_run/logical/tb/tb.v` adds one default-off hook, `+RVV_IRQ_ARITH`:
  after reset and a non-zero MSCRATCH arm it waits for
  `VCORE.x_aq_rvv_p2g_core_if.top.disp.eng.busy`, forces
  `biu_cp0_me_int` until `rtu_hpcp_int_vld`, then releases.  Existing hooks
  (`+RVV_IRQ_MID`, debug traces) are unchanged.

### Final gates (2e12)

* New A3 differential gate ON `vtb_sw1_e2e26804` (full md5
  `e2e268047c730e6894cbb737308dc368`): all 24 A3 modes `RTL-OK` against
  fresh QEMU reference and the committed `a3_ref_pins.txt` (including
  `a3irq` with `+RVV_IRQ_ARITH` and `a3flush` full-core signatures).
* Existing 188-row ON battery with the new binary vs 2e10 ON
  `vtb_sw1_a90be2ed`: bit-identical (39 IDENTICAL, 85 SAME-OK, 16 PIN-OK,
  2 XFAIL-OK `m6axist`/`m6axivst`, 38 DCON-OK, 8 RAND-OK; 0 legacy moves,
  0 pin failures).
* `run_unit.sh`: 76 passed / 0 failed / 0 skipped; all five generator
  `--check` gates and every preserved PASS line unchanged.
* Existing 59-row OFF battery with rebuilt OFF `vtb_sw0_03d1b67b` (full md5
  `03d1b67ba9a08397e20afab8284e62d0`) vs 2e10 OFF `vtb_sw0_02cfc5e5`:
  bit-identical 59/59, 0 legacy moves, 0 pin failures.

## 2e14. Full-core PPA baseline: flat/hierarchical Gowin synthesis and timing proxy

Doc/script step: no RTL, generated artifacts or benches changed.  Adds
`run_core_ppa.sh` and `core_ppa_report.py`, and records the full-core
synthesis-only baseline pair `b1bf6fa` (2e6, after the M6 review, before
Unified Math A0-A3) -> `3f0edef` (2e11; `gen_rtl` RTL unchanged in 2e12/2e13).
Both revisions sit after B4 (`b9f9508`); the non-RVV RTL edits between the
pair are only the A0/A3 decoder output tie-offs in `aq_idu_id_decd.v` and
the two RVV filelist additions.

### Flow

* Export `C906_RTL_FACTORY/gen_rtl` + `filelists` read-only into an output
  tree; strip simulation-only `$fatal` tripwires (affects
  `aq_rvv_vpu_rtu_arb.v`, `aq_fp_lsu_adapter.v`, `aq_fp_ld_wb_arb.v`) and
  lower the runtime-bound `widen_beat`/`widen_mask` loops in
  `aq_rvv_beat_conv` to fixed 8-iteration guarded loops.  The work tree is
  never edited.
* Read `.h`/`.vh` headers first, source files, then blackbox the
  `aq_f_spsram_*` wrappers with `read_verilog -lib`: 17 SRAM macro instances
  (1x1024x16, 4x1024x64, 1x128x8, 4x2048x32, 1x256x59, 4x64x58, 1x64x88,
  1x64x98) = 583,552 bits, reported separately instead of mapping the 1-bit
  `fpga_ram` arrays into LUTRAM.
* `synth_gowin -noalu` (Gowin LUT1..LUT4; `-noalu` gives every logic cell a
  LUT timing arc; no wide-mux cells in this plain-LUT mapping).  The plain
  ABC LUT4 script is `+strash; &get -n; &fraig -x; &put; scorr; dc2; dretime;
  strash; dch -f; if -K 4`; default ABC9 was too slow on the full core
  (`>20 min` in `&mfs`, killed).
* Two flows, kept separate because they measure different things:
  **flat** (`synth_gowin -noalu` with its normal early flatten) for the
  primary full-core totals + JSON; **hier** (`-noflatten`, then
  `flatten; opt_clean; stat`) for per-module attribution.  Module-isolated
  mapping cannot propagate parent-tied constants (e.g. the A3 gearbox
  `mode`/`wfactor` tie-offs), so its absolute totals are higher; they are not
  mixed with the flat totals.

Evidence logs (git-ignored / `/tmp/opencode/ppa/revs/<rev>/`):
`synth_flat.log` b1bf6fa 1096.36 s, hash `079e23fc9d`, 200 MB JSON; 3f0edef
1375.80 s, hash `8c6901e7dc`, 222 MB JSON; both exit 0.  No-flatten
`synth_json3.log` b1bf6fa 336.94 s (`c5ccc80305`), 3f0edef 455.77 s
(`dbd3fe21ad`).

### Flat full-core results (primary)

| metric | b1bf6fa | 3f0edef | delta |
|---|---:|---:|---:|
| LUT sites (LUT1/LUT2/LUT3/LUT4) | 152,835 (64/27,275/46,626/78,870) | 168,749 (68/29,454/52,229/86,998) | +15,914 (+10.4%) |
| DFF registers | 33,652 | 35,535 | +1,883 (+5.6%) |
| MULT9X9 / MULT18X18 | 10 / 0 | 10 / 9 | 0 / +9 |
| RAM16SDP4 | 144 | 144 | 0 |
| SRAM blackboxes | 17 macros / 583,552 bits | 17 / 583,552 | 0 |
| total leaf mapped cells | 190,028 | 207,838 | +17,810 (+9.4%) |

Register breakdown: DFF 4,154 -> 4,156; DFFC 1,632 -> 2,933; DFFCE 16,665 ->
17,171; DFFE 9,976 -> 10,045; DFFP 16 -> 18; DFFPE 306 -> 306; DFFR 49 ->
51; DFFRE 799 -> 800; DFFS 5 -> 5; DFFSE 50 -> 50.  The +9 MULT18X18 are
`synth_gowin`'s default DSP inference on small dynamic-index multiply
expressions in the collector (`op_slot` / `sch_slot`), not new arithmetic
units (`-nodsp` would map them to LUTs).

The no-flatten flow totals are much higher (b1bf6fa 190,411 LUT / 34,615
DFF -> 3f0edef 223,337 / 36,622; +32,926 / +17.3% LUT; +2,007 / +5.8% DFF;
pre-flatten recursive 196,640/36,257 -> 231,348/38,428, with
flatten+opt_clean dropping 6,229/1,642 and 8,011/1,806 unused cells).  Flat is
19.7% (b1) / 24.4% (3f) smaller in LUT sites because flatten-before-map
propagates parent constants across hierarchy; the flat delta (+15,914 LUT)
is the area claim, roughly half the no-flatten delta.

### Hierarchical attribution (no-flatten, recursive incl. submodules)

| module definition | b1bf6fa LUT / DFF | 3f0edef LUT / DFF | delta LUT / DFF |
|---|---:|---:|---:|
| aq_rvv_p2g_core_if | 12,613 / 1,472 | 46,611 / 3,503 | +33,998 / +2,031 |
| aq_rvv_dispatch | 10,904 / 1,142 | 44,748 / 3,173 | +33,844 / +2,031 |
| aq_rvv_math_engine | 10,790 / 832 | 44,633 / 2,844 | +33,843 / +2,012 |
| aq_rvv_op_collector | 2,929 / 586 | 5,769 / 628 | +2,840 / +42 |
| aq_rvv_lane | 4,442 / 0 | 5,488 / 0 | +1,046 / 0 |
| aq_rvv_beat_conv depth-4 (1 inst) | 0 / 0 | 6,451 / 357 | +6,451 / +357 |
| aq_rvv_beat_conv depth-8 (per inst; 2 in engine) | 0 / 0 | 10,906 / 645 | +10,906 / +645 |
| aq_rvv_int_mdu | 15,570 / 975 | 4,746 / 583 | -10,824 / -392 |
| aq_rvv_prod_kernel (1 inst) | 0 / 0 | 11,295 / 532 | +11,295 / +532 |
| aq_rvv_shared_mdu | 15,780 / 977 | 16,251 / 1,117 | +471 / +140 |
| aq_rvv_decd | 1,004 / 0 | 1,085 / 0 | +81 / 0 |
| aq_rvv_isa_tbl / aq_rvv_uop_map | 123 / 0, 130 / 0 | 195 / 0, 203 / 0 | +72/+73 / 0 |
| aq_rvv_lsu_seq | 1,807 / 1,026 | 1,812 / 1,026 | +5 / 0 |

Rows are nested (`p2g_core_if` contains dispatch -> engine -> lane /
collector / gearboxes) and must not be summed.  The A3 converter definitions
(1 depth-4 + 2 depth-8) total 28,263 LUT / 1,647 DFF standalone; the flat
delta is smaller because flattening lets parent `mode=0` etc. collapse the
unused WIDEN/NARROW/SAME paths.  The A2 product-kernel split is visible as
`int_mdu` -10,824 LUT while `prod_kernel` adds 11,295 LUT (+9 DSP for the
collector index expressions above).

### Timing proxy (cells_sim.v, pre-placement, loops cut)

The proxy walks the flat JSON with Gowin `cells_sim.v` max arc delays:
LUT4 I0/I1/I2/I3 = 1486/1583/1184/902 ps, LUT3 1486/1184/902, LUT2
1184/902, LUT1 902; DFF CLK->Q 660 ps, setup 576 ps (CE/CLR/SET 63);
RAM16SDP4 RAD->DO 405 ps, CLK->DO 565 ps, write setup 62 ps; MULT/SRAM
blackboxes have no timing model.  Combinational SCCs are detected and cut;
only the longest acyclic path is timed:

| revision | worst arrival | proxy Fmax | path LUTs | launch -> endpoint | cyclic SCCs |
|---|---:|---:|---:|---|---|
| b1bf6fa | 150,957 ps | 6.62 MHz | 111 | `rvv_lsu_seq.pend_vstart_DFFCE_Q_1` -> `idu_id_dp.ex1_int_inst_data_DFFE_Q_144` | 1 (21 LUTs) |
| 3f0edef | 150,527 ps | 6.64 MHz | 108 | `rvv_lsu_seq.pend_vstart_DFFCE_Q_1` -> `idu_id_dp.ex1_int_inst_data_DFFE_Q_72` | 1 (23 LUTs) |

The route launches in `rvv_lsu_seq`, crosses `lsu_ag` / `iu_bju` / RTU-IDU
forwarding into IDU EX1 data; results are essentially unchanged across
A0-A3 (-430 ps, -3 LUTs).  These absolute 6.6 MHz proxy numbers are a
synthesis-only LUT-chain artifact (no placement, routing, clock tree or
macro timing) and are not a device Fmax claim.

Two loop findings: (1) The no-flatten 3f JSON had a 7,451-LUT cyclic SCC
from the collector/engine `wb_tag`/`op_tag` identity across the module
boundary; flattening before optimization removes it (flat JSON has only the
LSU loop below).  (2) Both revisions have a pre-existing 21/23-LUT
combinational loop in the LSU vector-split address path: `ag_addr[2:0]`
feeds `aq_lsu_vsplit.base_off`, `start_off` depends on `base_off`, and
`ag_pipe_addr_offset` (`aq_lsu_ag.v:1245`) selects `vsplit_start_off` into
`ag_addr` (`aq_lsu_ag.v:1484`, instance at :1735).  The timing proxy cuts
the cyclic SCC; that path is untimed and this loop needs a separate RTL
review/fix (both revisions are otherwise timing-clean in the flat flow).

### Gates (2e14)

* No RTL or generated artifacts changed; `git diff --check` clean;
  `run_unit.sh`: 76 passed / 0 failed / 0 skipped with all five generator
  `--check` gates PASS.
* Script syntax/generation checked: `bash -n run_core_ppa.sh`,
  `python3 -m py_compile core_ppa_report.py`; generated `.ys` commands and
  sanitized tree outputs match the measured `/tmp/opencode/ppa` scripts
  byte-for-byte; `core_ppa_report.py` reproduces the flat/timing/hier
  numbers from both revisions' logs/JSON above.
* Dynamic metrics (memory stall, FP load/store latency, vector beat II) and
  P&R/macro timing remain unmeasured; B5 future FP cut-over is not covered
  and no B5 net-area claim is made.

## 2e15. Unified Math A4: scalar FP MUL/FMA cutover behind the equivalence switch

### Scope

Scalar single/double-precision `fmul`/`fmadd`/`fmsub`/`fnmadd`/`fnmsub`
move from the legacy vfmau pipe to the unified kernel: the VIQ intercepts
intercepted ops in EX1, a new `aq_rvv_scalar_fma` wrapper drives the shared
FMA kernel as client 1 of `aq_rvv_shared_mdu`, and results write back
through a new seventh rbus slot.  Half/bf16 stay on the legacy vfmau pipe;
FADD/FCVT/FSPU/FDIV are untouched.  The cutover sits behind a plain
constant wire `rvv_scalar_fp_ufma` in `aq_core.v` (mirroring
`rvv_mem_via_lsu`); the committed default is OFF and `programs/swu.py
on|off` flips it for experiment builds, exactly like `programs/sw.py`.

### Parts

* `aq_rvv_shared_mdu` client-1 acceptance handshake: the fp request is
  accepted only when the integer MDU would actually accept it (internal
  busy mirror, no valid/ready combinational loop); per-request
  `c0_req_flushable` records the accept-time client select so int-MDU
  flushes (`kern_flush`) cannot kill an fp request and vice versa.
* `aq_rvv_fp_fma_top` exactness closure: direction-aware far-path one-ulp
  correction with tie-break, exact-cancellation opposite-sign zero rule
  (+0 except round-down -0), sNaN invalid-op generation by rule (x86 host
  oracle suppresses NV on qNaN input; IEEE does not), after-rounding
  tininess matching the legacy pipe.  New rm-sweep battery
  `tb/gen_fma_rm.c` -> `tb/fma_rm_vectors.vh` (600 vectors per format,
  RNE/RTZ/RDN/RUP host-fenv oracle).
* `aq_rvv_scalar_fma` wrapper: input boxing/unboxing, RISC-V sign
  manipulation (product flip = neg, addend flip = neg^sub, arithmetic path
  only), legacy NaN propagation layered in the wrapper (priority
  snan0>snan1>snan2>qnan0>qnan1>qnan2, original payload sign-preserved
  quiet-bit-forced; canonical positive qNaN for invalid-op/misboxed;
  FP32 results boxed `{32'hffffffff, res32}`), kill-before-accept cancel,
  kill-drain, wb backpressure hold.  `tb_aq_rvv_scalar_fma` 25 checks.
* VIQ interception (`aq_vpu_viq_dp.v`): decode `ex1_ufma_hit` (func[5]
  single / func[6] double, low func bits fused-mul family, SIMD/half
  excluded), drop terms so the op never launches on vfmau
  (`gp_sel[0]` broadcast masked), capture exactly once when `ex1_stall`
  releases; the op stalls in EX1 while the ufma unit is busy.
* `aq_vpu_fwd_wb_rbus.v` widened to seven slots
  (vlsu[6] > vfdsu[5] > ufma[4] > ex5[3] > ex4[2] > ex3v0[1] > ex3v1[0]),
  fflags OR-extended, `vpu_rtu_no_op` includes `!ufma_busy`.
* Kill contract: the wrapper drains across normal flush and is killed only
  by `rtu_yy_xx_async_flush` (scalar FP retires at dispatch).

### Testbench loader fix (independent, prerequisite discovery)

The smart_run program loader in `smart_run/logical/tb/tb.v` wiped and
filled only `32'h100` rows of the system RAM - 1024 instructions / 4KB.
Any longer program executes zeros past `0x2000` and wedges the core in a
length-dependent way (pure-NOP streams reproduce it exactly at the 4KB
boundary; every apparent "scalar FP64 data-dependent wedge" during A4
harness bring-up was this artifact).  Cap raised to `32'h1000` rows
(16384 instructions / 64KB); the data region starts at row `0x4000` so the
regions cannot collide.  Behavior-neutral for all existing programs.

### Evidence

* `run_unit.sh`: 77 passed / 0 failed (includes the new scalar_fma TB).
* `run_core_lint.sh`: PASS, no warnings above baseline (fp_fma_top /
  fp_pack_grad width warnings fixed with properly-sized signed locals
  rather than baseline inflation).
* `qemu/run_a4_qemu.py`: seven modes (a4muls/a4muld/a4fmas/a4fmad/a4rms
  plus the a4chains/a4chaind FP-register dependency-chain modes), each
  ~50 rows of operand-table-driven scalar FP with per-row result and
  fflags hashing, qemu reference pins in `qemu/a4_ref_pins.txt`.
  OFF build `vtb_sw1_baf9dcba`: all 7 modes RTL-OK bit-exact against qemu.
* `run_a3_qemu.py` on the same OFF binary: 24/24 RTL-OK.
* ON/OFF equivalence (`qemu/cmp_a4_onoff.py`): all 7 modes bit-identical
  between OFF build `vtb_sw1_baf9dcba` and ON build `vtb_sw1_e5e01524`;
  the ON build is additionally bit-exact against qemu on all 7 modes
  directly.  Both binaries carry the loader fix, so the comparison is the
  switch alone.
* `ab.sh` 18-case RVV_R2B battery: bit-identical ON vs OFF and matching
  the a4int pre-integration baseline.

### Single-outstanding throughput note

The unified scalar FMA is single-outstanding where the legacy vfmau
pipelined independent scalar FMUL/FMA; the throughput regression on dense
independent scalar FP streams is accepted for this milestone (half/bf16
stay on the legacy pipe; no area claim in A4).

## 2e21. ISA capability gating, A4/A5-OFF equivalence, and experimental V Linux validation

### Capability gate

`aq_core.v` gains a `rvv_misa_vector` switch (committed default `1'b0`) wired
to `aq_cp0_info_csr`'s `misa_vector`, replacing the hardwired `1'b1`.  With
the default 0:

* `misa.V` reads 0, so OpenSBI reports `rv64imafdcx` (no V) and does not set
  `mstatus.VS`;
* `aq_cp0_regs` adds `!rvv_misa_vector` to `regs_vs_off`, making every vector
  CSR illegal; `aq_cp0_top` gates software vector-CSR write enables and
  `aq_rvv_cp0_vset_exec.vset_valid`;
* `aq_cp0_trap_csr` forces `vs` to Off and masks `mstatus`/`sstatus.VS` and
  `cp0_idu_vs` to 0 (SD uses the effective VS); dirty updates are gated;
* `aq_idu_id_decd` traps every vector opcode via
  `decd_vec_illegal = vec_trap || !rvv_misa_vector`.

`programs/swmisa.py on|off` flips the switch; `b.sh` now labels all four
switches `sw*m*u*v*`.  `tb_aq_cp0_trap_csr` checks VS read-only Off and
masked dirty updates when misa.V=0; `tb_aq_idu_id_decd` checks vector decode
traps when misa.V=0 with VS written on.  The committed defaults are restored:
`rvv_mem_via_lsu=1`, `rvv_misa_vector=0`, `rvv_scalar_fp_ufma=0`,
`rvv_vector_fp_ufma=0`.

### RVV arithmetic retirement freeze

Full-core interrupt probes with `+RVV_IRQ_ARITH` exposed a retirement-order
hazard in the experimental RVV integration: IDU issued scalar instructions
after an asynchronous p2g vector op, so the scalar's EX1 completion pulse
retired the vector op's PC slot and advanced the BJU PC counter with the
scalar's length.  With mixed 16/32-bit Linux code that shifted PC-relative
branches; on a timer interrupt the vector op was flushed while EPC pointed
past younger scalar instructions (pre-fix probe: out0=out1=50, scalar count
51, mepc=0x6c).  `aq_core.v` now computes

    rvv_arith_freeze = rvv_misa_vector &&
        (rvv_unit_busy || rvv_unit_inst_done || rvv_unit_trap_valid)

and ORs it into the IDU `lsu_idu_global_full` EX1 hold, so the younger
instruction stays in EX1 through the completion/trap pulse and
retirement/PC remain in program order.  With `rvv_misa_vector=0` the term is
constant 0 and the release build is byte-identical.

### Evidence (2e21)

* Unit: `OUT=/tmp/opencode/out_unit_final ./run_unit.sh` -> 78 passed / 0
  failed / 0 skipped, including all five `gen_rvv_* --check` gates.
* Lint: `./run_core_lint.sh` -> PASS, 0 errors, 163 warnings, none above
  baseline.
* Capability probe (temporary full-core harness built from release-default
  source with only the testbench's `vset_dirty_seen` precheck disabled so a
  trap-only program can reach the signature dump):
  * `sw1m0u0v0` (`Vtb_probe`): `R2B sig 3000: 112d 0094 6000 0000 0006 0000
    000c 0000 vs=00` -> misa low32 0x0094112d (bit 21 V = 0); mstatus
    readback 0x00006000 (FS=3, VS=00); six probes (vsetvli, vadd.vv, csrr
    vtype, csrw vstart, csrr vlenb, vle8.v) trapped with mcause=2 (count 6,
    sum of mcause 12); `cp0_idu_vs=00`.
  * `sw1m1u1v1` (capability ON): `R2B sig 3000: 112d 00b4 6600 0000 0000
    0000 0000 0000 vs=11` -> misa low32 0x00b4112d (V bit = 1); mstatus
    0x00006600 (VS=11); 0 traps; `cp0_idu_vs=11`.
* Retirement-freeze probe: after the fix the 50-iteration `vadd.vi` +
  `+RVV_IRQ_ARITH` probe reports out0=out1=iters=50 and flag=1; a compressed
  `c.addi`/`c.bnez` loop probe reports 8/8 with mepc at the instruction after
  the vector op.
* ON full-core regressions after the freeze:
  `vtb_sw1m1u1v1_f860a184` (md5
  `f860a184454310f727720eee765c5442`) passes `run_a3_qemu.py` 28/28
  QEMU+RTL (including `a3irq`, `a3flush`, `a3fpmove`), `run_a4_qemu.py` 7/7
  and `ab.sh` 18/18 with signatures identical to the pinned 2e19 set.  The
  ON capability probe output is unchanged (`112d 00b4 6600 ... vs=11`).
* OFF identity: release default `sw1m0u0v0` still builds to
  `vtb_sw1m0u0v0_37537fea` (md5
  `37537fea24ec5644fa7a7d9a4c1fe9db`) and `Vsim_linux` still builds to
  `f40f0103326765e7c1e53a68a6030082`, byte-identical to the pre-freeze
  artifacts.  The intermediate pre-freeze capability-ON/A4-A5-OFF
  byte-identical artifact (`sw1m1u0v0_ac6b3b55`) is superseded because the
  freeze is active in every `rvv_misa_vector=1` model.
* Scalar Linux RTL boot, A4/A5 ON + capability default 0 (`sw1m0u1v1`,
  `Vsim_linux` md5 6b996207915d8de5ed6eb837341a6206, checked-in scalar
  364,745-word image): OpenSBI `Boot HART Base ISA : rv64imafdcx`; Linux
  `riscv: base ISA extensions acdfim` / `ELF capabilities acdfim`;
  `LINUX_SHELL_PASS`; `SIM_LINUX: PASS at cyc=20066350`; truncated UART
  transcript in `smart_run/logical/linux/boot_log.txt`.
* Release-default scalar RTL boot (`sw1m0u0v0`, `Vsim_linux` md5
  f40f0103326765e7c1e53a68a6030082, checked-in 364,745-word image md5
  c56096d8b9828d477991015862e35940): OpenSBI `Boot HART Base ISA :
  rv64imafdcx`; Linux `riscv: base ISA extensions acdfim` / `ELF
  capabilities acdfim`; `C906_LINUX_INIT_OK`, `C906_LINUX_READY`,
  `C906_SHELL_OK`, `LINUX_SHELL_PASS`, `SIM_LINUX: PASS at cyc=20066350`,
  `OFF_RUN_RC=0`.
* Experimental V Linux (`smart_run/logical/linux`, 2e21 files): DT
  `riscv,isa-base="rv64i"` + `riscv,isa-extensions` with `"v"` (kernel HWCAP
  filled by `riscv_fill_hwcap_from_ext_list`, bypassing the T-Head legacy
  string mask); `CONFIG_RISCV_ISA_V=y`,
  `CONFIG_RISCV_ISA_V_DEFAULT_ENABLE=y`; compiler-generated freestanding
  suite with 386 vector instructions limited to the implemented subset
  (build_v audit: vsetivli 19, vmv.v.i 1, vmv.v.x 160, vadd.vi 1, vle32.v 2,
  vle64.v 4, vse32.v 195, vse64.v 3, vfmul.vv 1).  Same Image,
  config and initramfs passed a QEMU system boot
  (`qemu-system-riscv64 -machine virt -cpu rv64,v=true,zvbb=true,vlen=128,elen=64,vext_spec=v1.0,zvfh=true`):
  `PROC32_OK`, `THREAD32_OK`, `VFMUL_OK`, `TIMER_OK`, `SIGFRAME_OK`,
  `FORKEXEC_OK`, `CROSSPAGE_OK`, `RVV_TESTS_ALL_OK`.  RTL boot of the
  `sw1m1u1v1` model (fixed `Vsim_linux` md5
  `df7ba02e25784b81451ac360b31f4480`, `build_v.sh` image md5
  `031f0346d1b2a4ae66e6a6ca2b52a4a4`, 366,795 words): OpenSBI `rv64imafdcvx`;
  Linux `riscv: base ISA extensions acdfimv` / `ELF capabilities acdfimv`
  (no legacy fallback); all compiler-generated RVV test markers passed
  (`PROC32_OK`, `THREAD32_OK`, `VFMUL_OK`, `TIMER_OK`, `SIGFRAME_OK`,
  `FORKEXEC_OK`, `CROSSPAGE_OK`, `RVV_TESTS_ALL_OK`, `RVV_TESTS_RC=0`,
  `RVV_TESTS_PASS`), then `C906_LINUX_READY`, `C906_SHELL_OK`,
  `LINUX_SHELL_PASS`, `SIM_LINUX: PASS at cyc=23893147` (harness RC=0,
  transcript `smart_run/logical/linux/v_boot_log.txt`).
* `git diff --check` clean; no ISA table/generated artifact changes.

### 2e22: retirement invariants and validation gaps

Follow-up review items closed:

* **LSU combinational loop:** `aq_lsu_vsplit` captures `base_off_q` at start;
  `aq_lsu_ag` derives `ag_vsplit_base_off` from the pre-`start_off` access
  address, removing the `ag_addr -> base_off -> start_off ->
  ag_pipe_addr_offset -> ag_addr` SCC.  Verilator's UNOPTFLAT report no longer
  contains `aq_lsu_ag.ag_addr` (19 remaining UNOPTFLAT warnings are outside
  the LSU).
* **Explicit hold interface:** `aq_idu_top`/`aq_idu_id_ctrl` gain
  `rvv_retire_hold`; `aq_core` drives it from `rvv_lsu_freeze ||
  rvv_arith_freeze` instead of OR-ing into `lsu_idu_global_full`.
* **Invariant monitor:** `smart_run/logical/tb/tb.v` + `+RVV_RETIRE_CHK`
  enforces vector_inflight -> no_younger_retire, vector_done ->
  exactly_one_retire, vector_trap -> no_younger_commit and vector_flush ->
  no_stale_writeback.
* **Permanent probes:** `mk_fpseq.py` adds `a3freeze` (50-iteration vadd.vi +
  MEIP on engine busy, the temporary probe), `a3freeze_start`, `a3freeze_wb`,
  `a3freeze_last`, `a3freeze_done` (MSCRATCH-selected injection stage),
  `a3freezec` (32-bit vadd.vi + 16-bit c.addi/c.bnez loop) and `a3vtrap`
  (p2g vrgather trap with a younger scalar held; slot3 traps status
  `0x00102000`).  Run through `run_a3_qemu.py --bin`.
* **P2g trap PC:** `aq_core` feeds `aq_rvv_p2g_core_if.pc` from
  `iu_rtu_ex1_cur_pc` rather than the RAS `pc_pred` wire, so p2g trap EPCs are
  architectural.
* **Vector CSR gate regression:** `mk_fpseq.py capgate` +
  `qemu/run_cap_gate.py` drive all 7 vector CSRs x 8 access forms plus 7
  vset/vector-op gates on an OFF model (`+RVV_CAP_PROBE`): 63 traps, mcause
  sum 126, misa.V=0, mstatus.VS=Off, `vs=00`.  ON negative control sees 0
  traps and is rejected.
* **Parameterised builds:** `aq_core.v` switches are compile-time macros;
  `b.sh` and `smart_run/logical/linux/build_tb.sh` take
  `RVV_MEM_VIA_LSU`/`RVV_MISA_VECTOR`/`RVV_SCALAR_FP_UFMA`/`RVV_VECTOR_FP_UFMA`
  without editing RTL.  The V model built with the three V/A4/A5 switches
  (`Vsim_linux` md5 `bbafc1f2a3d14e852c31a2f4290713ee`).
* **Linux ISA audit:** `smart_run/logical/linux/check_vtest_isa.py` derives 248
  accepted spellings from the ISA table/memory legality artifacts and checks
  the 386 compiler-generated instructions (nine mnemonics); unknown mnemonics
  fail.  `build_v.sh`/`build_all.sh` OpenSBI patch application now checks
  strict reverse/forward `patch --dry-run --fuzz=0`, rejecting partial trees.

Evidence (2e22): unit 78/0/0; core lint PASS 0 errors / 164 warnings; ON
`vtb_sw1m1u1v1_4bc64dfd` md5 `4bc64dfdc88f65327779e99111ae5b0f` passes
A3 35/35 (including the seven new rows), A4 7/7 and A5 10/10; OFF
`vtb_sw1m0u0v0_7ea30c3e` md5
`7ea30c3ead95e0b370bcc5663fe6ff6d` passes `run_cap_gate.py`.  Defaults remain
`RVV_MEM_VIA_LSU=1`, `RVV_MISA_VECTOR=0`, `RVV_SCALAR_FP_UFMA=0`,
`RVV_VECTOR_FP_UFMA=0`.  Full Linux boot not rerun in 2e22 (see 2e21 artifact
at `db06c76`); PPA measurements must explicitly enable `RVV_MISA_VECTOR=1`
for the vector configuration.

### 2e23 -- Beat Engine first batch (carry, Zvbb, register/scalar moves)

* **Carry / Zvbb:** `vadc/vsbc` and both carry and zero-carry `vmadc/vmsbc`
  forms now execute with raw v0 carry beats, per-element ADC/SBC seeds, and
  mask-destination carry/borrow output; `vandn.vv/vx` and
  `vbrev8/vrev8/vbrev/vclz/vctz/vcpop.v` execute across all SEWs/masks.
* **Whole-register and scalar moves:** `vmv1r/2r/4r/8r.v` copy 16*nregs bytes
  as byte-granular beats with SEW-scaled vstart and v0 shadow updates;
  `vmv.s.x/vfmv.s.f` write element 0 only when `vl > vstart`; `vmv.x.s/vfmv.f.s`
  read element 0 with sign-extension/NaN-boxing; `vcpop.m/vfirst.m` reduce the
  one/two mask beats with optional v0 masking.  Scalar results use a held
  p2g `S_WB` handshake into the RTU GPR grant or shared FPR write port.
* **Validation:** 236-row ISA table regenerated (`RVV_LLVM_MC=llvm-mc-19`);
  unit 78/0/0; core lint PASS (0 errors, 180 warnings, none above baseline);
  ON `vtb_sw1m1u1v1_ec76dc84` passes A3 40/40, A4 7/7, A5 10/10; OFF default
  `vtb_sw1m0u0v0_d9b2abaf` passes `run_cap_gate.py`.


### 2e24 -- Element Walker: gather / slide / compress

* **Shared engine:** new `aq_rvv_element_walker.v` assembles one 64-bit
  destination beat at a time through the engine's shared direct VRF read
  port (no VLEN permutation crossbar), reusing the beat sequencer's body/v0
  masks and destination coordinates and the ordinary tagged writeback
  record.  `vcompress.vm` runs its own source-beat meter and packer with
  partial-beat tail merge.
* **Instructions:** `vrgather.vv/vx/vi`, `vrgatherei16.vv`, `vslideup/down`
  `.vx/.vi`, `vslide1up/down.vx`, `vfslide1up/down.vf` (with NaN-box checks)
  and `vcompress.vm`; 13 new rows in `rvv_int_isa.tbl`, 249 encodings.
* **uop width:** `RVV_OP_CFG_W` and the generated table grow to 8 bits so
  the high-page uops fit without changing legacy codes; all generated
  artifacts and width-aware benches updated.  The p2g trap-guard tests now
  use vector-FP `vfadd.vv` since `vrgather` executes.
* **Validation:** unit 78/0/0; core lint PASS, 0 errors, 174 warnings, none
  above baseline; ON `vtb_sw1m1u1v1_464fc760` (md5
  `464fc760335ff7188b8fdbd2c2a76176`) passes A3 41/41, A4 7/7, A5 10/10;
  OFF `vtb_sw1m0u0v0_a49c53fe` (md5 `a49c53feb020821c52671b05d453fa0f`) passes `run_cap_gate.py`.

### 2e25 -- Stateful Engine: reductions, mask prefix, iota and vid

* **Shared engine:** new `aq_rvv_stateful_engine.v` keeps cross-beat
  accumulator, first-hit and prefix-count state while sharing the Element
  Walker's direct VRF read mux and tagged writeback path.
* **Instructions:** all integer reductions (`vredsum/and/or/xor/minu/min/
  maxu/max.vs`, `vwredsumu/vwredsum.vs`), mask-prefix unary (`vmsbf.m/vmsif.m/
  vmsof.m`), `viota.m` and `vid.v`; 15 new rows, 264 encodings.  Masked
  forms fold v0 into the effective source mask; reductions write element 0
  only and preserve the rest; widening reductions walk source SEW beats while
  writing the 2*SEW destination element 0.
* **Validation:** unit 78/0/0; lint PASS; ON ``vtb_sw1m1u1v1_e10df73e` (md5 `e10df73e1722edcdb86ad8358d584dd1`)` passes
  `a3stateful` QEMU+RTL plus full A3 (42/42), A4 7/7, A5 10/10; OFF
  ``vtb_sw1m0u0v0_b1b44a05` (md5 `b1b44a052de450c1686371e1f64009a3`)` passes `run_cap_gate.py`.
