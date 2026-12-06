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

## The trap-harness eleven (pinned 2dk)

Not part of the 18-case gate, but part of every step's acceptance ("the trap
harness's eleven kinds bit-identical in both switch states"), so their recipes
and expected signatures are pinned here too. All commands run from
`programs/`; `data.pat` is the same 147456 B zero-filled boilerplate as the 18
cases, and the run shape is the same (`cd <kind-dir> &&
./vtb_<sw>_<md5-8> +RVV_R2B_SMOKE`).

```
python3 mk_fpseq.py <out> <kind>
# kinds: ecall rmbad zerobad1 fldbad fsdbad zero2gap fstap zerobad
#        fsonly fsoffint trapok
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

2dk moved these five rows off the 2di table (`mk_fpseq.py`'s `csrw` built
CSRRS; funct3 is 1 now, with an encoder self-test). The other six are
bit-identical to it because `mepc+4 == mepc|(mepc+4)` at every other trap PC
in the set. The as-measured 2di values stay in `r2b_beat_delivery.md` (its
table is marked superseded for these rows); the postmortem is the 2dk section
there. Trap runs end in `$fatal` by design, same as the 18 cases.
