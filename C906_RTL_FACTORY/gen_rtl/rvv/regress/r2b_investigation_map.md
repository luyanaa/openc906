# R2b investigation: the map, and what is left

Written after the investigation reached a state where every symptom of the two-beat R2b probe
program is explained by a located mechanism, each with the run that measured it.  Nothing in
this file is inferred from memory: each line names the probe and the commit whose log shows it.

## The program and its verdict

`sw x8 (0x1000..0x101C) -> vsetvli e32,m1 -> vle32.v v8,(0x1000) -> vle32.v v9,(0x1010) ->
vadd.vi v8 -> vadd.vi v9 -> vse32.v v8,(0x2000) -> sw 0x111,(0x3000) -> lw -> sw 0x3008 ->
vse32.v v9,(0x2010) -> sw 0x222,(0x3004) -> checks`.

Baseline with `rvv_mem_via_lsu = 1` and the vector path through the shared LSU:

```
R2B src 1000: 11 22 33 44 | 00 00 00 00     the eight scalar stores are all there (the
R2B src 1010: 55 66 77 88                   first dump only ever covered bytes 0..15)
R2B dst 2000: 12 23 34 45                   first group right
R2B dst 2010: 01 01 01 01                   second group is vadd of zero: v9 was never loaded
R2B sig 3000: 0111 0000                     marker after the first store only
```

## Symptom -> mechanism -> evidence

| # | symptom | mechanism | evidence | state |
|---|---|---|---|---|
| 1 | first group's beat 2 read the wrong half | `dc_hit_lfb_vreg_x` matched 64B, so 0x1008 claimed the entry of 0x1000 and the half was chosen from the entry's own address | `1a9709b` (A/B: dst `12 23 12 23` -> `12 23 34 45`) | fixed |
| 2 | scalar FP load/store never issued | `vector_beat_only` was `ag_func[11] \| ag_func[10]`, and every `FUNC_*_F*` has bit 10 set, so FLD/FSD were claimed by the vector path and required a beat they could never get | `9ba7cfa` (static argument + inert where measurable) | fixed |
| 3 | fills "never returned" | not true: the fill buffer drains, every entry created is served, and a response is attributed by the rid FIFO recorded at AR time | `192a881` (DBG48/46: buffer empty at 19.955M) | hypothesis closed |
| 4 | four scalar stores "missing" | not true: the dump read one byte lane per 16 bytes; the second group lives at index 0x101 and had never been printed | `1950fe3` (dump extended; both states show all eight) | hypothesis closed |
| 5 | second `vle32` never executes | the IDU selects it for one cycle while the sequencer is still walking; `rvv_lsu_seq_req` is false for `!busy` alone and the pulse is not repeated | `61339e6`, `2bad408`, `fcbf5df` (DBG50/52/53/55) | located |
| 6 | beat address = next access's base + this walk's offset | the request-buffer entry is also written from the staged instruction (`ag_inst_vld && ag_stall`), so one entry serves two accesses | `d536040`, `d8d068b` (DBG56: `addr=1018 off=0008 src0=1010`) | located |
| 7 | load path | fixed once the walk owns its base and its first-beat offset, selected by the identity `vec_acc_vld` rather than by the level `ag_pipe_vls` | `ba31fee` (DBG56: 0x1000 then 0x1008; v8 = 11 22 33 44) | measured fixed (uncommitted) |
| 8 | first store's address still wrong | the base latch is still reloaded while a walk is in flight, and the store's beat 1 offset came out as 16 | `0976ed5` (DBG56/57 at 17605000) | open |
| 9 | `vstart` used a relative element index | `slot_b = rel & (perb-1)` with `rel` from `vstart` | `befcc3a`/`e69cd26` series | fixed |

## What remains, in order

1. **The walk's descriptor must be private and complete before its first beat**: base, start
   offset, element count, byte enables, `last`, latched at the access's start and selected by
   "this walk" (a tag), not by a per-cycle level.  Item 7 shows the base half working; item 8
   is the same defect one level down (the latch's own load event).
2. **Back-pressure**: `lsu_idu_full` must cover `rvv_lsu_seq_busy`, otherwise a vector access is
   selected for exactly one cycle and dropped (item 5).  Implemented and measured together with
   item 7; it must be committed as a pair with item 1, with a negative control for each.
3. **Store completion in three phases**: `STORE_DATA_TAKEN` (DC took the data), `STORE_ACCEPTED`
   (address/data/mask in the STB), `DRAINED` (ordering point).  `st_vld && st_ack` today
   conflates the first two.
4. **Response identity**: `deliv_cnt` -> instruction epoch + beat tag; the first walk already
   counted a third delivery (`deliv=3 idx=2`) after its own end.
5. **`ag_xx_no_op` / FENCE**: `!vsplit_on` is a window, not a count of what is in flight.

## Verified state of the tree

* HEAD passes the core smoke with every opt-in probe in `tb.v`: `RVV_R2_PASS` + `RVV_R3_PASS`
  (`43b5293`); the unit suite does not compile the tb and last measured 71 PASS / 0 FAIL.
* `rvv_mem_via_lsu = 1'b0`, and the RTL is byte-identical to `9ba7cfa`; the only differences in
  the tree are `tb.v`'s opt-in probes and `rvv/regress/*.md`.
* No experimental edit of this investigation is in the tree: every one was measured and then
  reverted, and each is documented with its numbers.

## How to reproduce any of it

```
python3 gen_rtl/rvv/regress/programs/sw.py on|off   # flips rvv_mem_via_lsu (aq_core.v)
bash gen_rtl/rvv/regress/b.sh                       # ~5 min, prints BUILD_OK <sw> <md5>
bash gen_rtl/rvv/regress/ab.sh \
     smart_run/vwork/rvv/bin/vtb_<sw>_<md5> <label> # the 18-case set, one line per case
```

`~/rvv_tmp` is gone (deleted 12-05).  The runners are tracked at `gen_rtl/rvv/regress/{b,ab}.sh`
(the git-ignored `smart_run/vwork/rvv/bin/` copies are the working staging), the switch tool at
`gen_rtl/rvv/regress/programs/sw.py`, and the case set's manifest, recipes and expected
signatures are pinned in `r2b_caseset.md`; staged binaries and case dirs live in the git-ignored
`smart_run/vwork/rvv/{bin,cases}`.

Probes are all opt-in and change-triggered (never `$time` windows -- those silently printed
nothing twice): 8, 10, 12-20, 22-28, 37-57.

## Status after Step 2bs: R2b is closed

`RVV_R2b_PASS` with `rvv_mem_via_lsu = 1`: `dst 2000 = 12 23 34 45`, `dst 2010 = 56 67 78 89`,
`sig 3000 = 5a5a`, `VS = Dirty`.  Two fixes, now in the tree (`75164d7`):

* the second consecutive access starts -- capture of the accept strobe in the sequencer, `ag_idle`
  from the AG, the request-buffer entry created at the presentation cycle and popped only by
  `vec_last_acked`, and the IDU-side `lsu_idu_full` covering `busy | pend`;
* the reply carries the access's own doubleword -- `lfb_dc_data_vld` also requires the served
  entry's saved address bit 3 to equal the DC's current `dc_xx_pa[3]`, gated to vector loads.

The tree is still `rvv_mem_via_lsu = 1'b0`: with the switch on, `RVV_R2_SMOKE` and `RVV_R3_SMOKE`
still fail (`out0 = 0`, `case 3 beat 0 = 0`).  Those two programs are the next work, and they are
the only reason the switch is not on.

Verified state:

* `run_core_smoke.sh` (switch 0): `RVV_R2_PASS` + `RVV_R3_PASS`, `/tmp/smoke_g4`.
* `run_unit.sh`: 45 passed, 0 failed, `/tmp/unit_g5` (the sequencer's own test now drives the
  capture/fire protocol, `93604f0`).
* `git diff --stat 9ba7cfa HEAD -- "*.v"` is no longer "tb only": the four RTL files of the two
  fixes are in the tree on purpose now that the acceptance program passes.

Next, in order: (1) the two smokes with the switch on; (2) the trap path -- the sequencer's
`rvv_lsu_seq_trap`/`vl_upval` are still not in the architectural exception path and the acceptance
program was seen to re-execute from the top before this fix; (3) store phases
(`DATA_TAKEN / ACCEPTED / DRAINED`), (4) `ag_xx_no_op` as an exact in-flight count for FENCE,
(5) the cross-RF-beat alignment buffer, (6) the scalar FP regression proof.

Status after Step 2bu (`r2b_beat_delivery.md`, same step number):

* The two extra smokes are **not** switch-on evidence: `RVV_R2`/`RVV_R3` read and write
  `RVV_MEM = x_rvv_mem`, the vector unit's old simulation memory.  At switch 1 they cannot pass and
  their failure says nothing about this work.  The gate keeps running them at switch 0, where they
  are green (`/tmp/smoke_g5`, `/tmp/smoke_g6`).
* The tree's own `RVV_R2b` program at switch 1 gets the vector store right in memory and then stops
  with **no scalar load ever issued**.  The stall is `iu_idu_bju_global_full` -- the branch unit
  waiting for a load's operand -- and not the LSU (`ctrl_ex1_internal_stall`, `DBG71`).
* The `ag_pipe_tlb_miss` that never falls in the tail is the *idle* level of a level that is 1 in
  every cycle without a lookup.  The DTLB is not on this failure's path.
* The data cache never accepts a scalar access after the vector store (`dc_vls` still 1 at the end)
  and its standing reply blocker is an STB entry that covers the load address only partially.

Next, in order: (1) decide whether the first scalar `lw` is held inside the cache or lost at the
AG/DC handoff (probe `dc_inst_vld`/`dc_xx_idle` + retire PC); (2) the store's three completion events,
because the STB entry that blocks that load is a store that was taken but never finished; (3) the
trap path; (4) `ag_xx_no_op` as an exact in-flight count for FENCE; (5) the cross-RF-beat alignment
buffer; (6) the scalar FP regression proof.

Status after Step 2bw (`r2b_beat_delivery.md`, same step number):

* The hang with the switch on was the `vec_acc_vld` term of `vector_beat_only`
  (`aq_lsu_ag.v:1740`) still being set in the cycle the IDU presents the *first scalar*
  access after a vector one.  `ag_dc_inst_vld_dp` was gated away while `ag_dc_inst_vld`
  (another gate) stayed up, so the access looked valid, was never created, and completed
  without the cache running it.  Fix: `vec_acc_scalar_now = ag_inst_vld && !vlsu_owns_ex1
  && !ag_req_buffer_vld` un-gates it (`patches/r2b_scalar_after_vector.patch`).
* With the switch on, the tree's own `RVV_R2b` now passes (`sig 3000 = 5a5a`, all four
  `lw`/`bne` pairs) and the acceptance program still passes (`dst 2010 = 56 67 78 89`).
* Switch 0: `RVV_R2_PASS` + `RVV_R3_PASS` (/tmp/smoke_g8), `run_unit.sh` 71 passed,
  0 failed (/tmp/unit_g9).

Still open, in order: (1) the trap path; (2) the store's `DATA_TAKEN/ACCEPTED/DRAINED` split --
the vector store still retires before its beats are created; (3) `stb_xx_idle` stuck after the
last entry drains, so `lsu_cp0_fence_ack` is not an exact in-flight count; (4) the cross-RF-beat
alignment buffer; (5) the scalar FP regression proof.

Re-measured after Step 2bw's fix (both on the passing run, `RVV_R2b_PASS`):

* `stb_xx_idle` is **not** stuck: it returns to 1 (330 cycles after the last entry drains, and again
  for the whole spin loop).  Step 2bv's reading of it was the deadlock's signature.
* The vector store's `done` follows both of its beats into the cache (creates at 16.635/16.715 us,
  `done` at 16.755 us), so `DATA_TAKEN` holds; the phases that are still unproven are ACCEPTED vs
  DRAINED and a flush or trap arriving mid-walk.
* FENCE: `ag_xx_no_op = !vsplit_on` still leaves two covered-by-neither windows (dispatched-but-not-
  walking, and after the entry pops), plus the sequencer's `pend` window that the LSU cannot see.
  Proposed: `ag_xx_no_op = !vsplit_on && !ag_req_buffer_vld && !vec_acc_vld` and gating
  `lsu_cp0_fence_ack` with `!(rvv_mem_via_lsu & (rvv_lsu_seq_busy | rvv_lsu_seq_pend))`.
  **Not in the tree**: no test here has a fence between a vector store and a later access, so the
  change cannot be shown to matter yet.

Still open, in order: (1) the trap path (`rvv_lsu_seq_trap`/`vl_upval` not in the architectural
exception path); (2) store ACCEPTED/DRAINED, and the mid-walk flush; (3) the FENCE proposal above,
with a test that can fail without it; (4) the cross-RF-beat alignment buffer; (5) the scalar FP
regression proof (`FLD/FSD/FLW/FSW` at switch 0 and 1).

