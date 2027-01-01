# r2b_caseset.md — the 18+1 RVV_R2B acceptance case set (pinned 2026-12-06)

## Why this file exists

Every `rvv_mem_via_lsu` gate requires: *the 18-case R2B set reproduces its
switch-ON baseline signature table bit-exactly on the new binary* (plus
`bdly_v`, the P0-2 beat-count probe). The original case files lived in
`~/rvv_tmp` and were deleted on 12-05; the session that created the `vl_*`
family and `r2t` predates the current opencode.db, so those bytes are not
recoverable. This manifest pins a regenerable reconstruction from the
committed generators in `programs/`, so the set never depends on an
untracked directory again.

## The set and its recipes

All commands run from `gen_rtl/rvv/regress/programs/`. `<out>` is the case's
`inst.pat`. Every case dir also holds `data.pat` (147456 B, identical
zero-filled boilerplate in every dir — programs self-install their source
data with addi+sw pairs, first two words always `93020020 73a00230`; copy
from any existing dir).

| case | recipe | bytes | pin | expected on `vtb_sw1_dbe0a1e5` (P0-2) |
|------|--------|-------|-----|-------------------------------|
| bdly_v | `mk_brdly.py <out> 2 1` | 315 | byte (md5) | `5a5a 0000 000f` — **P0-2 delivered** |
| dr_2 | `mk_drift.py <out> 0 16` | 729 | byte (md5) | `0bad 0000 0010` — stays `0010` |
| brskip | `mk_brskip.py <out>` | 342 | byte (md5) | `0bad 0000 0056` — fail-block marker lands |
| br2 | `mk_br2.py <out>` | 180 | byte (md5) | `0bad 0000 0056` |
| v8b | `mk_v8b.py <out>` | 423 | byte (md5) | `5a5a ...` |
| r2 | `mk_r2b.py <tracked-inst.pat> <out>` | 621 | archaeology | `5a5a 0000 0222 0000 0012` + `RVV_R2b_PASS` |
| r2t | copy of tracked `smart_run/tests/cases/ISA/ISA_VECTOR/RVV_R2b/inst.pat` | 342 | archaeology | `5a5a ...` + `RVV_R2b_PASS` |
| vl_all8 | `mk_vl.py <out> 0xd0` | 540 | behavioral (0000) | all-zero |
| vl_c2 | `mk_vl2.py <out> 0xc2 8` | 531 | behavioral (0000) | all-zero |
| vl_d0 | `mk_vl2.py <out> 0xd0 8` | 531 | behavioral (0056) | `0bad ...` — moved with `fence` (same bytes) |
| gap | `mk_gap.py <out>` | 333 | byte (md5) | `5a5a ...` |
| fgap | `mk_fence_gap.py <out>` | 549 | byte (md5) | `0bad ...` — clean fail path now |
| fmark | `mk_fence_mark.py <out>` | 549 | byte (md5) | `0bad 0000 ffaa ffff` — marker lands |
| fence | `mk_fence.py <out>` | 531 | byte (md5) | `0bad ...` — clean fail path now |
| fence2 | `mk_fence2.py <out>` | 351 | byte (md5) | `5a5a ...` |
| branch | `mk_branch.py <out>` | 225 | byte (md5) | `5a5a ...` |
| dr_cd_ld | `mk_drift_load.py <out> 0 16` | 720 | byte (md5) | `0bad 0000 0010` |
| dr_novec | `mk_drift_novec.py <out> 0 16` | 711 | byte (md5) | `0bad 0000 0010` |
| dr_st | `mk_drift_store.py <out> 0 16` | 720 | byte (md5) | `0bad 0000 0010` — was all-zero derailment |

The 10 single-argument rows and the four `dr_*` rows are md5-identical to the
staged files (verified 12-06 against `programs/mk_*.py` output; the same
verification had already passed byte-level on 12-05 22:13 against the original
`~/rvv_tmp` files).

## Pinning provenance

* **byte (md5)**: the staged `inst.pat` is the generator's exact output.
* **archaeology**: `r2` is the committed `mk_r2b.py` selftest output generated
  against the tracked inst.pat (its "old-shape" reference), od-verified word
  5 = `0x01050693`, word 6 = `0x01058713`; `r2t` is the tracked inst.pat
  itself.
