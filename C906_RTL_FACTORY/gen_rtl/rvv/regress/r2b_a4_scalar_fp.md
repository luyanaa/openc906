# A4 scalar FP MUL/FMA cutover -- design sketch

Status: design draft rev2, oracle-reviewed (pre-RTL).  Milestone A4 of the
Unified Math mainline:
scalar FMUL/FMADD-family arithmetic moves off the legacy `aq_vfmau_top`
fixed pipe onto the unified raw product kernel (`aq_rvv_prod_kernel`,
client 1) plus the `aq_rvv_fp_fma_top` combinational pack path, behind an
equivalence switch, exactly as B4 did for scalar FP load/store
(`rvv_mem_via_lsu`).

## Scope

- In scope: scalar `fmul/fmadd/fmsub/fnmsub/fnmadd` single and double
  (`EU_FMAU` ops whose fmt bits are SINGLE/DOUBLE, `aq_idu_cfig.h:954-967`).
- Out of scope in A4: half/bf16 forms (`FUNC_FM*H`, bit [4]=0 in fmt field)
  stay on the legacy vfmau -- qemu rv64 user-mode zfh coverage is absent
  from the harness, so half ops cannot be equivalence-tested; they keep
  their legacy datapath and remain a known issue for full vfmau deletion.
  FADD/FSUB (vfalu), FCVT/FSPU, FDIV/FSQRT (vfdsu) are untouched.
- Scalar FP load/store, forwarding, WBT, retirement and fflags plumbing
  are untouched except for the integration points listed below.

## Architecture: FDSU-pattern interception inside VIQ0

`aq_fdsu` is the existing template for a variable-latency scalar FP unit
in this pipeline (`vdsp/rtl/aq_vpu_viq_dp.v`, `aq_vpu_fwd_wb_rbus.v`):

1. VIQ0 holds the op at EX1 while the unit is busy (new
   `ex1_ufma_stall = ex1_fmau_sel && ufma_switch && (S/D fmt) &&
   ufma_busy`, ORed beside `ex1_div_stall`; half ops are excluded so they
   take the legacy vfmau path unchanged).
2. Once accepted, the op does NOT enter EX2..EX5, exactly like gp3/FDSU:
   every gp3 drop term gains the ufma term, not just the three obvious
   ones: `ex1_stall` (:665, gp3 bypasses ex2_stall), the EX2 clock enables
   (:769,:806), the EX2 valid (:802) and the EX2 data capture (:831).
   Acceptance is qualified by `!ex1_stall` (in particular the denormal
   replay cycle must NOT accept -- otherwise the op double-issues); on the
   accept edge the op leaves EX1, exactly like FDSU.
   The legacy `aq_vfmau` must also be suppressed for intercepted ops:
   its EX1 pipe-down clocks data/special registers independently of VIQ
   EX2 valid (`aq_vfmau_ctrl.v:147-149`, `aq_vfmau_dp.v:355,377`), so an
   intercepted op would otherwise poison the next legacy half-precision
   FMAU op's EX2 data.  A `ufma_intercept` input forces vfmau's
   ex1_inst_vld/pipe_down low for intercepted S/D ops (half ops are not
   intercepted and keep the legacy pipe).
3. The new unit `aq_rvv_scalar_fma` captures func/rm/srcv0/1/2 from the
   EX1 broadcast (group-0 unit wires, `aq_vpu_group_unit.v`) plus
   `viq0_xx_ex1_vreg[6:2]` (the FDSU destination-index channel,
   `aq_vpu_top.v:728`) and dstf/dste qualifiers exported from VIQ --
   the group broadcast does not carry them.
