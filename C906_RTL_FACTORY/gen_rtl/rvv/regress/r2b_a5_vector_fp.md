# A5: vector FP FMUL/FMA on the unified math engine — design draft rev1

Status: design draft rev2, oracle-reviewed.  Scope fixed with the user:
vector FMUL/FMA family only (no FADD/FCVT/FDIV/FSPU/compare), .vv AND
.vf forms both in scope (user decision after oracle review).

## 0. Situation (verified by recon, 12-24)

Vector FP instructions do not execute today: `aq_rvv_isa_tbl.v` has
integer rows only, the legacy vector VPU path is disabled
(`aq_vpu_top.v` handle_double_vpu=0, viq1 tied off), and
`aq_rvv_p2g_top.v` traps every legal-but-unsupported vector op.  The
legacy vfmau is scalar-only.  A5 is therefore NEW enablement, not a
cutover: qemu-riscv64 (10.0.13, zvfh verified working) is the sole
oracle, and there is no ON/OFF equivalence battery.  A switch is still
wired (trap when off, execute when on) so experiments can bisect.

## 1. Instruction scope

OPFVV + OPFVF forms:

| funct6 | ops |
|--------|-----|
| 0x24 | vfmul.vv/.vf |
| 0x28-0x2f | vfmadd/vfnmadd/vfmsub/vfnmsub/vfmacc/vfnmacc/vfmsac/vfnmsac |
| 0x38 | vfwmul.vv/.vf |
| 0x3c-0x3f | vfwmacc/vfwnmacc/vfwmsac/vfwnmsac |

Element widths: e16, e32, e64 for non-widening; widening e16->e32 and
e32->e64.  (qemu covers all with zvfh=true; decode already legalizes
SEW in [1,2] for widening and SEW>=1 otherwise.)  vf scalar operand is
the fp scalar register replicated per element; for vf e16 the operand
uses the low 16 bits of the fp register (RISC-V NaN-boxing rules: the
register holds a NaN-boxed half, low bits are the value).

Sign-manipulation encoding identical to scalar A4: product flip = neg,
addend flip = neg^sub; flips never apply to NaN propagation.  The
madd/msub vs macc/msac families differ only in which operand is the
accumulator addend (addend = vd-old for *acc forms, vs1/vs2-positioned
for *add forms) — exactly as decode's f_acc_r already arranges sources.

## 2. Datapath architecture

Per 64-bit beat, elements are independent FP FMAs.  The kernel gives
raw significand products; `aq_rvv_fp_fma_top` instances complete them:

| width | elements/beat | kernel mode | fp_fma_top instances | passes/beat |
|-------|---------------|-------------|----------------------|-------------|
| e64   | 1  | 1 (64x64, 2-cycle) | 1x FP64 (EXP_W=11,FRAC_W=52) | 1 |
| e32   | 2  | 5 (2x FP32 sigs)   | 2x FP32               | 1 |
| e16   | 4  | 6 (2x FP16 sigs in tile0) | 2x FP16 (NEW EXP_W=5,FRAC_W=10 instance) | 2 |

e16 note: mode 6 produces only two 22-bit FP16 significand products per
kernel pass, so an e16 beat takes TWO kernel passes (elements 0-1 then
2-3).  The FP16 fp_fma_top instance is parameter-identical logic to the
proven FP32/FP64 ones; FP32 pairs use both tiles as in scalar mode 5
already validated.  Widening reuses the SAME product path: the
significand product width of the narrow input is what matters
(24x24 -> mode 5 slot, 11x11 -> mode 6 slot); the fp_fma_top instance
is built for the WIDE output format and takes the raw narrow product
exactly as scalar FP64 takes its 106-bit product.  Exponent geometry:
the wide format's exponent field is wide enough that narrow-input
products never overflow/underflow intermediate range except through the
final rounding — handled inside fp_fma_top exactly like scalar.
e16 widening: 2 elements out per beat-pass at e32 out; e32 widening:
1 element per pass at e64 out.  Beat-phase accumulation across the
destination beat pairs follows the existing integer widening precedent
(`req_sew[2]` destination beat phase, two source beats per destination
beat geometry is already generalized in beat_seq).

The FMA alignment/addend path inside fp_fma_top is combinational and
element-local; the accumulator addend is the vd-old element for *acc
forms or the third-source element for *add forms — both arrive through
the standard three-descriptor operand collection (A0/A1 contract
unchanged: srcv2 carries the accumulator/second-source beat).

## 3. Engine integration

- `aq_rvv_isa_tbl.v` / `aq_rvv_uop_map.v`: new FP rows mapping the
  funct6 table above to new RVV_FPU_* opcodes; supported=1 only when
  the A5 switch is on (compile-time constant wire
  `rvv_vector_fp_ufma` in aq_core.v mirroring the A4 mechanism).
  OFF behavior must preserve today's exact trap behavior.