* **behavioral**: original bytes lost with `~/rvv_tmp`. The recipe reproduces
  the recorded baseline sig on `vtb_sw1_c0b25e81`:
  * `vl_d0` = `mk_vl2.py 0xd0 8` → `0056` (distinctive match; note this
    output is byte-identical to `mk_fence.py`'s — same md5, 531 B — and both
    rows baseline `0056`, so the original `vl_d0` was almost certainly this
    same program generated fresh under a new name).
  * `vl_c2` = `mk_vl2.py 0xc2 8` and `vl_all8` = `mk_vl.py 0xd0` → all-zero.
    `0000` is ambiguous (any write-nothing/hang case reproduces it); these
    recipes were chosen for structural parallelism with `vl_d0` and the
    "all-8 elements" reading of the name (e8/m4, AVL 8 → vl = 8). Both are
    deterministic on `c0b25e81` (verified in the 12-06 candidate sweep and
    the full-set run).

## Gate semantics

* The set contains **deliberate failures** (drift/fence/branch bug probes).
  The gate is *no movement* against the table above — not "all pass".
* The table is the **post-P0-2** baseline.  P0-2 (map 2dj) changed six rows, all fixes:
  `bdly_v` `000c → 000f` (its target), `brskip`/`fmark` fail-block markers now land
  (`0056`, `ffaa ffff`), `dr_st` all-zero derailment → its exact answer (`0bad 0000 0010`),
  and `fence`≡`vl_d0`/`fgap` `0056` drift-corruption → `0bad` clean fail paths (checks 5-8 of
  these programs read past the vl=4 store's end -- a generator flaw, retracted at 2dl, not the
  "store-ordered hole"; the in-range read-backs pass: `fence4chk`/`fence_m2` in `programs/`).
  `dr_2` stays `0010`; `r2` keeps `RVV_R2b_PASS` and its check words.  Switch-off
  (`bafc6ab8`): 17/18 bit-identical to `e49a4ab9`; the one mover is `r2` word0
  `0111 → 0bad` (the stalled-vector compare-bne now lands on its fail block; `0222`
  present, no `0012`, no PASS — the switch-off stall property is unchanged).
* P0-3 (`r2b_beat_delivery.md` 2dl) reproduces this table bit-exactly on both new binaries
  (`53fbc033` on, `0b1d73ac` off), with `bdly_v` `000f` and the eleven trap kinds bit-identical
  in both switch states.  The fence-family `0bad` rows above are signatures of a by-construction
  failure (their checks 5-8 read past the vl=4 store's end), documented and retracted at 2dl;
  `fence2` plus `programs/fence4chk.py`/`fence_m2.py` carry the pass-proof.
* The R2/R3 root-cause step (`r2b_beat_delivery.md` 2dm) reproduces this table bit-exactly on
  its two new binaries (`a57d13ec` on, `28108820` off) -- no row moved in either switch state,
  `bdly_v` `000f` on / all-zero off, and the eleven kinds bit-identical to the table above on
  both.  The two switch-ON-path fixes (the `idu_rvv_ready` pend term, the `rvv_mem_v0_*`
  switch mux) touch no case's path; the switch stays OFF in the tree (the default-ON flip is
  worklist item 3).
* Every case ends in `$fatal` by design ("Aborted" in the log is expected).
  The result is the `R2B sig 3000: <8 groups> vs=11` line (window
  `0x3000-0x300F`); grep additionally for `RVV_R2b_PASS` / `RVV_R2b_FAIL`.
* The pre-P0-2 baseline table is recorded at
  `r2b_beat_delivery.md:4316-4319` (step 2di, binary `c0b25e81`, HEAD
  `88a67b0` + widened sig line).  The table above is the post-P0-2 baseline
  (binary `dbe0a1e5`); the measured deltas are in the map's 2dj block.

## How to run

Staging (git-ignored): `smart_run/vwork/rvv/{bin,cases}`.

```
bash gen_rtl/rvv/regress/ab.sh smart_run/vwork/rvv/bin/vtb_sw1_<md5-8> <label>
```

`ab.sh` (tracked; the git-ignored `smart_run/vwork/rvv/bin/` copy is the working
staging) runs the 18 cases (`timeout 900` each, `+RVV_R2B_SMOKE`) and prints
one `<case> <label> <sig line>` row per case; `bdly_v` runs separately with
the same invocation shape. Rebuilds: `bash gen_rtl/rvv/regress/b.sh`
(bit-deterministic per step 2di; prints `BUILD_OK <sw> <md5-8>` and saves
`vtb_<sw>_<md5-8>`). The switch is flipped separately with
`programs/sw.py on|off`.

