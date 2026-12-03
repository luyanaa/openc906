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