4. The result returns through a new dedicated rbus port
   (`ufma_rbus_fpr_wb_req/data/index` + `ufma_rbus_fflags[_vld]`),
   arbitrated in `aq_vpu_fwd_wb_rbus.v` one slot below vfdsu:
   priority `vlsu > vfdsu > ufma > viq0 ex5 > ex4 > ex3 > viq1 ex3`.
   This is a widening edit of the whole slot vector, not one line:
   `fpr_wb_sel` 6->7 bits (:414-419), grant masks (:389-392; ufma's grant
   depends only on higher-priority slots, never on its own req), the
   data/index muxes (:421-455), `fpr_wb_clk_en` (:468), the wb0 non-VLSU
   mask (:499 -- ufma IS a wb0/non-vlsu slot, keeping wbt cnt=0), the
   forward outputs (:459-461) and the fflags OR (:370-381).  The unit
   deasserts req the cycle after `req & grant` and holds result stable
   until then; WBT clears one cycle after grant through the registered
   wb0, same as viq/FDSU writebacks.
5. `vpu_rtu_no_op` gains `!ufma_busy` (`aq_vpu_fwd_wb_rbus.v:527`) so the
   CP0-fence / flush pipeline-empty ordering keeps its meaning: CSRR
   fflags/fcsr/frm, debug halt and BE flush still drain scalar FP work
   before proceeding, matching the legacy drain semantics.
6. fflags merge into `vpu_rtu_fflag` as a new OR term
   (`aq_vpu_fwd_wb_rbus.v:370-381`); sticky accumulation in cp0 is
   untouched.

The unit itself lives in `rvv/rtl/aq_rvv_scalar_fma.v` (unified-math
family), is instantiated in `vdsp/rtl/aq_vpu_top.v` beside `x_aq_vfmau_top`,
and only its product-kernel handshake (valid/ready/mode/a/b in,
valid/ready+shared 128-bit prod out, about 8+135 wires) is routed up
through `aq_core.v` to the kernel client-1 port exported from
`x_aq_rvv_shared_mdu` (`aq_core.v:2702`).

Internal structure (single outstanding op, FDSU-like):

```
accept (EX1 edge) -> capture op/operands
  -> unpack a/b significands (aq_rvv_fp_unpack)
  -> kernel client-1 request: mode 5 (FP32, tile0 24x24 -> prod[47:0])
     or mode 1 (FP64 53x53 -> prod[105:0]); flushable = 0
  -> on kernel response: combinational aq_rvv_fp_fma_top
     (FP32 W=75 or FP64 W=162 instance by captured fmt) with
     sign-manipulated operands
  -> register result+fflags; hold WB request until rbus grant
```

Sign manipulation (RISC-V): FMSUB/FNMSUB flip the c operand sign bit;
FNMSUB/FNMADD additionally flip the product sign -- implemented by
flipping the a_fp sign bit input to the pack top (exact for all inputs
including NaN, whose sign is irrelevant to propagation semantics here).
`fma`=1 for the four fused forms, 0 for FMUL (c operand ignored).

Latency becomes variable (~3-6 cycles) instead of fixed EX2-EX5; this is
invisible architecturally because retirement already happens at EX1
dispatch and all ordering is by the WBT/forward/fflags-drain machinery.
Throughput becomes one FMUL/FMA op in flight at a time (legacy vfmau is
fully pipelined): accepted as a documented A4 regression -- independent-
op scalar FP FMUL/FMA throughput drops; correctness and the dependency
chains used by the benches are unaffected.  Pipelining the unit is a
post-A4 PPA-driven candidate.

## shared_mdu client-1 redesign incl. acceptance handshake (prerequisite)

Oracle finding: the current `aq_rvv_shared_mdu` fires scalar/vector
requests (`shared_mdu.v:71-76`) without checking `aq_rvv_int_mdu`'s
`req_ready` (`int_mdu.v:111-115` is low for multiplies whenever kernel
c0 is busy).  Today this cannot wedge (nothing else occupies the kernel
long), but with a live client-1 it deadlocks permanently -- and it is
already a latent bug for a scalar multiply arriving during a flush
(kernel `c0_req_ready` has `~flush` while `scl_fire` does not).

Redesign:

- Acceptance handshake: `scalar_ready`/`vec_ready`/`scl_fire`/`vec_fire`
  are gated by actual int-MDU acceptance.  Implementation must avoid a
  valid->ready combinational loop on the scalar IU path (the documented
  constraint): `scalar_ready` may depend on int-MDU/kernel state but not
  on `scalar_valid`.  Where `int_mdu.req_ready` depends on the op (div
  vs multiply), the arbitration-fixed client select determines which op
  is relevant -- this is implementable because only one client can fire.