## The trap-harness twelve (pinned 2dk, grown 2dw)

Not part of the 18-case gate, but part of every step's acceptance ("the trap
harness's twelve kinds bit-identical in both switch states"), so their recipes
and expected signatures are pinned here too. All commands run from
`programs/`; `data.pat` is the same 147456 B zero-filled boilerplate as the 18
cases, and the run shape is the same (`cd <kind-dir> &&
./vtb_<sw>_<md5-8> +RVV_R2B_SMOKE`).

```
python3 mk_fpseq.py <out> <kind>
# kinds: ecall rmbad zerobad1 fldbad fsdbad zero2gap fstap zerobad
#        fsonly fsoffint trapok segtrap
```

Expected `R2B sig 3000` (2dk-corrected generator; identical on
`vtb_sw1_dbe0a1e5` and `vtb_sw0_bafc6ab8`):

| kind | sig | note |
|------|-----|------|
| ecall | `000b 0000 0068 0000 0000 0000 7ac0 0000` | |
| rmbad | `0002 0000 0068 0000 5153 0200 7ac0 0000` | |
| zerobad1 | `0002 0000 0068 0000 0000 0000 7ac0 0000` | |
| fldbad | `0002 0000 0068 0000 3007 0005 7ac0 0000` | |
| fsdbad | `0002 0000 0068 0000 3827 0025 7ac0 0000` | |
| zero2gap | `0002 0000 0070 0000 0000 0000 7ac0 0000` | |
| fstap | `0002 0000 0070 0000 3827 0025 7ac0 0000` | moved 2dk |
| zerobad | `0002 0000 006c 0000 0000 0000 7ac0 0000` | moved 2dk |
| fsonly | `bad0 0000 6600 0000 0084 0000 7ac0 0000` | moved 2dk |
| fsoffint | `bad0 0000 0600 0000 007c 0000 7ac0 0000` | moved 2dk |
| trapok | `bad0 0000 6600 0000 007c 0000 7ac0 0000` | moved 2dk |
| segtrap | `0002 0000 0068 0000 6407 e205 7ac0 0000` | added 2dw; re-pinned M5 2e4 |

2dk moved these five rows off the 2di table (`mk_fpseq.py`'s `csrw` built
CSRRS; funct3 is 1 now, with an encoder self-test). The other six are
bit-identical to it because `mepc+4 == mepc|(mepc+4)` at every other trap PC
in the set. The as-measured 2di values stay in `r2b_beat_delivery.md` (its
table is marked superseded for these rows); the postmortem is the 2dk section
there. Trap runs end in `$fatal` by design, same as the 18 cases.

2dw grew the family to twelve with `segtrap` -- then the fork's
temporary decoder segment trap: `vlseg2e8.v v8,(a0)` (`0x22050407`, nf=1)
was made illegal outside whole-register accesses (`op_legal_r && nf ==
3'b0` under `!f_whole_r`, `aq_rvv_decd.v`) and the row pinned the trap on
both 2dw pins (`vtb_sw1_c780897d`, `vtb_sw0_174f9bf6`): mcause 2, mepc
0x68, mtval 0x22050407, 7ac0 marker.  The trap was switch-independent by
construction -- it fired at decode, ahead of the LSU path the switch
selects.

M5 (2e4) makes segment load/store architectural, so the 2dw `nf=1`
encoding is legal now and that old pin no longer describes a trap.  The
row is kept (still the decode-legality protection row) but re-pinned to a
genuinely reserved segment encoding: `vlseg8e32.v v8,(a0)` under e8/m1
(`0xe2056407`; nf=7 => 8 fields, EEW=e32 => EMUL=4, so EMUL*NFIELDS=32
exceeds 8 and the group spans 32 registers).  The new signature is mcause
2, mepc 0x68, mtval `0xe2056407`, 7ac0 marker:
`0002 0000 0068 0000 6407 e205 7ac0 0000`, unchanged on both switch
states (decode trap ahead of the LSU path).  This is M5's one intentional
legacy-row re-pin; all other eleven trap kinds and the other 38 fpseq
legacy modes are bit-identical.  The postmortem is the 2dw section of
`r2b_beat_delivery.md` and the M5 2e4 section appended there.