Status after Step 2bx (fence test programs, `rvv/regress/programs/mk_fence*.py`):

* A plain `fence` between a vector store and the scalar read-back of the same line is harmless:
  the vl=4 program (`mk_fence2.py`) is `RVV_R2b_PASS` with `sig 3000 = 5a5a`.  The vl=8 variant
  fails because VLMAX is 4 with VLEN=128/e32, so it branches to its own `fail` -- my test's error.
* `lsu_cp0_fence_ack` is a *level* ("the LSU is quiet, a fence may be acknowledged"), not the
  fence's acknowledgement: it rises in every idle window, including between two scalar stores.
* A plain `fence` never starts the cp0 fence state machine at all: `fence_inst_vld` has
  `iui_special_fence` **commented out** (`aq_cp0_fence_inst.v:110`), and nothing else reaches the
  `else` branch of `FNC_FENC`, which is the only consumer of `lsu_cp0_fence_ack`.  So that ack,
  and the `ag_xx_no_op` term inside it, is unreachable logic -- the proposal in Step 2bw's
  addendum is withdrawn, not merely unverified.
* Re-scoped: `sync`/`synci` are the waiting instructions, and they wait on `lsu_cp0_sync_ack`
  (`lfb/icc/stb/vb idle & biu_lsu_no_op`), which has no AG, DC or RVV-sequencer term.  The same two
  windows apply there, and a test for them needs `fence_top_cur_state` plus
  `rvv_lsu_seq_busy/_pend`, not the `fence` instruction.
* A plain `fence` is therefore a **no-op** in this core, which matters for the RVWMO/RVA22 goal
  independently of vector memory: nothing but retire order and the store buffer orders a store
  against a later access today.
* Left for its own step: the vl=8 program's anomaly -- two accesses to address `0` at
  22.435/22.445 us, and a signature word of `0x0056` instead of the fail program's `0x0bad`
  after the taken branch.  Accesses that are not in the program need explaining before any of the
  ordering work can be trusted.

Still open, in order: (1) the trap path; (2) store ACCEPTED/DRAINED and the mid-walk flush;
(3) `sync` ordering (`lsu_cp0_sync_ack`) *and* a functioning `fence`; (4) the spurious address-0
accesses above; (5) the cross-RF-beat alignment buffer; (6) the scalar FP regression proof.

Status after Step 2by (the vl=8 anomaly, bounded by two controls):

* Not a taken branch: `programs/mk_branch.py` (scalar only, branch taken into a
  `lui`/`addi`/`sw` block) writes its signature correctly (`sig 5a5a`).
* Not RVV owning EX1: `owns=0` throughout the failing window (`DBG68`).
* Not spurious address-0 accesses: every one of those lines has `vld=0` and is the pipe's
  stale address register (the same reading error Step 2bv corrected).
* What it is: in the failing window the store at pc 0x0e4 runs at the right address (0x3000) with
  `t4 = 0x56` -- the value the last check left there -- so the `lui`/`addi` of the fail block
  never reached `t4`.  The shape needs both a preceding vector store and a taken branch: with the
  store but no taken branch (`mk_fence2.py`, vl=4) it passes, with a taken branch but no vector
  store (`mk_branch.py`) it passes.
* Next probe: `VDC.dc_st_data` at that store's create plus the IU's writeback valid/register
  for those two instructions -- that separates "the writebacks were dropped" from "the store data
  path captured t4 too early".

Still open, in order: (1) the trap path; (2) store ACCEPTED/DRAINED and the mid-walk flush;
(3) `sync` ordering (`lsu_cp0_sync_ack`) and a functioning `fence`; (4) the writeback anomaly
above; (5) the cross-RF-beat alignment buffer; (6) the scalar FP regression proof.

### Tools note: `smart_run/vwork/obj_dir/Vtb` is shared

`run_core_smoke.sh` builds into `$ROOT/smart_run/vwork`, the same directory `b.sh` uses, so a gate
run at switch 0 overwrites the switch-on binary.  Copying that path to a case directory after a gate
run silently gives you the wrong configuration -- measured during Step 2bx: the vl=8 program reported
`dst 2000 = 00 00 00 00` and looked like a second, unrelated defect.  Keep the switch-on binary
somewhere else (`~/rvv_tmp/vtb_on/Vtb`) and copy from there.

Status after Step 2ca (the vl=8 program was measuring the wrong thing):

* `vl` clamps at VLMAX, and with VLEN=128 and e32/m1 that is 4: the vl=8 programs
  stored four elements and then compared eight, so their fail branch was the
  program's own arithmetic.  Measured `cp0_idu_vl = 4`, `cp0_idu_vsew = 2`, and the
  sequencer walking exactly two beats.  The "second beat is lost" P0 is closed as a
  bad test; `mk_v8b.py` (e8/m1, vl = 16, two beats) passes with all sixteen bytes
  read back, so the beat ladder has no known defect.
* What survives from 2by/2bz is the lost instruction pair after a taken branch, now
  with two witnesses: `mk_fence_mark.py` (the block's first two instructions have no
  effect at all) and `mk_brskip.py` (the block's third instruction runs, and its
  store carries the register value the branch left behind).  Where the two go is
  still open.
* First working trace (trigger on the retiring PC, target in the payload): the first
  PC inside the branch target block is its *second* instruction, `iu_ifu_tar_pc_vld`
  is never asserted for this branch, and the retiring-PC trace is lossy (it misses the
  branch itself), so the next probe has to be a per-cycle dump and has to watch
  `ifu_iu_chgflw_*`/the RTU changeflow rather than the branch unit's target port.
  A per-cycle window then shows the redirect pulses on *none* of those ports: the
  front end is moved to the block's third instruction without `rtu_yy_xx_flush`, so
  the next probe belongs on the IDU's accepted-instruction PC and the instruction
  buffer, not on any changeflow port.
* Tooling: a probe whose signature contains a signal that is undriven in some cycles
  (store data, IFU target) never prints, because the `!=` trigger is unknown for
  ever -- three probes died that way.  Trigger on an always-driven signal and put the
  interesting ones in the payload.  `DBG79` is removed for that reason.

Still open, in order: (1) this lost instruction pair after a taken branch;
(2) `vsetvli rd != x0` stalls, so a program cannot even read `vl` back;
(3) the trap path (`rvv_lsu_seq_trap`/`vl_upval` still feed nothing architectural);
(4) store ACCEPTED/DRAINED and the mid-walk flush; (5) `sync` ordering
(`lsu_cp0_sync_ack`) and a functioning `fence`; (6) the cross-RF-beat alignment
buffer for unaligned vector accesses; (7) the scalar FP regression proof.

Status after Step 2cb (the lost pair is a wrong branch target, and it needs a vector store):

* The two instructions are never fetched: the IFU's instruction stream across the branch
  goes straight from the pass path to the block's third word (`+RVV_DBG83`).
* The target is `pc + immediate + k*4`, k = 1 or 2: `iu_ifu_tar_pc` = 0x84 for a branch
  whose target is 0x7c, and 0xf4 for one whose target is 0xf0.  Measured
  architecturally with a sixteen-`addi` landing pad: no vector memory or a vector load
  alone skips nothing, a vector load+store skips one, and the scalar control lands
  correctly.
* Cause: `bju_ag_cur_pc = bju_pcgen_pc` (live) when the redirect pulse comes out, one or
  two cycles after the branch completed, so the adder's base has already moved on.  A
  vector store stretches EX1, which is what widens that window.
* Two fix candidates were built and both changed nothing, so both are reverted: latching
  `bju_next_pc` at every EX1 cycle, and latching it once (frozen) on the branch's first
  EX1 cycle.  Drift 0x000f, marker 0bad, the two 0x0010 controls, the scalar 0x0056 and
  `RVV_R2b_PASS` are all identical before and after.
* The "it is the RTU changeflow" reading was falsified the same turn: `+RVV_DBG85` shows
  `rtu_ifu_chgflw_vld` **never asserts** in these programs, so the landing is the IFU's
  own path (`pcgen_delay_chgflw_*`), fed either by `iu_ifu_tar_pc_vld` or by the
  predictor, with `rtu_yy_xx_flush` only killing the fetched wrong-path instructions.
* The decisive trace (`+RVV_DBG86`): the fetch PC *does* reach the correct target
  (`pcgen_ifpc = 0x00f0` for a branch at 0xe8 whose target is 0xf0) and it is the
  **predictor** that put it there (`pred_pcgen_chgflw_vld = 1`,
  `iu_ifu_tar_pc_vld = 0`, `pcgen_pred_flush_vld = 0`).  The fetch pointer then moves on
  to 0xf4 and the instruction at 0xf0 is never delivered.  So the target arithmetic was
  never the fault, which is exactly why all three target-side patches did nothing.
* `+RVV_DBG87` names the mechanism: the predictor redirects the fetch to the correct
  target at cycle n=721 (and the wrong-path `jal` parcels are still entering the I-Buf),
  the IDU's own redirect arrives only at n=725 and *that* is what cancels the I-Buf
  (`pcgen_ibuf_chgflw_vld = rtu_ifu_chgflw_vld || iu_ifu_tar_pc_vld`, the one changeflow
  term without the predictor), delivery stops at n=726, and the pad resumes from its
  second word.  So the cancel throws away what was fetched at the target and the refetch
  continues past it: one instruction lost with one in flight, two with two.
* `+RVV_DBG88` names the wrong value in one line, at the redirect that costs the
  instruction: `tar=00f4 npred=00f4 agt=00f4 inc=00f0 pcg=00ec pred=00 tkn=1 ne=1 ev=0
  ep=0 ex1=1`.  It is a real mispredict (predicted not-taken, taken), the no-entry EX1
  path, and the value is the AG adder output computed from `bju_pcgen_pc = 0xec` while
  the branch is at 0xe8.  `inc=0x00f0` from the same stale base equals the correct
  target, which pins the error to the adder's base PC and to nothing else.
* Fix direction: feed the branch-target adder the branch's own PC (latched while the
  counter still names it, or taken from the DP side where the instruction's PC is
  pipelined) instead of the live `bju_pcgen_pc`.  The two patches that latched
  `bju_next_pc` could not work because that value is already wrong at every cycle they
  could see; the capture point has to be located with `idu_iu_ex1_bju_br_sel` plus
  `bju_pcgen_pc` over the branch's EX1 occupancy.
* A third candidate (capture at `rtu_iu_ex1_cmplt` for conditional branches, hold until
  the redirect) also changed nothing: 0x000f / 0bad / 0x0056 / `RVV_R2b_PASS` unchanged,
  reverted.  So the latch never presents, and the next build carries the probe *with* the
  patch -- `rtu_iu_ex1_cmplt`, `bju_cond_sel_ex1`, `bju_tar_pc_vld` and the latch, per
  cycle across the branch -- because the capture cycle has to be measured, not inferred.
  If no cycle exists in which the counter still names the branch at completion, the base
  must come from the DP side (`iu_rtu_ex1_cur_pc` / `rtu_iu_ex2_cur_pc`).
* Verification set (unchanged): landing pad 0x0010,

### Status after Step 2ce

- `mk_drift.py` (branch preceded by a vector store, no dependency) is **fixed** and stays green:
  landing area `0x0010`, with `0x000f` on the unpatched build of the same tree.  The cause was
  the AG adder's base, not the value muxed into `iu_ifu_tar_pc`: `bju_pcgen_pc` had already
  advanced by the time the branch was judged.  See `r2b_beat_delivery.md`, Step 2ce.
- Same fix, no other movement: 17 further cases unchanged, `r2` still `RVV_R2b_PASS`.
- `mk_brskip.py` still loses the first instruction of its taken block.  Its branch depends on a
  load, so it runs the `bju_depend_lsu_cmplt` path rather than `bju_ex1_inst_no_depd`.  Next.
- Open, in order: `mk_brskip.py` (dependent branch) -> `vsetvli rd!=x0` hang -> trap path
  (`rvv_lsu_seq_trap` / `vl_upval` not wired to architectural exceptions, `mtval`/`vstart`) ->
  `STORE_ACCEPTED`/`DRAINED` and mid-walk flush -> `sync` ordering and a usable `fence` ->
  cross-RF-beat unaligned alignment buffer -> Scalar FP load/store regression proof.
- Two audit items that are now cheaper: (a) the `bju_pcgen_pc` skew also feeds
  `iu_cp0_ex1_cur_pc` / `iu_lsu_ex1_cur_pc`, so any exception raised in that window reports
  PC+len; when the trap path is wired up, verify `mtval`/`EPC` against this step's tables.
  (b) `ab.sh` gives hash-tagged A/B for every case; use it instead of ad-hoc copies.

### Status after Step 2cj

- `dr_2` green with the 2ce fix committed (`8049fda`); 17 other cases unchanged.
- `brskip` root cause localised, not yet fixed: the redirect lands at 0x084 instead of the block
  start 0x07c because `bju_not_pred_pc_flop` is saved in the cycle `idu_iu_ex1_bju_sel` finally
  names the branch, by which time `bju_pcgen_pc` is 0x70 instead of 0x68 (2ch, 2ci).  Two counter
  advances behind, so neither the 2ce one-deep history nor a mux change reaches it.