- `c0_req_flushable` is driven per request from the accept-time client
  select (scalar int work -> 0, vector engine work -> 1), NOT from the
  registered owner latch: on the first acceptance edge the owner is not
  yet visible.
- `u_prod.flush` becomes the plain backend `flush`; the kernel kills
  exactly requests captured with flushable=1 (vector) and drains scalar
  int (c0 flushable=0) and scalar FP (c1 flushable=0) work by itself.
- `aq_rvv_int_mdu` keeps `kern_flush = flush & own_vec_r`: a vector-owned
  int-MDU transaction dies with a vector flush even when the kernel has
  already moved on; scalar-owned MDU state never coincides with
  own_vec_r.  Killing int_mdu mid-transaction leaks nothing: an
  already-consumed c0 response lives in int_mdu's own resp register,
  and an in-flight vector c0 is killed inside the kernel.
- Kernel client-1 ports are exported from shared_mdu and routed to the
  scalar FMA unit in the VPU; c1 requests carry `flushable=0` always.
- Flush-during-X unit TB matrix (extended tb_aq_rvv_shared_mdu/prod):
  scalar c0 in flight -> drains to response across flush; vector c0 in
  flight -> killed, no response; c1 FP pattern in flight -> drains; new
  request during kernel-busy -> not accepted until kernel ready; scalar
  multiply during flush -> not accepted.

## Async-flush (debug halt) drain contract

`rtu_yy_xx_flush` also asserts WITHOUT waiting for pipeline-empty on
`halt_req_dm_async` (`aq_rtu_retire.v:939-940,977-978`), together with
`rtu_yy_xx_async_flush`, which clears VIQ/WBT state.  Therefore the
scalar FMA unit must implement, on flush:

- cancel any not-yet-accepted c1 request (it simply never issues);
- for an already-accepted c1 request: keep draining the kernel -- assert
  `c1_resp_ready` when the response arrives, discard the result, suppress
  FPR writeback and fflags, and only then clear busy.  The unit must NOT
  hard-reset its kernel-transaction state on flush (that wedges the
  kernel: `active_r` held forever because nobody consumes the response).
  The WB/dirty/result-side state may be killed; the kernel-side drain
  FSM may not.

## Legacy semantic replication requirements

Bit-equivalence against the legacy vfmau path demands (oracle-corrected):

1. NaN propagation, exact legacy priority `snan0 > snan1 > snan2 > qnan0
   > qnan1 > qnan2` (aq_vfmau_special_judge_double.v:412-419), payload =
   the ORIGINAL operand bits including sign, quiet bit forced
   (special_judge:485-495,558-561).  Canonical positive qNaN when:
   input is a canonical/misboxed NaN (cNaN: a scalar single whose upper
   32 bits are not all-ones, aq_vpu_srcv_type.v:143-155), when
   `fxcr_dqnan=0`, or for invalid-op results (inf*0, inf-inf).
   Because the original NaN sign is preserved, sign manipulation for
   FMSUB/FNMSUB/FNMADD must apply only to the numeric/inf path: raw
   operand bits feed the NaN selection layer, sign-flipped operands feed
   the arithmetic path.  sNaN inputs raise NV independently
   (special_judge:376-385), including when a qNaN is also present; FMUL
   ignores the c operand entirely.  This layer lives in the scalar
   wrapper (`aq_rvv_scalar_fma`), NOT in the shared `aq_rvv_fp_fma_top`,
   which keeps IEEE-canonical behavior for the future vector FP (A5)
   path; `cp0_vpu_xx_dqnan` is plumbed to the wrapper.
2. FP32 input NaN-boxing check: each input must be classified through
   the full 64-bit FPR value (`fp[63:32]==32'hffffffff` for a valid
   boxed single) before the 32-bit unpack -- a misboxed input is a
   canonical-NaN input.