## The pcqdly family (pinned 2dn, 2026-12-07)

Item 2's directed matrix, and a standing acceptance for ON-path changes from
2dn on. The generator is committed (`programs/mk_pcqdly.py`); golden comes from
the generator itself: its `EXPECT` line lists the words the sig must show, and
every unmentioned word must read zero. `data.pat` is the same 147456 B
zero-filled boilerplate as the 18 cases; the run shape is the same (`cd
<case-dir> && ./vtb_<sw>_<md5-8> +RVV_R2B_SMOKE`), and runs end in `$fatal` by
design (rc=134, "Aborted" on stderr).

```
python3 programs/mk_pcqdly.py <out> <flavor> <d> <v>
# flavors: br rvc auipc jal jalr epc
#   d: delay instructions before the consumer (0/1/2/4/8)
#   v: 0 = no vector ops, 1 = a fenced vle8.v/vadd.vi/vse8.v trio,
#      2 = the same trio unfenced (the "2cb drift" shape)
```

Golden-word semantics: `br`/`rvc` land a `0000000f` bitmask at 0x3004 with the
`5a5a` preamble check at 0x3000; `epc` writes mepc = the illegal's own pc
(0x3004) and the handler's `7ac0` landing (0x300c); `jal`/`jalr` link at
0x3008 = pc+4; `auipc` puts its result at 0x3004.

The 43 combos, and the checker (sig line -> 4 little-endian words vs EXPECT,
unmentioned words zero):

```
combo() { # flavor d v -- regen, run, check
  python3 programs/mk_pcqdly.py <dir>/inst.pat $1 $2 $3 > <gen-out> 2>&1
  (cd <dir> && timeout 300 ./vtb_<sw>_<md5-8> +RVV_R2B_SMOKE > <log> 2>&1)
  python3 <checker> "$1" "$2" "$3" <gen-out> <log>
}
for d in 0 1 2 4 8; do combo br  $d 0; combo br  $d 2; done
combo br 0 1
combo br 2 1
for d in 0 1 2 4 8; do combo rvc $d 0; done
combo rvc 0 2
combo rvc 2 2
for d in 0 2 8; do for f in auipc jal jalr epc; do combo $f $d 0; combo $f $d 2; done; done
```