- `aq_rvv_decd.v`: no decode changes needed (forms/legality/EEW
  metadata already correct); verify f_acc/srcv2 wiring feeds the
  unified path.
- `aq_rvv_math_engine.v`: new FP execution mode — for FP rows the
  engine issues kernel client-0 requests in FP modes (1/5/6) instead
  of integer modes, drives the fp_fma_top column with per-element
  a/b/c slices + mask-active flags, gathers element results + fflags,
  and merges into the writeback beat through the existing merge_beat
  (undisturbed tail/mask policy unchanged).  rm comes from cp0 frm
  (dynamic; RVV has no static-rm encoding).
- fflags: per-element flags OR-reduced across the whole instruction and
  merged into the architectural fflags once at instruction completion
  through the existing engine completion path (vector FP has no
  per-element trap; flags are sticky-accumulate exactly like scalar).
  Need to verify the engine's completion/writeback path can carry a
  5-bit fflags payload to cp0 — the scalar ufma rbus slot mechanism
  does not apply (this is the math engine, not the VIQ scalar path).
  OPEN: inspect how vector integer vxsat reaches cp0 today and mirror
  that mechanism.
- NaN semantics: canonical NaN only (fp_fma_top intrinsic behavior).
  This matches the RISC-V vector spec mandate and qemu.  No payload
  propagation layer — the scalar-only wrapper layer stays scalar-only.
- Zvfh: e16 rows enabled whenever SEW=16 is otherwise legal; the core
  has no misa/visibility bit for Zfh in this project (scalar half
  already exists on vfmau) — no new gating.

## 4. Verification plan

- Unit: extend `tb_aq_rvv_fp_fma_top` with FP16 parameter row +
  directed FP16 vectors (new gen vectors from gen_fma_rm.c extended to
  binary16 via double-rounding-free host path — check host binary16
  support; alternative: python numpy-free soft oracle in generator).
  Kernel mode-6 product tests in tb_aq_rvv_shared_mdu/mul64.
- Engine-level: reuse A3-style streaming tests for e32/e64 first.
- Full-core differential: new `qemu/run_a5_qemu.py` cloning the A4
  driver: modes a5mule16/32/64, a5fmae32/64, a5wide16/32, a5rm
  (frm swept via fsrmi since vector has only dynamic rm), a5mask
  (masked-off/tail undisturbed rows), a5chain (vd -> vd dependency
  chains across instructions).  Signature = result hash + fflags hash,
  qemu pins in a5_ref_pins.txt.  QEMU_CPU gains zvfh=true for e16 modes.
  Vector instruction streams are built with the raw .word encoders
  already proven in mk_fpseq (vsetvli for e16/e32/e64 x LMUL variants).
- Regression preservation: full unit suite, lint, A3/A4 batteries,
  ab.sh 18-case, core smoke — all must stay green; OFF state must be
  bit-identical to afe91bd behavior (trap behavior included).

## 5. PPA

New area: FP16 fp_fma_top instance pair + FP column replication in the
engine.  Flat-flow spot check vs afe91bd at milestone end.  No vfmau
deletion in A5 (half scalar stays legacy).

## 6. Explicit non-goals

- vfadd/vfsub/vfwadd/vfwsub (VFALU path), compares, conversions, div/sqrt
- Scalar FP16 migration off vfmau
- vfmau deletion
- Payload-propagating NaNs for vector ops (spec-canonical is correct)

## Open questions for oracle review

1. Kernel pass-per-beat serialization for e16 (2 passes) — better
   alternative within existing tile geometry?
2. fflags accumulation plumbing: mirror vxsat path vs new sideband?
3. Widening accumulation forms (vfwmacc): addend is WIDE vd-old
   element — confirm the wide addend aligns into fp_fma_top's wide
   instance without a separate wide-narrow mixing stage (it should:
   the addend input is already wide-format).
4. vfscalar NaN-boxed half operand: replicate low-16 or full NaN-boxed
   pattern per spec — confirm qemu behavior and pin it in a test row.
5. Beat geometry for widening FP: source EEW vs dest EEW metadata —
   decoder already emits f_fp_widen_r forms; any gap vs integer widen?


---

# Rev2 amendments (oracle review 12-24, verdict: sound-with-fixes)

## R2.1 e16 kernel geometry
Use kernel `mode 3` (four unsigned 16x16 products, one per 32-bit field,
single cycle, both tiles) for e16 — one kernel request per beat yields
all four products.  `mode 6` is dropped from the plan.  FMA column: 2x
FP16 cores x 2 FMA cycles per beat (low area; kernel still one request).