3. Denormal inputs are exact (no FTZ); the unified wide-FMA path handles
   them through significand/exponent normalization.  The VIQ
   `ex1_fp_denormal_stall`/`id_reg` replay stays as-is for intercepted
   ops -- harmless one-cycle cost; the new unit ignores id_reg.
4. FP32 result NaN-boxing: `{32'hffffffff, res32}` written to the FPR
   (aq_vfmau_mult_double.v:862-874, special_judge:541-560).
5. Rounding modes all five (RNE/RTZ/RDN/RUP/RMM): `aq_rvv_fp_pack`/
   `pack_grad` implement rm sign rules; unit vectors today cover only
   RNE -- extended rm-sweep vectors are part of this milestone.  Two
   correctness defects in the helper must be fixed first
   (they are wrong even for pure IEEE vector use):
   - exact cancellation sign of zero: legacy/IEEE give +0 except RDN
     (-0); `aq_rvv_fp_fma_top.v:118` currently emits the product sign
     (aq_rvv_fma_wide `prod_ge` path) -- fix in the helper.
   - `addend_far`/`prod_far` bypasses: under RUP/RDN a tiny nonzero
     term still moves a tie/exact dominant term one ulp in the rounding
     direction; the current bypass returns the dominant operand with
     only NX set (:71-75,116-128) -- fix sign/direction-aware rounding
     in the helper.
   - opposite-sign zero sum: c zero + zero product must apply the
     add-rounding rule (+0 except RDN), not blindly prod_sign
     (aq_rvv_fp_special.v:47-53 vs legacy special_judge:436-437).
6. fflags semantics: NV/OF/UF/NX from the pack path; DZ never for
   mul/fma; bit order `{nv,dz,of,uf,nx}` matching the rbus merge.

## Verification plan (equivalence gates)

1. Unit: `tb_aq_rvv_scalar_fma` -- directed + random vectors across
   FP32/FP64 x {fmul,fmadd,fmsub,fnmsub,fnmadd} x 5 rounding modes x
   specials/NaN-payload propagation/subnormals; oracle from C library /
   SoftFloat-style generation (fma_vectors.vh pattern, regenerated with
   rm sweep).  Kernel-contention corner cases in the shared_mdu/prod
   unit TBs.
2. Architecture differential: new `mk_fpseq.py` scalar-FP arithmetic
   modes (fpfma*, dependency chains, rm sweeps via fcsr writes,
   NaN-payload inputs, subnormal inputs/outputs, interleaving with
   scalar MUL/div and vector ops to stress kernel arbitration) executed
   under qemu-riscv64 and pinned in `qemu/a4_ref_pins.txt` through a
   `run_a4_qemu.py` modeled on `run_a3_qemu.py`; RTL signatures must
   match on the ON binary.
3. ON/OFF switch bit-equivalence: the existing 188-row ON / 59-row OFF
   battery methodology -- same program binary, legacy-path vs new-path
   RTL builds, bit-identical signatures (harness details settled during
   implementation, mirroring the rvv_mem_via_lsu B4 equivalence).
4. Preserved gates: `run_unit.sh` (76+x passed incl. five generator
   --check), full-core elaboration + `run_core_lint.sh` PASS, matrix/
   kinds/smoke as in 2e11-2e13, A3 differential (`run_a3_qemu.py`)
   bit-identical.
5. PPA: no net-area claim for A4 in this milestone beyond a flat-flow
   `run_core_ppa.sh` spot check vs 3f0edef (vfmau is still instantiated
   for half ops, so deletion savings are deferred).

## Known issues / deferred

- Half/bf16 FMUL/FMA remain on legacy vfmau; vfmau deletion is post-A4
  (needs zfh-capable oracle coverage).
- Single-outstanding throughput regression for independent scalar FMUL/
  FMA bursts (vs fully pipelined vfmau); dynamic metrics unmeasured.
- `aq_rvv_fp_fma_top` header comment re gradual subnormals is stale
  (implemented in 8d88e12); fix as part of the RTL pass.
- Vector FP (A5) will reuse `aq_rvv_fp_fma_top` with canonical-NaN
  behavior; the scalar propagation layer must stay scalar-only.