Checker core (reconstructs from the two files; `sig` is the `R2B sig 3000:`
line's 8 halfwords, `g` the generator output):

```
words: every "0x(300[048c])=0x<hex>" after "EXPECT" in g -> int & 0xffffffff
got:   hws = [int(x,16) for x in sig.split()]; if len(hws)==8:
         got[0x3000+4*i] = (hws[2*i+1]<<16)|hws[2*i] for i in 0..3
FAIL iff any addr in union(words, got) differs; print flavor/d/v PASS|FAIL sig
```

The 2dn ON baseline (`vtb_sw1_ca994ac2`, measured 2026-12-07) -- 42/43:

```
br     d=0  v=0  PASS 5a5a 0000 000f 0000 0000 0000 0000 0000
br     d=0  v=2  PASS 5a5a 0000 000f 0000 0000 0000 0000 0000
br     d=1  v=0  PASS 5a5a 0000 000f 0000 0000 0000 0000 0000
br     d=1  v=2  FAIL 0000 0000 0000 0000 0000 0000 0000 0000  0x3000 exp=00005a5a got=00000000; 0x3004 exp=0000000f got=00000000
br     d=2  v=0  PASS 5a5a 0000 000f 0000 0000 0000 0000 0000
br     d=2  v=2  PASS 5a5a 0000 000f 0000 0000 0000 0000 0000
br     d=4  v=0  PASS 5a5a 0000 000f 0000 0000 0000 0000 0000
br     d=4  v=2  PASS 5a5a 0000 000f 0000 0000 0000 0000 0000
br     d=8  v=0  PASS 5a5a 0000 000f 0000 0000 0000 0000 0000
br     d=8  v=2  PASS 5a5a 0000 000f 0000 0000 0000 0000 0000
br     d=0  v=1  PASS 5a5a 0000 000f 0000 0000 0000 0000 0000
br     d=2  v=1  PASS 5a5a 0000 000f 0000 0000 0000 0000 0000
rvc    d=0  v=0  PASS 5a5a 0000 000f 0000 0000 0000 0000 0000
rvc    d=1  v=0  PASS 5a5a 0000 000f 0000 0000 0000 0000 0000
rvc    d=2  v=0  PASS 5a5a 0000 000f 0000 0000 0000 0000 0000
rvc    d=4  v=0  PASS 5a5a 0000 000f 0000 0000 0000 0000 0000
rvc    d=8  v=0  PASS 5a5a 0000 000f 0000 0000 0000 0000 0000
rvc    d=0  v=2  PASS 5a5a 0000 000f 0000 0000 0000 0000 0000
rvc    d=2  v=2  PASS 5a5a 0000 000f 0000 0000 0000 0000 0000
auipc  d=0  v=0  PASS 5a5a 0000 00a0 0000 0000 0000 0000 0000
auipc  d=0  v=2  PASS 5a5a 0000 00ac 0000 0000 0000 0000 0000
jal    d=0  v=0  PASS 5a5a 0000 000f 0000 00a4 0000 0000 0000
jal    d=0  v=2  PASS 5a5a 0000 000f 0000 00b0 0000 0000 0000
jalr   d=0  v=0  PASS 5a5a 0000 000f 0000 00ac 0000 0000 0000
jalr   d=0  v=2  PASS 5a5a 0000 000f 0000 00b8 0000 0000 0000
epc    d=0  v=0  PASS 0002 0000 00b8 0000 0000 0000 7ac0 0000
epc    d=0  v=2  PASS 0002 0000 00c4 0000 0000 0000 7ac0 0000
auipc  d=2  v=0  PASS 5a5a 0000 00a8 0000 0000 0000 0000 0000
auipc  d=2  v=2  PASS 5a5a 0000 00b4 0000 0000 0000 0000 0000
jal    d=2  v=0  PASS 5a5a 0000 000f 0000 00ac 0000 0000 0000
jal    d=2  v=2  PASS 5a5a 0000 000f 0000 00b8 0000 0000 0000
jalr   d=2  v=0  PASS 5a5a 0000 000f 0000 00b4 0000 0000 0000
jalr   d=2  v=2  PASS 5a5a 0000 000f 0000 00c0 0000 0000 0000
epc    d=2  v=0  PASS 0002 0000 00c0 0000 0000 0000 7ac0 0000
epc    d=2  v=2  PASS 0002 0000 00cc 0000 0000 0000 7ac0 0000
auipc  d=8  v=0  PASS 5a5a 0000 00c0 0000 0000 0000 0000 0000
auipc  d=8  v=2  PASS 5a5a 0000 00cc 0000 0000 0000 0000 0000
jal    d=8  v=0  PASS 5a5a 0000 000f 0000 00c4 0000 0000 0000
jal    d=8  v=2  PASS 5a5a 0000 000f 0000 00d0 0000 0000 0000
jalr   d=8  v=0  PASS 5a5a 0000 000f 0000 00cc 0000 0000 0000
jalr   d=8  v=2  PASS 5a5a 0000 000f 0000 00d8 0000 0000 0000
epc    d=8  v=0  PASS 0002 0000 00d8 0000 0000 0000 7ac0 0000
epc    d=8  v=2  PASS 0002 0000 00e4 0000 0000 0000 7ac0 0000
```

The `br d=1 v=2` row was the 2dn baseline's one FAIL -- pre-existing Bug C,
fixed as 2do (postmortem: `r2b_beat_delivery.md` 2do): the unfenced vse8's
release fold spends the still-owed vadd's retire slot, the counter runs one
vec-len below the stream, and the bne's same-cycle AG base read tgt-4 (fetch
parks at the park jal; all-zero, watchdog).  The fix -- a `drift` bracket
exported from the seq, one corrected sub-branch in the bju's `bju_ag_cur_pc`
-- flips the row to `5a5a 0000 000f` and leaves every other row's sig
unchanged: the standing ON baseline is 43/43 on `vtb_sw1_d3b74e11` (the 2dn
table above with this one row green; the rvc v=2 rows now pass through the
corrected 0xc0 path -- their pre-2do pass was the 0xbe accident, see the 2do
postmortem).  The family at OFF (br x v2, d=0/1/2, plus the fenced d=1 v=1
spot) still fails in the pre-existing mode (a trap-to-mtvec=0 loop before
any branch verdict; the 2do OFF build is byte-identical to 2dn's `999073e9`)
-- the family is ON-path development coverage, not an OFF gate: the OFF
acceptance is the pinned 18-case/kinds/smoke set above.

### M6 (2e5) re-pins and new directed rows

* `vl_all8` intentionally moved on both switch states when the F1/F2 AVL
  table closure landed: AVL=8 with e32/m1 is clamped to VLMAX=4, so the
  program now reaches its fail-block marker.  ON is
  `0bad 0000 0004 0000 0000 0000 0000 0000`; OFF is
  `0000 0000 0004 0000 0000 0000 0000 0000`.  All other 17 ab-18 rows are
  bit-identical in both switch states.
* The M6 family is 19 directed fpseq rows (11 context/CSR rows, `m6ctx_ab`
  two-context save/restore, plus the 7 P0 rows `m6alignld m6alignst
  m6misalign m6misst m6dchit m6dcfwd m6dcevict`); pins are in
  `r2b_beat_delivery.md` 2e5 and 2e5b.  M6 rows are ON-path coverage, not
  part of the OFF gate, like M4/M5.
* The three full-context rows `m6ctx m6whole m6ctx_ab` run with
  `+RVV_R2B_SMOKE +RVV_R2B_LONG` (1 ms window, needed for the 512-byte
  final compare); every other row keeps the 200 us `+RVV_R2B_SMOKE` shape.
* The `m6alignst` seed loop was corrected from five to six words so the
  0x2414 boundary check actually has its pre-filled 0xaaaaaaaa word; its pin
  is `0000 0000 6666 6666 9999 9999 7ac0 0000`.
* 2e5b review fixes: `m6ctx`/`m6whole` now compare all 512 bytes (end 0x2600)
  and fold the 64-bit mismatch into the printed low 32 bits; `m6ctx_ab` pins
  `0007 0000 00ca 0000 0000 0000 7ac0 0000 | dst2010=01 02 03 04`.

### M6 review follow-ups (2e6) -- D-cache axis, full-system exceptions, lint

* The M6 family is now 31 directed fpseq rows: the 19 above plus
  `m6dccross m6sv39s m6sv39u m6dccmo m6dcfence m6foftrig m6foftrig0
  m6axild m6axist m6axivld m6axivst m6irqmid`.  Pins and row shapes are in
  `r2b_beat_delivery.md` 2e6; M6 stays ON-path feature coverage, not part of
  the OFF gate.  The new no-arg rows are:
  * `m6dccross` `0005 0000 00e4 0000 8000 0000 0002 0000 | dst2010=c0 00 11 88`
    -- S-mode bare + PMP cross-page fault/restart, D-cache ON, handler opens
    PMP and writes SATP=0 to flush the stale UTLB denial, `dcache.call`
    before TB sampling;
  * `m6sv39s` `000d 0000 01f0 0000 8000 0000 0002 0000 | dst2010=c0 00 11 88`
    (S-mode Sv39 3-level PTW, D-cache ON, page-8 fault / map / `sfence.vma` /
    resume from vstart 2);
  * `m6sv39u` `000d 0000 01e4 0000 8000 0000 0002 0000 | dst2010=c0 00 11 88`
    (U-mode Sv39, D-cache OFF, same fault/map/resume cycle);
  * `m6dccmo` `0000 0000 0000 0000 0000 0000 0000 0000 | dst2010=c0 00 1a 81`
    -- MCOR=0x22 / `dcache.call` / `dcache.ciall` / `dcache.iall` clean and
    invalidate phases;
  * `m6dcfence` `0000 0000 0000 0000 0000 0000 0000 0000 | dst2010=c0 00 1a 81`
    -- dirty cached line + four STB miss lines + `FENCE_IORW` drain +
    `dcache.call`; run with `+RVV_FENCE_CHK`;
  * `m6foftrig` `0003 0000 00a8 0000 0000 0000 0002 0000 | dst2010=c0 00 00 00`
    and `m6foftrig0` `0003 0000 00a8 0000 0000 0000 0000 0000 |
    dst2010=c0 00 00 00` -- real mcontrol DTU trigger on FOF beat 1 / beat 0
    (size=any; cause 3, mepc 0xa8, mtval 0, vstart 2 / 0);
  * `m6axild` `0005 0000 0060 0000 0000 1f02 0000 0000 | dst2010=c0 00 00 00`
    (scalar load SLVERR, async delivery at next PC 0x60) and `m6axivld`
    `0005 0000 0090 0000 0000 1f02 0000 0000 | dst2010=c0 00 00 00` (vector
    load SLVERR at PC 0x90);
  * `m6axist` `0007 0000 0068 0000 0000 1f02 0000 0000 | dst2010=c0 00 00 00`
    and `m6axivst` `0007 0000 00a0 0000 0000 1f02 0000 0000 |
    dst2010=c0 00 00 00` -- 2e34: store SLVERR responses are consumed by
    `aq_biu_write_channel` and delivered as imprecise store/AMO access
    faults (mcause 7, mtval = write address; mepc is the imprecise retiring
    pc 0x68/0xa0), normal PASS.  Pre-2e34 these rows pinned the `bad0`
    no-trap sentinel as XFAIL because `pad_biu_bresp` had no consumer;
  * `m6irqmid` `000b 0000 0084 0000 0000 0000 0002 0000 | dst2010=c0 00 11 44`
    -- interrupt at vector element 2; run with `+RVV_IRQ_MID`.
* `mk_fpseq.py` optional third arg `dcon` prepends MHCR.DE=1
  (`addi t0,x0,2; csrw mhcr,t0`) to non-trapping rows.  On the 2e6 ON
  binary all 38 variants -- 4 EEW + 16 M3 mask/strided/indexed + 18 M5
  segment rows -- match their cache-OFF programs bit-for-bit (`DCON-OK`).
  Trap rows with absolute-EPC pins are excluded from `dcon` because the two
  prepended words shift code addresses.
* New TB opt-in plusargs in `smart_run/logical/tb/tb.v` and
  `smart_run/logical/axi/axi_slave128.v` (default behavior unchanged):
  `+RVV_FENCE_CHK` checks CP0 fence completion sees LSU/STB drained;
  `+RVV_IRQ_MID` forces MEIP once ele>=2 during a walk; `+RVV_DBG_DTU`
  traces DTU/vector-trigger state; `+RVV_AXI_RAND` inserts deterministic
  random R latency, W-ready gaps, and B delay.  Eight rows
  (`m6dchit m6dcfwd m6dcevict m6dccross m6sv39s m6sv39u m6dcfence m6irqmid`)
  pass with `+RVV_AXI_RAND` and unchanged pins.
* 6.4 lint audit: `run_core_lint.sh` PASS with 0 errors and 233 non-timescale
  warnings, none above the unchanged `lint_baseline.txt` (PINMISSING 6,
  WIDTHEXPAND 168, WIDTHTRUNC 21; TIMESCALEMOD 98 excluded).  The fixes are
  the `aq_lsu_vsplit.v` 24-bit subtraction and the `tb.v` debug-probe casts
  listed in `r2b_beat_delivery.md` 2e6.

### M6 review round 2 (2e7) -- interrupt commit boundaries, true S-mode rows, XFAIL

* The M6 family grows to 46 rows: the 31 rows of 2e6 (with `m6irqmid`
  re-pinned after the commit-boundary fix and bit63 handler split) plus
  `m6irqmask m6irqidx m6irqseg m6irqfo m6irqstore` and the true S-mode rows
  `m6sspfload m6ssv39u m6sstore m6snonid m6sa0 m6sd0 m6sro m6ssum m6sasid
  m6stimer`.  Pins are in `r2b_beat_delivery.md` 2e7.  `m6irqmid` and the
  five other IRQ rows run with `+RVV_IRQ_MID`; the TB hook waits for a
  non-zero `MSCRATCH` arm written just before the target vector instruction.
  Their handlers fold `mcause[63]` into bit 31 of `R2B sig 3000` word 3, so
  the pins carry `8000` in the final 16-bit group (interrupt-valid check,
  not only low cause id).
* New IRQ rows exercise the sequencer commit-boundary policy across
  strided (`m6irqmid`), masked (`m6irqmask`), indexed with allowed
  `vd==vs2` overlap (`m6irqidx`), segment (`m6irqseg`), FOF (`m6irqfo`) and
  store with handler source rewrite/vstart restore (`m6irqstore`).
  `tb_aq_rvv_lsu_seq.v` additionally injects a level IRQ at every cycle of
  every walk across beat load/store/FOF, masked, strided, indexed, segment
  and combined segment forms (16 walk configurations, all FSM states
  0..10); it asserts the trap only appears at a commit boundary, `vl_upval`
  equals committed elements/tuples, segment field count is a tuple multiple,
  and no commit continues after abort (12,061 checks).
* S-mode rows use a true `stvec` handler with `medeleg` (load/store page
  faults) / `mideleg` (STI) instead of an M-mode handler:
  `m6sspfload`/`m6sstore` delegate causes 13/15 and resume from vstart 2;
  `m6ssv39u` delegates a U-mode RVV page fault to the S handler (SPP=0,
  SUM=1) and resumes U-mode; `m6snonid` maps VA 0x9000 -> PA 0x8000;
  `m6sa0`/`m6sd0`/`m6sro` observe A=0 load, D=0 store and W=0 store faults
  and verify the hardware leaves the PTE unchanged; `m6ssum` faults with
  SUM=0 then resumes after the S handler sets SUM=1; `m6sasid` checks ASID
  switching, ASID-only vs all-entry `sfence.vma` and global-page survival;
  `m6stimer` programs the hardware CLINT `STIMECMP0` at `0x400400D000` and
  takes a delegated S-mode timer interrupt (`scause=5`, bit63 folded into
  word3).
* `m6axist` and `m6axivst` were explicitly **XFAIL** in the gate runner
  (`xfail=2 m6axist,m6axivst`), not normal PASS: `pad_biu_bresp` is
  generated by `axi2ahb.v` but was unconsumed by `aq_biu_write_channel.v`.
  **Closed in 2e34**: the B response is consumed and both rows re-pin to
  mcause-7 imprecise store/AMO access-fault signatures as normal PASS; see
  the README 2e34 section and `r2b_beat_delivery.md` P1 for the
  implementation and the `aq_rtu_retire` asynchronous-ack correction.

### A3 full-core arithmetic differential rows (2e12)

`programs/mk_fpseq.py` carries 24 A3 rows whose 16-byte `0x3000` signatures
are differential against `qemu-riscv64` (pins in `qemu/a3_ref_pins.txt`;
driver `qemu/run_a3_qemu.py`, also called by `run_all.sh` in QEMU-pins mode):

| group | rows | coverage |
|---|---|---|
| widening add/sub | `a3vwadd a3vwaddw a3vwaddx a3vwaddwx` | `vwadd[u]/vwsub[u]` `.vv/.vx/.wv/.wx` at e32/m2, dest m4 groups |
| widening shift/ext | `a3vwsll a3ext a3ext8` | `vwsll.vv/.vx/.vi` incl. e32 6-bit shifts; `vzext/vsext.vf2/.vf4/.vf8`; e32/m8 LMUL=8 dest + highest-part overlap |
| narrowing | `a3narrow a3narrowx a3narrowni a3frac` | `vnsrl/vnsra/vnclip[u]` `.wv/.wx/.wi`, shifts >= SEW, lowest-part overlap, fractional e16/mf2 + e8/mf2 |
| boundaries | `a3maxgrp a3lmul8` | e32/m4->EMUL8 widening add, e8/m4->EMUL8 widening MUL, e16/m4 narrowing from EMUL8; e8/m8 vl128 vsmul |
| vsmul/round/sat | `a3vsmul a3vsmulx a3vsmul64` | all four vxrm modes, vcsr/vxsat readback, vxsat sticky set/write/clear, e64/e32 saturation |
| widening multiply/MAC | `a3wmul a3wmulx a3wmacc a3wmaccx` | `vwmulu/vwmulsu/vwmul` and `vwmacc[u,su,us]` `.vv/.vx`, signed/unsigned roles and scalar negative operands |
| interleave/context | `a3interleave a3ctx` | scalar MUL/MULH + scalar FP add/mul interleaved with RVV widening multiply/MAC/vsmul; save/restore v8..v10 + vtype/vl/vstart/vcsr around A3 ops |
| IRQ/flush | `a3irq a3flush` | `+RVV_IRQ_ARITH` forces MEIP while `aq_rvv_math_engine` is busy (`0x80000b00` status); younger illegal trap after in-flight vsmul must not cancel older result (`0x00020000` status) |

The QEMU reference runs the exact generated instruction words at 0x1000 (same
data/signature addresses) after NOPing the mstatus enable; the two privileged
rows additionally NOP privileged CSR ops/MRET/park and (for `a3flush`) the
faulting zero word while checking only words 0..2, with word 3 checked against
the architectural trap expectation.  All 24 ON full-core signatures match
QEMU; the existing 188-row ON battery stays bit-identical to 2e10.