- Preferred repair shape: stop `bju_pcgen_pc` advancing past an instruction the BJU has not
  finished with, rather than compensating at each sampling point (2ci option (b)).  That also
  covers the `iu_cp0_ex1_cur_pc` / `iu_lsu_ex1_cur_pc` skew that would put PC+len in
  `mtval`/`EPC`.
- Blocker for calling any such fix verified: **no passing case exercises the entry path** (2cj).
  `PC90E` shows `dr_cd_ld` never raises `bju_entry_vld`.  Add an entry-path program first
  (`mk_brskip` sibling, one with the BHT direction right, one with a longer wait), then patch.
- Still open afterwards, in order: `vsetvli rd!=x0` hang -> trap path
  (`rvv_lsu_seq_trap` / `vl_upval`, `mtval`/`vstart`) -> `STORE_ACCEPTED`/`DRAINED` and mid-walk
  flush -> `sync` ordering and a usable `fence` -> cross-RF-beat unaligned alignment buffer ->
  Scalar FP load/store regression proof.

### Status after Step 2cn

Supersedes the branch-target reading in `Status after Step 2cj`.  Two separate bugs are in play:

- **Redirect base (fixed, `8049fda`).** `bju_ag_cur_pc` took the live counter, which had already
  advanced past the branch, so the target was PC+len.  `dr_2` 0x000f -> 0x0010; 17 other cases
  unchanged; `r2` still `RVV_R2b_PASS`.  Evidence: 2ce.
- **Lost block head (open).** A taken branch's target loses its first **two** instructions.
  Minimal case `mk_brdly.py 2 1 0` -> signature word `0x000c` (bits 1 and 2 of the head
  accumulator missing), retire stream `0x54 0x58 | 0x68 0x6c ...` for branch 0x58 -> 0x60.
  Measured properties: needs the vector traffic before the branch (`vec=0` -> `000f`); independent
  of the distance from the dependent load to the branch (gap 0/2/4 all `000c`); independent of the
  redirect-base fix; and only the **first** fetch of the block after the redirect is affected
  (`twice=1` -> `001b` = 12 + 15).  Evidence: 2cm, 2cn.

So the next work is on the fetch path, not the branch unit and not the entry save: instrument
`pcgen_ifpc`, `pcgen_ibuf_chgflw_vld`, `ipack_ibuf_inst_vld` and `ibuf_create*` across the
redirect in `mk_brdly.py 2 1 0`, and check whether the two head instructions are fetched and then
dropped, or never fetched.  `brent5`'s clean single entry (2cl) is the one observation that does
not fit and should be accounted for by the same probe.

The `brskip` narrative in 2ch/2ci stands as measurement but is no longer the leading explanation:
`npf=0084` is only consulted when `bju_entry_vld`, and `bdly2/3/4` produce the same two-instruction
loss with no entry set.

Open after that, in order: `vsetvli rd!=x0` hang -> trap path (`rvv_lsu_seq_trap` / `vl_upval`,
`mtval`/`vstart`) -> `STORE_ACCEPTED`/`DRAINED` and mid-walk flush -> `sync` ordering and a usable
`fence` -> cross-RF-beat unaligned alignment buffer -> Scalar FP load/store regression proof.

### Status after Step 2cp

The branch-target line is now explained end to end; what remains is one RTL change and its proof.

- **Fixed and verified (`8049fda`).** `bju_ag_cur_pc` took the live counter instead of the branch's
  own PC.  `dr_2` 0x000f -> 0x0010, 17 other cases unchanged, `r2` `RVV_R2b_PASS`.  It is a
  one-instruction compensation, so it covers only the depth it was measured at (2ce).
- **Root cause, measured (2co, 2cp).** For a taken branch behind a vector store, the IDU's EX1
  controls lag the counter by however long the stall lasted: in `bdly_v` the branch is at 0x054, the
  counter is 0x054 while `rtu_iu_ex1_cmplt` is already high, and it is identified and judged only
  at counter 0x05c -- so the AG emits 0x070 instead of 0x068.  Three measurements agree (head
  accumulator `0x000c`, retire stream `0x54 0x58 | 0x68`, `iu_ifu_tar_pc = 0x070`).  Not the entry
  path (`evld=0`), not the fetch, not a fixed pipeline depth: `rtu_iu_ex1_cmplt` and
  `idu_iu_ex1_bju_sel` do not describe the same instruction.
- **Next, one change:** gate the `bju_pcgen_pc` update on the same hold that keeps the IDU's EX1
  controls in place (2cp candidate 1), or derive that hold from `idu_iu_ex1_bju_sel` (candidate 2).
  Acceptance: `bdly_v` -> `0x000f`, `dr_2` -> `0x0010`, the 17 other cases unchanged, `r2`
  `RVV_R2b_PASS`; and `+RVV_R2_SMOKE` / `+RVV_R3_SMOKE` no worse than the identical failure they
  show on both current binaries.
- Same counter feeds `iu_cp0_ex1_cur_pc` / `iu_lsu_ex1_cur_pc`, so this fix also removes the
  PC+len-in-`mtval`/`EPC` hazard before the trap path is wired up.
- Build hygiene, learned the hard way this session: `sw.py` state decides whether the vector
  programs progress at all; an edit may not bump the mtime verilator compares, so `touch` it; after
  that, `rm -rf smart_run/vwork/obj_dir` if a build still looks stale; and confirm a probe is in the
  binary with `strings obj_dir/Vtb | grep <probe>` before trusting a silent run.

Open after this: `vsetvli rd!=x0` hang -> trap path (`rvv_lsu_seq_trap` / `vl_upval`, `mtval`,
`vstart`) -> `STORE_ACCEPTED`/`DRAINED` and mid-walk flush -> `sync` ordering and a usable `fence`
-> cross-RF-beat unaligned alignment buffer -> Scalar FP load/store regression proof.

### Status after Step 2ct

The branch-target line is closed as a *diagnosis*; its repair is not in the branch unit.

- **In and verified (`8049fda`).** `bju_ag_cur_pc` takes the counter's previous value for a
  conditional mispredict.  `dr_2` 0x000f -> 0x0010, 18-case set unchanged, `r2` `RVV_R2b_PASS`.
  It compensates one instruction of skew, which is what `dr_2` has.
- **Root cause (2co, 2cp).** Behind a vector store the IDU's EX1 view is held back by the stall while
  the branch unit's PC counter keeps advancing, so the AG takes PC+len(+imm).  The skew is however
  long the stall was, which is why it is one instruction in `dr_2` and two in `bdly_v`.
- **Three gates rejected with numbers**: `!bju_depend_lsu` (2cq) moves nothing;
  `idu_iu_ex1_inst_vld && pipedown_vld` (2cr) breaks `gap`/`fgap`/`fence`/`branch`;
  `!idu_iu_ex1_stall` (2ct) breaks ten cases including `dr_2`.  All reverted.
- **Why they had to fail (2ct).** In the 16-deep window the counter stands on the branch while
  `idu_iu_ex1_bju_sel` is still 0, and it rises only once the counter is two instructions past.  No
  register in the IU holds that branch's PC at judge time, and the IDU has no per-instruction PC
  output, so there is nothing for a gate to hold on to.

Next target, therefore, is the stall itself rather than the PC: **stop blocking decode behind the
vector store**.  That is the same boundary as the store `ACCEPTED` / `DRAINED` split already on the
audit list, so the two items should be worked together: the sequencer must treat "DC took the store
data" and "the store is safe in the STB" as separate events, and the second must not hold EX1 long
enough for the front-end PC to run two instructions ahead.

Acceptance for whatever comes next is unchanged: `bdly_v` -> `000f`, `dr_2` -> `0010`, the 18-case
set unmoved (`br2` 0056, `v8b` 5a5a, `gap` 5a5a, `fgap` 0056, `fence` 0056, `branch` 5a5a, `r2`
0222), and `+RVV_R2_SMOKE` / `+RVV_R3_SMOKE` no worse than the identical failure both binaries show.

