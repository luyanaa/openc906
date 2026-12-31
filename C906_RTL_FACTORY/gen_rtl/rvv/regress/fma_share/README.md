# Scalar/vector FMA sharing: measurement

This directory holds the measurement that decides whether the scalar FP
FMA unit and the vector FP FMA engine should share their arithmetic
core.  Nothing here is RTL that ships: it is a *measurement* of two
structures built from the real RTL modules.

## The four-layer model

The proposed split is

1. per-domain input semantic adapters,
2. one unified product generation layer,
3. a shareable align / add-sub / normalize / round core,
4. per-domain result and flag adapters.

Layers 1 and 4 stay per domain by construction (the scalar unit has a
legacy-exact NaN propagation layer and its own writeback/flag slot, the
vector engine has per-lane flags folded into a sticky per-instruction
word).  The status of layers 2 and 3 in the current RTL:

| layer | state | evidence |
|-------|-------|----------|
| 2: product generation | **already shared** | `aq_rvv_shared_mdu` feeds both clients (scalar = client 1, vector = client 2) from one `aq_rvv_prod_kernel` (in-core 11,433 LUT / 534 DFF) |
| 3: align/add/normalize/round | duplicated | one `aq_rvv_fp_fma_top` per client instance |

Duplicated layer-3 instances in the full core (2e31 hierarchical
synthesis, `out/ppa_base/57f8419/summary.txt`):

| format | instance area | instances | owner |
|--------|---------------:|----------:|-------|
| FP16 | 2,687 LUT | 2 | vector `vfp16_0/1` |
| FP32 | 4,817 LUT | 3 | scalar `ufma32`, vector `vfp32_0/1` |
| FP64 | 9,862 LUT | 2 | scalar `ufma64`, vector `vfp64` |

The scalar unit as a whole is 15,378 LUT (its own ufma32 + ufma64 plus
699 LUT of capture/FSM/NaN-layer/writeback logic).

**The legacy-exact NaN layer is not the blocker.**  An ablation of
`aq_rvv_scalar_fma` (module-isolated, deterministic recipe, 17,652 LUT
with both cores) gives:

| variant | LUT |
|---------|---:|
| both cores, legacy-exact NaN layer | 17,652 |
| both cores, NaN layer removed | 17,206 |
| => the NaN layer costs | **446** |
| the unit's own logic (no cores) | ~195 |

So the earlier note that "scalar/vector FMA sharing is blocked by the
legacy-exact NaN layer in `aq_rvv_scalar_fma`" is **wrong**: the NaN
layer is 446 LUT, it belongs to layer 4, and it can stay per domain.

## The measurement

Only FP64 is a candidate for sharing:

* FP32 cannot be shared without halving the vector FP32 rate (the vector
  engine evaluates **2 elements per beat** with two FP32 cores, so a
  shared core would give it one);
* FP16 exists only in the vector engine (the scalar unit has no FP16
  core), so there is nothing to share;
* FP64 is 1 element per beat in the vector engine, so a shared lane
  would not slow the vector down.

Two structures are built from the real RTL modules and synthesised with
the same recipe (`read_verilog; hierarchy -check; flatten;
synth_gowin -noalu; stat; write_json`, Gowin `LUT1..LUT4` counted as
LUT, `MUX2_LUT5..LUT8` counted as mux):

* **`proto_dup`** - today's structure: the real `aq_rvv_scalar_fma`
  (which owns `ufma32` *and* `ufma64`) plus the vector engine's own
  FP64 `aq_rvv_fp_fma_top`.
* **`proto_shared`** - the 4-layer split candidate: the real
  `aq_rvv_scalar_fma` with its FP64 core removed
  (`make_nocore.py` generates `aq_rvv_scalar_fma_nocore64.v`, the unit
  with the core's operands leaving as ports and its result/flags coming
  back in; nothing else is changed) plus **one** shared
  `aq_rvv_fp_fma_top` and a **registered** grant.  The grant is a flop
  output, as a real arbitration would be, so the owner mux is a single
  mux level in front of the core and the grant logic is not on the
  shared path.

Both prototypes drive their clients from the same stimulus module
(`proto_stim`), so the difference between them is the price of the
sharing and nothing else.

### Result

```
proto_dup     LUT= 18765 DFF=  409 mux=11769 | scalar wb flop-D= 67975 ps | vector result net=107084 ps
proto_shared  LUT= 14226 DFF=  538 mux= 7577 | scalar wb flop-D= 69056 ps | vector result net=103213 ps
shared - duplicated: LUT= -4539 DFF= +129 mux=-4192 | scalar path +1081 ps (+1.6%) | vector path -3871 ps
```

* area: **-4,539 LUT (-24.2% of the prototype)**, at the price of 129
  arbitration flops;
* scalar critical path (capture flop -> shared core -> legacy NaN layer
  -> writeback flop): **+1,081 ps, i.e. +1.6%** - the owner mux in front
  of the core;
* vector result path: -3,871 ps (the shared core sees one client at a
  time instead of two independent ones).

### Scaling to the core

The prototype's absolute LUT counts are not the core's (the prototype is
only the FP datapath), so the saving has to be scaled by the *core
instance* that is removed: one in-core FP64 `aq_rvv_fp_fma_top` is 9,862
LUT and the prototype removes 4,539 LUT net of the arbitration for a
comparable pair, i.e. roughly a third of one instance.  On the 2e31
core (330,761 LUT) that is **~3.5k LUT, about 1.1% of the core**.  The
FP32 variant (scalar `ufma32` borrowing a vector lane) would be of the
same order, but it halves the vector FP32 rate, so it is rejected.

### Verdict

The four-layer split is *feasible* - the NaN layer is not in the way and
the shared core is a single mux level away from the scalar.  But on the
criterion that was set for it (synthesis area and scalar critical path)
it is a **marginal trade**:

* ~1.1% of the core area for FP64 sharing (~2% if FP32 were also
  shared, which halves the vector FP32 rate and is therefore rejected);
* +1.6% on the scalar FP64 critical path, and only if the scalar FP
  path happens to be the core's critical path at all;
* a new cross-domain protocol that does not exist today: the scalar
  unit is single-outstanding with its own capture/kill/flush FSM, the
  vector engine is beat-queued with a 2-beat FP32 pipeline, and a
  shared core needs a grant/stall handshake *between* the two domains
  (the vector engine would have to stall its FP pipeline while the
  scalar owns the core, and the scalar would have to wait for the
  vector lane to drain);
* FP64 throughput contention: a scalar FP64 op issued while the vector
  is streaming FP64 would stall.

A ~1% area gain does not pay for a new cross-domain stall protocol in
the scalar pipeline, so **the sharing is deferred**.  If a later step
needs the area, FP64 with a registered grant is the only candidate that
does not cost throughput.

## Reproducing

```
cd C906_RTL_FACTORY/gen_rtl/rvv/regress/fma_share
python3 measure_fma_share.py          # synthesise and measure (~10 min)
python3 measure_fma_share.py --reuse  # reuse the cached netlists
```

The generated `*.json` netlists and the generated
`aq_rvv_scalar_fma_nocore64.v` are build products and are not tracked.