## R2.2 Correct operand roles
qemu-verified: `*add` forms: product = vd-old x vs1, addend = vs2
(op_a).  `*acc` forms: product = vs1 x vs2, addend = vd-old (op_c).
Product flip = funct6[0]; addend flip = funct6[0]^funct6[1].  All FP FMA
rows must set desc_c.use=1 (extend mac_needs_c) because vd-old is a
product operand for *add forms, not only the accumulator for *acc.

## R2.3 Widening requires an explicit exact narrow->wide prepare stage
Feeding raw narrow products into the wide fp_fma_top is wrong (sign/
exponent misparse, product scaled 2^-26/2^-58).  Add a combinational
exact-widen prepare for narrow a/b: classify, exponent rebias (+112 /
+896), fraction alignment, subnormal normalization via small LZC;
kernel significand operands derive from the normalized significands and
the product is left-justified by 26/58 bits.  The wide vd-old op_c goes
directly to c_fp.  One narrow source beat spans TWO wide destination
beats; q0_bidx[0] selects the half, mirroring int_mdu req_sew[2].

## R2.4 Kernel client: new vector-FP client, not client-0 modes
The engine's client-0/int-MDU path cannot carry FP modes or 128-bit
products.  Add a dedicated `vf_*` client (engine -> dispatch -> p2g_top
-> p2g_core_if -> core -> shared_mdu).  Decision: extend the kernel with
client c2 rather than sharing c1 — isolation of flush semantics (vector
flushable=1, scalar drains) beats the wiring saving.  Vector requests
are flushable; scalar remains non-flushable drain.

## R2.5 fflags: existing bridge sideband, OR-arbitrated
Use the tied-off `aq_rvv_vpu_rtu_bridge` fflag_vld/fflag sideband
(aq_core.v:3496-3497) -> rtu_wb -> cp0_float_csr OR-merge.  Do NOT
mirror vxsat.  Fix aq_rvv_vpu_rtu_arb to OR legacy+rvv fflags (kill the
mutual-exclusion fatal) since scalar ufma and vector FP can complete
simultaneously.  Per-element flags gated by active mask (masked/tail
lanes raise none); accumulate sticky across the instruction, report once
at completion aligned with inst_done.  mstatus.FS dirty on vector FP
completion — verify against priv spec during implementation.

## R2.6 rm/fs plumbing
cp0_idu_frm/cp0_idu_fs into p2g_core_if/p2g_top (replacing the hardwired
cp0_frm=0/cp0_fs=2 re-decode) and captured rm in dispatch/engine like
vxrm.

## R2.7 .vf scalar operand path (in scope per user)
New VIDU combinational FPR read mux (32 reg_dout) + forwarding from
vpu_vidu_fp_fwd_data + RAW-ready interlock from the VIDU writeback
tracker, delivered as a scalar-FP operand input into p2g_core_if/
dispatch/engine with EX1 stall until ready.  uop_map scalar_en gains
OPFVF; p2g_top scalar-source mux connects vec_srcf1_vld.  NaN-boxing
rule (qemu-verified): e16 .vf uses low 16 bits if boxed, canonical
0x7e00 if misboxed; e32 likewise 0x7fc00000; e64 no box check;
widening checks at SEW width.  Box check BEFORE broadcast replication.

## R2.8 FP16 instance parameters
FP16 fp_fma_top: EXP_W=5, FRAC_W=10, W=36 explicitly.  PPA accounting
must include FP32x2/FP64x1/FP16x2 columns + widen expanders + 128-bit
client wiring.

## R2.9 Table/generator
FP rows in rvv/isa/rvv_int_isa.tbl via gen_rvv_isa.py --encode (extend
macro regex + OPFVF operand spelling); distinct uop codes carrying
fma/acc/neg/widen attributes.  Support gating: constant switch input
rvv_vector_fp_ufma in aq_core.v -> p2g_top legality (OFF preserves
today's trap behavior bit-exactly).

## R2.10 Verification additions
Boxed/misboxed .vf rows, canonical-NaN rows, masked/tail fflags rows
(inactive lanes raise no flags), scalar+vector FP kernel/fflags
contention rows, flush/kill of an in-flight vector-FP kernel request,
widening subnormal input rows, exact FP16 integer oracle (no host
_Float16), tu/mu undisturbed rows.  Harness already built: 10 modes in
qemu/run_a5_qemu.py with a5_ref_pins.txt.

## Pass plan
- P1: plumbing foundations (kernel c2 + shared_mdu, fflags sideband +
  arb OR fix, frm/fs plumbing) — behavior-neutral gates.
- P2: engine FP non-widening .vv e32/e64 (+e16), FP column, client
  wiring — vv qemu rows green.
- P3: widening prepare stage — wide rows green.
- P4: .vf FPR path — vf rows green.
- P5: contention/flush/mask hardening + PPA spot check + commit.