Then, still open: `vsetvli rd!=x0` hang -> trap path (`rvv_lsu_seq_trap` / `vl_upval`, `mtval`,
`vstart`; note the PC-counter skew above would also have put PC+len in `mtval`, so check it against
2co's tables once traps are wired) -> `sync` ordering and a usable `fence` -> cross-RF-beat unaligned
alignment buffer -> Scalar FP load/store regression proof.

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
| F1 | `aq_core.v` | restore scalar FP forwarding/stall ownership at the LSU interface -- **done, 2dq, verified in r2b_beat_delivery.md** |
| F2 | `aq_vidu_vid_dp_fp.v` | export explicit FP-store operand valid/data/ready -- **done, 2dr, verified in r2b_beat_delivery.md** |
| F3 | new `aq_fp_lsu_adapter.v` | single-outstanding FP store data buffer -- **done, 2ds, verified in r2b_beat_delivery.md** |
| F4 | `aq_lsu_dc.v` | accept store data by transaction owner -- **done, 2dt, verified in r2b_beat_delivery.md** |
| F5 | FP writeback arbiter | migrate the FLD/FLW response, keep the WBT contract -- **done, 2du, verified in r2b_beat_delivery.md** |
| F6 | RF backend | allow legacy FPR / future Unified Math RF to swap behind one interface -- **done, 2dv, verified in r2b_beat_delivery.md** |
| F7 | legacy VLSU | delete the VTB/SSEG resources no longer used -- **done, 2dw, verified in r2b_beat_delivery.md** |
| F8 | `aq_core.v` + `aq_rvv_decd.v` | the whole-register forms walk their full register count: the sequencer takes the form's own bound ((nf+1) x VLEN/8 at its EEW), and EEW != SEW traps at decode -- **datapath done 2dx; semantics open (the store SEW=8 lock, the vstart zero; r2b_beat_delivery.md 2dy) -- closed by M0/M1** |

F0/F1 are the cheap ones and F0 is now done.  Regression list to grow alongside (all under both
`rvv_mem_via_lsu` settings): `fld`->`fsd`, `flw`->`fsw` (32-bit moves and NaN-boxing), `fmv.d.x`->
`fsd`, `fadd.d`->`fsd`, `fmadd.d`->`fsd`, `fld`->`fadd.d`, `fld f0`->`fsd f0` (f0 is not a zero
register), two writes to one FPR then `fsd`, `vse`->`fld`->`fsd`->`vle` (scalar/vector ownership),
FP store page fault, flush during `FLD`, and FS=Off taking an illegal instruction.

## After F0: the FP item is closed, and the mix item with it

* 2df (15e8520, a459bd5): `flwfsw`, `fmvdx`, `fadd`, `f0case`, `twowrites`, `fmadd`, `fmadd2` and
  `fsw32` all read the same signature with `rvv_mem_via_lsu` off (`4d81d26a`) and on (`73224788`).
  This closes the "scalar FP load/store must not regress" item of the P0 list.
* 2dg: illegal-instruction behaviour cannot be observed in this harness.  An FS=Off FP instruction, a
  reserved rounding mode, an unimplemented CSR and even the all-zero instruction all leave the
  signature untouched, while legal FP and integer work both reach the fall-through store.  Trap work
  needs a tb probe or a handler-visible harness first.  `fp_fs_illegal` -> `decd_fp_illegal` ->
  `x_decd_illegal` -> `IDU_ILLEGAL` is verified statically instead.  (Retracted in 2di: the
  skeleton's own mtvec write was mis-encoded -- `0x30529073` is `csrw mtvec, t0`, not
  `csrw mtvec, t3` -- so the handler was never installed and no fault could ever reach it.)
* 2dh (c424ebb): the scalar/vector mix works on the shared LSU - `vle8`/`vse8` copies at 0x1000 and at
  0x2400, `vse8` followed by an integer load (0x15), the same through `vadd.vi` (0x16), and
  `vse8` -> `fld` -> `fsd` -> `vle8` -> `vse8` leaving 0x15151515 in both signature words.  With the
  switch off the first vector memory instruction never retires, which matches `vl_d0`.
* 2di (84ce9f6): the trap harness works and 2dg's negative result is retracted.  The rewritten
  `skeleton()` installs the handler with encoder-built CSR instructions, records
  mcause/mepc/mtval, returns with `mepc+4` and `mret`, and marks completion in 0x300C; the tb
  prints 0x3000-0x300F.  Trap delivery is precise in both switch states (bit-identical sigs,
  `e49a4ab9` off / `c0b25e81` on): `ecall` (mcause 11 at the exact mepc), FS=Off `fld` and `fsd`
  each trapping alone with `mtval` the faulting word, the reserved rounding mode, single and
  nop-separated illegal instructions.  Banked for the precise-exception/restart item: the
  corrected `fstap` is its measurement anchor -- three consecutive precise traps, every `mret`
  landing exactly (2di's "landing-site derailment" was the generator's own `csrw` building CSRRS,
  `mepc|(mepc+4)`, not the RTL; retracted in 2dk) -- and `csrr` of unimplemented CSR 0xfff does
  not trap (strictness deviation, logged not fixed).  Also settled: the eighteen-case table is a
  switch-on measurement and reproduces 18/18 on the switch-on build of this step.

### Event names (fixed in 2dk)

"Completion" has meant three different events in this file's history.  From 2dk they are named
independently and no doc overloads one word for two of them again:

* `ex1_release` -- the op leaves EX1; for a vector op this is the AG handover pulse (2dj's tick,
  the same event that releases the dp slot), for a scalar op the EX1 finish.
* `pc_advance` -- the front end moves past the op: the redirect consumed, or sequential fetch.
* `mem_complete` -- the op's memory transaction is fully done in the LSU: store ordered, load
  data back.
* `mem_fault` -- the LSU raises a fault on the op's transaction (TLB, permission, alignment).
* `architectural_retire` -- the op's architectural state change is committed and unrecoverable.

The 2dj pulse is `ex1_release` (≈ `pc_advance`), explicitly **not** `architectural_retire`: a
vector op's memory effects are still in flight at handover, and a fault on them arrives after
`ex1_release`.  Items 1 and 2 below build the contracts that make these events separately
observable; the naming is prerequisite, not cosmetics.

Next, in order:

1. **P0-3 -- store-transaction lifecycle and load-response identity, together**
   (`aq_rvv_lsu_seq.v`, `aq_lsu_dc.v`, `aq_lsu_top.v`):
   * Store half: split `st_ack` into `store_data_taken` / `store_accepted` / `store_ordered` --
     no new STB, no new MSHR.  Export true acceptance from the existing DC/STB: entry created,
     address/data/byte-enable complete, sync permission exceptions handled, replay does not
     duplicate, FENCE does not drop in-flight AG/DC transactions.  Today `S_HOLD` advances on
     `st_vld && st_ack` and `st_ack` is `dc_vlsu_wdata_take` (`vlsu_create_wdata_en`) -- a
     data-taken handshake, not STB-entry acceptance; a port accepting data is not the transaction
     completing.  The 2dj completion is `ex1_release` and must stay exactly that.
   * Load half: replace the `deliv_cnt`/`lsu_data_vld`-edge attribution with explicit response
     identity -- owner/epoch/beat-tag/data/byte-enable/fault, single outstanding in v1
     (correctness first, not parallelism).  Every response is a `mem_complete` or a `mem_fault`
     for one named transaction, never an edge count.
   * Acceptance: the fence family is the A/B vehicle -- `fence`/`fgap`/`fmark` now run their
     read-back checks to completion and fail them through their own fail paths (`0x3000 = 0bad`,
     the `fmark` marker landing) because the scalar load behind `fence` still sees the store in
     flight; the split is done when those read-backs pass without moving any other case.
   **Landed at 2dl (`r2b_beat_delivery.md`): both gates, `bdly_v`, the eleven traps and the
   off-state R2/R3 all unmoved on `0b1d73ac`/`53fbc033`; the acceptance clause is met by the
   in-range read-backs -- the pinned fence programs' checks 5-8 read past the vl=4 store's end
   and fail by construction, so the "store-ordered hole" this item was cut around is retracted
   and `store_ordered` was not added (nothing left to probe).**
2. **P1 -- precise exception and restart**: `rvv_lsu_seq_trap` is declared and driven in
   `aq_core.v` and consumed nowhere; wire it to the restart path with fault address and `vstart`.
   The corrected `fstap` (2dk) is the anchor -- three consecutive precise traps, exact landings;
   2di's "mret-landing-site derailment" is retracted (generator bug) and gates nothing.  The
   `vsetvli rd != x0` trap (`mtval`/`vstart`) and FENCE ordering land here.  First a directed
   test for `bju_pcgen_pc_q` (aq_iu_bju.v): branch redirect delayed 0/1/2/4/8 cycles, covering
   RVC, AUIPC, JAL/JALR and exception EPC -- pin that the latched PC is the redirect target,
   never a stale fetch PC.  Short term a true conditional PC latch is acceptable; long term PC
   rides as instruction payload (the architecture goal kept from 2dj: `iu_rtu_ex1_cur_pc`/EPC,
   the AUIPC adder, jal/jalr link values, the depend-LSU entry branch).
   P0-3 measurement for this item: R2/R3 on sw1 are unmoved by the load-response identity
   (`out0 = 0`, `beat 0 = 0` on `53fbc033`, identical to `dbe0a1e5`) -- the `deliv_cnt`
   mis-attribution was not what breaks them; off-state R2/R3 stay green on `0b1d73ac`.
3. **P1 -- Shared LSU as the default build**: fix the unaligned RF/memory beats for real-memory
   R2/R3 variants (the cross-RF-beat alignment buffer), then flip the default and keep both modes
   as build configuration rather than hand-edited RTL.
4. **P2 -- the FP list F1-F7**: F1 is the scalar FP forwarding in `aq_core.v` -- restored under
   the 2da ownership key by 2dq, no longer zeroed on the default build; the FP store page fault
   and flush-during-`FLD` regressions belong to this list.

Acceptance for every step: both gates green, the eighteen-case set unmoved under the switch-on
build (the recorded table is a switch-on measurement; switch-off builds reproduce the integer cases
and stall the vector ones, per 2dh/2di), and the trap harness's eleven kinds bit-identical in both
switch states (the 2dk-corrected table in `r2b_caseset.md`).

### 2dj. The P0-2 cut: one completion per vector op, at handover

The payload-PC base is unbuildable inside P0-2: `ifu_iu_ex1_pc_pred` is `ras_pred_pc`
(aq_ifu_pred.v:813), a latch of `pred_ras_tar` (:701-705) -- RAS only. No EX1-aligned fetch PC
exists anywhere in the IFU; carrying one means re-plumbing the fetch pipeline, which is the P1
architecture item (with `iu_rtu_ex1_cur_pc`/EPC, the AUIPC adder, jal/jalr link values, and the
depend-LSU entry branch -- all counter-derived, all stale-prone behind walks).

The cut that needs no payload PC: the vector op's RTU/pcgen completion is its **AG handover --
the same event that releases the dp slot** -- which is the scalar-LSU idiom (dp release at the
presentation; data drains in the background). Measured pieces:

- The pcgen counter advances on `rtu_iu_ex1_cmplt && !rtu_iu_ex1_inst_split` (aq_iu_bju.v:709),
  where `rtu_iu_ex1_cmplt = ctrl_ex1_cmplt_for_pcgen` = alu|mul|bju|div|**lsu_for_pcgen**|**vec**
  |cp0 (aq_rtu_ctrl.v:151-158). Every +4 in the probe ledgers was a pulse on that OR.
- A switch-ON mem op pulses it three times: the AG entry pulse (`ag_pipe_cmplt_normal`,
  dt_fsm_idle-gated, fires at presentation when the dt pipe is idle), the bridge walk-done vec
  term (`rvv_mem_done` -> `inst_done` -> `vpu_rtu_ex1_cmplt`, aq_core.v:2945/:2816), and the AG
  pop pulse (buffer_vld + dt_fsm_idle after the walk). dr_2's vse8 exposed the entry pulse's
  hole: at its handover (19695000) `dt_fsm_idle` was 0 (the pipe still draining the vle8 pop),
  so the natural pulse missed and the op's first tick was the post-beq walk-done.
- The handover event itself is reliable and already exported: `lsu_rtu_ex1_cmplt_dp =
  ag_pipe_cmplt_dp = (ag_dp_sel||ag_req_buffer_vld) && !expt_ff && !vsplit_busy` (aq_lsu_ag.v:
  1097/:1356/:2009). At a vector presentation the buffer is empty -- the walk's entry is created
  at `ag_vsplit_start` (create path 3, :870, `!ag_req_buffer_vld`-guarded, no in-place replace)
  -- and vsplit is not yet busy, so it fires exactly there, single-shot. The vse8's dp release
  at 19695000 is that pulse (the li issued off it at 19705000).

**Part 1 -- AG (aq_lsu_ag.v:2008):** the for_pcgen output becomes
`ag_pipe_cmplt_normal && !(vec_acc_vld && !vec_acc_scalar_now)  ||  ag_pipe_cmplt_dp &&
vlsu_owns_ex1 && !ag_req_buffer_vld`. The window term (`vec_acc_vld` spans handover+1 through
the pop; `vec_acc_scalar_now` :1754 is the stale-flag escape) kills the gap/pop pulses; the
second term is the handover tick, anchored on the dp release. The `!ag_req_buffer_vld` guard
keeps it single-shot through a parked presentation (create path 1, `ag_inst_vld && ag_stall`).
Fast cmplt (`ag_pipe_cmplt_req`), the expt paths, and the dp output are untouched.

**Part 1b -- bridge (aq_core.v:2945):** the bridge's `inst_done` drops the walk-done's LSU arm:
`rvv_unit_inst_done || (rvv_mem_via_lsu ? 1'b0 : rvv_mem_done)`. Switch-OFF keeps its native
completion verbatim (:2816 mux untouched). Everything else keeps walk-done semantics and is
untouched: the vec scoreboard's `complete_valid` (:2505 -- vector-vector serialization, the v0
dependency), `rvv_normal_complete` -> `rvv_vstart_clear` (:2538/:2278), `vec_dirty`, `busy`,
`trap_valid` (the dangling `rvv_lsu_seq_trap` stays P1's item 3).

**Part 2 -- rtu_dp (aq_rtu_dp.v:357):** `case` -> `casez`, vec arm first with pattern
`7'b??????1` (bit0 = the vec pulse, which can coincide with the cp0 dp level a fence holds
high, aq_cp0_iui.v:846 -- bdly_v's vadd +2 was this arm falling to default, len=x->0). VPU-native
ops keep their tick on the vec bus; this makes its len/split deterministic (len=1, split=0).
Ties to the onehot TODO at :335.

**Part 3 -- bju base (aq_iu_bju.v:482):** 8049fda's unconditional `pc_q` is right only for the
late (EX2-stall) redirect; same-cycle it is one tick stale for back-to-back issue (it then holds
the *previous* instruction's PC -- dr_2 passed 12-04 and today only via the pre-pivot +8 skew
putting the beq's own PC there). The discriminator is already in the bju: `rtu_iu_ex1_cmplt`
(:148) -- the same tick that folds the counter. Same-cycle (cmplt high: the beq at 19715000,
sel/cmplt/tarvld all high, measured) the tick has not folded, so `pc` holds the branch's own PC;
late (cmplt low -- the branch held in EX1 blocks every other completion, single-issue) the tick
has folded and `pc_q` holds it. Mux: `(cond_sel_ex1 && !entry_vld && tar_pc_vld) ?
(rtu_iu_ex1_cmplt ? bju_pcgen_pc : bju_pcgen_pc_q) : bju_pcgen_pc`.

Arithmetic under the cut, dr_2: ticks vsetvli, vle8-handover, vse8-handover, li -- in order,
+4 each -- so at the beq's cycle `pc`=0xe8 (its own PC) and `pc_q`=0xe4; same-cycle -> base
0xe8 -> target 0xf0 -> t4=16 -> `0bad 0000 0010`. bdly_v: all three vector ops tick +4 clean
(vle8/vse8 at handover, vadd on the vec bus with part 2's len), counter at the bne = 0x54 ->
0x68 -> `000f`. 8049fda's late case keeps working: a branch held in EX1 cannot see another
tick, so `pc_q` is exact there.

Superseded by this section: the 2ct option-1 static model (S_HOLD release timing, falsified by
probe) and the earlier P0-2 shape "suppress entry+pop, keep walk-done, payload-PC base". The
AG-adder survey (jalr/AUIPC target use) moves to P1 with the payload-PC work.

Verify with b.sh on both switch states: bdly_v `000f`, dr_2 `0010`, r2 keeps `RVV_R2b_PASS`,
the 18-case table unmoved, traps 11 kinds bit-identical, R2/R3 gates green; investigate any
shifted case for accidentally-masked counter consumers before accepting.

**Measured (switch-on `dbe0a1e5`, switch-off `bafc6ab8`, both from this tree):** bdly_v is
`5a5a 0000 000f`, dr_2 stays `0bad 0000 0010`, r2 keeps `5a5a 0000 0222 0000 0012` with
`RVV_R2b_PASS`, and the eleven trap kinds read bit-identical to the 2di table in both switch
states.  Twelve of the eighteen cases are bit-identical to `c0b25e81`; six moved and every one
is a fix.  `brskip` -> `0bad 0000 0056`: the fail block's `0x56` marker at 0x3004 lands, closing
the 2bs/2ca "first instruction(s) at a jump target are lost" family -- the taken bne behind
vector traffic lands exactly on its target.  `dr_st` -> `0bad 0000 0010`: was an all-zero
derailment, now the store-drift variant's exact answer (pad 16, same as dr_2).  `fence`/`vl_d0`
(same bytes) and `fgap` -> `0bad`, `fmark` -> `0bad 0000 ffaa ffff`: the old `0056` was a taken
check-bne (the read-back behind `fence` mismatches) landing on a drifted base inside the pass
sequence and storing a stale check constant, and the old `fmark` lost the marker store at the
fail label; the new runs land exactly, store their own fail value, land the `fmark` marker
(`0xffffffaa` at 0x3004), and keep failing the read-back -- the store-ordered hole itself, item
1's remaining half, untouched by design.  (Retracted at 2dl: checks 5-8 of these programs read
past the vl=4 store's end -- a generator flaw, not a store-ordered hole; the in-range read-backs
pass on this same binary.)  Switch-off: seventeen of eighteen bit-identical to
`e49a4ab9` (the four recorded integer cases reproduce), the R2 and R3 gates green, and the one
mover is the same fix: r2's word0 `0111 -> 0bad` -- the compare-bne taken because the vector
work stalls now lands on its fail block instead of the pass-path park one word short (`0x222`
still present, no `0012`, no `RVV_R2b_PASS`: the switch-off stall property is unchanged).  R2/R3
on the switch-on build fail identically on `c0b25e81` and `dbe0a1e5` (`out0 = 0`, `beat 0 = 0`)
-- the condition recorded under the 2bs status note and item 2's work, unchanged by this step.
Also fixed here: b.sh's switch detection is line-scoped (`assign rvv_mem_via_lsu = 1'b1`); the
old whole-file "LOCAL EXPERIMENT" grep matched the stray marker at aq_core.v:976 and mislabeled
the first switch-off build made after that comment landed (`bafc6ab8` was built and verified
with the switch line at `1'b0`).

### 2dk. The trap harness's own `csrw` built CSRRS -- the 2di readback was OR-ed, the "landing-site derailment" is retracted

The 2dj review found the encoder bug one field over from 2dg's: `mk_fpseq.py`'s `csrw()` built
funct3 2, so every skeleton "csrw" was a read-OR-write.  Three writes were affected, one fatally:

* `mstatus` (preamble): only ever set bits, so it worked -- but 2di's readbacks `0x7f00`/`0x1f00`
  were `old | written`, not the written word.
* `mtvec` (preamble): mtvec resets to 0, OR equals write; unaffected in effect.
* `mepc` (handler return): computed `mepc | (mepc+4)`, which is `mepc+4` only while bit 2 of
  `mepc` is clear.  The single-trap kinds trap at `0x68` and `zero2gap` at `0x70` -- both landed
  by luck.  `fstap`/`zerobad`'s second trap sits at `0x6c`: `0x6c | 0x70 = 0x7c`, and the `mret`
  jumped to `0x7c` -- the end-marker store with the stale `t3` -- skipping the `fsd` trap and the
  marker `lui`/`addi`.  2di's finding 1 is retracted: no landing-site derailment exists in the
  RTL; MRET and the IFU trap redirect are exonerated.

funct3 is 1 now, and an encoder self-test pins the three words on every generation
(`csrw(0x305,28) == 0x305e1073`, `csrw(0x341,5) == 0x34129073`, `csrr(5,0x341) == 0x341022f3`).
Regeneration moved exactly three words per kind (mstatus, mtvec, handler `mepc`), one hex digit
each, verified byte-level across all eleven kinds.  The FP and mix families emit no CSR
instructions (`skeleton()` is the only emitter, dispatch :422) and the eighteen-case recipes do
not use `mk_fpseq.py` at all, so nothing outside the eleven kinds moved.  No RTL change: re-run
on the committed binaries without rebuilding (`dbe0a1e5` on / `bafc6ab8` off), bit-identical
across switch states.  Five kinds moved, all exactly as the arithmetic predicts (at every other
trap PC in the set `mepc+4 == mepc|(mepc+4)`, so the other six are bit-identical to 2di):

* `fstap` `0002 0000 0070 0000 3827 0025 7ac0 0000` -- three consecutive precise traps
  (`fld`@`0x68` -> `fadd.d`@`0x6c` -> `fsd`@`0x70`), every `mret` landing exactly, `mtval` the
  `fsd` word, marker landing.  This is now the precise-exception/restart anchor (worklist 2).
* `zerobad` `0002 0000 006c 0000 0000 0000 7ac0 0000` -- the record is unchanged (second trap at
  `0x6c`) and the end marker lands now.
* `fsonly`/`trapok` mstatus readback `0x7f00 -> 0x6600`, `fsoffint` `0x1f00 -> 0x0600`: the
  written word (`0x6200`/`0x0200`) lands exactly, plus `0x400` -- a direct measurement of
  `vsetvli` dirtying `mstatus.VS` Clean->Dirty before the readback.  2di hypothesized exactly
  this and could not separate it from the OR; the mechanism reading was right, its arithmetic
  was not.

The corrected eleven-kind table is pinned in `r2b_caseset.md` (the operative reference; 2di's
table keeps the as-measured values, five rows marked superseded) and the postmortem is the 2dk
erratum in `r2b_beat_delivery.md`.  With this the review's new P0 is closed and the worklist
above is re-cut: store lifecycle and load-response identity are one item (P0-3), precise
exception/restart and the default-ON flip are P1, FP F1-F7 is P2, and the event names
(`ex1_release`/`pc_advance`/`mem_complete`/`mem_fault`/`architectural_retire`) are fixed before
the contracts that need them are written.

### Status after Step 2dm

R2/R3 at switch 1 are root-caused and fixed, and the 2bs/2bu "cannot pass at switch 1"
verdict is retracted as a harness artifact (postmortem: `r2b_beat_delivery.md` 2dm).  The old
`out0 = 0` / `beat 0 = 0` signatures compared `x_rvv_mem` -- a memory the ON path never
touches -- against preloaded sources the DUT never saw; `tb.v` now branches at runtime on the
switch itself, mirroring the sources into system memory and checking the stores there
(`+RVV_R2B_SMOKE` runs excluded, so the r2b set never enters the new paths).  With real
sources the two programs immediately exposed two bugs, both switch-ON-path only, both fixed in
`aq_core.v`:

* The pend window: `idu_rvv_ready` covered `rvv_lsu_seq_busy` but not the sequencer's
  captured-but-not-walking access (`rvv_lsu_seq_pend`), so the IDU issued compute into the
  window and it sourced registers whose loads had not landed (R2: `vadd` read v2 as 0,
  v3 = v1+0).  Fixed with `&& !(rvv_mem_via_lsu && rvv_lsu_seq_pend)` at the
  `idu_rvv_ready` assign alone; `rvv_mem_busy` and its RTU-bridge consumers
  (aq_core.v:2990/:2998) are untouched, so no fence signature moved.
* The v0 mask shadow: driven only by the memory unit, which the switch never issues, so a
  `vle32.v v0` through the sequencer's RMW never reached it and the following `v0.t` op ran
  all-inactive (R3 beat 16 kept the old v3).  Fixed with a switch mux on the `rvv_mem_v0_*`
  chain: the memory unit's drive moves to `rvv_memu_v0_*`, and under the switch the RMW's
  merged doubleword drives the shadow with the memory unit's per-beat shape.  The pend fix
  keeps the engine idle for that write, so the two land as one set.

Measured: `vtb_sw1_a57d13ec` `RVV_R2_PASS` + `RVV_R3_PASS`; unit 71/71; ON gate 18/18
unchanged vs `53fbc033` and the pinned table with `bdly_v` `000f`, eleven traps bit-identical;
OFF (`vtb_sw0_28108820`) R2/R3 green, 18/18 unchanged vs `0b1d73ac`, eleven bit-identical.
The switch stays OFF in the tree.

Superseded by this section: the 2bs-era status note "with the switch on, `RVV_R2_SMOKE` and
`RVV_R3_SMOKE` still fail (`out0 = 0`, `case 3 beat 0 = 0`) ... the only reason the switch is
not on", the worklist item 2 sub-note "R2/R3 on sw1 are unmoved by the load-response identity"
(they were unmoved because the harness could not see the path), and the 2dj-era "R2/R3 on the
switch-on build fail identically on `c0b25e81` and `dbe0a1e5`" observation -- all three
measured the old harness.  What remains of the re-cut P1: item 2, precise exception/restart
with the `bju_pcgen_pc_q` directed test first (the anchor is the 2dk-corrected `fstap`), then
item 3, the default-ON flip (the unaligned RF/memory beats for real-memory R2/R3 variants are
its own sub-item); P2 is the FP list F1-F7.


### Status after Step 2dn

Item 2 is landed (postmortem: `r2b_beat_delivery.md` 2dn; recipes, checker and
the 43-row table: `r2b_caseset.md`, pcqdly section).  The directed test came
first: `programs/mk_pcqdly.py` puts every pc consumer (`br`/`rvc`/`auipc`/
`jal`/`jalr`/`epc`) at delays 0/1/2/4/8 after a vec-mem access in three vec
shapes (none / a fenced trio / the unfenced "2cb drift" trio), 43 combos,
golden = the generator's EXPECT words.  It found two ON-path bugs in the
vec-mem handover window, both fixed with switch-qualified terms:

* The window's pc readers all sampled the pre-fold counter at the handover
  release (the vec op's tick and the first post-handover consumer's selection
  commit at the same edge): the AG base, the jal/jalr link, the fold length
  (the RTU casez's LSU arm reads the WAITING inst's length -- a 16-bit waiting
  illegal folded the counter +2) and the RTU's `cur_pc` (mepc's source).  The
  sequencer exports the window (`handover = pend_vld || (busy && !busy_q)`,
  `aq_rvv_lsu_seq.v`); the core switch-qualifies it into `rvv_lsu_ex1_arrival`;
  inside it the bju forces the vec op's 4-byte inc, serves the AG the
  post-fold pc, links from the post-fold pc plus the consumer's own length,
  and presents the fold target as `cur_pc` on the boundary completion.  An IDU
  dispatch stall through the window was falsified first (B1: the d0-v2
  failures were byte-identical with it, so EX1 is not dispatch-held there).
* The cp0 packet vs the VPU straggler: a vadd-class op outlives the handover,
  and the cp0 packet behind it stamped from a counter the straggler had not
  caught up -- epc d0v2's handler stamps all read +4 and the csrw flush
  skipped the mret.  `rvv_cp0_unit_wait` (switch-qualified, `aq_core.v`) now
  stalls the cp0-selected packet (`aq_cp0_iui.v:773`) until the straggler
  folds, and the cp0 expt valid is gated during the wait (:887) so the
  exception stays on the packet's own token.  The sel qualification is
  load-bearing: unqualified, the stall parked the whole scalar stream behind
  the unit busy and regressed the ab-18 set (`vtb_sw1_b5a4858a`, retracted
  candidate).

Measured: ON `vtb_sw1_ca994ac2` -- matrix 42/43, ab 18/18 identical to the
pinned table, the eleven kinds bit-identical to 2dk, unit 71/71, R2/R3 smoke
green; OFF `vtb_sw0_999073e9` -- ab 18/18 identical to the 28108820 OFF
record, the eleven kinds bit-identical to 2dk and to 28108820, the documented
r2/r2t/bdly_v OFF readings, smoke green (6/6 across ca994ac2/999073e9/
28108820).  No pinned signature moved in either switch state.  The switch
stays OFF.

Bug C, found by the matrix and NOT 2dn's, is queued as 2do: br d=1 v=2 hangs
identically on the pre-2dn ON goldens (bbe7297f, 53fbc033) -- at the bne's
resolve the 2dj same-cycle arm of `bju_ag_cur_pc` reads a counter that still
owes the delay tick's fold (the unfenced vse8's late completion serialized it
onto the resolve cycle), so the AG bases the target on the tick's pc and fetch
parks at tgt-4 (DBG88: `tar=00bc agt=00bc inc=00b0 pcg=00ac`, byte-identical
on 53fbc033 and ca994ac2).  The fix needs a discriminator -- the counter's
pending fold at the resolve being the branch's own tick vs an earlier one --
or a dispatch-time pc capture into the bju entry; a blanket inc swap would
regress the normal same-cycle read.  Companion finding, same family at OFF:
fails at every measured d (0/1/2, both OFF builds) in a different, also
pre-existing mode -- a trap-to-mtvec=0 loop before any branch verdict; the
stock path cannot run the unfenced vse8-then-branch shape at all, and the ON
path (passes d=0/2/4/8, misses only d=1) is strictly better on it.

What remains, in order: 2do -- fix Bug C, target matrix 43/43; then item 3,
the default-ON flip (the unaligned RF/memory beats for real-memory R2/R3
variants are its own sub-item); P2 is the FP list F1-F7.  Superseded by this
section: the 2dm block's remaining-worklist line ("item 2, precise
exception/restart with the `bju_pcgen_pc_q` directed test first") -- the
directed test landed as the pcqdly family, and item 2's fixes are 2dn's two
bugs.

### Status after Step 2do

Bug C is closed (postmortem: `r2b_beat_delivery.md` 2do; the pcqdly standing
baseline: `r2b_caseset.md`, 43/43).  The 2dn closing question -- at the
resolve, is the counter's pending fold the branch's own tick or an earlier
one -- resolved to neither: the unfenced vse8's release fold spends the
still-owed vadd's retire slot while the vadd sits in the engine, so the
counter runs one vec-len below the stream from that edge to the vadd's
self-healing VEC fold.  The seq exports the bracket (`drift`: S_WAITENG with
the engine busy -- entered only when the engine held a program-older op at
the release, and the casez's vec-arm priority means a pending VEC fold can
never be jumped, so owed is exactly 4 while the flag is live); aq_core
switch-qualifies it to the iu as `rvv_lsu_ex1_drift`; the bju adds a
registered chgflw void (the bracket outlives the reader's own redirect) and
a 16-bit-overfold latch (2dn's window folds a 2-byte rvc tick as +4 -- the
rvc v=2 rows passed pre-fix by jumping to 0xbe onto a benign halfword) and
serves the same-cycle cond-branch base from the raw 32/16-bit inc adders,
byte-domain.  pcqdly 43/43 on `vtb_sw1_d3b74e11` (br d1v2's counter folds
0xac -> 0xc0 first-try); ab-18/kinds/unit/smoke green at ON; the OFF rebuild
is byte-identical to 2dn's `999073e9` (full md5 verified against the pinned
per-case copies), so every pinned OFF record carries verbatim.  The worklist
now: item 3, the default-ON flip; P2 is the FP list F1-F7.

### Status after Step 2dp

Item 3 is landed: rvv_mem_via_lsu is the committed default (aq_core.v:2742,
`assign rvv_mem_via_lsu = 1'b1;`); `programs/sw.py` inverts with it -- `off`
marks the stock 0.7.1 VPU path as the local experiment, `on` restores the
default; `b.sh`'s sw-label grep is unchanged.  Both states' binaries are the
pinned ones, built from the flipped tree: the default build is byte-identical
to the 2do ON bin (`BUILD_OK sw1 d3b74e11` -- the full 2do acceptance applies
verbatim), and the off-experiment build is the byte-identical OFF binary a
third time (`BUILD_OK sw0 999073e9` -- the pinned OFF records carry
verbatim).  The 2bs-era bar for the flip (R2/R3 failing with the switch on)
was retired by 2dm.  What remains of P1: the item 3 sub-item -- the unaligned
RF/memory beats for real-memory R2/R3 variants; then P2, the FP list F1-F7.

### Status after Step 2dq

F1 is landed (2dq): the store-data port's forwarding triple in `aq_core.v` --
`vlsu_lsu_fwd_vld/_data/_dest_reg`, mode-keyed and dead since the original
R2b cut -- is re-keyed on the 2da ownership key `rvv_owns_lsu_wdata`,
closing the asymmetry 2da left (the five data muxes and the stall half
ownership-keyed, the forward mode-keyed).  The issue side still lets an FP
store go with its producer on the forward port (F0's kept exemption, term
1), and the captures for that store -- `dc_fwd_fpu` in the DC, `stb_fwd_vld`
in the STB entry -- are that port, so the fix restores the stock release the
issue side always assumed; with the forward zeroed the mover's FPR reread
was the only data source left.  The commit build `vtb_sw1_f35d621c` carries
every gate: FP/mix 14/14 bit-identical to the pre-F1 baseline, ab-18 18/18
vs the pinned ON record, kinds 11/11, pcqdly 43/43, unit 71/71, smoke R2/R3
green; a transient `+DBGF1` probe build measured the restored port live
(five STB late captures with exact architectural values, the port presented
to the DC in the mover-read-returned window).  OFF did not move: `sw.py off`
on the F1 tree rebuilds the byte-identical `999073e9` (full md5,
`cmp`-verified, fourth build in a row), fresh ab-18/kinds reruns on it
reproduce the pinned OFF lines exactly, `sw.py on` restored.  The F-plan's
regression list needed no new generator: the ten harnessable shapes were
already the committed `mk_fpseq.py` family; the FP store page fault and the
flush-during-`FLD` rows stay documented residuals.  Next on the F-plan: F2
-- `aq_vidu_vid_dp_fp.v`, export explicit FP-store operand valid/data/ready.

### Status after Step 2dr

F2 is done: `aq_vidu_vid_dp_fp.v` exports the dispatching FP store's
operand presentation -- `vidu_fp_st_operand_{vld,data,reg,rdy}` --
routed through `aq_vidu_top` to `aq_core`, dangling there until F3
(`aq_fp_lsu_adapter.v`) consumes it.  `data` is the srcf2 presentation
(FPR port 2 with the vpu forward mux), `reg` the FPR it reads -- added
beyond the map's valid/data/ready because the LSU side keys its depd
and forward captures on a register number, the way `lsu_src2_reg` keys
the RVV mover's -- and `rdy` the final-ness bit; the store decode is
`EU_VLSU_SEL && FUNC_STORE_SEL` (dp_fp:295), so only FSD/FSW-class
dispatches fire the export.  The `vld` key is the step's finding: the
first draft keyed it on `vidu_vpu_vid_fp_inst_dp_vld` and the transient
`+DBGF2` probe showed that signal is the ctrl window's *level* -- a
held store re-presents its operand every cycle (212 firings for `mix`),
stale FPR data with `rdy=0` on the RAW-held cycles, which a
single-outstanding buffer must never sample.  The stall-qualified
sibling `vidu_vpu_vid_fp_inst_vld` (ctrl_fp:193-195, :335; the stall is
VPU back-pressure or dep stall, :224-225) is the one-cycle pipedown
event: the second probe build printed exactly one firing per store in
all nine store-bearing modes, every firing `rdy=1` (structural -- the
dep stall holds a store until its operand is final, and `vld` requires
the stall clear), the data byte-identical to the first probe's
dispatch-cycle print and reconciling with each run's signature; zero
firings in the five store-free modes.  `fsw32` shows the nuance F3/F4
must honor: `data` carries the full FPR content including the NaN-box
upper bits (`ffffffff40600000` for the word store of 3.5f); the store's
size comes from the transaction's FUNC, not the export.  Neither image
moved -- the dangling chain DCEs away in both switch states: the commit
build is `BUILD_OK sw1 f35d621c`, `cmp`-identical to the 2dq ON image
(full md5 f35d621ca810e4515bcef5b2f37ae023), whose gate table therefore
transfers (FP/mix 14/14, ab-18 18/18, kinds 11/11, pcqdly 43/43, unit
71/71, smoke R2/R3); fresh this step: FP/mix 14/14 (`F1FP_DONE
2dr_f2_on`), smoke rc=0 with RVV_R2_PASS/RVV_R3_PASS.  OFF: `sw.py off`
rebuilds the byte-identical `999073e9` (full md5
999073e9b434231c93a0cec068ee3ee5, `cmp`-verified, the fifth build in a
row of the same bytes), fresh kinds 11/11 (`KINDS_DONE 2dr_off`) and
ab-18 18/18 label-stripped-norm identical to the pinned OFF record,
`sw.py on` restored, the ON rebuild `cmp`-identical again.  The
regression list is unchanged: no new generator, no case moved, every
row green; the FP store page fault and flush-during-`FLD` residuals
stay documented.  Next on the F-plan: F3 -- new `aq_fp_lsu_adapter.v`,
the single-outstanding FP store data buffer consuming the four signals
(`vld` the capture event, `data`/`reg` the payload and key, `rdy` the
held contract).

### Status after Step 2ds

F3 is done: new `lsu/rtl/aq_fp_lsu_adapter.v` -- the four-slot in-order
operand queue between the F2 export and F4's DC wiring, instantiated at
`aq_core`.  Fill keys on `vidu_fp_st_operand_vld` (2dr's one-cycle
pipedown event, one fill per store; `rdy=1` is structural -- the
contract bit, not a gate), consume on `fp_lsu_data_grant` (2dt ties it
to the DC's capture conjunction so both sides count the same event),
flush drops everything unconsumed -- only squashed stores' operands can
still be queued at a flush, because an uncaptured store has not created
its STB entry (`dc_st_reply` needs `dc_wdata_vld_final`,
aq_lsu_dc.v:1772) and has not completed, and no store older than the
trap can still be uncaptured or it could not have retired.  Depth four:
the LSU pipe holds at most three uncaptured fls entries (EX1, AG, DC)
plus margin, and the head is always the oldest store's operand -- the
invariant F4's in-order capture relies on.  The outputs
(`fp_lsu_data_vld/wdata/src2_reg`) dangle until 2dt; the grant is tied
low this step, so the legacy vpu_vlsu path keeps serving every store.
The transient `+DBGF3` probe build (`vtb_sw1_d610f53a`, the probe block
removed before the commit build) drove the grant and measured the queue
with the payload live: `fills == takes` in every mode (the eight
single-store modes 1/1, no stuck entry at park), and `twofsd`'s trace
shows the pressure case -- four fills, four grants all `present=1`,
four takes in fill order with every take the oldest fill's reg and data
unchanged, `rdy=1` on every fill, the `[12725000]` cycle a concurrent
fill+take (accepting reg=4 while presenting reg=3), peak occupancy 2
against the depth-four bound.

The generator grows the family's pressure case `twofsd`: four
`fmv.d.x`, four back-to-back `fsd`, every stored word read back and
xored, the signature self-describing (mismatch at 0x3008, stores
checked at 0x300C; `0000 0000 1110 1111 0000 0000 0004 0000`) --
additive, no committed case moved, green on both switch settings.  The
trap for whoever extends the family: the preamble must dirty VS (the
`addi t0, x0, 16` + `vsetvli` pair after the mstatus write) or the
TB's `vset_dirty_seen` watcher fatals at tb.v:2149-2150 before the
signature prints.

The step's finding is the payload-read boundary.  The first commit
build -- the adapter wired as designed, its data input on the export --
moved the ON image to `d32d5776`: the operand bits flow through one
combinational expression (the dp's srcf2 forward mux,
aq_vidu_vid_dp_fp.v:369) that the FP-inst srcf2 bus and the export's
data port (:393) both mirror, and its only architectural reader is the
VIQ0 ex1 capture, into which the elaborator inlines it (the 2dr model
is grep-clean for both aliases: no field, no name, no reset).  Any
second reader -- the adapter on either mirror; both builds are
byte-identical -- makes the elaborator materialize the expression
instead: exactly one 64-bit root field plus one `VL_RAND_RESET_Q(64)`
(the reset file's entire diff, 9755 -> 9756), and no later pass undoes
it after the adapter DCEs; no signal name reaches the image (the
string tables differ only in codegen noise).  So the 2ds instantiation
ties the payload to `64'b0` -- dead this step anyway (grant low,
outputs dangling) -- and 2dt wires it live with the DC under the fresh
pin F4 takes anyway; the `vld`/`reg`/`rdy` reads are footprint-free
(their dp-side chains have no second live consumer).

Both pins held: the commit build is `BUILD_OK sw1 f35d621c` (full md5
`f35d621ca810e4515bcef5b2f37ae023`, `cmp`-identical to the 2dq/2dr ON
image, the third step in a row on the same ON bytes), whose gate table
transfers; fresh: FP/mix 15/15 incl. twofsd (`F1FP_DONE 2ds_f3_on`),
smoke rc=0 (`RVV_R2_PASS`, `RVV_R3_PASS`), `run_unit.sh` 71/0/0
(fresh -- the step adds an RTL file).  OFF: `sw.py off` rebuilds the
byte-identical `BUILD_OK sw0 999073e9` (full md5
`999073e9b434231c93a0cec068ee3ee5`, `cmp`-verified, the sixth OFF
build in a row of the same bytes); fresh on it: the FP family 9/9 with
twofsd's first switch-off run reading its pinned sig (`F1FP_DONE
2ds_f3_off`; the runner's six mix rows read all-zero -- 2dh's
documented switch-off non-completers, not an F3 gate), kinds 11/11
(`KINDS_DONE 2ds_off`), ab-18 18/18 label-normalized diff empty
against the 2dq OFF record; `sw.py on` restored.  The regression list
grows by twofsd -- the queue-depth shape -- run under both switch
settings; the FP store page fault and flush-during-`FLD` residuals
stay documented.  Next on the F-plan: F4 (2dt) -- `aq_lsu_dc.v`
accepts store data by transaction owner (`dc_fls`), the adapter
outputs wire into the DC's fls capture, the payload tap goes live
under a fresh pin, and the grant keys on the DC's own capture
conjunction.

The F4 step lands the wiring: `aq_lsu_dc.v` takes store data by
transaction owner -- the capture conjunction `dc_stage_vld &
dc_st_inst & dc_fls & !dc_wdata_vld & fp_lsu_data_vld` (`dc_st_inst &
dc_fls`, not `dc_vfls`: the FFLS decode covers FLW/FLD too, so
`dc_fls` alone would let a float load in the stage consume a younger
store's adapter head), the grant the conjunction itself (both sides
count the same event), the final/ready terms and the `dc_st_wdata`
mux gained, the data final (the capture clears `dc_src2_depd`, no
depd copy), the presenter held off with its identical-value
presentation still granted-and-dropped, no `dc_vlsu_data_shift`
write; `aq_lsu_top.v` passes the four signals through; `aq_core.v`
gates only the vld (`rvv_mem_via_lsu & fp_lsu_data_vld`) -- the raw
switch never enters the LSU.

The step's finding is the OFF allocation boundary.  The F4 wiring
structurally cannot keep the OFF pin: Verilator drops new module state
only when the whole cell early-DCEs on structurally-unread outputs
(2ds's dangling-outputs situation), and 2dt's aq_core reads -- the
gate and the lsu_top connections -- defeat that whatever the switch's
value.  The late folds still kill every logic path (all fp arms dead,
the conjunction constant 0, the grant gone), but the adapter's
registers survive as reset-only allocations and the payload
materializes (`vidu_fp_st_operand_data`: one root field + one
`VL_RAND_RESET_Q(64)`, written from the dp's srcf2 expression, read
once by the VIQ0 ex1 capture -- the identical value chain the 2ds
build inlined); the model diff against a normalized 2ds-OFF reference
(98 files, 24 differing) holds nothing else: the DC's DFG temps are
the same 24 renumbered (a transient fp-capture temp, eliminated
late), the rest partition shuffles.  So the OFF pin re-pins once,
`999073e9` -> `42e46c58`, on 2dn's precedent (the last re-pin:
`28108820` -> `999073e9`, behaviorally re-proven) -- the byte-streak
was a held-while-folding property, never an absolute.

Both pins moved, everything fresh.  ON `BUILD_OK sw1 3ce367dc` (full
md5 `3ce367dc263366b511b38d229cef7d89`): FP/mix 15/15 incl. twofsd's
pinned sig -- the first gate evidence for the live adapter -> DC ->
STB path (`F1FP_DONE 2dt_f4_on`); kinds 11/11 (`KINDS_DONE
2dt_f4_on`); ab-18 18/18, label-normalized empty against the
`f35d621c` ON record; pcqdly 43/43, per-combo identical to the 2dq
table; `run_unit.sh` 71/0/0; smoke rc=0 (`RVV_R2_PASS`,
`RVV_R3_PASS`).  OFF `BUILD_OK sw0 42e46c58` (full md5
`42e46c58cb77c7a1ec9bd1b74ea81509`): the FP family 9/9 with twofsd's
pinned sig (`F1FP_DONE 2dt_f4_off`; the six mix rows all-zero --
2dh's documented non-completers, not a gate); kinds 11/11
(`KINDS_DONE 2dt_f4_off`); ab-18 18/18, label-normalized empty
against the `999073e9` OFF record -- the re-pin's core proof; smoke
rc=0 (`RVV_R2_PASS`, `RVV_R3_PASS`); `sw.py on` restored, the tree's
diff F4 alone.  Next on the F-plan: F5 (2du) -- the FP writeback
arbiter migrates the FLD/FLW response onto the FP forward port,
keeping the WBT contract.

The F5 step lands the presenter: `aq_fp_ld_wb_arb` (lsu/rtl,
switch-free) takes the scalar FP load response -- `resp_vld`
pre-gated in aq_core (`rvv_mem_via_lsu & lsu_vlsu_data_vld &
func[10] & !expt_vld`), the func[10] arm gated out of the VPU's
`lsu_vlsu_data_vld` at the instance -- and presents it on the FP
writeback ports in the rbus's own timing: fwd and the WBT's wb1 in
the DA cycle (the legacy 0-cycle latency), the registered FPR
write and the `vlsu_lsu_fwd` mirror one cycle later, the values
the DC's `dc_fwd_fpu` and the STB's `stb_fwd_vld` capture.  The
load side holds because only it can: the VPU's FPR write is a
committed capture one cycle after its forward, the LSU's pulse is
push-only, so the presenter waits under the legacy forward and
presents only in cycles it presents nothing -- exclusivity by
construction, four slots, `hold_busy` freezing FP dispatch from
the first held response, the fifth a `$fatal` tripwire, no flush.
The presentation ports at the instance are renamed `legacy_fp_*`
like the rtu ports, the merge and the wb1 derivation in aq_core,
the unit bench driving pass-through, hold-then-present, the
four-slot fill/drain with the shared deq/enq cycle and a
six-cycle contention streak (71 -> 72); the case set grows
additively -- mk_fpseq's ldpress, two fadd.d chains interleaved
with eight independent FLDs so the responses and the VPU's
registered writebacks land in one window, sig `0000 4020 0000
0000 0000 0000 0010 0000`, mode-independent.

The step's finding is the measurement discipline.  Both pins moved
-- ON `3ce367dc` -> `703adf34`, OFF `42e46c58` -> `bdaa7f72` --
and the first OFF forensics pass was contaminated: `b.sh` never
cleans obj_dir, and intermediate F5 development builds had left a
stale DepSet (`...ha183790c__7__Slow.cpp`, the then-current arb's
rand-reset partition) that the `ls`-glob tarball captured into
both models' tarballs -- the "arb-free" reference held exactly one
arb-mentioning file.  Both models rebuilt from wiped obj_dirs: the
stashed 2dt tree reproduced `42e46c58` bit-exact (98 files, zero
arb mentions), the F5 tree reproduced `bdaa7f72` (98 files, 13
arb files, 80 arb lines), identical 98-file name sets, 31 files
differing -- the presenter's content all new (the skid's
allocations, the tripwire sites, the folded logic's remnants), the
`vpu_vidu_wbt_fp_wbN_*` -> `legacy_fp_*` renames (25 deleted /
105 added lines), and a forward-fanout re-emission cascade around
the rewired consumer (the inlined VIDU WBT read-data trees
re-emitted, 432/356 normalized lines, fdsu, fcnvt, vpu and the MDU
divider's hoisted function locals shifting with it) -- FPU and MDU
RTL untouched, the git diff aq_core.v + the filelist line + the
new module, the OFF gates bit-identical: codegen moved, behavior
did not.  The re-pin is the 2dn/2dt remedy.

Both pins moved, everything fresh, the runners rebuilt from the
pinned recipes and validated first (twofsd's pinned sig on the 2dt
binaries, the kinds expectations line-for-line against the pinned
table, the pcqdly checker on positive and negative controls).  ON
`BUILD_OK sw1 703adf34` (full md5
`703adf34133efa9a3069eeeb7482ce83`): FP/mix 16/16 incl. ldpress
and twofsd's pinned sig (`F1FP_DONE 2du_f5_on`); kinds 11/11
(`KINDS_DONE 2du_on`); ab-18 18/18, label-normalized empty against
both the `3ce367dc` ON record and the `f35d621c` ON record; pcqdly
43/43, per-combo identical to the pinned table (`MATRIX_DONE
2du_on`); `run_unit.sh` 72/0/0; smoke rc=0 (`RVV_R2_PASS`,
`RVV_R3_PASS`), the smoke binary byte-identical to the pin.  OFF
`BUILD_OK sw0 bdaa7f72` (full md5
`bdaa7f728d49a0e7d430ddaec05fb507`): FP/mix 16/16 -- the ten FP
rows bit-identical to the ON run's, the six mix rows all-zero,
2dh's documented non-completers, not a gate (`F1FP_DONE
2du_f5_off`); kinds 11/11 (`KINDS_DONE 2du_off`); ab-18 18/18,
label-normalized empty against both the `42e46c58` OFF record and
the `999073e9` OFF record -- the re-pin's core proof; smoke rc=0
(`RVV_R2_PASS`, `RVV_R3_PASS`), likewise byte-identical; `sw.py
on` restored, the tree's diff F5 alone.  Next on the F-plan: F6
(2dv) -- the RF backend lets the legacy FPR and a future Unified
Math RF swap behind one interface.

The F6 step lands the backend interface: aq_vidu_vid_rf_backend
(vidu/rtl, switch-free, logic-free) presents the legacy FPR's own
3R/1W contract -- three combinational dispatch reads with the
cell's same-cycle write-through (aq_vidu_vid_gpr_reg_fp.v:81,91),
one registered write port fed by the merged writeback
(aq_core.v:3012-3014), the clock-gating pins -- with the legacy
file unmodified inside (x_aq_vidu_vid_gpr_fp: 32 gated cells, the
one-hot decode, the three 32:1 muxes); a future Unified Math RF
replaces the file inside and nothing outside moves.  The VIDU's
site swap one word (aq_vidu_top.v), the filelist entry,
run_unit.sh's -y gaining vidu/rtl and clk/rtl (the bench chain:
backend -> legacy file -> cells -> gate cell), the unit bench 12
steps / 72 checks (72 -> 73).

The step's finding is identity, measured at every level.  Both
builds (obj_dir wiped first, the 2du lesson) reproduce the 2du
pins byte-for-byte -- ON BUILD_OK sw1 703adf34 (full md5
703adf34133efa9a3069eeeb7482ce83), OFF BUILD_OK sw0 bdaa7f72 (full
md5 bdaa7f728d49a0e7d430ddaec05fb507), cmp-identical to the saved
goldens.  The mechanism, measured: ver.d proves the wrapper
compiled; the model source carries it only as the flattened
identifier level (586 lines, 10 files, the one form -- the
inliner renaming the FPR-chain variables through the added
hierarchy); pairing the fresh OFF model against the clean 2du OFF
model (identical .h name sets, the same 86+11 partition shape, the
DepSet hash ha183790c -> hfe20aad3 the only name change) and
removing exactly that level, the paired normalized diff is empty
(97 source files byte-identical); zero backend strings in either
binary (internal linkage, vanishing at compilation); identical
objects, identical binary.  The convention's strongest form:
cmp-identical binary, the prior table transfers -- no pin moved,
nothing re-pinned.  The 2du gate tables transfer wholesale (FP/mix
16/16, kinds 11/11, ab-18 18/18, pcqdly 43/43, smoke R2/R3, both
pins); the fresh evidence is the unit suite 73/0/0, the bench the
only place the boundary exists (real under iverilog, inlined to
nothing under Verilator).  No new sim case -- zero behavior
change; the residuals stay.  Next on the F-plan: F7 (2dw) --
delete the legacy VLSU VTB/SSEG resources no longer used.

## The post-2dx review: the M-plan and the A-plan (2dy, 2026-12-10)

The F-plan closed at F8 (2dx, datapath); the review after 2dx re-marks F8's
semantics open -- the whole-form store executes only at SEW=8 and the walk
forces vstart=0, two spec deviations with a six-row M1 acceptance (four red
on the 2dx pins, r2b_beat_delivery.md 2dy).  The live plan is two mainlines;
the F-plan table above stays as history.

Mainline M (memory/system), the review's ordering:

| step | content |
| ---- | ------- |
| M0 | the latched memory descriptor: one dispatch-latched descriptor (data/index EEW, EVL/vstart/mask, base/stride/NFIELDS, instruction PC/epoch, load/store/FOF) drives the RF address generator and the memory AGU/splitter alike -- no live instruction or cp0 SEW read during execution; the 2dx whole-form mux in `aq_core.v` is its first deletion -- **done 2dz: the descriptor was already the seq's pend capture plus the AG's request buffer (vl/vstart already flowed captured); the one live leak (`vlsu_lsu_vsew` = cp0 vsew, `aq_core.v:2936`) closed by the seq's `seq_sew` export -- zero behavior change, every row identical on both pins; the 2dx mux is not deleted, it is the descriptor's capture decode, where M2/M3's per-form entries grow (r2b_beat_delivery.md 2dz)** |
| M1 | whole-register full semantics: the EEW!=SEW trap and the vstart zero dissolve; the 2dy six rows green -- **done 2e0: both deletions in, plus the entry-sew capture (aq_lsu_ag.v), the level-start re-fire guard (aq_rvv_lsu_seq.v), the LFB beat-tag identity (aq_lsu_lfb_entry.v/aq_lsu_dc.v), and the dp-capture-window phantom gate (ag_dc_inst_vld_dp); rows 5/6 green, all batteries bit-identical (r2b_beat_delivery.md 2e0)** |
| M2 | mixed-EEW unit-stride + alignment (`vle8.v` at e32 reads 4 B, not 16) -- **done 2e1: the seq's sew and the LSU func width are both the instruction's EEW (aq_core.v rvv_lsu_seq_sew_in, aq_idu_id_decd.v/aq_rvv_lsu_func eew port), so element_size == sew on every vector access and the 0.7.1 re-spacing tables pass packed bytes untouched; vl/vstart stay cp0's element counts; the four rows pin it (eewld8/eewst8/eewld64/eewvst), the 39 legacy modes and every other battery bit-identical (r2b_beat_delivery.md 2e1)** |
| M3 | mask / strided / index: independent EVL, the index-supply contract -- **done 2e2: the shared per-element walk (aq_rvv_lsu_seq/vsplit/AG elem_mode, one slot per beat, mask bits from v0, stride from x[rs2] via the scalar src1 read, index from vs2 at its own EEW while data stays SEW/LMUL), vlm/vsm as byte walks at ceil(vl/8), and the LFB/beat-tag identity fixes (monotonic 0..254 beat tags, tag-matched delivery capture, no create after stage_mine, non-vector stage tag 0xff, create pulse respects vlsu_vs_stall); sixteen rows green, every battery bit-identical (r2b_beat_delivery.md 2e2)** |
| M4 | precise exception / restart: the seq's `trap`/`vl_upval` into the architectural path, vstart on fault, FOF's vl update, the RTU bridge off `rvv_mem_trap` -- **done 2e3: the IDU freeze while the walk owns the pipeline, the sequencer trap/vl_upval packet on the LSU ex1 exception road (effective mux at the RTU port only), vstart via the existing `retire_vstart_updt`, fault-only-first vl update through the CP0 vl port, `seq_abort` releasing AG/vsplit/rw, the DA expt pulse + DCS fast-path + phantom-expt gate, the bridge off `rvv_mem_trap` under the switch, and the `lsu_idu_full` scoreboard gate (the R3 drop); eight rows pinned and pre-M4 negative-controlled (r2b_beat_delivery.md 2e3)** |
| M5 | segment / FOF -- F7's decode trap was development protection, not ISA closure -- **done 2e4: the decoder's non-whole `nf==0` trap is deleted; the sequencer walks each (segment,field) flat slot through the existing element walk, with architectural tuple `ele` kept for vl/vstart/mask/FOF/trap and the field's RF element `fld*max(VLMAX, elems_per_reg)+ele` (fractional-EMUL fields start in successive registers), flat `vl*NFIELDS`/`vstart*NFIELDS` to vsplit, unit/strided/indexed field offsets, whole-segment masking, indexed-segment no-overlap, and FOF segment trim/trap; 24 M5 rows pinned, `segtrap` intentionally re-pinned, all other batteries bit-identical (r2b_beat_delivery.md 2e4)** |
| M6 | Linux vector context save/restore -- **done 2e5: the 11-row Linux context family (full standard-V save/restore of all 32 registers, CSR restore order, whole-register `vs8r`/`vl8r`, VS-state/read-only/held/race/vsetvl/vill edge cases) plus the 7 P0 rows; the F1-F7 vset/rd-writeback/CSR-flush/VS-Dirty fixes, separate `csr_vstart_data`, `cp0_rtu_vstart_eq_0` single source, `base_low` element-walk fallback, FOF memory-cause filter, vector-owned exception filtering with 11-bit beat tags (LFB vldbus 21->32 port fix and owner-gated retag), and the AG `ag_dc_inst_vld` vector ownership gate that fixed duplicate D-cache fills/way ORing in `m6dcfwd`; 114-row fpseq battery, matrix 43/43, kinds 12/12, ab-18 only intentional `vl_all8` re-pin, unit 74/74, smoke both switches (r2b_beat_delivery.md 2e5); 2e5b review closure: 512-byte verify + 64-bit fold, m6ctx_ab two contexts, flush `beat_no` increment with late-response unit test, `$onehot0(dc_tag_hit)` and DC valid/datapath consistency assertions, +RVV_R2B_LONG for context rows (r2b_beat_delivery.md 2e5b); 2e6 review closure (6.2/6.3/6.4): D-cache axis via `dcon` (38 rows DCON-OK), 12 new M6 rows (`m6dccross` S-mode PMP cross-page restart, `m6sv39s`/`m6sv39u` S/U Sv39 PTW fault/map/resume, `m6dccmo` MCOR/call/ciall/iall, `m6dcfence` STB drain + `+RVV_FENCE_CHK`, `m6foftrig`/`m6foftrig0` real DTU trigger with AG beat-create `!dt_stall` gate + cause-3 cancel, `m6axild`/`m6axivld` AXI load SLVERR, `m6axist`/`m6axivst` store bresp ignored by BIU, `m6irqmid` walk interrupt via seq `int_pending` abort), `+RVV_AXI_RAND` opt-in AXI latency/backpressure (8 rows RAND-OK), lint audit PASS 233 warnings with no baseline edit; 127-row fpseq, 88 feature pins, 38 dcon, 8 rand, OFF 59-row gate, matrix 43/43, kinds 12/12, ab-18 only `vl_all8`, unit 74/74, smoke both switches (r2b_beat_delivery.md 2e6); 2e7 second review round: `int_boundary` restricts interrupt acceptance to beat `S_REQ` / element `S_SLOT fld==0` commit boundaries (gating `beat_req`; unit per-cycle IRQ sweep over 16 walk shapes, 12,061 checks), system IRQ rows with `mcause[63]` folded into signature bit31 (`m6irqmid/mask/idx/seg/fo/store`), 10 true S-mode `stvec` triggered rows (`m6sspfload m6ssv39u m6sstore m6snonid m6sa0 m6sd0 m6sro m6ssum m6sasid m6stimer` covering medeleg/mideleg, non-identity mapping, cause15, A/D and W/U permissions, ASID/shootdown/global, CLINT STIMECMP timer), `m6axist/m6axivst` reclassified XFAIL; 142-row fpseq, 103 feature rows (85 prior identical, 16 new pins, 2 XFAIL), 38 dcon, 8 rand, OFF 59-row gate, matrix 43/43, kinds 12/12, ab-18 identical vs 2e6, unit 74/74, smoke both, lint 233 warnings PASS (r2b_beat_delivery.md 2e7)** |

Mainline A (unified math): **A0 done 2e8** (shared `aq_rvv_op_desc.vh`
per-operand descriptor/request/writeback record; collector tagged forwarding
connected with own-tag suppression; engine queue/tag/writeback wiring;
behavior-neutral 188-row battery identical to 2e7), **A1 done 2e9**
(mixed-EEW gearbox: decoder per-operand absolute EEW/EMUL metadata through
uop_map/dispatch/engine, mixed-EEW `aq_rvv_beat_seq` addressing, engine
descriptor fill, `aq_rvv_beat_conv` four-slot destination-beat FIFO + NARROW
partial hold; behavior-neutral 188-row battery identical to 2e8), **A2 done
2e10** (shared `aq_rvv_prod_kernel` around `aq_rvv_mul64`: two-client raw
128-bit request/response handshake, client-0 priority, mode/tag echo,
response hold and same-cycle refill, flushable/non-flushable ownership;
`aq_rvv_int_mdu` converted to a raw-product client with unchanged 2/3-edge
latency; kernel instantiated in `aq_rvv_shared_mdu` and the engine local MDU
path; behavior-neutral 188-row battery identical to 2e9), **A3 done 2e11**
(integrated mixed-width stream: 7-bit uop/table with `.wv/.wx/.wi` and vs1
selector gating for vzext/vsext, `aq_rvv_beat_conv` factor-4/8 + eight-slot
parameter wired into the engine for widen/narrow, serialized A3 beat path,
narrow second-source prefetch + two-step lane/NARROW packing, vsmul via two
MDU halves + lane rounding/sat, widening multiply/MAC on the shared raw
product kernel via MDU codes 12..15, vwsll.vi unsigned5 immediate;
behavior-neutral battery identical to 2e10), **A3 full-core differential
validation done 2e12** (24 FPSEQ rows spanning all A3 forms, register-group/
fractional/LMUL=8 boundaries, legal overlap, vxrm/vxsat, interleaved scalar
MUL/FP/RVV multiply, context restore and arithmetic IRQ/flush; independent
qemu-riscv64 signatures pinned in `qemu/a3_ref_pins.txt`, driven by
`qemu/run_a3_qemu.py`; new `+RVV_IRQ_ARITH` hook waits on math-engine busy;
24/24 RTL-OK on ON `vtb_sw1_e2e26804`, old 188-row battery bit-identical to
2e10), **full-core PPA baseline done 2e14** (flat Gowin synthesis baseline
pair `b1bf6fa` -> `3f0edef`: 152,835 -> 168,749 LUT sites (+15,914/+10.4%),
33,652 -> 35,535 DFF (+1,883/+5.6%), +9 MULT18X18, same 17 SRAM macros /
583,552 bits; timing proxy 150,957 -> 150,527 ps with a 111 -> 108-LUT
acyclic path, pre-existing LSU vsplit loop cut; `run_core_ppa.sh` +
`core_ppa_report.py`), **A4 scalar FP MUL/FMA cutover done 2e15**
(unified-kernel scalar single/double fmul/fmadd/fmsub/fnmadd/fnmsub
behind `rvv_scalar_fp_ufma` in `aq_core.v`, committed default OFF,
`programs/swu.py` experiment switch; 7-mode qemu differential bit-exact
on both OFF `vtb_sw1_baf9dcba` and ON `vtb_sw1_e5e01524`, ON/OFF
bit-identical incl. dependency chains; smart_run loader 4KB cap fixed),
**A5 vector FP / Zfh done 2e16** (vector FMUL/FMA `.vv`/`.vf` e16/e32/e64
plus widening on the unified engine behind `rvv_vector_fp_ufma` default
OFF; kernel client c2, FP16/FP32/FP64 columns, widen prepare, fflags
sideband, FPR `.vf` path, 10-mode qemu differential; flat PPA spot check
and remaining RVV gaps recorded in `README.md`), A6 unified math RF
(waiting on PPA/dynamic choice; baseline now 2e14/2e16).  Before
the generators (P3): the LSU and the math engine hold their own instruction
PC/length/epoch and
completion/exception valids -- the 2dn/2do PC fix is a fixed-pipeline repair,
not an interface, and no more global-PC-counter compensation.

Priorities: **P0** whole-register EEW/vstart (M0/M1 -- **done 2dz/2e0**),
LSU precise exception (M4 -- **done 2e3**: the seq trap/vl_upval/trap packet
into the architectural path, vstart/FOF vl, the abort and DA pulse paths),
FP FIFO/response safety (**done 2e3**: the adapter's full flag into the VIDU
stall with its tripwire, the arbiter's depth-16 circular FIFO over the
eleven-response ceiling, and the squash-tag window dropping only younger
trapped FP accesses while older committed responses land -- the FP store
page fault and flush-during-`FLD` residuals are closed and pinned by
`mk_fpseq.py`'s fpstfault/fpfsdfull/fpldflush/fpldtrap/fpsquash rows);
**P1** the memory and
arithmetic descriptors, the mixed-EEW gearbox, the raw product kernel, the
full-core PPA baseline (**done 2e14**); **P2** RVV FP / Zfh (scalar FP
cut-over done 2e15, vector FMUL/FMA done 2e16; vector FP add/sub/compare/
convert/div/sqrt and permutation/reduction/mask/move groups still open);
**P3** the RF/BPU/cache/pipeline generators; **P4** the P extension and RVA22
closure (the `csrr 0xfff` non-illegal among them).

The PPA baselines: B0 the original C906; B1 `50084a2` shared integer MDU;
B2 `45e3a80` pre-shared-LSU; B3 `5f693b3` shared LSU default-on; B4
`b9f9508` FP LSU migration + SSEG deletion (through 2dx); B5 the future FP
cut-over.  Measure full-core and per-module area, register count, critical
path, Fmax, memory stall, FP load/store latency, vector beat II; watch the
two FP queues' 628 bits vs data-MUX amplification, the old VTB's surviving
combinational logic, the FP WB arbitration's place in the VIDU critical
path, the default-ON pruning of the old simulation memory path, and the R2b
path's hit latency against the old scalar access.  2e14 measured the
post-B4/pre-A4 pair `b1bf6fa` -> `3f0edef` with flat (primary) and
hierarchical (attribution) Gowin synthesis: flat full-core LUT sites
152,835 -> 168,749 (+10.4%), DFF registers 33,652 -> 35,535 (+5.6%), and
+9 MULT18X18 (collector index expressions); the no-flatten totals are
190,411 -> 223,337 LUT / 34,615 -> 36,622 DFF (+17.3% / +5.8%) and the
recursive module table (p2g_core_if +33,998 LUT, beat_conv depth-4/8
standalone +6,451/10,906 each, int_mdu -10,824, prod_kernel +11,295,
shared_mdu +471) explains where the growth sits without being additive.
The cells_sim.v-based timing proxy is 150,957 -> 150,527 ps on a 111 ->
108-LUT acyclic path (pre-placement, no P&R or Fmax claim; both revisions
have a pre-existing 21/23-LUT LSU vsplit address loop that is cut).  Dynamic
metrics (memory stall, FP load/store latency, vector beat II), P&R/macro
timing, standalone B0-B3/`b9f9508` measurements and B5 FP cut-over are still
unmeasured, so no B5 net-area claim.

M0 starts with a design sketch (descriptor fields, latch point, the
sequencer/AG/merge read points, the 2dx mux deletion point, the M1 rows as
acceptance) before any RTL.
