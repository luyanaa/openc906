# RVV regression

Two levels, matching the state of the RVV bring-up:

1. **Unit level** (`run_unit.sh`) — runs every `rvv/tb/tb_<name>.v` against a
   DUT named `<name>.v`. The DUT is looked up in `rvv/rtl` first, then in any
   other block's `rtl/` directory (integration tests such as
   `tb_aq_idu_id_decd`). A test passes when it prints a line starting with
   `PASS`.
2. **Architectural level** (`gen_vectors.sh`) — generates the
   [chipsalliance/riscv-vector-tests](https://github.com/chipsalliance/riscv-vector-tests)
   suite for the target configuration, checked out at `deps/riscv-vector-tests`:

   | knob | value | why |
   |------|-------|-----|
   | `VLEN` | 128 | architectural vector length (vlenb = 16) |
   | `XLEN` | 64 | ELEN follows XLEN in this generator, so ELEN = 64 |
   | `MODE` | machine | bare-metal bring-up first |
   | `TEST_MODE` | self | self-checking binaries; `cosim` once a co-simulator exists |

   Prerequisites are `go >= 1.19`, `riscv64-unknown-elf-gcc` with RVV 1.0 and
   `zvl128b`, and `spike`. `gen_vectors.sh --check` reports what is missing.

## Current state

The RVV 1.0 **decode** is complete in `rvv/rtl/aq_rvv_decd.v`:

* every OP-V and vector load/store encoding from riscv-v-spec 1.0, including
  `vsetvli`/`vsetvl`/`vsetivli`, whole-register and mask memory, `vmv<nr>r`,
  `vrgatherei16`, `vfcvt`/`vfwcvt`/`vfncvt` (including `rtz` and `rod`),
  `vfrsqrt7`/`vfrec7`;
* the architectural read/write set (including `vd` as merge/accumulator
  source, `v0` as the mask/carry input, reductions reading `vs1[0]`), and a
  canonical micro-op `{form, funct6, vm, subop}`/memory descriptor;
* reserved-encoding, register-group alignment/range, destination/source
  overlap, SEW/LMUL, widening/narrowing, FP state/rounding, and `vstart`
  rules.

The IDU dispatch item (`decd_sel[5]`, dispatch code `6'h20`) and the full
3-bit `vtype` path from CP0 are wired. `misa.V` is gated by the core
capability switch `rvv_misa_vector` in `aq_core.v` (committed default 0):
when 0 the IDU traps every vector opcode, CP0 rejects every vector CSR, and
`mstatus`/`sstatus.VS` reads as Off and ignores writes.  The switches are
compile-time defines in `aq_core.v` (`RVV_MEM_VIA_LSU`, `RVV_MISA_VECTOR`,
`RVV_SCALAR_FP_UFMA`, `RVV_VECTOR_FP_UFMA`); experiment builds override them
with `b.sh`/`build_tb.sh` without editing RTL, while the legacy `sw*.py`
helpers still flip the source defaults for historical workflows.
`RVV_MISA_V_EN` in `aq_idu_id_decd.v` remains the decoder compile-time
cut-over to the runtime capability/VS/encoding trap set.


## Physical datapath (P0/P1)

The 64-bit baseline is being built under `rvv/rtl`:

* `aq_rvv_vrf.v` -- 32 architectural registers, parameterized `LANES`
  (`LANES=1`: 64-bit x 2 banks; `LANES=2`: 128-bit x 1 bank), three normal
  read ports, a dedicated v0 mask read port, and one write port.  The
  bank/width choice is a parameter, not a rewrite.
* `aq_rvv_lane.v` -- one 64-bit integer lane for SEW 8/16/32/64:
  add/sub/logic/shift/rotate/slide/compare/min/max/merge/move.  Per-SEW adders keep
  carries/borrows inside each element.
* `aq_rvv_alu.v` -- `LANES` copies of the lane.  A future 2x-throughput
  build changes `LANES`/the VRF width; the operation encoding and the
  64-bit LSU/FPU interfaces stay unchanged.
* `aq_rvv_beat_seq.v` -- VL/vstart to beat/element mapping, per-operand
  register/bank addresses, body/v0/active masks, compare-mask destination
  bank/shift, beat_ack handshake, vl=0 / vstart>=vl / flush.  Tail and
  masked-off policies are "undisturbed" (architecturally legal for
  vta=1/vma=1).  This is the LANES=1 sequencer; the 2x build will widen
  the v0 mask window.
* `aq_rvv_prefix8/4.v`, `aq_rvv_adder64.v` -- P2a partitionable prefix
  adder.  One 64-bit slice datapath with 8-bit local Kogge-Stone CLAs;
  the 64-bit mode uses a 3-level group prefix over the eight slices, the
  32-bit mode two 4-slice prefixes, the 16-bit mode 2-slice chains, and
  the 8-bit mode the per-element seeds.  There is no four-adder
  replication; only the small group-carry network is mode-selected.
  `seed[7:0]` covers ADD(0)/SUB(1)/ADC(v0)/SBC(~v0); `elem_cout[7:0]`
  is the per-element carry/borrow tap for compare/min/max/saturation and
  vmadc/vmsbc.
* `aq_rvv_prod_asm.v` -- sparse 64x64 product assembly from the four
  32x32 partials: 64-bit 3:2 CSA + 64-bit CPA for bits [95:32], 32-bit
  high fixup (C63 + T64 - s01 - s10) for bits [127:96], and a 128-bit
  logical result buffer.  No generic 128-bit 3-input adder.  Signed
  cross terms use sign-extended P01/P10 and s01/s10 corrections.
* `aq_rvv_csa3.v`, `aq_rvv_mul_tile.v` -- P2e-2 partitionable
  32x32 multiplier tile.  One shared 20-row radix-4 Booth/CSA array
  serves 1x32 (one 64-bit product), 2x16 (two packed 32-bit products)
  and 4x8 (four packed 16-bit products).  The packed modes use their own
  narrower Booth encoders and place each product in a field; every CSA
  level masks the carry out of each field, and the local CPA is per
  field, so a field's carry can never leak into the next element.  The
  final `product_sum`/`product_carry` rows are retained for the
  global-CSA/FMA bypass (`product = sum + (carry << 1)` in 1x32; the
  packed modes use the same rows with per-field CPAs).  `signed_a` and
  `signed_b` are separate so mixed-sign partial products are possible.
* `aq_rvv_mul64.v` -- two-tile 64x64 product engine.  Two
  `aq_rvv_mul_tile` instances in 1x32 mode produce P00/P10 then
  P01/P11 over two cycles; `aq_rvv_prod_asm` assembles the 128-bit
  result.  A signed 64x64 keeps the low halves unsigned and sign-extends
  the high halves; the cross-term correction uses the actual P01/P10
  sign bits.  Unsigned 64x64 uses zero extension and no correction.
  The sequencer-facing start/valid/busy interface is deliberately small.
* `aq_rvv_divsub.v`, `aq_rvv_div.v` -- P2e iterative vector divider.
  All lane elements divide in parallel through a 72-bit segmented
  subtractor (8 fields of 9 bits for e8, 4x17 for e16, 2x33 for e32,
  1x65 for e64).  Two restoring radix-2 steps execute per cycle, giving
  fixed 4/8/16/32-cycle latency for SEW 8/16/32/64.  Signed vdiv/vrem
  use magnitude division plus sign restoration; divide by zero returns
  quotient all-ones and remainder = dividend; INT_MIN / -1 returns
  INT_MIN with remainder zero.  done_mask marks the active element
  fields when quotient/remainder are valid.  This is a standalone block;
  P2g owns the instruction/scoreboard integration.
* P2f Zvbb decode in `aq_rvv_decd.v`: vandn.vv/vx, vrol.vv/vx,
  vror.vv/vx/vi, vwsll.vv/vx/vi (with widening destination sizing), and
  the unary vbrev/vbrev8/vrev8/vclz/vctz/vcpop.v selectors in the
  OPMVV funct6=0x12 space.  The decoder accepts only the ratified
  selectors, keeps vwsll subject to the 2*SEW/EMUL legality checks, and
  leaves all other selector/funct6 points reserved.  Execution mappings
  for vandn/vbrev/clz/ctz/cpop remain later work; vrol/vror already have
  lane datapath support and vwsll (vv/vx/vi) executes in A3.
* `aq_rvv_sh_stage.v`, `aq_rvv_shifter.v` -- P2b segmented barrel
  shifter.  A single 64-bit right barrel (six 1/2/4/8/16/32 stages) is
  shared by all element widths; each stage masks the in-element shifted
  bits and supplies the fill (zero for SRL/SLL, replicated sign for SRA,
  wrapped low bits for ROR/ROL).  SLL/ROL run the same right barrel on
  per-element bit-reversed data and reverse the result back.  BSLL/BSRL
  are whole-vector byte-granular shifts with zero fill.  Physical widths
  are 8x8, 4x16, 2x32, 1x64; per-element shift amounts are the low
  log2(SEW) bits of each `src1` element.  Single-element slide1up/down
  are included in the same block; variable slides and vrgather remain
  P3 permutation.
* `aq_rvv_lane.v` / `aq_rvv_alu.v` -- P2c integration: the lane no longer
  keeps its own behavioral shifter.  SLL/SRL/SRA/ROL/ROR/BSLL/BSRL and
  slide1up/down all route through `aq_rvv_shifter`; the lane and ALU take
  a 64-bit `slide_src` neighbor per lane (LANES=2 passes independent
  neighbors).  All other P1 operations are unchanged.
* `aq_rvv_beat_conv.v` -- P2d common widening/narrowing beat-rate
  converter.  WIDEN turns one 64-bit source beat of SEW-bit elements
  into two destination beats of 2*SEW-bit elements (zero/sign extended);
  NARROW turns two source beats of 2*SEW-bit elements into one
  destination beat of SEW-bit elements (low-bit packing).  SAME is a
  registered 1:1 pass.  Per-element masks are remapped with the rate
  change; a valid/ready stream holds each destination beat until
  `dst_ready`.  SEW 8/16/32 are supported (SEW=64 would exceed ELEN).
  A1 adds destination-beat buffering: a four-slot destination-beat
  FIFO decouples source acceptance from destination backpressure (a
  WIDEN source beat needs two free slots, SAME and NARROW's second beat
  need one, and a simultaneous destination pop counts as free space),
  and NARROW always accepts its first source beat into a partial
  register until the second arrives (the second may be accepted on the
  cycle a destination beat is consumed).  Flush discards both the queued
  destination beats and the partial NARROW beat.  A3 wires the converter
  into the integrated mixed-width stream: `FIFO_DEPTH` is a parameter
  (engine instances use 8 so a vf8 source beat expands to all eight
  destination beats in one push) and WIDEN takes a `wfactor` for factor
  4/8; the default four-slot behaviour and timing are unchanged.
## P2u Unified Math RF (before FPU/P2g)

The single-issue, in-order 64-bit Math Engine can share one physical RF
between FPR and VRF without merging architectural state.  Raw storage
bits do not shrink (FPR and VRF must hold independent state), but ports,
address decode, operand MUXes, forwarding and bank wiring can.

Target structure (provisional; not yet a PPA commitment):

| option | FPR | VRF | note |
|---|---|---|---|
| RF0 | independent 3R1W | independent 2R1W | performance baseline |
| RF1 | independent 3R1W | banked 1R1W | low-cost fallback |
| RF2 | unified 3R1W | unified 3R1W | simple, likely larger |
| RF3 | unified 4-bank 1R1W | same | main candidate |
| RF4 | unified 128-bit-word banks | same | vector-supply alternative |

Implemented P2u-1: `aq_rvv_math_rf_map.v`, `aq_rvv_math_rf.v` and
`tb_aq_rvv_math_rf.v`.

* 4 banks, 64-bit, 1R1W each; FPR rows 0..7, VRF rows 8..
* FPR: `bank=freg[1:0]`, `row=freg[4:2]`.
* VRF: `bank=vreg[1:0]^vreg[3:2]^{1'b0,vreg[4]}^beat`,
  `row=8+(vreg[4:2]*NBEATS)+beat`.
* Static map, no renaming; VLEN 128/256; v0 is a normal VRF row
  (a dedicated shadow port is P2u-2).
* The RF exposes one read and one write per bank; same-bank operands
  must be serialized by an operand collector.

Preliminary bank-conflict measurements from the RTL test (representative
aligned groups; 64-bit words):

| VLEN | LMUL | vadd 2-read | vfmacc 3-read | direct-beat map |
|---|---|---|---|---|
| 128/256 | 1 | 6% | 20% | 100% |
| 128/256 | 2 | 7% | 14% | 100% |
| 128/256 | 4 | 0% | 0% | 100% |
| 128/256 | 8 | 0% | 0% | 100% |

The folded-XOR map is effective for vector groups, but a scalar FMA's
three independent FPR reads conflict in **62%** of random FPR triples on
the 4-bank 1R1W structure, versus 0% for RF0's independent 3R1W FPR.
The operand collector can hide some of this, but RF1 remains the fallback
if scalar FMA II/latency degrades too much.

P2u-2 implemented `aq_rvv_op_collector.v` and `aq_rvv_v0_shadow.v`:

* double-buffered A/B/C operand collection with in-order output; one
  request can be held while the next is collected;
* one RF read per bank per cycle; same-bank operands are serialized,
  operands sharing a bank and row are read once and broadcast;
* scalar broadcast data is latched at request acceptance and held with
  the operand pair;
* unified writeback forwarding updates pending, captured, and already
  complete operands; output forwarding covers a writeback in the same
  cycle as consumption;
* FPR/VRF descriptor and `is_fp` bits stay independent; NaN-boxing and
  vector tail/mask policy remain consumer responsibilities;
* v0 has a dedicated mask shadow read port, updated by the v0 write
  snoop, so the mask unit does not consume a normal RF read port.

The collector test covers random descriptors, same-bank serialization,
row broadcast, double-buffer ordering, scalar latch, forwarding, and
FPR/VRF independence (83 requests).  The v0 shadow test covers both
beats and synchronous write visibility.

P2u-3 implemented `aq_rvv_math_rf128.v`, the four-bank 128-bit-word RF,
using the same folded map with `NBEATS = VLEN/128`.  VLEN=128 has one
128-bit beat per register, VLEN=256 has two; FPR values occupy the low
64 bits of their word.  The test covers map rows for both VLENs, banked
write/read, and RF3/RF4 conflict rates.  On the current folded map the
conflict percentages are identical; RF4 reduces the number of RF rows
(VLEN128: 16 vs 24, VLEN256: 24 vs 40) and the read/write bank width
grows to 128 bits.  This is a structural/DFF proxy comparison only:
no SRAM-macro, routing, timing, or PPA claim is made.

Mainline A0 (2e8) makes the collector/engine boundary descriptor-based via
`aq_rvv_op_desc.vh`: each operand carries `{use,eew,emul,beat,is_fp,reg}`
(`RVV_OP_W=15`); the decoder fills per-operand eew/emul in A1.  The
collector latches and returns the full descriptor unchanged, uses its `use`
bit for done-on-entry/no-read, and forwards tagged writebacks by physical
`is_fp/reg/beat` while suppressing the consumer's own tag (`vd==vs2`).  The
math-engine beat queue carries the three source descriptors, destination
descriptor and a per-beat tag, and feeds `wb_valid/wb_tag/wb_desc/wb_data`
back into the collector; the RF write map and v0 snoop use destination
`is_fp`.  A0 is behavior-neutral: the full 188-row battery, smoke and lint
are identical to 2e7.

Mainline A1 (2e9) adds the mixed-EEW gearbox metadata path.  The decoder
exports absolute per-role EEW/EMUL (`vec_{dst,s0,s1}_{eew,emul}`, EEW
0..3 = 8/16/32/64 bits, EMUL in ISA `vlmul` encoding); `aq_rvv_uop_map`
passes them through, dispatch latches them, and the engine latches them at
start and fills `new_desc_a/b/c`/`new_wdesc` with the role metadata and
operand-local beat positions.  `aq_rvv_beat_seq` takes explicit per-role
metadata and generates operand-local register/bank/beat addresses:
destination EEW drives beat expansion and v0 mask windows, while each
operand beat shifts between EEWs and fractional EMUL stays in register
0/bank 0.  `aq_rvv_beat_conv` gains the destination-beat FIFO buffering
described above.  Lanes stay behavior-neutral: executed instructions are
same-width, e8/m1 metadata 0/0 preserves the A0 descriptor/writeback
contract, and the 188-row ON / 59-row OFF battery is bit-identical to 2e8.

Mainline A2 (2e10) adds the shared 128-bit raw product kernel.
`aq_rvv_prod_kernel` wraps the single `aq_rvv_mul64` tile pair behind a
two-client request/response handshake: client 0 has strict priority,
requests capture mode/signed/a/b/tag/flushable, and the kernel returns the
full raw 128-bit `prod` with mode/tag echo, stable hold under
backpressure, same-cycle response-take/refill and per-request flushable
cancellation (non-flushable work drains across flush).  `aq_rvv_int_mdu`
becomes a raw product client and extracts the SEW low/high fields plus
MAC/div exactly as before, preserving its 2-edge packed / 3-edge e64
latency and single-outstanding contract.  `aq_rvv_shared_mdu` and the
math engine's local MDU generate path instantiate the kernel beside
`aq_rvv_int_mdu`; at A2 client 1 is tied off until the A4/A5 FP
significand consumers activate it (A4 scalar FP on c1, A5 vector FP on the
new c2 client).  Behavior-neutral: the 188-row ON / 59-row OFF battery is
bit-identical to 2e9.

Mainline A3 (2e11) integrates the mixed-width stream and adds the
widen/narrow/vsmul/round/saturate instruction group.  The ISA decode table
widens the uop field to seven bits (`RVV_OP_CFG_W`; old numeric values
0..53 unchanged, new ALU codes 64..79 and MDU codes 80..86), gains
`.wv/.wx/.wi` suffix handling and a vs1 selector predicate for the
vzext/vsext vf2/vf4/vf8 encodings (read from the assembler), and is
regenerated into `aq_rvv_isa_tbl.v`; `aq_rvv_uop_map`/`aq_rvv_dispatch`
propagate `uop_op[6:0]` while `aq_rvv_p2g_top` external ports (including
`mdu_req_op[3:0]`) stay unchanged.  `gen_rvv_sem.py` keeps its operand-family
oracle in step with `.wv/.wx/.wi` forms and adds the WIDEN_W family; the
UNMODELED code default now matches the header (6).  `aq_rvv_math_engine`
serializes A3 beats through one queue entry, formats narrow operands with
two WIDEN gearboxes (`vwadd/vwsub` and `.w` forms, `vwsll`, `vzext/vsext`,
discarding earlier phases when `vstart` begins mid-group), and for narrowing
prefetches the second 2*SEW source beat, runs the lane on each wide half,
then packs the low SEW halves through a NARROW converter.  `aq_rvv_int_mdu`
adds widening raw-product request codes 12..15 (four sign combinations,
base SEW in `req_sew[1:0]`, destination phase in `req_sew[2]`) on the same
shared 128-bit product kernel, so widening multiply/MAC share the kernel
while `mdu_req_op` remains 4 bits; `vsmul` uses two ordinary MDU requests
for the low/high product halves and the lane rounds/saturates internally.
`aq_rvv_lane` implements the widen/narrow/vsmul/round/sat semantics,
`aq_rvv_beat_conv` adds the factor-4/8 and eight-slot modes, and
`aq_rvv_decd` treats the `vwsll.vi` 0x35 immediate as unsigned5.  Existing
instructions are unaffected; the ON/OFF battery stays bit-identical (see
`r2b_beat_delivery.md` 2e11).  `aq_rvv_beat_seq` and A0/A1/A2 contracts are
unchanged.

## Unified Math A4 (2e15): scalar FP MUL/FMA cutover

Scalar single/double `fmul`/`fmadd`/`fmsub`/`fnmadd`/`fnmsub` can execute
on the unified FMA kernel: the VIQ intercepts them in EX1, a new
`aq_rvv_scalar_fma` wrapper (client 1 of `aq_rvv_shared_mdu`) boxes
operands, applies the RISC-V sign manipulation, layers the legacy NaN
propagation, and writes results back through a seventh rbus slot.
Half/bf16 stay on the legacy vfmau pipe; FADD/FCVT/FSPU/FDIV are
untouched.  The cutover is behind `rvv_scalar_fp_ufma` in `aq_core.v`
(committed default OFF; `programs/swu.py on|off` flips it for experiment
builds).  The seven-mode qemu differential (`qemu/run_a4_qemu.py`:
mul/fma single+double, an rm sweep, and FP-register dependency chains) is
bit-exact on both the OFF and ON builds and the ON/OFF pair is
bit-identical.  Also fixes the smart_run loader cap (1024 -> 16384
instructions) in `smart_run/logical/tb/tb.v`; longer programs previously
executed zeros past the 4KB boundary.  Details in
`r2b_beat_delivery.md` 2e15.

Flush ownership is split per client instead of inheriting the integer
MDU's `flush & own_vec_r` condition.  The raw product kernel keeps its own
`active_r`/`owner_r`/`flushable_r` state and receives the plain backend
flush: c0 captures `flushable = vec_fire` (scalar drains, vector is
killed), c1 (scalar FP) is always non-flushable and drains across flush,
and A5's c2 (vector FP) is always flushable and is killed.  `aq_rvv_int_mdu`
alone still uses `kern_flush = flush & own_vec_r`; its scalar-owned state
is never flushed, and the owner latch clears only on a vector-owned flush
or response take.  `aq_rvv_scalar_fma` is killed only by the async
debug-halt flush (`rtu_yy_xx_async_flush`): it cancels an unaccepted c1
request, drains/discards an accepted c1 response and suppresses writeback/
fflags, so the kernel cannot wedge.  Normal backend flush does not cancel
already-retired scalar FP work.  Covered by `tb_aq_rvv_shared_mdu` c1/c2
drain/kill rows, `tb_aq_rvv_prod_kernel` flushable/c2 rows and
`tb_aq_rvv_scalar_fma` kill-before-accept/kill-drain checks.

## Unified Math A5 (2e16): vector FP FMUL/FMA

The vector FMUL/FMA family (`vfmul`, `vfmadd`/`vfnmadd`/`vfmsub`/`vfnmsub`,
`vfmacc`/`vfnmacc`/`vfmsac`/`vfnmsac`, and widening `vfwmul`/`vfwmacc`/
`vfwnmacc`/`vfwmsac`/`vfwnmsac`) executes in `.vv` and `.vf` forms for
e16/e32/e64 (widening e16->e32, e32->e64) behind `rvv_vector_fp_ufma`
(committed default OFF; `programs/swv.py on|off` flips it for experiments).
A5 is new enablement, not a cutover; the OFF build keeps the pre-A5 trap
behavior bit-exact and qemu-riscv64 10.0.13 (+zvfh) is the differential
oracle.  The engine gets FP columns (1x FP64, 2x FP32, 2x FP16), an exact
narrow-to-wide prepare stage, per-element active-mask fflags accumulation
via the bridge sideband, frm/fs plumbing, mstatus.FS dirty on vector FP
completion, and a `.vf` FPR read/forward/RAW-ready interlock path.  Kernel
client c2 carries the 128-bit raw product with flushable/killed flush
semantics; c0/c1 are unchanged.  `run_a5_qemu.py` covers 10 modes (mul/fma
e16/e32/e64, wide, rm sweep, mask/tail, vd chains) pinned in
`qemu/a5_ref_pins.txt`.  Details in `r2b_a5_vector_fp.md`.

Scope gaps after A5: vector reductions, gather/slide/compress, vector FP
add/sub/compare/convert/div/sqrt remain unimplemented (float `.vf`
move/merge is closed in 2e20); no RVV 1.0/RVA23 compatibility claim is
made.  A5's flat PPA spot check (recorded in commit 401811d) measured
LUT 168,948 -> 186,755 (+10.5%), DFF 35,542 -> 35,787, and timing proxy
148,929 -> 396,492 ps with no new mapped combinational loop beyond the
pre-existing LSU SCC.

## Unified Math A3 extension (2e19): mask logical and integer move/merge

Integer mask-logical instructions (`vmandn`, `vmand`, `vmor`, `vmxor`,
`vmorn`, `vmnand`, `vmnor`, `vmxnor`, `.mm`, OPMVV vm=1) execute on raw mask
bit positions over the full VLEN mask width (two 64-bit beats at VLEN=128),
independent of SEW/LMUL, with bits below `vstart` and at/above `vl`
undisturbed.  A reserved `vsew`/`vlmul` without `vill` therefore remains
legal for mask logical, matching the mask-only vtype rule; `vill` still
traps.  Integer `vmerge.vvm/.vxm/.vim` (vm=0, v0 mask, old-vd merge and
undisturbed tail) and `vmv.v.v/.v.x/.v.i` (vm=1, vs2=0, scalar/immediate
broadcast and undisturbed tail) execute per SEW/LMUL; writes to v0 also
update the v0 mask shadow.  The generator adds `vm` column/role-aware rows
with explicit `vs2=0` guards and is regenerated with
`RVV_LLVM_MC=llvm-mc-19`; the engine adds mask-mode beat sequencing and lane
truth tables.  New full-core differential modes `a3masklog`, `a3merge`,
`a3move` are pinned in `qemu/a3_ref_pins.txt` and checked against
qemu-riscv64.  `run_a3_qemu.py` passes 27/27 QEMU+RTL modes on both the ON
and OFF full-core builds; A4 7/7 and A5 10/10 stay exact, the A5 OFF build
matches the pre-2e19 OFF trap signatures, `ab.sh` 18-case and R2/R3/R2b
smoke results are unchanged, and core lint passes with no baseline change.
Float `.vf` move/merge was still the deferred gap above at 2e19.

## Unified Math A5 extension (2e20): float `.vf` scalar move/merge

`vfmv.v.f` (OPFVF funct6 0x17, vm=1, vs2=0 guard) and `vfmerge.vfm`
(OPFVF funct6 0x17, vm=0) rejoin the existing engine move/merge paths
behind the same `rvv_vector_fp_ufma` switch, with `uop_is_fp` extended so
the OFF build still traps both encodings illegal exactly as before.  The
scalar FPR operand is NaN-box checked at SEW before broadcast: e32 needs
FPR[63:32] all ones and e16 needs FPR[63:16] all ones, otherwise the
canonical qNaN (`0x7fc00000`/`0x7e00`) is replicated; e64 carries the raw
64-bit scalar.  Active elements broadcast the scalar for `vfmv.v.f`, and
`vfmerge.vfm` selects the scalar when the v0 mask bit is 1 and `vs2` when
it is 0; tail and pre-vstart elements keep old `vd`.  Both pulse the fflags
sideband with zero flag data.  The generator adds `.vfm` operand/spelling
support and is regenerated with `RVV_LLVM_MC=llvm-mc-19`; `a3fpmove` is
pinned in `qemu/a3_ref_pins.txt` and qemu-riscv64 (+zvfh for e16) is the
oracle.  `run_a3_qemu.py` passes 28/28 QEMU+RTL modes on the ON build; the
27 existing modes and A4 7/7 stay exact on OFF, A5 10/10 stays exact on ON,
and the OFF build's new-mode trap matches the 2e19 OFF baseline.

## ISA capability gating and experimental V Linux validation (2e21)

The committed scalar core no longer advertises V.  `rvv_misa_vector` in
`aq_core.v` (default `1'b0`) drives `aq_cp0_info_csr.misa_vector`, and the
same wire gates the rest of the capability surface: CP0 marks every vector
CSR illegal (`regs_vs_off` includes `!rvv_misa_vector`), blocks software
vector-CSR writes and vset execution, and masks `mstatus`/`sstatus.VS` (and
SD) to read-only Off; IDU traps every vector opcode in
`decd_vec_illegal = vec_trap || !rvv_misa_vector`.  `programs/swmisa.py
on|off` flips the switch for experiment builds; `b.sh` labels all switches
(`sw*m*u*v*`).  `tb_aq_cp0_trap_csr` and `tb_aq_idu_id_decd` add the
misa.V=0 VS-mask and vector-trap checks.

The experimental p2g arithmetic path completes asynchronously while the
scalar RTU retires one instruction per EX1 completion pulse.  A full-core
`+RVV_IRQ_ARITH` probe exposed that scalar instructions following a vector
op could retire its PC slot first (and with mixed 16/32-bit code shift the
BJU PC counter).  `aq_core.v` now ORs
`rvv_arith_freeze = rvv_misa_vector && (rvv_unit_busy ||
rvv_unit_inst_done || rvv_unit_trap_valid)` into the IDU
`lsu_idu_global_full` hold path, holding the younger EX1 instruction through
the p2g completion/trap pulse.  The freeze is constant 0 for the release
default `rvv_misa_vector=0`.

Evidence:

* `run_unit.sh`: 78 passed / 0 failed / 0 skipped (all five `gen_rvv_* --check`
  gates PASS); `run_core_lint.sh`: PASS, 0 errors, 163 warnings (none above
  baseline).
* Full-core capability probe (temporary harness with the vset-Dirty
  precondition disabled so a trap-only program reaches the signature dump):
  on release-default `sw1m0u0v0` the signature is misa low `0x0094112d`
  (V bit 21 = 0), mstatus readback `0x6000` (FS=3, VS=Off), six probes
  (`vsetvli`, `vadd.vv`, `csrr vtype`, `csrw vstart`, `csrr vlenb`, `vle8.v`)
  trapped with mcause=2 (trap count 6, sum 12), `vs=00`; on the capability-ON
  `sw1m1u1v1` build misa reads `0x00b4112d` (V bit 21 = 1), mstatus reads
  `0x6600`, zero traps, `vs=11`.
* Retirement freeze / ON regressions: pre-fix the 50-iteration `vadd.vi`
  interrupt probe reported out0=out1=50 with scalar count 51 and EPC 0x6c;
  post-fix it reports out0=out1=iters=50 and flag=1, and a mixed compressed
  loop probe reports 8/8 with EPC at the next instruction.
  `vtb_sw1m1u1v1_f860a184` (md5 `f860a184454310f727720eee765c5442`) passes
  `run_a3_qemu.py` 28/28 (QEMU+RTL, including `a3irq`, `a3flush`,
  `a3fpmove`), `run_a4_qemu.py` 7/7 and `ab.sh` 18/18 with signatures
  identical to the pinned 2e19 set.
* Release-default OFF identity: `sw1m0u0v0` rebuilds to the same
  `37537fea` binary (md5 `37537fea24ec5644fa7a7d9a4c1fe9db`) as before the
  freeze, and its `Vsim_linux` rebuild is byte-identical
  (`f40f0103326765e7c1e53a68a6030082`); the freeze folds to constant 0 when
  `rvv_misa_vector=0`.  The pre-freeze capability isolation artifact
  `sw1m1u0v0` (`ac6b3b55...`) is superseded because every
  `rvv_misa_vector=1` model now carries the freeze.
* Scalar Linux RTL boot on current HEAD with A4/A5 ON and capability default
  0 (`sw1m0u1v1`): OpenSBI reports `Boot HART Base ISA : rv64imafdcx` (no V),
  Linux reports `riscv: base ISA extensions acdfim` / `ELF capabilities
  acdfim`, shell `LINUX_SHELL_PASS`, `SIM_LINUX: PASS at cyc=20066350`
  (`smart_run/logical/linux/boot_log.txt`).  Release-default scalar boot
  (`sw1m0u0v0`, `Vsim_linux` md5 `f40f0103326765e7c1e53a68a6030082`)
  also passes on the checked-in 364,745-word image (md5
  `c56096d8b9828d477991015862e35940`): OpenSBI `rv64imafdcx`, Linux
  `acdfim`, `LINUX_SHELL_PASS`, `SIM_LINUX: PASS at cyc=20066350`,
  `OFF_RUN_RC=0`.
* Experimental V Linux (`smart_run/logical/linux/{c906_v.dts,
  linux_v.config,init_v,rootfs_v.spec,build_v.sh,vtests/rvvtests.c}`):
  DT uses `riscv,isa-base="rv64i"` plus `riscv,isa-extensions` including
  `"v"` (no legacy ISA string, so the T-Head legacy-string V mask does not
  mask HWCAP.V), kernel has `CONFIG_RISCV_ISA_V=y` +
  `CONFIG_RISCV_ISA_V_DEFAULT_ENABLE=y`, and OpenSBI drives `mstatus.VS`
  from hardware `misa.V`.  The same Image/config/initramfs passed a
  `qemu-system-riscv64` virt boot (all compiler-generated RVV test markers
  pass; prevalidation before RTL).  RTL boot of the `sw1m1u1v1` model with
  the `build_v.sh` 366,795-word image reports OpenSBI `rv64imafdcvx` and
  Linux `acdfimv` / `ELF capabilities acdfimv` (no legacy fallback), then
  runs the compiler-generated RVV suite: `RVV_TESTS_START`, `PROC32_OK`,
  `THREAD32_OK`, `VFMUL_OK`, `TIMER_OK`, `SIGFRAME_OK`, `FORKEXEC_OK`,
  `CROSSPAGE_OK`, `RVV_TESTS_ALL_OK`, `RVV_TESTS_RC=0`, `RVV_TESTS_PASS`,
  `C906_LINUX_READY`, `C906_SHELL_OK`, `LINUX_SHELL_PASS`,
  `SIM_LINUX: PASS at cyc=23893147`, harness `RC=0` (transcript
  `smart_run/logical/linux/v_boot_log.txt`; fixed `Vsim_linux` md5
  `df7ba02e25784b81451ac360b31f4480`).
* The suite's compiled vector mnemonics are restricted to the implemented
  subset (`vsetivli`, `vmv.v.i/x`, `vadd.vi`, `vle32/64.v`, `vse32/64.v`,
  `vfmul.vv`); details of all six tests (proc32, thread32mix+vfmul, timer,
  sigframe, forkexec, crosspage) and the Linux syscall vector-state discard
  ABI used to shape the live-register tests are in
  `smart_run/logical/linux/README.md`.

## P2g Integration

P2g-1 implemented `aq_rvv_math_engine.v`, the first integrated integer
math-engine slice:

* the beat sequencer expands one vector ALU instruction into 64-bit
  beats and supplies the vd/vs2/vs1 group registers and active masks;
* each beat is collected from the P2u four-bank Math RF through the
  operand collector, executed by the P1 64-bit lane ALU, merged with the
  old destination bits for masked-off/tail elements, and written back;
* vd writes update both the Math RF and the dedicated v0 shadow; v0
  mask reads use the shadow's dedicated port;
* one beat is outstanding at a time; the next beat is issued after the
  writeback/ack, so the beat_ack handshake is exact;
* the external RF/v0 load/inspect ports are a temporary P4 VLSU stand-in
  used by the integration test.

The test covers e8 add (LMUL1, 2 beats), masked e8 with vstart/tail,
e32 sub, LMUL2 group addressing, and vl=0.  These exercise the
beat -> collector -> RF -> ALU -> merge -> RF path plus the v0 shadow.

P2g-1 did not cover compare-mask destination writes, FP/widening/
narrowing, LSU/v0 architectural load, precise exceptions, a resource
interlock, or back-to-back beat pipelining.

P2g-2a added compare-mask destination and a basic exception/interlock path:

* for SLT/SLTU the collector's C operand selects the mask destination
  word (`mask_dst_reg/bank`); `cmp_mask` is merged at `mask_dst_shift`
  with the old mask bits, and the write goes to the mask destination
  instead of vd;
* compare writes to v0 also update the v0 shadow; the follow-on masked
  add consumes the shadow result;
* `exc`/`exc_code` report unsupported slide/undefined ops (code 1) and
  a start while busy (code 2); `start_ready` is the single-entry
  scoreboard interlock and a rejected start does not disturb execution;
* the integration test adds compare-mask -> v0 shadow -> masked add and
  both exception cases.

P2g-2b added a two-entry beat descriptor queue:

* the beat sequencer is acknowledged when a descriptor is queued, not
  at writeback, so the next beat is collected while the previous beat is
  executing/writing back; normal ALU beats prefetch up to two entries;
* compare-mask beats serialize through one entry because the mask
  destination is read-modify-written at the same mask word;
* the operand collector now preserves slot age: a new request may only
  enter slot1, so slot0 cannot be refilled with a younger request while
  slot1 still holds an older one; the collector unit test still passes;
* the engine relies on the RF write and beat ordering rather than the
  collector's same-cycle writeback forwarding; the collector's
  forwarding feature remains available for a future dispatch/scoreboard
  integration;
* the integration test checks that queue occupancy reaches two for
  multi-beat normal instructions.

P2g-2b did not include the resource-table interlock, dispatch connection,
precise trap delivery, FP/widening/narrowing, or LSU/v0 architectural
load.

P2g-2c integrated the resource table and added a dispatch-facing shell:

* `aq_rvv_res_table` now has explicit `busy`/`block` sensitivity (the
  previous `@*` loop could leave `issue_ok` X before the first issue);
* the engine classifies integer add/logic versus shift operations into
  the P2v resource profile, starts through the table, and drives
  `start_ready` from `issue_ok`; a start rejected by the table reports
  exception code 3;
* `aq_rvv_math_engine` now has the missing `busy_i` block input used by
  the table (the integration test caught the Z input);
* `aq_rvv_dispatch` is a one-uop valid/ready shell: it latches an
  IDU-facing vector ALU uop, holds it until `start_ready` (including the
  resource interlock), starts the engine, and reports one done or
  exception pulse;
* the dispatch test checks result data, busy backpressure for a second
  uop, a second accepted uop, and unsupported-op exception.

P2g-2c still does not connect the real IDU/CP0 dispatch, precise traps,
FP/widening/narrowing, LSU/v0 architectural load, or P3/P4.  The
architectural suite remains blocked on dispatch/CP0/misa.V as noted
below.

P2g-3a added the precise exception packet at the dispatch boundary:

* `aq_rvv_dispatch` now accepts the accepting uop's `uop_pc` and
  `uop_inst` and holds them with the single in-flight uop;
* engine exceptions are mapped to `exc_cause=2` (illegal instruction),
  `exc_tval` = the instruction bits, and `exc_pc` = the accepting PC;
  the engine's internal `uop_exc_code` remains available for debug;
* because the shell accepts only one uop and keeps it until completion,
  no younger uop can pass the reported exception;
* the dispatch test drives an unsupported op and checks causing/tval/PC.

This is the precise packet, not the final CP0 trap handoff.  P2g-3b
still needs the IDU vector decode-to-engine uop mapping, the CP0 vset
execution/writeback path, and integration of the exception packet into
the core's trap logic.  The current vector decode has funct6/form
information but no mapping to the engine's compact ALU opcode yet.

P2g-3b added the IDU decode-to-engine uop mapper and the CP0 vset
operand handoff:

* `aq_rvv_uop_map.v` maps the currently executable OPIVV subset
  (vadd/vsub/min/max/minu/maxu/and/or/xor, vsll/vsrl/vsra/vrol/vror,
  vmslt/vmsltu and vmv.v.v) to the compact lane ALU opcode.  It is now a
  thin adapter over `aq_rvv_isa_tbl.v`, whose contents are generated --
  see "Generated decode table" below;
* OPIVX/OPIVI (no scalar/immediate operand path), mask/multiply/
  reduction/FP/widen/narrow/clip and vmerge map to `supported=0`, which
  the dispatch shell reports as an illegal-instruction packet (P2g-3c/A2/A3
  later enabled the scalar/immediate ALU forms, multiply/divide, the A3
  mixed-width rows and 2e19 mask-logical/move/merge; see the Mainline
  A2/A3 and 2e19 notes and the generated decode table);
* `tb_aq_rvv_uop_map.v` drives real `aq_rvv_decd` encodings through the
  mapper, covering both supported and deliberately unsupported forms;
* `aq_rvv_vset_handoff.v` translates vsetvli/vsetvl/vsetivli operands
  into the `aq_rvv_csr` vset_vld/AVL/vtype interface; the test covers
  the AVL three-way rule, x0/VLMAX, vsetivli uimm and reserved vtype
  (vill, vl=0).

These are unit-level handoffs, not yet wired into `aq_idu_top` /
`aq_cp0_float_csr`; the exception packet is still not connected to the
core trap logic.

P2g-3c added `aq_rvv_p2g_top.v`, a clean decoder/CP0/dispatch/engine
front-end integration:

* the real `aq_rvv_decd` decodes the instruction;
* vsetvli/vsetvl/vsetivli go through `aq_rvv_vset_handoff` and the real
  `aq_rvv_csr`, establishing vtype/vl/vstart;
* `aq_rvv_uop_map` supplies the engine ALU opcode and operands;
* `aq_rvv_dispatch` starts the resource-interlocked math engine and
  carries the precise exception packet;
* one instruction is accepted at a time and `inst`/PC are latched at
  acceptance.

The integration test issues an encoded vsetvli (e8,m1, AVL=16), then
vadd.vv and checks the engine RF result, then an unsupported OPIVX
vadd.vx and checks cause/tval/PC.

#### Generated decode table

`aq_rvv_decd` decided legality and `aq_rvv_uop_map` decided the operation,
in two independently hand-maintained tables that nothing related.  The
P0-3 defect lived in that gap: funct6 0x18 is `vmseq.vv`, but the mapper
gave it the unsigned-less-than operation, so `vmseq` silently computed a
comparison into a full vector register while `vmsltu.vv` -- which the
mapper did not list -- trapped as an illegal instruction.  Both encodings
are legal and both write a mask, so no check over the two tables could
see the difference.

The mapping now has one source, in three files under `rvv/isa`:

| file | kind | contains |
|---|---|---|
| `rvv_int_isa.tbl` | hand-written | mnemonic -> operation.  No encodings. |
| `rvv_int_isa.enc` | generated, committed | mnemonic -> form, funct6, read out of a RISC-V assembler |
| `rvv/rtl/aq_rvv_isa_tbl.v` | generated, committed | `aq_rvv_isa_tbl`, the table itself |

`gen_rvv_isa.py --encode` is the only step that touches an assembler, so the
encoding half of the mapping cannot drift from the ratified ISA -- `vmsltu.vv`
is 0x1a because the assembler says so, not because someone remembered it.
`gen_rvv_isa.py --check` needs no assembler and runs as the first unit
target, failing when the committed Verilog is not what the committed table
and encoding file produce.  Presenting an encoding means putting it in the
table; leaving it out means it traps, and there is no second list that has
to agree.

`tb_aq_rvv_isa_tbl` checks the properties rather than the contents: every
listed encoding resolves to its listed operation, the `vm`/`vs2` predicates
gate, every operation the table can produce is inside the ALU or MDU ranges
the engine defines, the vector and scalar forms of a multiply agree, and a
sweep of all 8 funct3 codes x 64 funct6 finds nothing outside the table that
executes.  `--encode` additionally refuses a row whose operation name does
not appear in its mnemonic, which is the only link in the chain without an
independent oracle and the one that broke.

#### The legality oracle

The execution table says what an encoding *does*; it cannot say whether the
encoding *exists*.  That second question belongs to `aq_rvv_decd`, which
answers it with a hand-written case over (operand form, funct6) plus, in five
spaces, a `vs1` selector.  A hand-written table cannot police another
hand-written table.

`rvv/isa/gen_rvv_legal.py` asks a disassembler about every key the decoder
decides over -- 7 operand forms x 64 funct6 x both `vm` values x all 32 `vs1`
values, 28672 keys -- and emits `rvv/rtl/aq_rvv_legal.v`.  `tb_aq_rvv_legal`
runs both and reports the disagreements per space, as a `vs1` bitmask, which
is the form that says which case arm to open.

`aq_rvv_decd` exposes `vec_op_legal` (the table hit plus the `vm` constraint,
and nothing else) for this.  Splitting it out was necessary rather than
cosmetic: the size, alignment, overlap and FP checks depend on vtype and on
register indices, and as long as one verdict covered all of it a wrong table
entry could hide behind an unrelated satisfied check.

Two things the oracle taught, both of which contradicted an earlier reading
of the spec in this document:

* `OPMVV` funct6 `0x3e` is `vwmaccus` only in the **scalar** form.  The
  vector-vector encoding is unallocated, and the decoder accepted it as a
  widening MAC.  That was the only over-acceptance in the whole space and it
  is now gone; the test fails if any returns, so over-accept is ratcheted
  at zero.
* `VMUNARY0` selectors are `1`=`vmsbf`, `2`=`vmsof`, `3`=`vmsif`, `16`=`viota`,
  `17`=`vid`, with `0` unallocated.  The decoder was already right about
  1/2/3; it is only missing `vid`.  An earlier note in this README claimed
  the selectors were shifted and that `3` was reserved -- that was wrong, and
  it was the kind of wrong that a second opinion from a disassembler settles
  in one command.

`VFUNARY0` (`OPFVV` `0x12`) is likewise already grouped correctly: the legal
selectors are `0-3`, `6-12`, `14-23`, and the decoder's three width classes
cover exactly those.  The earlier claim that six of them were misplaced does
not survive the oracle.

#### The load/store oracle

`rvv/isa/gen_rvv_mem.py` does the same job for the vector load/store opcodes,
over 5120 encodings: is_store x mop x lumop x width x nf x mew x vm.  The
decoder's memory legality is set-theoretic in a way the arithmetic space is
not -- whole-register forms restrict nf to the register counts that exist, mask
forms forbid the masked encoding, indexed forms put a register where lumop
would otherwise be -- so a table read out of a disassembler is worth more here
than anywhere else.

It found one real gap: `nreg_ok`, which rejects whole-register accesses whose
nf field spells a register count that does not exist, was only feeding the
alignment check.  That is the wrong bin -- an nf of 3 is not a misaligned
encoding, it is an encoding that does not exist -- and it is now part of
`vec_op_legal`, where the oracle can see it.  With that moved, the decoder's
memory legality matches the ISA exactly: 0 over-accept and 0 under-accept over
all 5120 keys.

One thing about that zero was wrong until later: only the over-accept ratchet
was armed.  The memory test carried `MAX_UNDER = 999999`, so an under-accept
anywhere in the memory space would have printed its line and passed anyway --
the arithmetic oracle has had both ratchets at zero since the 348-under-accept
sweep, and the memory one quietly had no gate at all.  Both are zero now, and
the gate is proved to bite rather than assumed to: rejecting one legal load
class in a scratch copy of the decoder (`width = 111` loads) turns the report
into 276 under-accepts and `FAIL tb_aq_rvv_mem_legal: under-accept grew past
0`, and the scratch edit is reverted before the next run.

Two more corrections, both from the data:

* Whole-register loads with a non-zero width are **not** reserved.
  `vl1re16.v`, `vl1re32.v` and `vl1re64.v` are real instructions, so requiring
  width 000 on the load side would have been an under-accept, not the missing
  check an earlier note claimed.  Only the store form restricts width.

* The `width` field's 010 and 011 are not vector widths at all -- they are the
  scalar `flw`/`fld` sharing the opcode.  The oracle records nothing for those
  encodings and the vector decoder claims nothing, so they agree at "illegal
  for the vector unit" for the right reason; the script says so rather than
  silently scoring them.

What a legality oracle cannot see is which *register* an operand role maps to,
so operand roles need directed tests instead.  One was reported wrong and is
not: `vrgatherei16.vv` takes its 16-bit index in **vs1** and its data in vs2,
which is what `deps/riscv-vector-tests` states outright in
`generator/insn_vdvs2vs1vm.go` ("vrgatherei16 reads vs1 (16-bit indices) and
vs2 (SEW data)") and what the RTL does with `i_log2 = lmul + 4 - sew`.  The
claim that the index was analysed on the wrong register was inverted.

`tb_aq_rvv_decd` now pins it with cases that a vs2-indexed implementation fails
rather than with a restatement: at e8/m1 the index group is two registers, so
an index on vs1 forces vs1 even and leaves vs2 free, while an index on vs2
would do the opposite.  Swapping `i_align`/`i_range` to vs2 by hand makes
exactly the discriminating case fail, so the assertions are not vacuous.  A
second case pins the 16-bit EEW independently of SEW (at e32/m1 the index group
falls below one register and carries no alignment requirement), and a third
keeps plain `vrgather.vv` on SEW/LMUL indexing so the special case cannot leak
across the two instructions.

Both ratchets now read zero: the decoder's verdict agrees with the
disassembler everywhere in the OP-V arithmetic space.  Getting there needed
three corrections to the oracle before any RTL changed, and the honest account
of the 348 is that only 64 of them were real.

* The `vs1` field is a selector in some spaces and data in others, and two
  candidate discriminators both fail.  Pseudo-instructions name one encoding
  twice (`vfneg.v` is `vfsgnjn.vv` with `vs1 == vs2`), so counting mnemonics
  marks data spaces as selectors; and the spaces whose `vs1` really is a
  selector are exactly the ones whose instructions write a scalar register
  through that field (`vmv.x.s`, `vcpop.m`, `vfirst.m`), so looking for a
  scalar operand marks selector spaces as data.  What works is simply whether
  all 32 values are legal, applied per `vm` because `vmerge.vvm` and `vmv.v.v`
  share funct6 `0x17` and differ only in the `vm` bit.  Fixing this alone
  removed about a hundred phantom under-accepts.

* The sweep now holds `vs2` at zero instead of sampling two values and taking
  the union.  `vid.v` and `vmv.s.x` require the bits they do not use to be
  zero, so a non-zero `vs2` makes them look unallocated -- but the union then
  also made `vs2`-guarded encodings look legal, and the decoder was reported as
  rejecting 284 encodings it was right to reject.  The price is that this table
  says nothing about a non-zero `vs2`, so that dimension is pinned by directed
  assertions in `tb_aq_rvv_decd` instead: `vmv.v.v`, `vmv.v.i`, `vmv.v.x`,
  `vfmv.v.f`, `vmv.s.x` and `vid.v` are all reserved with a non-zero `vs2`,
  and `vfmv.f.s` is the exception, asserted legal, because there `vs2` is the
  real source vector.

The 64 that were real: `OPIVI` funct6 `0x15`, half of `vror.vi`.  Its immediate
is six bits and does not fit in `vs1`, so the top bit is the low bit of funct6
-- `010100` is the `imm[5]=0` half and `010101` the `imm[5]=1` half of one
instruction.  The decoder listed only `0x14` and so rejected every rotate by 32
or more.  `tb_aq_rvv_decd` had asserted the missing half was reserved; that
assertion was wrong and is now the opposite assertion.

Nothing else moved: an instruction the engine does not implement still traps,
but it now traps at the execution table rather than at the decoder, which is
where "not implemented" belongs.  The test passes under both Icarus and
Verilator 5.032.

### Operand widths: vector extension and store data groups

Two operand-width bugs reported in review were real and are fixed; a third
report was real but has no oracle, so it is not implemented.

**`vzext`/`vsext` had the widening direction backwards.**  The decoder computed
the destination as `LMUL * 2^f` and the source as `LMUL`, and its size check
required `SEW * 2^f <= 64`.  Extension instructions are the other way round:
SEW and LMUL describe the *destination*, and the source is read at `SEW/2^f`
with `EMUL = LMUL/2^f`.  The old code is self-refuting, because it accepted
only nonsense: `vsext.vf8` passed the size check only at SEW=8, where its
source element width would be one bit, and it rejected every real use (at
SEW=64 the check computes `3 + 3 > 3`).  The direction is now
`d_log2 = LMUL`, `s0_log2 = LMUL - f`.

The source-width rule is confirmed by the test generator's own configs rather
than by recollection: `deps/riscv-vector-tests/configs/v/vzext.vf2.toml` has an
**empty** `sew8` list while `sew16` and `sew32` carry values, which is exactly
"the source is SEW/2, so SEW=8 has no legal encoding".

**The extension selector to factor map was wrong for four of six selectors.**
Disassembly of `OPMVV` funct6 `0x12` gives `vs1` 2 `vzext.vf8`, 3 `vsext.vf8`,
4 `vzext.vf4`, 5 `vsext.vf4`, 6 `vzext.vf2`, 7 `vsext.vf2`.  The decoder sliced
`vs1[2:1]`, which yields `2->2, 3->2, 4->3, 5->1, 6->1, 7->1`: 6 and 7 right,
the first four wrong.  It is now an explicit `case` over the selector pairs.
No encoding oracle can see this, because every selector is a legal encoding, so
`tb_aq_rvv_decd` pins each selector pair with a case whose width requirement
separates it from its neighbours.

**Store data groups were checked against SEW/LMUL instead of the memory EEW.**
For a unit-stride or strided store the data sits in the `vs3` field and spans
`LMUL * EEW / SEW` registers, but only the load path consumed the memory-EMUL
descriptor (`d_chk_log` is gated on `dstv_r`, which a store does not set).
Store data was therefore sized by `s1_log2 = LMUL`.  `vse8.v` at e64/m8, whose
data group is one register, was rejected for not being eight-register aligned,
while `vse64.v v1` at e8/m1, whose data group is eight registers, was accepted.
Indexed stores were already right by accident, because their data EMUL really
is LMUL.  Both directions now have a directed case, and the load side gets the
same pair so a future edit cannot fix one and break the other.

**`vrgatherei16`/indexed-segment overlap is not implemented.**  The claim was
that an indexed segmented load must not overlap its destination segment group
with the index group, and there is no local oracle for it: no specification text
is present, and `deps/riscv-vector-tests/generator/insn_vdvs2vm.go` allocates
`vs2 = vd * 2`, so the generator never emits an overlapping case and therefore
says nothing about whether overlap is legal.  Adding a rejection rule on
recollection would risk trapping valid programs, so the decoder is unchanged
here and the gap is recorded instead of guessed at.

For the same reason the extension overlap rule is left as it was: it permits the
source only at the top of the destination group, which under the corrected
operand model means a fractional source EMUL can never overlap.  That matches
the widening rationale (a source in the low part would be overwritten by the
earlier destination elements) and it keeps `vzext.vf2 v0, v0` legal at e32/m1
while rejecting it at e16/m8, which is the pair the testbench now asserts.

One Verilog trap surfaced while fixing the size check: `(lmul_l2 - f_ext_r) >= -3`
never holds, because `f_ext_r` is a bare `reg` and mixing it with a signed
`integer` makes the whole expression unsigned, so `-3` becomes `32'hFFFFFFFD`.
The bound is now applied to `s0_log2`, which is already an integer, through
`emul_ok`.

`aq_rvv_vpu_rtu_arb`'s structural checks printed `ERROR: ...` and continued,
and `run_unit.sh` only scans for the testbench `PASS` line, so those assertions
could never fail a run.  They are `$fatal` now.

### Rounding area: one incrementer instead of a second adder

Post-shift rounding was mathematically right but structurally wrong.  The lane
added the rounding result with a second `aq_rvv_adder64`, which is carry-
lookahead machinery for a `+1`, and it rebuilt the guard/sticky selection that
the shifter had already computed on the way through.

`+1` is a prefix-AND problem, not an add problem: adding one flips the run of
trailing ones plus the first zero and touches nothing else.  `aq_rvv_inc_seg`
therefore computes

```
p[i]   = AND of a[j] for j in [element_start(i), i)
sum[i] = a[i] ^ (inc[element(i)] & p[i])
```

with the propagate chain restarting at each element boundary, which is the same
partition property the adder had.  The element masks are vectors rather than
four unrolled copies of the loop, so one 64-bit pass covers every SEW.  The
lane now decides one bit per element instead of building a 64-bit increment
vector, so the four `case (vxrm)` arms collapse to one.

`aq_rvv_shifter` gained `guard` and `sticky` outputs, because it is the only
block that knows which bits a shift discarded.  The lane no longer owns a
second variable-bit-select network.

Measured with `yosys 0.70`, `hierarchy -top; flatten; proc; opt -full;
techmap; opt -full; abc -lut 4; stat`, because an area claim without a number is
just an opinion:

| block | before | after | delta |
|---|---|---|---|
| `aq_rvv_lane` (flattened, contains the whole rounding path) | 1133 LUT4 | 731 LUT4 | **-402 (-35.5%)** |
| `aq_rvv_adder64` alone | 252 LUT4 | -- | |
| `aq_rvv_inc_seg` alone | -- | 129 LUT4 | **-123 (-49%) versus the adder** |

Both halves of the change pay.  The incrementer replaces a 252 LUT4 adder with
129 LUT4, and relocating guard/sticky is worth more than that again, because
inside the lane the bits feed a one-bit decision and `abc` can optimise across
the boundary.  Measuring the shifter as its own top instead reports +247 LUT4
for the same block, which is why the aggregate above is quoted from the lane:
with `guard`/`sticky` as primary outputs, no consumer exists to fold the
reduction into, and the isolated number overstates the cost.  That trap is worth
remembering for the next area claim.

### One incrementer, and why a hand-built prefix tree loses

The averaging group added a *second* incrementer, because `(a +/- b) >> 1` also
ends in `Q + 0/1`.  Two 64-bit prefix networks sat in the same combinational
block for two operation families that can never execute in the same beat, so
they are now one, with the operand and increment byte selected ahead of it
(`is_avg ? avg_q : shift_result`).

`regress/run_area.sh` reproduces both sides: with no argument it measures the
working tree, with a revision it exports that revision and measures it.  The
flow is `synth_gowin`, because the part this is aimed at is a Gowin FPGA: the
counts are then cells the device actually has -- LUT1..LUT4 plus the wide
`MUX2_LUT5/6` primitives -- rather than one aggregate `$lut` number.

| variant | `aq_rvv_inc_seg` sites | lane LUT sites | lane wide muxes | lane cells |
|---|---|---|---|---|
| INC0: two flat incrementers (before) | 245 | 7860 | 3547 | 12293 |
| INC1: one shared incrementer | 245 | **7589** | **3306** | **11720** |
| INC2: one shared, carry-select prefix | 232 | 7846 | 3469 | 11896 |

INC1 wins by 512 cells, 5.4% of the lane.  INC2 -- the eight-bit carry-select
grouping, written because the flat version looks like a 64-link chain -- is
**worse**: +257 LUT sites, and no faster.

The reason is worth recording, because it is the opposite of the intuition the
proposal was based on.  `abc` reassociates associative AND chains itself, so the
flat recurrence is not 64 LUTs deep after mapping: `ltp` reports length 8 for
the flat version and length 8 for the carry-select one.  Hand-building the
prefix tree spends logic to shorten a path the mapper had already shortened, and
the group selects it adds are exactly the optimisation `abc` was already doing
for free.  The carry-select version is therefore not in the tree; it was kept as
`regress/area/inc2_carry_select.v` instead, built and tested against the
exhaustive incrementer testbench (`PASS`) before being rejected on the number.
`./run_area.sh inc2` re-measures it, so the row above is reproducible rather
than a remembered measurement.

### One source at a time: the collector is told what the operation reads

Every request used to carry three descriptors and the collector read all three,
whether or not the operation had anything to do with the third.  It now carries
a use mask as well, and an operand whose bit is clear is marked complete on
entry with zero data, so it never issues an RF read.

Which bits can be cleared is not a single question:

| operand | when it is not read | decided by |
|---|---|---|
| B (vs1) | the `.vx`/`.vi` forms, whose second operand is the scalar broadcast | the encoding |
| C (old vd) | only when the beat writes all eight elements | the mask and the tail, per beat |
| C (old vd) | never for the mask compares and the two MAC families | the opcode |

The C row is the one worth stating out loud, because the first version of this
change cleared it for every non-MAC opcode and would have been a silent
correctness bug: the old vd is the **merge value** for every element the beat
does not write, so `vta=1` with a tail, or any `vm=0` beat, needs it even though
no arithmetic reads it.  It is now gated on `&active`, and the MAC/comparison
exceptions are or-ed in.

That means the win is one read per beat on the scalar forms, not a latency win:
with four banks and at most three descriptors the collector already finished in
one cycle.  What it removes is RF read-enable activity per beat, which is why it
is here as a supply change and not as a speedup.

`tb_aq_rvv_op_collector` pins both directions: a request with the B and C bits
clear must complete with those operands **zero** (the negative control, a
collector that ignores the mask, reads real register contents instead and fails
the same two comparisons), and the same request with all bits set must still
return all three.

Two things this does not say.  These are synthesis numbers, not place-and-route:
utilisation is a pre-P&R cell count and nothing here is an Fmax claim.  And the
`abc -lut 4` figures quoted above for R1 are not comparable with this table --
they report a single `$lut` cell type, while the numbers here are device cells,
which is why the same lane reads 4002 there and 7860 sites here.

The first version of the shifter change decoded the guard position into a
one-hot mask per element and derived the below-mask with a per-element subtract.
That is tidier to read and measured 441 LUT4 in the shifter, about three times
the dynamic-index form it replaced, so it was discarded after measuring rather
than kept for looks.  The kept formulation is the original one, moved.

`tb_aq_rvv_inc_seg` checks the incrementer against `aq_rvv_adder64` as an
independent reference, which is exactly the substitution being made: all-ones
elements, one increment at a time with quiet neighbours, exhaustive element-0
values at e8, and random vectors over all four SEWs.  `tb_aq_rvv_shifter` gained
guard/sticky coverage with a reference that walks the bits and compares each
against the shift amount directly, rather than reproducing the mask arithmetic,
plus a case asserting that a left shift reports no discarded bits.

### Scalar and immediate operand forms

The engine executed 41 encodings, all of them `.vv`.  The scalar forms were
decoded as legal RVV and then trapped as unimplemented, which is consistent but
left the most valuable headroom on the table: the multiplier already took a
scalar operand, so the ALU forms needed a source path, not new arithmetic.

What was actually missing, once the path is traced:

* `aq_rvv_uop_map` asserted the scalar operand for `OPMVX` only, so a `.vx`
  ALU op reached the engine with `scalar_en` low and quietly ran as if `vs1`
  were the second vector operand.
* `aq_rvv_math_engine` wired `.src1(op_b)` into the ALU unconditionally.  The
  scalar broadcast existed, but only on the MDU operand.  Both now share one
  `bcast` function and one `alu_src1` mux, so there is a single place where a
  scalar becomes an element-wide operand.
* The immediate forms have no register to read: the 5-bit signed immediate sits
  in the `vs1` field.  `aq_rvv_p2g_top` selects `{{59{inst[19]}}, inst[19:15]}`
  for `OPIVI`, sign-extended to 64 bits, so the engine's per-SEW truncation
  produces the SEW-wide sign extension without needing to know it is an
  immediate.  `vadd.vi vd, vs2, -1` therefore adds minus one, not 31.
* `vrsub` subtracts the other way round.  It is its own lane operation
  (`RVV_ALU_RSUB`) rather than a flag on `SUB`, because the operand order is a
  property of the instruction.  The swap happens on the adder inputs, so the
  carry and overflow logic stays one statement per element width instead of a
  second copy with the operands exchanged.

The table is where the decision lives, so the new forms are lines in
`rvv_int_isa.enc`'s source, and the generator learned to handle them: a row may
name several forms with `+`, the suffix comes from the form rather than from the
spelling in the table, and every spelling that assembles is recorded rather than
just the first.  That last point matters more than it looks.  `vror.vi`'s rotate
amount is six bits and does not fit in `vs1`, so `imm[5]` is the low bit of
funct6: `0x14` and `0x15` are two halves of one instruction.  Encoding one
spelling would have left half of `vror.vi` unimplemented, which is the same bug
class the decoder had.

Two latent defects surfaced while crossing 41 -> 68 table rows, both invisible
below 64:

* the generated golden module took its index as `input [5:0] i`, so rows 64 and
  up aliased onto 0 and up, and the table test lost exactly the two rows that
  had just been added;
* `load_golden` in the same testbench passed `q[5:0]`, so it aliased the same
  way even after the port grew.

Both now derive their width from the row count.  The lesson generalises: a fixed
index width in a generated artifact is a limit that only announces itself at the
boundary.

Three unit tests had encoded the gap as an expectation -- `vadd.vx` and
`vadd.vi` asserted unsupported in the uop-map test, and both the p2g tests
asserted that a `vadd.vx` traps.  Each became an execution case with a checked
result, plus a trap case for an `OPIVX` form that is still unimplemented
(`vmseq.vx`), so the scalar path cannot have widened what the engine claims to
support without a test noticing.  The `vadd.vx` case is also what caught an
argument-order mistake in my own test: `vaddvx`'s first argument is `vs2`, not
`vd`, and the first version silently checked the wrong operands.

Coverage now: 68 encodings, from 41.  Everything the ALU can already compute
has its scalar and immediate forms where the ISA defines them, and `vrsub` is
new in both scalar forms.  Still absent, and still trapping: the widening,
narrowing, saturating and reduction families, the mask comparisons beyond
slt/sltu, gathers and slides, and the FP forms.

### The operand-semantics oracle

The encoding oracle asks whether an encoding is an instruction.  Every bug of
the last three rounds was in the *next* question, which nothing was checking:
given that it is an instruction, which registers does it touch, at what width,
and what may overlap what?  An extension instruction read as a widening one and
a store data group sized by SEW instead of by the memory EEW are both perfectly
legal encodings, so no amount of encoding sweep can see them.

`rvv/isa/gen_rvv_sem.py` builds the missing reference.  The trick that makes it
affordable is that the space does not need 897 hand-written rows: almost every
instruction in it is an instance of one of a handful of operand *families*, and
the family follows from the mnemonic, which the disassembler already supplies.
So the hand-written part is a rule per mnemonic prefix, and the generated
`rvv_vec_sem.enc` assigns a family to every one of the 16,990 legal
(form, funct6, vm, vs1) keys.  A mnemonic that matches no rule is counted as
UNMODELED rather than guessed at, and the testbench reports how many spaces it
skipped: 712 of 896, currently.

Families, and what each says about operands:

| family | src0 | src1 | dst | overlap |
|---|---|---|---|---|
| SAME | SEW | SEW / scalar / imm | SEW | free |
| CMP | SEW | SEW / scalar / imm | mask | vd != 0 when masked |
| WIDEN | SEW | SEW / scalar / imm | 2*SEW | source only at the top |
| NARROW | 2*SEW | SEW / scalar / imm | SEW | source only at the bottom |
| EXT | SEW/2^f | -- | SEW | source only at the top |
| VMV | SEW | -- | SEW | free |

The reference model in `tb_aq_rvv_sem` is then one paragraph, because the
ISA's per-family size rules all collapse into a single statement: **an operand
is legal when its EEW is a real element width (8..64 bits) and its EMUL =
LMUL * EEW / SEW is between mf8 and m8.**  The decoder spells this out family
by family -- WIDEN needs SEW <= 32, NARROW needs that and a source that fits,
EXT needs SEW/2^f >= 8 -- and every one of those is a consequence.  Which is
the point: reading an extension as a widening instruction violates the single
rule immediately, and that is exactly the bug class that survived four earlier
review rounds.

The sweep is 184 keys x 4 SEW x 8 LMUL x 7 register patterns: 41,216 checks,
two ratchets at zero.

Making it non-vacuous was not free, and the reason is worth recording.  The
first version collected one key per space by asking the generated table at
`vs1 = 0`.  Selector spaces have no entry there -- the extension selectors are
2..7 -- so every EXT space was silently classified as unmodeled and skipped, and
the oracle reported a clean zero while checking none of the family it was built
for.  Re-injecting the extension-direction bug left it green, which is how the
hole was found.  It now probes the selector range, and the same injection gives
26 over-accept and 26 under-accept in EXT.  Any future claim that this oracle
passes should be accompanied by that injection test.

Three disagreements it found, all resolved by looking rather than guessing:

* `vwredsum`/`vwredsumu` were classified as WIDEN by my rule, because their
  mnemonic starts with `vw`.  They are reductions: the 2*SEW is the accumulator
  width and the destination is a single element.  Every destination check for
  them was wrong.  `vwsll` (OPIVV funct6 0x35) is the real widening shift and
  was missing from the rule.
* `vmv` is three operand shapes, not one: `vmv.v.*` moves a vector, `vmv.x.s`
  writes a scalar, and `vmv.s.x` takes a scalar source.  Matching the base name
  merged them.
* `vlmul` 101/110/111 mean mf8/mf4/mf2, so a model that reads the field as an
  integer puts fractional LMUL on the wrong side of the alignment rule.  The
  testbench had to decode it, which is the same trap the decoder avoids with
  `vlmul_l2 = vlmul[2] ? vlmul - 8 : vlmul`.

What is not covered here is memory operands: data EEW comes from the
instruction's width field rather than from SEW, and there is an index operand
with its own EMUL.  That is a separate family, described next.

### The memory operand oracle

Memory does not need the disassembler the arithmetic families needed, because
the *fields* name the operation: `mop` separates unit-stride from strided from
indexed, and for unit-stride `lumop` separates the plain form from whole
register, mask and fault-only-first.  So `rvv/isa/gen_rvv_mem_sem.py` reads the
legal-encoding table `gen_rvv_mem.py` already produces and attaches a family to
each of its 598 legal (store, mop, lumop, width, nf, vm) keys.  `lumop` is
folded to zero when `mop != 0`, because those five bits are the vs2 register
number there and all five spellings in the legal table name the same
instruction.

One guard is worth naming because it is the failure mode that cost the two
earlier rounds: the family derived from the encoding fields is asserted equal
to the family derived from the mnemonic the disassembler produced, on all 139
legal rows.  The fields are authoritative, but a mapping written by hand from a
table and what an assembler actually calls the instruction are made to check
each other rather than trusted separately.

The families differ in exactly one respect -- which EEW sizes which group:

| family | encoding | data group | index group |
|---|---|---|---|
| UNIT | mop=00 lumop=00000 | EEW = width, nf fields | -- |
| FF | mop=00 lumop=10000 | as UNIT, load only | -- |
| STRIDED | mop=10 | as UNIT | -- |
| INDEXED | mop=01, 11 | EEW = SEW, nf fields | vs2, EEW = width |
| WHOLE | mop=00 lumop=01000 | one group, EMUL = nf+1 | -- |
| MASKMEM | mop=00 lumop=01011 | one group, EMUL = m1 | -- |

Everything else is the same single rule the arithmetic model uses: a group is
legal when its EEW is a real element width, its EMUL is between mf8 and m8, it
is aligned to its own size, it fits under v31, and a multi-field span is at
most eight registers.  One extra rule is architectural rather than
size-related: a masked load may not write v0.

The sweep is 598 keys x 8 LMUL x 4 SEW x 4 register patterns: 66,976 checks and
two ratchets at zero.  41,116 of those checks (61%) expect a rejection, which is
the number that says the sweep is not merely agreeing with itself.

Non-vacuity was established the same way as for the arithmetic oracle, by
re-injecting each half of the removed bug and requiring a failure that is
*localised to the family it belongs to*:

| injected fault | over-accept | under-accept | families hit |
|---|---|---|---|
| store data group sized by SEW instead of memory EEW | 1000 | 436 | UNIT, STRIDED |
| indexed data group sized by memory EEW instead of SEW | 1616 | 816 | INDEXED |
| indexed index group sized by LMUL instead of memory EEW | 2864 | 48 | INDEXED |

The disjoint signatures are the useful part: the first fault does not touch
INDEXED and the second does not touch UNIT, which is the distinction the model
exists to make.  All three leave the 598-key encoding sweep green, which is why
this oracle had to be built.

The indexed overlap rule is modeled and enforced: for a single-field indexed
load the measured spike/QEMU rule allows overlap only at the slots the operand
sweep establishes (an index group at least as wide as the destination at `vs2
= vd`; a narrower one at the top of that group; fractional narrower groups at
none), while a segment/multi-field indexed load destination may not overlap
the index group at all.  Indexed stores read both operands and stay
unrestricted in this model (QEMU is stricter; the difference is recorded in
the regression notes).  `tb_aq_rvv_mem_sem` carries the same rule as the
decoder's `mem_idx_ovl_ok`.

Execution rather than operand legality is covered by directed programs in
``programs/mk_fpseq.py`: M1 whole-register EEW/vstart, M2 mixed EEW, M3
mask/strided/indexed element walks, M4 precise trap/restart and FOF, M5
segment field ordering, fractional-EMUL field placement, whole-segment
mask/vstart, indexed segments and fault-only-first segment loads, M6
Linux standard-V context save/restore (all 32 registers via four vse8/vle8
groups, 512-byte compare, two-context `m6ctx_ab`, CSR restore order,
whole-register vs8r/vl8r, VS state/CSR races), and the 2e6 M6 review rows:
D-cache-clean/invalidate (`m6dccmo`), cache-enabled mask/stride/index/segment
(`dcon` variants), S/U-mode Sv39 page-fault map/restart (`m6sv39s`/`m6sv39u`),
cross-page S-mode fault/restart (`m6dccross`), fence+STB drain
(`m6dcfence`), interrupt at a non-zero element (`m6irqmid`, `m6irqmask`,
`m6irqidx`, `m6irqseg`, `m6irqfo`, `m6irqstore` with mcause[63] pinning),
real DTU debug trigger on FOF (`m6foftrig`/`m6foftrig0`), AXI load SLVERR
faults (`m6axild`/`m6axivld`, plus the XFAIL-classified store-response rows),
natural-alignment element-walk fallback/trap controls, D-cache-enabled
hit/forward/eviction coherence rows, and the 2e7 true S-mode exception rows
(`m6sspfload`/`m6ssv39u`/`m6sstore` delegated faults with stvec/SRET and
vstart resume, `m6snonid`, `m6sa0`/`m6sd0`/`m6sro` PTE A/D/W checks,
`m6ssum`, `m6sasid` ASID/shootdown/global, `m6stimer` CLINT STIMECMP
interrupt).  The memory-operand model deliberately remains a
decode-legality oracle only.

A3 full-core arithmetic differential (Step 2e12) adds 24 FPSEQ rows to
`programs/mk_fpseq.py` covering widening add/sub `.vv/.vx/.wv/.wx`,
vwsll `.vv/.vx/.vi`, vzext/vsext vf2/vf4/vf8, narrowing shifts/clips
`.wv/.wx/.wi`, fractional LMUL, the max legal EMUL=8 groups and LMUL=8
same-width boundary, legal differing-EEW overlap, vsmul/vxrm/vxsat, all
widening multiply/MAC sign roles, interleaved scalar MUL/FP/RVV multiply,
vector context save/restore, and arithmetic IRQ/flush cases.
`qemu/run_a3_qemu.py` links each generated instruction stream at 0x1000 for
`qemu-riscv64` user mode (same data 0x2400/signature 0x3000), checks the
committed QEMU pins in `qemu/a3_ref_pins.txt`, and optionally runs a full-core
`vtb` with `+RVV_R2B_SMOKE` and compares the complete 16-byte signature.
The IRQ row uses the new TB hook `+RVV_IRQ_ARITH`, which injects MEIP while
`aq_rvv_math_engine` is busy; the flush row traps a younger illegal
instruction right after an in-flight vsmul.  For those two rows the first
12 signature bytes are QEMU-differential arithmetic hashes and word 3 is the
architectural trap-status expectation (0x80000b00 / 0x00020000).

### The mask compares, and the execution work list

Six mask compares had no implementation: vmseq, vmsne, vmsle, vmsleu, vmsgt and
vmsgtu.  They decoded as C_CMP already, so they trapped as *unsupported* rather
than illegal, which is the failure mode that costs a debugging round: the
encoding was right, the operation was simply absent.

They need no new arithmetic.  Two primitives cover all six -- the adder's
element sum is zero exactly when the operands are equal, and the signed or
unsigned less-than the existing vmslt/vmsltu cases compute -- and
less-or-equal is `lt | eq`, greater-than its complement.  So the change is six
opcodes, one `case` in aq_rvv_lane, the range statement in aq_rvv_math_engine
(whose `op_in_range` and `is_cmp` both name the codes explicitly, and a missing
entry there silently makes the lane compare `src0 + src1` instead of
`src0 - src1`), and six rows in rvv_int_isa.tbl.  The assembler decides the form
availability: vmseq and vmsne have all three operand forms, vmsle and vmsleu
have all three, and vmsgt/vmsgtu exist only in scalar and immediate form.

Three things came out of doing it rather than describing it.

* The trap guard in tb_aq_rvv_p2g_top and tb_aq_rvv_p2g_core_if used vmseq.vx as
  its example of "an OPIVX form with no uop must trap".  Implementing vmseq made
  that assertion fail, which is the guard working: the property under test is
  that an unimplemented scalar form traps, not that this particular encoding
  does.  Both moved to vsaddu.vx, which was unimplemented at the time; it has
  since been implemented too, so the guard lives on vwsll.vx now -- see the
  fixed-point section below.
* A masked compare **may** name v0 as its destination.  Assumed illegal and
  written as an assertion; spike runs `vmseq.vv v0, v8, v9, v0.t` without
  complaint, because masked-off elements of a mask destination are undisturbed
  and nothing is lost by aliasing the mask source.  The assertion now pins the
  measured verdict.
* tb_aq_rvv_isa_tbl restates the engine's executable range so a new code cannot
  be added to one and not the other.  It now names the macros instead of the
  literals, so the two statements are literally the same expression.

The decode harness's "legal but not executable" note also became a work list.
It used to print one number; it now prints one line per (form, funct6) with a
count, which is enough to read the remaining coverage off the log:

| family | legal-but-unexecuted (form, funct6) rows |
|---|---|
| OPIVV (form 0) | 22 |
| OPFVV (form 1) | 37 |
| OPMVV (form 2) | 36 |
| OPIVI (form 3) | 15 |
| OPIVX (form 4) | 21 |
| OPFVF (form 5) | 38 |
| OPMVX (form 6) | 22 |

191 rows, 725 encodings -- the rows differ in weight because a data-field space
counts 4 encodes and a selector space fewer.

The note itself went from 789 encodings to 725, and the six compares are the
whole of that difference: 16 (form, funct6) rows x 4 encodes-per-row.  It is
685 after the saturating family, in the fixed-point section below.  Folded
fixed-point (vsadd/vsaddu/vssub/vssubu/vsmul/vssrl/vssra/vnclip/vnclipu), the
carry family (vadc/vmadc/vsbc/vmsbc), reductions, permutes and all of FP are
still in the list, and each of them needs arithmetic the lane does not have yet.

### Fixed-point: the saturating add/sub family

vsaddu, vsadd, vssubu and vssub were the cheapest quadrant of the fixed-point
group, and the only one that needs no new arithmetic at all: saturation is a
clamp on a sum the lane already computes.  The existing adder produces each
element's sum and an element carry, so

* unsigned add saturates exactly when the element carries out,
* unsigned subtract saturates exactly when it borrows, which is `~carry` of
  `a - b`,
* signed add overflows when both operands share a sign and the sum's sign
  differs, and signed subtract when they differ and the sum's sign follows the
  subtrahend.

so the clamp is one comparator-free `case` over `add_cout[e]`, the result's sign
bit and `add_a`'s sign bit per SEW, choosing all-ones, all-zeros, or the signed
min/max literal.  The four opcodes cost the lane a 6-bit `sat_e` register and
one `case`; they cost aq_rvv_alu and aq_rvv_math_engine nothing but the range
statement (`op_in_range`), which is the part that fails silently if forgotten --
an omitted code makes the lane add where it should compare.

**The opcode space forced a width change.**  The 5-bit ALU opcode could not
hold four more codes: 0..19 are the original ALU operations, 20..28 are taken by
the mask compares added last round, and 29..31 are all that is left.  So the
saturating family sits at 44..47, immediately after the MDU range (32..43), and
`op` became 6 bits from `aq_rvv_lane` through `aq_rvv_alu` to the engine
instantiation.  That width change reached the generator, and the generator had
a latent bug: `op_expr()` assembled every opcode with a literal `{1'b0, ...}`,
which was correct only while every macro was 5 bits wide.  Widening the macros
made it drop the high bit -- the supported flag -- so the whole table read as
"no uop" and every vector instruction in the integrated tests became an illegal
instruction trap.  `read_cfig()` now returns each macro's declared width and
`op_expr()` zero-extends to 6 bits instead of assuming it.

**vxsat finally has a source.**  D9 in the earlier control-plane review noted
that the sticky saturation flag could never become 1: the CSR existed, the
engine had no way to report a saturation, and `vxsat_we` was only driven by
software writes that all trapped.  The last of those was fixed when the vector
CSRs were made reachable (they are now in the CSR legality table, gated on
`mstatus.VS`), so software writes work; this round adds the hardware side.
The lane raises `sat_v` per element, the engine accumulates it into `sat_seen`
while the instruction runs and reports it as `vxsat_set` in the same cycle as
`done`, dispatch forwards it as `uop_vxsat_set` only when `run` is set, `done_r`
is not yet set and there is no exception, and aq_rvv_csr ORs it into the flag --
so a same-cycle software write cannot clear a hardware saturation.  A flushed
instruction reports nothing, which is what the new engine test checks.

Two things about that path were wrong on the first attempt and only the
core-facing test caught them, which is the argument for asserting at the
boundary rather than inside the block that owns the signal:

* aq_rvv_dispatch connected the engine's report pin to the shell's *own*
  output (`vxsat_set(uop_vxsat_set)` with `uop_vxsat_set` reading that same
  pin) instead of to an intermediate wire.  That is a combinational loop that
  simulates without complaint and reports nothing; the unit tests on the
  engine and on the wrapper both passed while the flag was dead.
* the engine raises the report in the cycle its own done is high, which is a
  cycle before the shell presents `uop_done`, and two before the core-facing
  `inst_done` (the wrapper registers it).  Forwarding the pin combinationally
  would have pulsed the flag a cycle early and needed a `!done_r` guard to
  stop it re-reporting.  The shell now latches it and presents it with
  `uop_done`, and the test watches the flag across the whole instruction
  rather than sampling at `inst_done`, so the off-by-a-cycle is stated rather
  than papered over.

What was still missing at that point: vssrl, vssra, vaaddu, vaadd, vasubu and
vasub needed the rounded shift R1 had already built with a different operand,
and they are the next section.  vsmul and the narrowing clip pair need the
product halves and the width gearbox respectively, so they stay out.

Directed tests were added at four levels, and the two guards that had been
standing in for "unimplemented scalar form" had to move again:

| level | what is pinned |
|---|---|
| aq_rvv_lane | every saturation boundary per SEW: carry/borrow, signed pos/neg overflow, and the in-range case that must not clamp |
| aq_rvv_math_engine | the four clamps read back through the RF, the reporting cycle of `vxsat_set`, and that a flushed instruction does not raise it |
| aq_rvv_decd | the three legal forms, plus OPIVI 0x22/0x23 as reserved, with `EU_VALU` and the uop fields |
| aq_rvv_uop_map, aq_rvv_isa_tbl | the four opcodes and their place in the engine's executable range |

The trap guard in tb_aq_rvv_p2g_top and tb_aq_rvv_p2g_core_if moved from
vsaddu.vx to vwsll.vx (funct6 0x35, widening shift).  That is the third time the
same assertion has had to move -- vmseq.vx, then vsaddu.vx, now this -- and it
is worth naming as a pattern: "a legal encoding with no uop must trap" is a
property that has to be re-pointed at whatever is still unimplemented, so the
example is a moving target by construction and its comment records the chain.

With the saturating family executable, the decode harness's work list drops
from 191 (form, funct6) rows / 725 encodings to 181 / 685:

| family | legal-but-unexecuted rows | encodings |
|---|---|---|
| OPIVV (form 0) | 18 | 66 |
| OPFVV (form 1) | 37 | 148 |
| OPMVV (form 2) | 36 | 126 |
| OPIVI (form 3) | 13 | 49 |
| OPIVX (form 4) | 17 | 63 |
| OPFVF (form 5) | 38 | 148 |
| OPMVX (form 6) | 22 | 85 |

Ten rows and forty encodings, and ten is exactly four OPIVV rows (the four
instructions), four OPIVX rows (the two adds and the two subtracts) and two
OPIVI rows (the adds only, since the subtracts have no immediate form).

### Fixed-point: the scaling shifts and the averaging group

Two of the four remaining fixed-point groups need no new arithmetic, so they
went in together.  vssrl/vssra are the existing barrel shifted right with the
R1 rounding increment switched on, and vaaddu/vaadd/vasubu/vasub are
`(a +/- b) >> 1` on a sum the adder already produces.

**The scaling shifts.**  The lane already computed `Q = X >> d` with guard and
sticky from the shifter, and already had the per-element increment decision --
it was simply never reachable, because `round_en` was tied to zero and vxrm was
hardwired.  So vssrl/vssra are two opcodes, a shifter-opcode mux (the fixed-point
codes are 48..53 and the shifter's own field is five bits, so passing
`op[4:0]` would have handed it a rotate code), and a rounding decision that is
on because of the opcode rather than because of an outside enable.

The one genuinely new piece looked like a saturation report.  A rounding
increment can carry out of the element, so the first version noticed the carry
out -- `inc_e[e] && the shifted element is all ones` -- and raised `sat_v`, and
asserted that spike does the same.  That was wrong on both counts and is
corrected in the next section: vssrl/vssra do not saturate at all, so they no
longer touch the flag, and no fixed-point opcode may report a saturation for an
element it does not commit.

**The averaging group.**  `(a ± b) >> 1` needs one bit more than SEW for the
exact value, and both halves of that bit were already available:

| operand form | the (SEW+1)-th bit |
|---|---|
| vaaddu / vaadd | the adder's element carry |
| vasubu / vasub | the borrow, i.e. `~carry` |
| vaadd (signed) | both operands share a sign → that sign, else the sum's sign |
| vasub (signed) | the operands differ in sign → the first operand's sign, else the sum's |

The signed rows are the same expression the lane's vmslt uses, which is why
`vasub 0x80 - 0x01` gives 0xc0 under RNU and 0xbf under RDN: the exact value is
-129, which does not fit in eight bits, and taking the sum's own sign bit would
have produced a positive average.  Guard is bit 0 of the sum, sticky is empty,
and Q[0] is bit 1, so the four vxrm modes reuse the incrementer with no second
adder.

A note on where these live: the averaging ops are funct6 0x08..0x0b in the
**OP-MVV** major opcode, next to the reductions, not in OPIVV.  The decoder
already accepted them as integer binary operations; the assembler is what says
which opcode they are, and `rvv_int_isa.tbl` names them there.

**vxrm is now a wire from CP0 to the lane.**  It was a CSR with no consumer:
`aq_rvv_csr` recorded it, `aq_rvv_cp0_vset_exec` exposed it, `aq_cp0_top` read
it back for software, and the engine drove the lane with a literal `2'b0`.  The
mode now travels `cp0_idu_vxrm` → the vector unit → the shell (latched with the
rest of the descriptor, so a vset between issue and execution cannot change it)
→ the lane.  Nothing else changed: vsrl/vsra still pass `round_en = 0`, so plain
shifts never round.

### The LSU vector path gets a SEW decoder

R2b puts the RVV 1.0 memory unit on the real LSU, and the AG is where SEW has to
become an element size.  In this fork the AG's vector side is not thin, it is
*absent*: `aq_lsu_ag` hardwires `vsplit_on = 1'b0`, `vsplit_access_size = 4'b0`,
`vsplit_acc_cnt = 4'b0`, `vsplit_last = 1'b0` and `ag_pipe_vls = 1'b0`, and the
two places that still look at `ag_pipe_sew` spell out `BYTE/HALF/WORD` by hand.
So an e64 access had no size, no aligned address and a zero store-data shift.

`aq_lsu_vsew_dec` is that decode, as a module with no state:

| sew | element bytes | per 64-bit beat | align mask | store shift for one consumed element |
|---|---|---|---|---|
| 00 (e8) | 1 | 8 | 0 | 1 |
| 01 (e16) | 2 | 4 | 1 | 2 |
| 10 (e32) | 4 | 2 | 3 | 4 |
| 11 (e64) | 8 | 1 | 7 | 8 |

It also produces the byte-valid mask of a single element placed at the access
offset, which is the piece an e8 store needs and the old constant (`bytes_vld_vmask
= all ones`) could not give.

The AG now takes its element size, address alignment mask, byte-valid mask and
store-data shift from this decode, instead of from the scalar size field
(`ag_pipe_func[3:2]`, which for a vector instruction carries the operation, not
a size) and instead of a hand-written case.  Everything is behind `ag_pipe_vls`,
which is still `1'b0` -- the vector path is not reachable until the LSU is made
to see vector instructions -- so no scalar timing path changes, and the change is
verified the only way that currently means anything: the decoder's own exhaustive
test, then the whole-core smoke unchanged.

`tb_aq_lsu_vsew_dec` is a sweep, not directed cases: 4 SEWs x 8 access offsets x
16 consumed-element counts, every output checked against `1 << sew`, plus the
byte-valid mask bit by bit.  It also pins the two e64 statements that the old
hand-spelled case got wrong (mask `0xff`, shift 8) so a regression to
`BYTE/HALF/WORD` fails rather than silently passing.

### The AG gets an element sequencer, and `ag_pipe_vls` stops being a constant

The AG runs one 64-bit beat per EX1 replay, so what it needs per beat is not the
vector length but three facts about the beat in front of it: which element it
starts at, how many of its slots are spent, and whether the vector ends inside
it.  `aq_lsu_vsplit` is that sequencer, and it is where `vsplit_acc_cnt`,
`vsplit_ele_next_align`, `vsplit_last` and `vsplit_on` now come from instead of
`4'b0`/`8'b0`/`1'b0`.

    slot(i) = (base_offset_in_beat + i) mod per_beat
    n(i)    = min(per_beat - slot(i), vl - vstart - i)
    last    = i + n(i) >= vl - vstart

`base_offset_in_beat` is what makes a misaligned base cost slots in the first
beat instead of reading past it, and `vl - vstart` is what makes a resume after
a fault a restart of this sequencer with a different `vstart` rather than a new
mechanism.  `vl <= vstart` retires with **no beat at all** -- the instruction
completes and touches no memory, which is the case a "one empty beat" shortcut
would get wrong.

`ag_pipe_vls` is now `vsplit_busy`: the slot carries a vector access exactly when
the sequencer has one in flight.  That is a definition instead of a constant, and
it is what turns the whole vector side of the AG (element size, alignment,
byte-valid mask, store-data shift, the replay protocol) into logic that is merely
*waiting for a driver*.  The driver is the next step; `aq_lsu_top` ties
`vlsu_vs_start` low, so nothing in the core reaches it yet and no scalar timing
path changes.

`tb_aq_lsu_vsplit` checks properties, not expected values, over
(sew x vl x vstart x base offset): the beats cover `[vstart, vl)` exactly once
and in order, `last` fires on exactly one beat, `acc_cnt` is the slot the beat
starts in and no beat carries more than its remaining slots, the beat count is
`ceil((vl - vstart + slot0) / per_beat)`, and `vl_upval` ends at `vl`.
Negative control: asserting `last` only from slot 0 (i.e. pretending every access
is beat-aligned) fails 572 of the checks.

### The core-side sequencer for one vector access

`aq_rvv_lsu_seq` is the other end of that handshake: it holds `vl`/`vstart` and
the element progress, tells the RF side which element a store must fetch or a
load must merge, and reports `vl_upval` when the AG faults.  It does not touch an
address -- the AG owns AGU, DTLB, PMP, cache and store buffer, and
`aq_lsu_vsplit` owns the element split.

The contract is written down in the module header because the 0.7.1 peer that
used to define it is gone: `seq_start` (one cycle), `seq_vl`, `seq_vstart`,
`seq_ack` per beat, load data back with a byte-valid mask, and `lsu_expt_vld` for
a fault on the beat being presented.

Three decisions are worth naming, because each of them was wrong in the first
version and is now pinned:

* a beat advances the element counter by the elements it actually carried, not by
  `per_beat`.  Advancing by the width leaves `vl_upval` past `vl` -- 8 for a
  one-element e8 vector -- and `vl_upval` is the resume point;
* the indices handed to the RF side (`st_ele`, `ld_ele`) are **architectural**
  element indices, `vstart + offset`, not offsets inside the remaining work: a
  store re-executed after a fault must fetch the element it fetched before;
* `vl <= vstart` retires with no beat and no memory access, and `done` stays
  asserted until the next issue so a completion with zero beats is observable at
  all.

`tb_aq_rvv_lsu_seq` runs both directions over (sew x vl x vstart) against a
behavioural model of the AG and asserts the beat count, the element indices the
RF side sees, the empty-vector case, and that a trapped beat leaves `vl_upval` at
the in-flight element.  Negative control: advancing by `per_beat` instead of the
beat's own element count fails 222 checks.

### It is wired into the core, and idle

The four ties in `aq_lsu_top` are gone: `vlsu_vl[7:0]`, `vlsu_vs_start`,
`vlsu_vs_ack` and `vlsu_vstart[6:0]` are top-level inputs of the LSU now, and
`aq_core` drives them from one `aq_rvv_lsu_seq`.  `seq_start` is
`assign rvv_lsu_seq_start = 1'b0`, so the AG's vector side stays in the state
`ag_pipe_vls = vsplit_busy` puts it in when no access is in flight, and no scalar
path changes.  `aq_rvv_lsu_seq.v` is in `C906_asic_rtl.fl`.

What this step buys is not behaviour, it is that the whole path is compiled,
elaborated and measurable before anything is allowed to issue onto it.  Three
gates hold it:

| gate | result |
|---|---|
| `run_core_lint.sh` | 0 errors, 589 warnings, none above `lint_baseline.txt` |
| `run_core_smoke.sh` | `RVV_R2_PASS`, `RVV_R3_PASS` |
| `run_unit.sh` | 67 passed |

Two negative controls, because "it compiles" is not the claim:

* restoring the previous `aq_lsu_top.v` (the revision with the four ties) and
  re-running the same lint gives `%Error-PINNOTFOUND` four times, at
  `aq_core.v:1870-1873` -- the ports are the connection, not a decoration;
* renaming `seq_ack` inside the sequencer gives `PINMISSING 8 -> 9`, i.e. the
  baseline histogram notices a port left dangling.

### A lint gate that is not the smoke

`run_core_smoke.sh` has to pass `-Wno-fatal`, so a new `MULTIDRIVEN` or
`WIDTHTRUNC` scrolls past as a notice.  `run_core_lint.sh` elaborates the same
file set with `--lint-only --timing` and keeps three things separate:

* `%Error-*` lines are failures, whatever `-Wno-fatal` says;
* the per-code warning histogram is compared with `lint_baseline.txt`, so any
  code that grows by one is a failure and any code that shrinks is reported as
  an improvement;
* `--update` rewrites the baseline, and the resulting diff is the review.

The legacy tree enters at 589 warnings; that number is a floor to defend, not a
target.  The gate takes about 25 s, so it belongs in front of the smoke rather
than after it.

The 2e6 audit closed the remaining local width drift against the unchanged
`lint_baseline.txt` (the `aq_lsu_vsplit.v` narrowing and the opt-in `tb.v`
debug-probe casts; `PINMISSING` improved 8->6, `WIDTHEXPAND` 171->168,
`WIDTHTRUNC` 21->21): `run_core_lint.sh` now passes with 0 errors and 233
non-timescale warnings, none above baseline.

### Who owns a vector access in EX1

A vector load/store is decoded as `EU_VLSU`, and `EU_LSU_SEL` and `EU_VLSU_SEL`
are the same bit, so the IDU already knows the LSU's column of the EU vector is
set; the only reason the LSU never saw one is the `!ex1_eu_sel[EU_VEC_SEL]` term
in its three select expressions.  `rvv_mem_via_lsu` (a new IDU input, tied low in
`aq_core`) moves that ownership to the LSU and suppresses the vector selects,
which is the precondition for the AG, DTLB, PMP, cache and store buffer serving
the access.

It stays low until the vector-side data path exists, and the reason is written
down as a failing test rather than as an argument: with the input forced to 1
and nothing else changed, `RVV_R2` reports `out0=0 out1=0` because the loads
never reach the VRF while the LSU treats the instruction as one scalar 8-byte
access.  That is the negative control that says the switch moves ownership; see
`r2b_shared_lsu.md` for the three things still missing behind it.

The first of the three is in: `aq_rvv_lsu_wdata` maps one vector element onto
the LSU's store-data port (`lsu_wdata`, `lsu_data_shift`, `src2_reg`,
`src2_depd`).  The contract is dictated by `aq_lsu_dc`, which adds the element
offset to the address shift and rotates the data itself, so the block fills the
whole doubleword with the element instead of placing it.  `tb_aq_rvv_lsu_wdata`
pins the replication, the offset and the byte lanes; see `r2b_shared_lsu.md`.

Two of the three are in now.  `aq_rvv_lsu_merge` takes the load direction: which
vector register and which 64-bit half an element belongs to (`ele * SEW`, not
`ele`), and a byte-mask merge that keeps every byte the AG did not mark valid --
so one expression covers e8..e64 and a partially valid beat from a fault or a
misaligned base.  `tb_aq_rvv_lsu_merge` pins it over (sew x ele 0..127 x vd);
see `r2b_shared_lsu.md`.

`aq_rvv_lsu_rw` and `aq_rvv_lsu_seq` close the loop from the other end: the
sequencer starts when the LSU takes the EX1 op (`idu_lsu_ex1_sel` with
`func[FVLS]`), and the RF block serves one element per access, one read and at
most one write, with the element cut out of its doubleword for a store and the
byte-mask merge for a load.  Both are unit-tested and neither is instantiated
while `rvv_mem_via_lsu` is low; see `r2b_shared_lsu.md`.

`aq_rvv_lsu_func` is the gate the other two cannot work without: the LSU treats
an EX1 op as a vector access only when `func[FVLS]` is set (`aq_lsu_dc.v:1436`,
`:1475`), and that bit selects the per-element byte enables, the store-data port
and the absence of a GPR writeback.  The block maps RVV 1.0 onto the 0.7.1
`FUNC_VL*`/`FUNC_VS*` encoding that is still in `aq_idu_cfig.h`, and its
testbench checks it against those macros rather than against a restatement.

### vxsat records committed saturations only, and vssra does not saturate

Two corrections, both of which only appear if the flag is cleared before each
case and read back afterwards, rather than inferred from the result bytes.

**Masked-off, tail and pre-vstart elements may not raise the flag.**  The lane
merged the inactive bytes of `result` back to the architectural merge value --
correct -- and then reduced `sat_v` across all eight elements, so an element
that was never written could still set vxsat.  In the sequence below the sixth
element is past `vl` at e8: it saturates, its flag reaches the engine's sticky
accumulation, and a program that never touched it sees vxsat set.

```
vsaddu.vv v4, v8, v12       # vl=5, e8, tu/mu: v8[5]=0xff, v12[5]=0x01
```

The filter is per element and sits where the merge happens, because that is the
only place that knows each element's first byte, and that byte's `byte_en` and
`src*_vld` are what decide whether the element is active.  The engine needs no
change: it still ORs whatever the lane reports on a beat that was not flushed.

| case | vxsat |
|---|---|
| the saturating element is active | 1 |
| it is masked off (v0 bit clear) | 0 |
| it is past vl (tail) | 0 |
| every element is masked off | unchanged |
| vl = 0 | unchanged |

Every row is a spike result, and each of the three zeros has a matching one in
the same test file, so a filter that simply never reports a saturation fails
just as loudly as one that always does.

**vssrl/vssra wrap; they do not saturate.**  vxsat means a result had to be
clipped to fit the destination format.  A scaling shift rounds and wraps: at
e8, `0xff >> 1` under vxrm=RNU gives 0x00, which is the exact value -0.5
rounded up to 0, and 0 fits in a signed byte, so nothing was clipped.  Spike
agrees -- the result is 0x00 and the flag does not move -- and the paragraph
this section replaces was written from the result byte alone, without ever
clearing or reading the flag.  The opcode branch now produces the result and
leaves `sat_v` untouched.

That leaves the two clamping groups as the only fixed-point sources of vxsat,
which is what the architecture says: vxsat is about **saturation**, and the
rounded shift has none.

### The OPIVI immediate is not always signed

`aq_rvv_p2g_top` built the scalar operand of every `.vi` form the same way, by
sign-extending the five-bit rs1 field.  For the arithmetic forms that is right
-- the value is truncated back to SEW, so the sign bits cancel -- but three
groups read the field differently:

| group | immediate |
|---|---|
| vadd.vi, vand.vi, vmul.vi, ... | sign-extended five bits |
| vsll/vsrl/vsra/vssrl/vssra.vi, vnsrl/vnsra.wi, vnclip/vnclipu.wi | zero-extended five bits |
| vrgather.vi, vslideup.vi, vslidedown.vi | zero-extended five bits (element index) |
| vror.vi | six bits: `imm[5]` is the low bit of funct6 |

The decoder now classifies the immediate (`vec_imm_kind`: signed, unsigned,
rotate-six) next to the rest of the decode, and p2g_top builds the value from
the classification.  The failure mode this closes is silent: every one of those
encodings is legal, so a legality oracle sees nothing.

Two cases distinguish the readings, and both are now directed tests in
tb_aq_rvv_p2g_top, at e64 because at e32 the sixth bit is not used:

| instruction | correct | with the sign-extended reading |
|---|---|---|
| `vsrl.vi v4, v16, 24` at e64 | shift by 24 | shift by 56 |
| `vror.vi v4, v16, 32` at e64 | rotate by 32 | rotate by 0 |

Both were confirmed by a negative control: the old expression, rebuilt as
`scalar_src = is_opivi ? {{59{imm[4]}}, imm[4:0]} : rs1_r`, makes exactly those
four checks fail (`got=0x0000000000000010`, `got=0x0123456789abcdef`) and
nothing else, which is the evidence that the tests measure the immediates and
not something adjacent.

**Test expectations came from spike, not from the RTL.**  Every directed number
in tb_aq_rvv_lane and tb_aq_rvv_math_engine is a value spike produced for the
same vtype, operands and vxrm:

| case | RNU | RDN | RNE | ROD |
|---|---|---|---|---|
| vssrl e8 `0x83 >> 1` | 0x42 | 0x41 | 0x42 | 0x41 |
| vssrl e8 `0x81 >> 1` | — | — | 0x40 | — |

plus vaaddu `0x01+0x00` (1 / 0), vasubu `0x01-0x02` (0x00), vasub `0x7f-0xff`
(0x40) and `0x80-0x01` (0xc0 / 0xbf), e16 vaaddu `0xffff+0xffff` (0xffff),
e16 vssrl `0x8001 >> 1` RNE (0x4000), e32 vasub `0x8000_0000 - 1` (0xc000_0000),
and vssra `0xff >> 1` RNU (0x00, with vxsat unchanged -- see below).

Getting the spike harness to answer took a detour worth recording, because it
is the difference between an oracle and a plausible number.  This build of
spike (1.1.1-dev) **hangs** on every narrowing instruction -- `vnsrl.wi`,
`vnsrl.wv`, `vnclip.wi`, `vnclip.wv`, at e8 and e16, from any vtype -- so
vnclip has no execution oracle from spike at all, and that is why the clip pair
is not in this change.  The harness itself needs `mstatus.FS/VS` set before it
touches vxrm or any vector instruction (the CSR write traps otherwise, and with
no trap handler the run turns into an infinite trap loop that looks exactly
like a hang), `tohost`/`fromhost` declared `.globl` for the HTIF exit, and one
byte of answer per run because the exit code is eight bits.

With the six new opcodes executable, the decode harness's work list drops from
181 (form, funct6) rows / 685 encodings to 167 / 629:

| family | rows | encodings |
|---|---|---|
| OPIVV (form 0) | 16 | 58 |
| OPFVV (form 1) | 37 | 148 |
| OPMVV (form 2) | 32 | 110 |
| OPIVI (form 3) | 11 | 41 |
| OPIVX (form 4) | 15 | 55 |
| OPFVF (form 5) | 38 | 148 |
| OPMVX (form 6) | 18 | 69 |

Fourteen rows and fifty-six encodings: six from vssrl/vssra (three operand
forms each) and eight from the averaging group (four instructions times the two
forms the ISA defines).

### The same model, checked against qemu

Every oracle above compares the decoder against a reference model written in
this tree, so a misunderstanding shared by the decoder and the model stays
invisible.  `regress/qemu/run_qemu_sem.sh` removes that blindness for the memory
operands by asking a second, independent implementation of the same
architecture.  It builds a bare-metal RVV program (`-M virt -cpu rv64,v=true,
vlen=128,elen=64`), one case per (key, vtype, register pattern), and prints one
character per case; qemu reports a rejected operand set as a trap, and a trap
handler that reads `mcause` turns that into a verdict.  qemu is installed on
both machines used here, and it gives the same numbers on both.

Spike (riscv-isa-sim 1.1.1-dev, `--isa=rv64gcv -m256`) is the third opinion and
runs the same sweep through `regress/qemu/run_spike_sem.sh`.  Spike has no
UART, so its guest cannot print: it carries the expected verdict vector in
`.rodata`, counts its own disagreements, and exits through HTIF `tohost` with
that count, which is why the runner reports a number rather than a diff.

Cases are emitted as raw `.word` encodings rather than mnemonics, because
llvm-mc refuses at assembly time exactly some of the things being tested: a
masked load with `vd = 0`, and a whole-register group that is not aligned to its
own size.  That filter is itself a third opinion, but it hides the cases, so the
sweep bypasses it.

Two harness bugs had to be fixed before the sweep measured anything, and both
produced convincing green:

* `vsetvli x0, x0, vtypei` leaves **vl = 0**.  The first version used it, so
  every vector instruction after it was a silent no-op, and the sweep "agreed"
  with the model everywhere.  With `rd != x0` the AVL is VLMAX and the
  instructions actually run.
* a vtype whose `SEW/LMUL` exceeds 64 is reserved, so it sets `vill` and *every*
  later vector instruction traps for that reason rather than for its operands.
  The first sweep reported 9,540 mismatches that were entirely this.

With those fixed: 52,624 cases, 40,656 of them outside the indexed family, and
**zero** disagreements there -- including zero cases where the model rejects
something qemu runs.  That is an independent confirmation of the three width
rules fixed in the last round (a store's data group sized by the memory EEW, an
indexed op's data at SEW, its index at the memory EEW) and of the
whole-register and mask descriptors, none of which the encoding oracle could
see.

Two real gaps came out of it.

**`SEW/LMUL <= 64` was missing from `aq_rvv_csr`.**  qemu reserves exactly
`{e16/mf8, e32/mf4, e32/mf8, e64/mf2, e64/mf4, e64/mf8}`, at VLEN = 128 and at
VLEN = 256 alike, which says the constraint is on the ratio and not on VLMAX:
`e16/mf8` has VLMAX = 1 and is still reserved.  The CSR computed VLMAX and
rejected only a zero one, so it accepted `e16/mf8`, `e32/mf4` and `e64/mf2`.
`tb_aq_rvv_csr` had the gap written into it as an expectation -- the `e64/mf2`
case asserted `vill = 0, vl = 1` with the comment "VLMAX = 1" -- which is why
the hole survived a VLMAX-based test.  Both the RTL and that expectation are
fixed, and the testbench now sweeps all 64 (vsew, vlmul) pairs against an
independent formula, so a VLMAX-only rule cannot pass again.

**The indexed data/index group relation**, which the decoder did not check at
all, is now modelled and enforced.  It took three implementations to settle it.
Reading qemu's verdicts alone gives a rule that fits most cases and then
misclassifies 40 of them, because the pattern is not visible in one variable at
a time: with the *qemu* verdict vector loaded as the expected vector, spike
reproduces all 11,264 indexed loads exactly, so the two emulators are one
witness rather than two, and the fit below is against 11,264 reference verdicts
rather than against a hypothesis.

What the two references agree on, per (destination EMUL, index EMUL, field
count, register numbers):

| case | verdict |
|---|---|
| groups disjoint | legal |
| more than one field, groups overlap | illegal |
| index group at least as wide as the data group, overlapping | legal only at `vs2 == vd` |
| narrower index group, integral EMUL, overlapping | legal only at `vs2 == vd + regs(d) - regs(i)` (the top of the data group) |
| narrower index group, **fractional** EMUL, overlapping | illegal -- no slot exists |
| indexed **store**, groups overlap | no constraint (both operands are read) |

`aq_rvv_decd`'s `mem_idx_ovl_ok`, `tb_aq_rvv_mem_sem`'s `expected_ill` and
`gen_rvv_mem_qemu.expected_ill` carry the same five lines.  Injecting the
absence of the check produces exactly 3,020 over-accepts in the testbench, all
in the indexed family, so the rule is load-bearing rather than decorative.

The store row is the one place the two references disagree: spike implements no
constraint, qemu rejects the overlap anyway.  The model follows spike, 1,496
cases of the sweep differ from qemu for that reason alone, and
`run_qemu_sem.sh` names and counts that class while failing on anything else.
`run_spike_sem.sh` has no such class left: it now reports **0** mismatches over
all 52,624 cases, indexed loads and stores included.

The earlier top integration failure was not Icarus-specific: the mapper
input operand fields and its `uop_*` outputs were tied to the same
wires, creating a combinational loop.  Separating the mapper inputs
from the `uop_*` outputs fixed both simulators.

P2g-3c is still a clean side front end, not embedded in `aq_idu_top` /
`aq_cp0_float_csr`; core trap-packet wiring, the real IDU vector
dispatch fields and CP0 trap delivery remain P2g-3d.

P2g-3d-1 added `aq_rvv_trap_map.v`, the architectural packet mapper at
the engine/dispatch exception boundary:

* any current engine exception class (unsupported encoding, busy-start
  protocol error, resource-rejected start) becomes
  `trap_valid`, illegal-instruction `trap_cause=2`, `trap_tval=inst`
  and `trap_epc=pc`;
* protocol/resource failures are retained as illegal-instruction for
  now; a core-specific debug cause can refine them later;
* the mapper is verified under Icarus and Verilator 5.032.

The core `mcause/mepc/mtval`/RTU handoff and embedding the front end in
`aq_idu_top` / `aq_cp0_float_csr` are not done yet.  P2g-3d remains a
staged integration.

P2g-3d-2a added `aq_rvv_p2g_core_if.v`, the CP0-facing wrapper around
the clean P2g front end:

* `aq_rvv_p2g_top` remains the decoder/CSR/dispatch/engine front end;
* `aq_rvv_trap_map` converts engine/dispatch exceptions into the
  architectural packet;
* the wrapper exposes `mcause`, `mepc`, `mtval` and `trap_valid` at the
  core boundary;
* the test executes encoded vsetvli then vadd.vv, checks the engine RF
  result, then an unsupported OPIVX vadd.vx and checks
  `trap_valid`, `mcause=2`, `mepc` and `mtval`.

The wrapper passes under Icarus and Verilator 5.032.  It is still not
instantiated inside `aq_idu_top` / `aq_cp0_float_csr`; the real IDU
vector dispatch fields, CP0 trap-register writes and RTU precise-trap
integration remain P2g-3d-2b.

P2g-3d-2b-1 instantiated `aq_rvv_p2g_core_if` in `aq_core` as the
vector-unit footprint:

* clock/reset/flush are connected (`forever_cpuclk`, `cpurst_b`,
  `rtu_yy_xx_flush`);
* `ifu_idu_id_inst` is presented, but `inst_valid` is tied 0, PC/rs1/uimm
  are stubbed and the unit outputs are not yet on the architectural
  scoreboard/trap paths;
* this establishes the top-level instance and elaboration before the
  IDU issue, full vtype/vl and CP0/trap connections are cut over.

The vector unit is idle in this step; it does not execute architectural
vector instructions.  Unit suite remains 41/41 and the full `aq_core`
elaborates.

P2g-3d-2b-2a connected the OP-V instruction stream to the instantiated
vector unit:

* `rvv_ifu_vector_issue` observes `ifu_idu_id_inst_vld` and the OP-V
  opcode (`1010111`);
* the vector unit now decodes/executes those instructions in a side path,
  updating only its own CSR/engine state;
* the scalar IDU still traps vector instructions while `misa.V=0`, and
  the vector unit's ready/done/trap outputs are not on the architectural
  scoreboard or trap path; PC/rs1/uimm remain stubbed.

This is a live side-unit connection, not architectural vector execution.
Unit suite remains 41/41 and the full `aq_core` elaborates.

P2g-3d-2b-3a added the full 8-bit `cp0_idu_vl` path:

* `aq_cp0_regs` now exposes the architectural `vl_value[7:0]` as
  `cp0_idu_vl`;
* `aq_cp0_top` exposes it;
* `aq_idu_top` receives the full VL (not just `vl_zero`);
* `aq_core` wires the CP0 output to the IDU input.

The path is present but not yet consumed by a vector issue port or the
vector unit; `vl_zero` remains the only scalar-IDU use.  Unit suite is
41/41 and full `aq_core` elaborates.

P2g-3d-2b-3b added the first IDU vector issue/ready interface:

* `aq_idu_top` exposes `idu_rvv_issue` (OP-V from the IFU instruction),
  raw `idu_rvv_inst`, full `idu_rvv_vl/vill/vsew/vlmul/vstart` from CP0,
  and accepts `idu_rvv_ready`;
* `aq_core` routes those to the vector unit and returns the unit's
  `inst_ready` to `idu_rvv_ready`;
* the vector unit is still a side unit: IDU does not yet stall on
  `idu_rvv_ready`, scalar IDU still traps vectors, and the vector unit
  uses its own CSR rather than consuming the exposed CP0 vtype/vl.

Unit suite is 41/41 and full `aq_core` elaborates.

P2g-3d-2b-3c-a connected the vector-unit ready to the IDU/IFU stall:

* `aq_idu_top` keeps the original controller stall as
  `idu_ifu_id_stall_ctrl`;
* the exported `idu_ifu_id_stall` is now
  `ctrl_stall || (idu_rvv_issue && !idu_rvv_ready)`;
* `aq_core` already returns the vector unit `inst_ready` to
  `idu_rvv_ready`, so an OP-V instruction is held until the side unit can
  accept it.

The vector unit remains a side path: scalar IDU still traps vectors,
the unit uses its own CSR rather than the exposed CP0 vtype/vl, and
ready/done/trap are not on the architectural scoreboard.  Unit suite is
41/41 and full `aq_core` elaborates.

P2g-3d-2b-3c-b-1 made the vector unit consume external CP0 state:

* `aq_rvv_p2g_top` and `aq_rvv_p2g_core_if` accept
  `use_cp0_state`, `cp0_vill/vsew/vlmul/vstart/vl`;
* when selected, the decoder and uop mapper use the external CP0
  vtype/vl instead of the unit's internal CSR;
* the core vector-unit instance selects external CP0 state;
* a directed test uses `use_cp0_state=1`, `vl=8` and no new vsetvli;
  only beat 0 executes, proving the external VL is consumed.

Scalar IDU still traps vectors, the vector unit remains off the
architectural scoreboard, and CP0 vset execution is still the tied-off
path.  Unit suite remains 41/41; full `aq_core` elaborates.

P2g-3d-2b-3c-b-2a added `aq_rvv_vpu_rtu_bridge`, the completion bridge
between the clean vector unit and the legacy VPU->RTU interface:

* `inst_done` becomes `vpu_rtu_ex1_cmplt`;
* vec/fp dirty, fflags, GPR writeback and no_op are forwarded;
* `trap_valid`/`busy` are accepted as future scoreboard handshake inputs
  but the current legacy RTU interface has no sideband for them.

The bridge passes Icarus and Verilator 5.032.  It is not yet instantiated
or tied into `aq_core`; scalar vector-trap suppression and the
architectural scoreboard/writeback decision remain open.  Unit suite is
42/42 and full `aq_core` elaborates.

P2g-3d-2b-3c-b-2c bound the IDU ex1 vector dispatch to the vector unit:

* `aq_rvv_idu_ex1_pack` reconstructs the OP-V instruction word from the
  IDU ex1 payload (`DIS_VEC_FUNC` form/funct6/vm plus vd/vs1/vs2) and
  carries the IFU ex1 predicted PC;
* `aq_idu_top.idu_rvv_issue` is now the IDU ex1 vector select instead of
  the IFU-side tap;
* `aq_core` feeds the reconstructed instruction/PC to the vector unit;
  the vector ready still stalls IDU/IFU.

Scalar IDU still traps vectors, the vector unit has no architectural VRF
writeback/scoreboard, and completion/trap are not tied to RTU.  Unit
suite is 43/43 and full `aq_core` elaborates.

P2g-3d-2d-1 defined the architectural VRF ownership and added a vector
scoreboard:

* the architectural vector register file is the P2u four-bank Math RF
  inside `aq_rvv_math_engine`; the engine writeback is the vector
  writeback, and the core-facing `ext_*` ports remain the temporary
  software/LSU access until P4;
* `aq_rvv_vec_scoreboard` tracks the one in-flight vector instruction
  (the current engine is single-instruction) with its vd/vlmul;
* IDU vector issue is stalled by the scoreboard `issue_ok` as well as the
  unit `idu_rvv_ready`; unit done or trap clears the scoreboard entry;
* `aq_rvv_idu_ex1_pack` exposes vd/vs1/vs2 for the scoreboard.

This is a single-entry, serial scoreboard, matching the current engine.
Scalar IDU still traps vectors, CP0 vset is tied off, and vector
completion/trap are not yet on RTU.  Unit suite is 44/44; full
`aq_core` elaborates.

P2g-3d-2e-1 added `aq_rvv_cp0_vset_exec`, the CP0 vset execution and
integer-rd block:

* wraps `aq_rvv_vset_handoff` and the real `aq_rvv_csr`;
* supports vsetvli/vsetvl/vsetivli, x0/VLMAX, uimm AVL and reserved
  vtype (vill, vl=0);
* outputs the new architectural VL as `rd_value` for the integer rd
  writeback, plus vtype/vill/vsew/vlmul/vl/vstart.

The block passes its directed test, unit suite is 45/45 and full
`aq_core` elaborates.  It is not yet instantiated in `aq_cp0_top` and
the scalar GPR writeback port is not connected.

P2g-3d-2e-2 wired CP0 vset execution and integer rd:

* `aq_cp0_iui` now decodes vsetvli/vsetvl/vsetivli from the raw OP-FP
  instruction and exports AVL/rs1/vtype/uimm and kind;
* `aq_cp0_top` instantiates `aq_rvv_cp0_vset_exec`; the decoded operands
  drive the vset CSR, and its combinational new VL feeds
  `special_iui_vsetvl_wdata`;
* `iui_inst_vsetvl` is no longer tied to 0, so the existing CP0 integer
  rd writeback path becomes active for vset;
* `cp0_idu_vill/vl_zero/vl/vlmul/vsew/vstart` are muxed from the vset
  execution state rather than the stale float-CSR view.

The internal float-CSR vtype/vl readback is still not overridden, and
the exec state is a side CP0 state.  Scalar vector trap and RTU
completion/trap remain.  Unit suite is 45/45; full `aq_core` elaborates.

P2g-3d-2e-3 made the vset execution state authoritative for the CP0
vector CSR view:

* `aq_cp0_regs` accepts external vtype/vl/vstart and uses them for the
  VTYPE/VL/VSTART CSR reads and the VS-dirty reduction;
* `aq_cp0_top` supplies the vset-exec vtype, vl and vstart; vstart writes
  now go to the vset-exec CSR as well;
* `cp0_idu_vill/vl_zero/vl/vlmul/vsew/vstart` remain sourced from the
  vset execution state.

The legacy float-CSR vector state still exists but is bypassed for these
reads.  Scalar vector trap and RTU completion/trap remain open.  Unit
suite is 45/45; full `aq_core` elaborates.

Next: vector done/trap to vpu_rtu_* and RTU precise trap.  P3
permutation/reduction, P4 VLSU, P5 A2 FP wrapper.

## P2v Arithmetic Datapath Fusion

Target **Deep Fusion B** for the single-issue, in-order Math Engine:
share the arithmetic primitives, not only the issue slot and RF.  The
shared resources are the segmented adder, segmented shifter, multiplier
tiles/CSA/CPA, leading-zero count, rounding incrementer and iterative
divide/sqrt recurrence.  FP exponent/NaN/Inf handling, AGU and branch
comparison stay dedicated; FP64 FMA wide alignment/accumulation cannot
be squeezed into the 128-bit integer product network (the FP64 internal
significand path is wider than 128 bits).

P2v-1 implemented `aq_rvv_res_table.v` and `aq_rvv_res_profile.v`:

* eight reservation resources: adder, shifter, multiplier, assembly,
  LZC, rounder, writeback, wide FP align/accumulate;
* six future-cycle stages; issue checks the shifted reservation table,
  so back-to-back operations that use a resource in the same cycle stall
  while operations in different stages overlap;
* multi-cycle DIV/SQRT and backpressured RVV beats additionally hold the
  `block` input; no OoO, no renaming;
* first profiles: integer ADD/SHIFT/AVG, FP ADD, FP MUL, FP FMA.  For
  example, FP ADD reserves adder at stage 1, so a following integer ADD
  must wait; two FP ADDs can overlap because the shared shifter is used
  for align at stage 0 and normalize at stage 2.

P2v-2 (next) extends the P2 adder/shifter with significand alignment,
LZC and the shared rounding incrementer.  P2v-3 unifies the multiplier /
FMA domains (FP32 24-bit and FP64 53-bit partial products, wide assembly
for FP64) while keeping the dedicated wide normalization path.  P2v-4
shares the iterative integer/FP divide and sqrt recurrence.  These will
be compared as Selective Fusion A versus Deep Fusion B; B is the target,
A remains the lower-risk fallback.  P2g-2/P3/P4/P5 remain in the plan.

P2v-2 implemented the first shared significand primitives:

* `aq_rvv_lzc.v`: per-element clz/clo for SEW 8/16/32/64 plus a full
  64-bit normalization count.  The 64-bit count is the FP normalize
  input; the per-element counts are the Zvbb vclz domain.  (vctz/vcpop
  execution remains a later mapping.)
* `aq_rvv_sig_align.v`: right significand alignment with an OR-reduction
  sticky bit, or left normalization, reusing `aq_rvv_shifter` rather than
  a second barrel.  Shift >= 64 saturates with sticky covering the whole
  significand.
* `aq_rvv_round_inc.v`: shared rounding decision for IEEE rm
  (RNE/RTZ/RDN/RUP/RMM) and RVV vxrm (rnu/rne/rdn, with a rod LSB-force
  flag); the +1 is performed by the shared `aq_rvv_adder64`, not a
  separate incrementer.  It exposes inc/rounded/carry/inexact/rod_set.

These are the 64-bit significand primitives.  FP64 FMA wide alignment /
accumulation remains the dedicated wide path in P2v-3.

P2v-3a implemented the unified significand multiplier domain in
`aq_rvv_mul64.v`.  The same two `aq_rvv_mul_tile` instances now serve:

| mode | operation | latency | output |
|---|---|---|---|
| 0 | int64 | 2 cycles | 128-bit integer product |
| 1 | FP64 raw significand (53-bit, unsigned) | 2 cycles | 128-bit significand product |
| 2 | two int32 elements | 1 cycle | two full 64-bit products (128 bits) |
| 3 | four int16 elements | 1 cycle | four full 32-bit products (128 bits) |
| 4 | eight int8 elements | 1 cycle | eight full 16-bit products (128 bits) |
| 5 | two FP32 significands (24-bit) | 1 cycle | two 64-bit slots, low 48 each |
| 6 | two FP16 significands (11-bit) | 1 cycle | packed low 64 |

No second multiplier array was added: the single-cycle modes reuse the
same tile Booth/CSA/CPA networks, and the 64-bit modes reuse the existing
two-phase P00/P10/P01/P11 assembly.  FP64 forces unsigned significand
multiply.  This is the raw product domain; FP exponent/NaN handling,
normalization/rounding and the FMA wide accumulate are P2v-3b.  The
FP64 FMA internal alignment/accumulate path remains wider than 128 bits
and will be a dedicated wide path, not forced into the integer CSA.

P2v-3b-1 implemented the dedicated wide normalize/GRS primitives for
the FP FMA path, deliberately outside the 64/128-bit integer networks:

* `aq_rvv_lzc_wide.v` (parameter W): leading zero/one count up to the
  dedicated FP internal width; FP64 uses W=162, FP32 W=72.
* `aq_rvv_align_wide.v` (parameter W): right alignment with sticky or
  left normalization; shift >= W saturates.
* `aq_rvv_add_wide.v` (parameter W): wide add/sub; for sub, the carry
  output is the no-borrow indicator.
* `aq_rvv_norm_wide.v` (W, P): normalizes to a P+1-bit significand and
  emits guard/round/sticky plus the exponent adjustment; P=53 for FP64,
  P=24 for FP32.  The P2v-2 `aq_rvv_round_inc` consumes the GRS and the
  shared 64-bit adder performs the rounding increment.

This is the wide normalize/round half of P2v-3b.  The wide FMA alignment
and accumulation (product + addend, cancellation, exponent/special-case
handling, final pack) remain P2v-3b-2; FP exponent/NaN/Inf and the full
A2 wrapper remain dedicated/P5.

P2v-3b-2a implemented `aq_rvv_fma_wide.v`, the wide significand
accumulation core:

* product (2*P bits) and addend (P+1 bits) are aligned with
  `aq_rvv_align_wide`; the addend shift is right/left with sticky;
* sign/magnitude handling performs same-sign add or larger-minus-smaller
  subtract; result sign comes from the larger magnitude;
* the wide sum goes through `aq_rvv_norm_wide` to P+1 bits plus GRS, with
  the alignment sticky merged into the final sticky; exponent adjustment
  and zero are exposed;
* FP64 uses W=162/P=53, FP32 W=75/P=24.  Directed cancellation and
  random product/addend/shift/sign cases pass.

This is still a significand core: exponent/special-case handling
(NaN/Inf/subnormal/overflow) and the final FP pack remain P2v-3b-2b/P5;
the legacy A2 wrapper is not yet the target integration.

P2v-3b-2b-1 implemented the FP format/special-case pieces:

* `aq_rvv_fp_unpack.v`: FP32/FP64 sign/exponent/fraction/significand
  unpack plus zero/subnormal/normal/inf/nan classification.
* `aq_rvv_fp_special.v`: FMA NaN/Inf/zero product/addend resolution,
  including 0*Inf and Inf-Inf invalid cases.
* `aq_rvv_fp_pack.v`: normal FP32/FP64 pack with the P2v-2 rounder,
  hidden-bit carry, IEEE overflow result selection and flags.  Underflow
  currently flushes to signed zero with UF/NX; gradual subnormal packing
  is deferred.

The exponent/shift top that ties unpack + product + `aq_rvv_fma_wide` +
special + pack together, and gradual subnormal output, remain
P2v-3b-2b-2.  This keeps the special-case and pack semantics explicit
rather than hiding them in the significand core.

P2v-3b-2b-2 implemented `aq_rvv_fp_fma_top.v`, the FP32/FP64
exponent/special/pack top around `aq_rvv_fma_wide`:

* the raw 2*P-bit product is an input from the P2v-3a multiplier domain;
* shift = Ec - (Ea + Eb) + (P-1), and
  Eres = (Ea + Eb) - 2(P-1) + (W-1) - exp_adj;
* product-only, zero-product+c, cancellation, NaN/Inf/zero, overflow and
  flush-underflow are selected before/after the significand core;
* pack uses the P2v-2 rounder; fflags expose NV/DZ/OF/UF/NX.

Directed FP32/FP64 cases cover exact add/mul, cancellation, rounding
ties, overflow, flush-underflow, Inf+Inf/Inf-Inf, 0*Inf and NaN
propagation.  Gradual subnormal output, subnormal-input edge cases and
broad randomized FMA comparison remain P2v-3b-2b-3.  The product input
also keeps P2g responsible for multiplier scheduling.

P2v-3b-2b-3 completed the FP FMA edge semantics:

* `aq_rvv_fp_pack_grad.v` performs gradual subnormal packing: right-shift
  the normalized significand by EMIN-Eres, form new GRS from the
  discarded bits, round, and handle round-up to the smallest normal.
  Exact tiny results do not set UF; inexact subnormal results set UF+NX.
* subnormal inputs work through the same exponent path and raw-product
  interface; the exponent-dominance bypass handles operands whose
  leading bit falls outside the dedicated wide window.
* the FMA top directed tests now include exact subnormal results,
  subnormal inputs and inexact underflow.
* randomized comparison uses 120 FP32 `fmaf` and 120 FP64 `fma` vectors
  generated by the C library with the default RNE mode, checking result
  bits and NV/OF/UF/NX flags.  Vectors live in
  `rvv/tb/fma_vectors.vh`; the unit runner adds that include path.

The FP top is still combinational with the raw product supplied by the
P2v-3a multiplier domain; P2g owns multiplier scheduling and lane/VRF
integration.  The legacy A2 wrapper and architectural FP exception path
remain P5.

P2v-4a implemented `aq_rvv_divsqrt_core.v`, the shared unsigned
divide/sqrt recurrence:

* one remainder/root datapath of parameterized width W;
* division performs two restoring bits per cycle (W/2 cycles), square
  root produces one root bit per cycle (W/2 cycles);
* division reuses quotient/divisor and two subtract steps; sqrt shifts
  the remainder by two, consumes two radicand bits and subtracts
  `(root<<2)|1`;
* W=32/64/128 tests cover directed and random division/remainder and
  integer square root plus remainder (radicand - root^2).

P2v-4b implemented the FP divide/sqrt exponent, special-case and pack
tops.  Both are combinational and consume the shared core quotient/root
and remainder; the core clock/scheduling remains P2g.

* `aq_rvv_fp_div_top.v`: FP32/FP64 divide.  The core supplies
  `q=(Ma<<P)/Mb` and `rem`; `q` is normalized to GRS and `rem` supplies
  guard/round when the integer quotient fills exactly P bits, otherwise
  sticky.  Handles finite/subnormal operands, signed zero, Inf/NaN,
  0/0 and Inf/Inf invalid, finite-nonzero/0 divide-by-zero, and
  overflow/underflow/inexact through the gradual pack.
* `aq_rvv_fp_sqrt_top.v`: FP32/FP64 square root.  A subnormal
  significand is normalized to its hidden bit and the exponent is
  adjusted before the radicand is scaled; the radicand scale parity
  makes the square-root exponent integral.  The root fills P or P+1
  bits and the exact remainder supplies the remaining guard/sticky.
  Negative nonzero sets NV, -0 preserves its sign, and Inf/NaN and
  gradual underflow are handled.
* NaN results are canonical qNaN.  `fflags` is
  `{NX,UF,OF,DZ,NV}` for the C-library comparison.
* Tests use 136 FP32 and 132 FP64 `fdiv` vectors plus 112 FP32 and 111
  FP64 `sqrt` vectors generated by the C library (RNE), covering random
  finite/subnormal inputs, special values, signed zero, overflow,
  underflow and the exact flags.  Vectors live in
  `rvv/tb/div_vectors_sv.h` and `rvv/tb/sqrt_vectors_sv.h`.
* Result: 268/268 divide vectors, 223/223 sqrt vectors; unit suite 31/31.

This is the FP exponent/special/pack half of P2v-4.  The core is shared
with integer division/sqrt but the vector integer divider remains the
parallel `aq_rvv_div`; P2g owns core scheduling, lane/VRF integration
and the exception path.

## P2g-3d final: architectural IDU/CP0/RTU handoff

The vector unit is now issued from the IDU ex1 vector handshake, not an
independent IFU tap:

* IDU ex1 now passes the raw architectural instruction (`idu_vidu_ex1_raw_inst`)
  together with vd/vs1/vs2 and scalar rs1; `aq_rvv_idu_ex1_pack` no longer
  reconstructs the instruction from decoded fields.  The issue is
  `idu_vidu_ex1_vec_sel`, not an IFU decode side path.
* `aq_rvv_vec_scoreboard` gates issue on the destination group and is
  completed by either vector `inst_done` or the precise trap.
* `aq_rvv_p2g_core_if` consumes the authoritative CP0 vtype/vl/vstart
  state (`use_cp0_state=1`), so the engine sees the values produced by
  the CP0 vset execution, including `vsetvl`'s GPR rd.
* Legacy VIDU FP completion/dirty and the new RVV completion/dirty are
  separate nets.  `aq_rvv_vpu_rtu_arb` latches the issue owner and forwards
  only that owner's completion, dirty and exception packet to RTU; a stale
  FP or vector completion cannot drive the shared RTU inputs.
* `aq_rvv_vpu_rtu_bridge` maps RVV completion/trap to the private RVV net;
  a trap also drives `vpu_rtu_ex1_expt_{vld,vec,tval}` on the same edge.
  The trapped instruction still completes the RTU slot, with the RTU-held
  PC as EPC.
* `aq_rtu_expt_mux` merges CP0, VPU and LSU ex1 exceptions; VPU trap is
  selected only with its completion source, preserving precise capture.
  `aq_rtu_dp` now captures the VPU exception vector/tval in its ex2 trap
  packet.
* `aq_rvv_vset_handoff`/`aq_rvv_csr` implement the vsetvl rs1=x0 split:
  rd!=x0 uses VLMAX, rd=x0 uses the current VL and marks a changing-VLMAX
  request reserved.  The requested vtype is full XLEN; reserved bits above
  bit 7 set vill.
* CP0 owns VSTART/VXRM/VXSAT/VCSR writes and reads.  Software VSTART writes,
  normal vector completion vstart clear, and RTU resume-point writes share
  one CSR state.  The math engine suppresses its RF/v0 write on flush.
  `misa.V` is 1 when the capability switch is enabled (hardwired 1 at this
  historical step; gated by `rvv_misa_vector`, default 0, since 2e21);
  `mstatus.VS` still starts Off.
* `misa.V` is advertised as 1 when the capability switch is enabled (default
  0 since 2e21); `mstatus.VS` still starts Off, so software must enable
  vector state before issuing vector instructions.
* IDU vector trap is selected by `RVV_MISA_V_EN=1` in `aq_idu_top`; the
  decoder test keeps the default historical view and additionally checks
  the enabled legal/VS=Off paths.
* Unit suite: 47/47 (including the VPU/RTU ownership arbiter, RTU expt mux
  and the extended completion/trap tests).  Full `aq_core` elaboration is
  clean.

The remaining architectural gaps are P3 permutation/reduction, P4 vector
load/store, P5 A2 FP wrapper and an end-to-end core ISA run.  The legacy
float-CSR copy of VL/VTYPE/VSTART is now bypassed for architectural reads
but still exists as dead state and should be deleted with the old VIDU/VPU
cleanup.  Partial-element traps do not yet publish a resume vstart, and
vector fixed-point vxsat has no engine sticky source.  The generated
riscv-vector-tests binaries remain the acceptance target once those paths
are present; the runner reports the missing pieces instead of silently
passing.

Layout:

```
rvv/regress/
  run_unit.sh        # unit-level regression (iverilog), exit != 0 on failure
  run_core_lint.sh   # strict whole-core lint, warning histogram vs baseline
  run_core_smoke.sh  # real-core R2/R3 programs under Verilator
  run_area.sh        # Gowin LUT/yosys area for one lane configuration
  gen_vectors.sh     # riscv-vector-tests generator wrapper with --check
  run_all.sh         # unit tests, plus vectors when WITH_VECTORS=1
  lint_baseline.txt  # per-code warning counts the lint gate defends
  out/               # logs and vvp binaries (git-ignored)
```


## R1: partitionable arithmetic lane envelope

`aq_rvv_lane` now uses `aq_rvv_adder64` for add/sub and the comparator/
min/max select.  The R1 control envelope is explicit:

* per-byte `src0/1/2_vld`, `byte_en`; inactive bytes preserve `src2`.
* `vxrm[1:0]` plus `round_en` add the fixed-point rounding increment
  inside each element before a right shift.
* per-element carry, signed overflow and saturation flag outputs.
* `aq_rvv_alu` and `aq_rvv_math_engine` propagate the active byte mask;
  the engine currently drives `vxrm=0/round_en=0` until fixed-point uops
  are mapped.

Tests: `tb_aq_rvv_lane` covers e8/e16/e32/e64 carry isolation, signed
overflow, min/max, rnu/rdn/rne rounding, source validity, byte enables and
raw flag outputs.  Unit suite 48/48; full `aq_core` elaboration clean.

## R2: first full-core vector program

`aq_rvv_mem_unit` implements the unit-stride e32 load/store slice. The
smart SoC runs `vsetvli -> vle32 -> vle32 -> vadd.vv -> vse32` through
the real `aq_core` IFU/IDU/CP0/RTU, with a simulation vector memory port.
`run_core_smoke.sh` builds the testbench and requires `RVV_R2_PASS`:

```sh
TMPDIR=/grid/tmp_compile ./run_core_smoke.sh
```

Acceptance checks 0x2000 = `000000160000000b`, 0x2008 =
`0000002c00000021`, and retired VS=Dirty. The program explicitly enables
VS after the architectural Off reset; mstatus/sstatus expose VS at bits
10:9. RVV readiness enters IDU's existing `vec_full` path, so EX1 and
its payload hold until accepted, rather than stalling IFU alone and
losing blocked instructions. Memory and arithmetic share the scoreboard
and never overlap ownership of the VRF. Vector memory instructions do
not also issue into the scalar LSU.
The bounded memory slice supports naturally aligned unmasked unit-stride
e32, LMUL=1 only; other memory forms trap. Accepted read requests are not
repeated while awaiting data. Per-element VRF merges and byte strobes
preserve pre-vstart/tail elements, and loads into v0 update its mask shadow.

The smoke is opt-in (`RVV_R2_SMOKE`); ordinary smart_run tests retain
their original termination mechanism. This proves the simulation memory
path, not cache/MMU-backed vector memory. The same runner also executes
the mixed scalar/vector R3 program described below.

## R3: shared scalar/vector integer execution

`aq_core` instantiates one `aq_rvv_shared_mdu`. Its scalar client is
`aq_iu_mdu`; its vector client is the existing collector/math engine,
with `EXTERNAL_MDU=1`. Standalone vector unit tests use the same
`aq_rvv_int_mdu` locally. The old scalar multiplier, divider, and their
private Booth/shift kernels are removed from the RTL and filelist.

The two existing multiplier tiles cover all 64 input bits in packed
e8/e16/e32 modes, producing 128 bits of full per-element products.
`signed_a` and `signed_b` are independent; `vmulhsu` treats vs2 as
signed and vs1 as unsigned. The integer backend extracts per-element
low or high halves and implements `vmacc`, `vnmsac`, `vmadd`, and
`vnmsub`, using the old destination as the third operand. The existing
segmented divider supplies signed/unsigned quotient and remainder.
OPMVV and OPMVX forms support e8/e16/e32/e64; scalar operands are
truncated to SEW then broadcast. Widening and fixed-point multiply
forms remain unsupported.

Requests use valid/ready; each response and its owner remain stable
until consumed. Scalar requests have priority only when idle. An
accepted request is never preempted. The scalar adapter retains its
destination and result until the corresponding RTU writeback grant;
all W results, including DIVUW/REMUW, are sign-extended from bit 31.
Accepted scalar instructions drain across front-end flush. Shared
backend cancellation matches the vector engine's back-end flush, so
an in-flight vector instruction cannot lose its response during RTU
front-end drain. Vector beats advance only after writeback and preserve
inactive, pre-vstart and tail elements.

`smart_run/tests/cases/ISA/ISA_VECTOR/RVV_R3/rvv_r3.S` is the core
program source; its byte-lane `inst.pat` runs without an assembler
dependency. It interleaves scalar M/W operations with vector
mixed-sign high multiply, scalar broadcast, MAC/subtract, DIV and REM.
Branches compare scalar results, including division by zero, signed
overflow, and unsigned-W sign extension. A mask loaded into v0 gates a
following multiply, preserving inactive destination elements. The final
signature is stored only after every scalar comparison succeeds. The
testbench checks all 20 stored 64-bit words and VS=Dirty, then prints
`RVV_R3_PASS`.

Run the unit regressions and both real-core programs from the repo root:

```sh
C906_RTL_FACTORY/gen_rtl/rvv/regress/run_all.sh -v
TMPDIR=/grid/tmp_compile C906_RTL_FACTORY/gen_rtl/rvv/regress/run_core_smoke.sh
```

Final integrated acceptance: the runner prints `RVV_R2_PASS` at 200us and
`RVV_R3_PASS` at 1ms. Logs are kept in `regress/out/core/RVV_R2.log`,
`RVV_R3.log` and `build.log`. Focused state/memory coverage also checks
VS alias readback and writes, Off-to-enabled-to-Dirty retirement, delayed
and same-cycle read responses, VL/VSTART tails, and loaded v0 mask state.

Final unit acceptance: all 64 unit targets pass under Icarus -- 59
testbenches plus the five generated-table drift checks. The R3
reference helpers use task-local element counters and mask/shift assembly
for every SEW; request handshakes are sampled before sequential state
updates, and bounded waits keep a missing response from hanging the run.

VS clock gating uses the same completion strobe as the state write,
including `vsetvli`/`vsetivli` completions without the register-`vsetvl`
datapath strobe. The CSR bench gates its clock and drives the two strobes
independently; both core smoke programs also require VS=Dirty immediately
after that CP0 completion, before any vector load or arithmetic retires.

## Full-core PPA baseline (2e14)

`run_core_ppa.sh` (with `core_ppa_report.py`) measures full-core
Gowin-FPGA synthesis-only area, registers and a pre-placement timing proxy
for any git revision, without touching the working tree.  The baseline pair
is `b1bf6fa` (2e6, after the M6 review and before Unified Math A0-A3) and
`3f0edef` (2e11, the post-A3 RTL; `gen_rtl` is unchanged in 2e12/2e13).  The
delta is therefore the A0-A3 unified-math cost, both revisions sitting
after B4 (`b9f9508`):

| flat full-core metric | `b1bf6fa` | `3f0edef` | delta |
|---|---:|---:|---:|
| LUT sites (LUT1..LUT4) | 152,835 | 168,749 | +15,914 (+10.4%) |
| LUT1 / LUT2 / LUT3 / LUT4 | 64 / 27,275 / 46,626 / 78,870 | 68 / 29,454 / 52,229 / 86,998 | +4 / +2,179 / +5,603 / +8,128 |
| DFF registers | 33,652 | 35,535 | +1,883 (+5.6%) |
| MULT9X9 / MULT18X18 | 10 / 0 | 10 / 9 | 0 / +9 |
| RAM16SDP4 (LUTRAM) | 144 | 144 | 0 |
| SRAM blackboxes (macros / bits) | 17 / 583,552 | 17 / 583,552 | 0 |
| total leaf mapped cells | 190,028 | 207,838 | +17,810 (+9.4%) |

The largest register additions are DFFC +1,301, DFFCE +506 and DFFE +69
(DFF +2, DFFP +2, DFFR +2, DFFRE +1; DFFPE/DFFS/DFFSE unchanged).  The nine
additional MULT18X18 primitives come from `synth_gowin`'s default DSP
inference on small dynamic-index multiplies in the collector (`op_slot` /
`sch_slot` expressions), not from new arithmetic datapaths.

Two synthesis flows are reported separately because they answer different
questions:

* **Flat flow (primary totals and timing):** `synth_gowin -noalu` with its
  normal early flatten, plain custom ABC LUT4 mapping, and `-noalu` so all
  logic has LUT timing arcs.  Flattening lets parent constants propagate
  across module boundaries before mapping (for example the A3 gearbox
  `mode`/`wfactor` tie-offs), so this is the realistic full-core area.
* **Hierarchical flow (`-noflatten`, attribution only):** maps each module
  definition with its ports boundary intact, then flattens and `opt_clean`s
  for the no-flatten totals (190,411 -> 223,337 LUT sites, +32,926/+17.3%;
  34,615 -> 36,622 DFF, +2,007/+5.8%).  It overstates absolute area because
  parent-tied constants are not propagated into module definitions; it is
  kept only for the per-module attribution below and must not be summed.

Per-module recursive counts from the hierarchical flow (one module
definition including submodules below it; rows are nested, not additive):

| module definition (incl. submodules) | `b1bf6fa` LUT / DFF | `3f0edef` LUT / DFF | delta LUT / DFF |
|---|---:|---:|---:|
| `aq_rvv_p2g_core_if` | 12,613 / 1,472 | 46,611 / 3,503 | +33,998 / +2,031 |
| `aq_rvv_dispatch` | 10,904 / 1,142 | 44,748 / 3,173 | +33,844 / +2,031 |
| `aq_rvv_math_engine` | 10,790 / 832 | 44,633 / 2,844 | +33,843 / +2,012 |
| `aq_rvv_op_collector` | 2,929 / 586 | 5,769 / 628 | +2,840 / +42 |
| `aq_rvv_lane` | 4,442 / 0 | 5,488 / 0 | +1,046 / 0 |
| `aq_rvv_beat_conv` depth-4 (1 inst) | 0 / 0 | 6,451 / 357 | +6,451 / +357 |
| `aq_rvv_beat_conv` depth-8 (per inst; 2 in engine) | 0 / 0 | 10,906 / 645 | +10,906 / +645 |
| `aq_rvv_int_mdu` | 15,570 / 975 | 4,746 / 583 | -10,824 / -392 |
| `aq_rvv_prod_kernel` (1 inst) | 0 / 0 | 11,295 / 532 | +11,295 / +532 |
| `aq_rvv_shared_mdu` | 15,780 / 977 | 16,251 / 1,117 | +471 / +140 |
| `aq_rvv_decd` | 1,004 / 0 | 1,085 / 0 | +81 / 0 |
| `aq_rvv_isa_tbl` / `aq_rvv_uop_map` | 123 / 0, 130 / 0 | 195 / 0, 203 / 0 | +72 / 0, +73 / 0 |
| `aq_rvv_lsu_seq` | 1,807 / 1,026 | 1,812 / 1,026 | +5 / 0 |

The A3 converters account for 6,451 + 2 x 10,906 = 28,263 LUT / 1,647 DFF
in the module-isolated attribution; the flat-flow delta is only +15,914 LUT
because flattening lets parent constants (such as the gearbox
mode/wfactor tie-offs) propagate before mapping.  The A2 product-kernel split moves the multiplier from
`aq_rvv_int_mdu` to `aq_rvv_prod_kernel` (`aq_rvv_shared_mdu` net +471 LUT,
+140 DFF).  These hierarchical figures explain where the growth is, while
the flat table above is the area claim.

### Timing proxy (pre-placement, no P&R claim)

The timing proxy walks the flat JSON with Gowin `cells_sim.v` maximum arc
delays (LUT4 1486/1583/1184/902 ps, DFF CLK->Q 660 ps, setup 576 ps,
RAM16SDP4 405/565 ps); MULT9X9/MULT18X18 and the SRAM blackboxes have no
timing model.  Combinational SCCs are detected and cut; the reported path is
the longest acyclic one.

| revision | worst arrival | proxy Fmax | path LUTs | endpoints |
|---|---:|---:|---:|---|
| `b1bf6fa` | 150,957 ps | 6.62 MHz | 111 | `rvv_lsu_seq.pend_vstart_DFFCE_Q_1` -> `idu_id_dp.ex1_int_inst_data_DFFE_Q_144` |
| `3f0edef` | 150,527 ps | 6.64 MHz | 108 | `rvv_lsu_seq.pend_vstart_DFFCE_Q_1` -> `idu_id_dp.ex1_int_inst_data_DFFE_Q_72` |

The critical route is the scalar vector-walk/AG path through
`rvv_lsu_seq -> lsu_ag -> iu_bju -> rtu_rbus -> idu_id_dp`; it is essentially
unchanged across the A0-A3 delta (-430 ps, -3 LUTs) and is dominated by the
synthesis-only LUT chain, not any device Fmax.  Both flat netlists contain
one pre-existing combinational loop in the LSU vector-split address path
(21 LUTs in `b1bf6fa`, 23 in `3f0edef`: `ag_addr[2:0] -> vsplit base_off ->
start_off -> ag_pipe_addr_offset -> ag_addr`); the timing proxy cuts that
SCC, so that loop's path is untimed and needs separate RTL review.  The
no-flatten 3f netlist also had an extra 7,451-cell apparent loop from the
collector/engine tag identity across a module boundary; the flat flow
resolves it by flattening before optimization.

Dynamic metrics -- memory stall, FP load/store latency, vector beat II --
and place-and-route/clock/macro timing remain unmeasured; B5 (future FP
cut-over) is not part of this baseline and no net-area claim is made for it.

Reproduce (writes git-ignored logs/JSON under `regress/out/core_ppa/<rev>/`;
roughly 22 min flat + 8 min hierarchical per revision):

```sh
C906_RTL_FACTORY/gen_rtl/rvv/regress/run_core_ppa.sh b1bf6fa 3f0edef
```

## Retirement invariants and validation-gap closure (2e22)

The p2g arithmetic path is asynchronous to the single-issue scalar pipe.  Its
retirement hold is now an explicit IDU input `rvv_retire_hold` (from
`rvv_lsu_freeze || rvv_arith_freeze`) instead of sharing
`lsu_idu_global_full`, and four invariants are checked in simulation
(`smart_run/logical/tb/tb.v`, enabled by `+RVV_RETIRE_CHK`):

* `vector_inflight -> no_younger_retire`
* `vector_done -> exactly_one_retire`
* `vector_trap -> no_younger_commit`
* `vector_flush -> no_stale_writeback`

The checks cover engine in-flight, completion/trap, retirement and
flush windows.  The p2g front end now receives the real EX1 PC
(`iu_rtu_ex1_cur_pc`) rather than the IFU RAS `pc_pred` value, so p2g trap
EPCs/mepc point at the offending vector instruction.

Permanent A3 rows replace the temporary retirement probes:
`a3freeze` (50-iteration vadd.vi + `+RVV_IRQ_ARITH`, the original probe),
`a3freeze_start`, `a3freeze_wb`, `a3freeze_last` and `a3freeze_done` (MSCRATCH
selects interrupt injection at engine start, RF writeback, last beat and
outer completion pulse), `a3freezec` (8-iteration 32-bit vadd.vi + 16-bit
c.addi/c.bnez loop, 8 bytes per iteration) and `a3vtrap` (unsupported legal
vrgather.vv with a younger addi in EX1, precise p2g trap EPC, no younger
commit).  `run_a3_qemu.py` passes `+RVV_RETIRE_CHK` for these rows.

The LSU vector-split combinational loop is also closed: `aq_lsu_vsplit` now
captures `base_off_q` at start and `aq_lsu_ag` feeds it a pre-`start_off`
address expression (`ag_vsplit_base_off`) that excludes the first-beat
`vsplit_start_off` term.  Verilator that once reported `aq_lsu_ag.ag_addr`
as UNOPTFLAT no longer emits that warning; no LSU combinational SCC remains
(the other 19 pre-existing UNOPTFLAT reports are outside the LSU).

Validation gap closures:

* `qemu/run_cap_gate.py` runs the permanent `mk_fpseq.py capgate` program on
  the capability-OFF model with `+RVV_CAP_PROBE`: all seven vector CSRs
  (`vstart`, `vxsat`, `vxrm`, `vcsr`, `vl`, `vtype`, `vlenb`) are exercised
  with eight access forms (`csrrw`, `csrrs`, `csrrc`, `csrrwi`, `csrrsi`,
  `csrrci`, `csrr`, `csrw`) plus the seven vset/vector-op gates (63 traps
  expected, mcause sum 126).  The OFF run reports misa `0x0094112d` (V=0),
  mstatus `0x6000` (VS=Off), traps=63, cause_sum=126, `vs=00`; the ON
  negative control reports misa `0x00b4112d`, mstatus `0x6600`, traps=0,
  `vs=11` and is rejected.
* V-enabled RTL builds are parameterised: `RVV_MISA_VECTOR=1
  RVV_SCALAR_FP_UFMA=1 RVV_VECTOR_FP_UFMA=1 ./build_tb.sh` produced a V
  `Vsim_linux` (md5 `bbafc1f2a3d14e852c31a2f4290713ee`) with the source tree
  unchanged.  `b.sh` takes the same environment variables and labels builds
  `sw*m*u*v*` from them.
* `smart_run/logical/linux/check_vtest_isa.py` derives the accepted Linux
  vector mnemonic set from `rvv_int_isa.tbl`/`.enc`, `rvv_mem_legal.enc` and
  the three vset encodings (248 spellings); the current 386 compiler-emitted
  vector instructions (nine mnemonics) pass, and an injected unknown mnemonic
  is rejected.  `build_v.sh` and `build_all.sh` check OpenSBI patches with
  strict (`--fuzz=0`) reverse/forward dry-runs rather than marker strings;
  partial or stale trees fail.

Evidence (2e22):

* `run_unit.sh`: 78 passed / 0 failed / 0 skipped (including all five
  `gen_rvv_* --check` gates).
* `run_core_lint.sh`: PASS, 0 errors, 164 warnings, none above baseline.
* Full-core ON `vtb_sw1m1u1v1_4bc64dfd` (md5
  `4bc64dfdc88f65327779e99111ae5b0f`): `run_a3_qemu.py --bin ...` 35/35
  (QEMU+RTL), including all seven new rows; `run_a4_qemu.py` 7/7;
  `run_a5_qemu.py` 10/10 (all ten A5 vectors re-run against the current
  model).
* Full-core OFF `vtb_sw1m0u0v0_7ea30c3e` (md5
  `7ea30c3ead95e0b370bcc5663fe6ff6d`): `run_cap_gate.py` PASS as above.
* Source defaults remain `RVV_MEM_VIA_LSU=1`, `RVV_MISA_VECTOR=0`,
  `RVV_SCALAR_FP_UFMA=0`, `RVV_VECTOR_FP_UFMA=0`; no source switch edits are
  required for the parameterised builds.  The 2e21 Linux RTL boot evidence
  remains at commit `db06c76`; 2e22 rebuilt the parameterised V model but did
  not rerun the hour-long Linux boot.  The 2e22 PPA follow-up must set
  `RVV_MISA_VECTOR=1` (and the intended A4/A5 flags) so synthesis does not
  constant-fold the vector logic away.

## Beat Engine first batch: carry, Zvbb, whole-register and scalar moves (2e23)

The cross-element execution framework starts with the low-cost Beat Engine
expansion.  All instructions below were already classified by `aq_rvv_decd`;
2e23 adds their executable mappings, datapath behaviour, and scalar writeback
plumbing.

* **Carry-in and mask-result forms.** `vadc`/`vsbc` and both carry-in and
  zero-carry forms of `vmadc`/`vmsbc` map to dedicated uops in
  `rvv_int_isa.tbl` (encoding vm=0/1 and the `.vvm/.vxm/.vim` vs `.vv/.vx/.vi`
  spellings come from the assembler).  The beat sequencer gains a carry mode
  so v0 is the per-element carry/borrow input, not an execution predicate:
  active elements are the whole body `[vstart, vl)`.  The raw v0 mask beat is
  queued with each beat and the shared `aq_rvv_adder64` gets per-element seed
  `v0[e]` for ADC and `~v0[e]` for SBC (or zero when `vmadc`/`vmsbc` is
  unmasked).  `vmadc`/`vmsbc` write carry/borrow into the mask destination
  through the same read-modify-write mask path as compares.
* **Zvbb.** `vandn.vv/vx` and the six selector operations
  (`vbrev8/vrev8/vbrev/vclz/vctz/vcpop.v`) execute in `aq_rvv_lane`: bit and
  byte reversal, leading/trailing zero count, and per-element population
  count at SEW 8/16/32/64.  The unary rows use the existing vs1-selector guard
  and suppress the unused vs1 operand read.
* **Whole-register copies.** `vmv1r/2r/4r/8r.v` are decoded by the existing
  `C_VMVNR` class and mapped to four selector-guarded uops.  The engine runs
  the copy as byte-granular e8 beats over 16*nregs bytes, ignoring `vl` and
  `vtype`; `vstart` advances by SEW-sized elements (`byte offset = vstart <<
  vsew`, qemu-verified), bytes below it stay undisturbed, and an offset at or
  past the group is a no-op.  Writes to v0 update the v0 shadow beat by beat.
* **Scalar vector moves with real scalar writeback.** `vmv.s.x` and
  `vfmv.s.f` force a one-element beat at element 0 when `vl > vstart` (the
  defined no-op otherwise), merging into old vd.  `vmv.x.s` and `vfmv.f.s`
  read element 0 irrespective of `vl`/`vstart`, sign-extend to XLEN (integer)
  or copy and NaN-box to FLEN (FP), suppress the VRF write, and hand the value
  to a new scalar-writeback handshake: `aq_rvv_math_engine` -> dispatch ->
  `aq_rvv_p2g_top` (`S_WB`) -> `aq_rvv_p2g_core_if`.  In `aq_core`, GPR results
  wait for the RTU VPU writeback grant, and FPR results wait for the shared
  FPR write port and VIDU FP hazard to be clear.  The shell holds the request
  until accepted and only then raises `inst_done`.
* **Mask reductions.** `vcpop.m` and `vfirst.m` are scalar-destination
  selector rows; the beat sequencer emits the one/two 64-bit mask beats of
  the whole mask register, uses `mask_data_mode` to apply the v0 mask word
  when vm=0, and the engine accumulates count/first-hit across beats.  The
  result returns through the same scalar-writeback path (`-1` for an empty
  `vfirst.m`).
* **FS dirty alignment.** `aq_core` holds the FP-in-flight flag from the p2g
  fflag pulse through the instruction completion pulse, so the RTU's
  completion-gated FS-dirty update lands for A5 and scalar FP moves even
  though the p2g fflags sideband is presented one cycle before `inst_done`.

Differential mode additions in `mk_fpseq.py` / `run_a3_qemu.py`:
`a3carry`, `a3zvbb`, `a3vmvnr`, `a3scalarmove`, `a3maskcnt` (40 A3 modes total).
Unit additions cover the new lane arithmetic/bit ops in `tb_aq_rvv_lane`, and
engine carry/Zvbb/vmvNR/scalar/mask-reduction checks in
`tb_aq_rvv_math_engine`, plus uop-map and ISA-table cases.

Evidence (2e23):

* `run_unit.sh`: 78 passed / 0 failed / 0 skipped (including all five `gen_rvv_* --check` gates).
* `run_core_lint.sh`: PASS, 0 errors, 180 warnings, none above baseline.
* Full-core ON `vtb_sw1m1u1v1_ec76dc84` (md5
  `ec76dc84c0cf54d7a2e310f32f32f360`): `run_a3_qemu.py --bin ...` 40/40
  (QEMU+RTL), including the five new rows; `run_a4_qemu.py` 7/7;
  `run_a5_qemu.py` 10/10.
* Full-core OFF `vtb_sw1m0u0v0_d9b2abaf` (md5
  `d9b2abafb8f81abfa8e64c9ed5fbc36a`): `run_cap_gate.py` PASS (misa.V=0,
  VS=Off, traps=63, cause_sum=126, vs=00).
* Source defaults remain `RVV_MEM_VIA_LSU=1`, `RVV_MISA_VECTOR=0`,
  `RVV_SCALAR_FP_UFMA=0`, `RVV_VECTOR_FP_UFMA=0`; no source switch edits are
  required for the parameterised builds.  The 2e21 Linux RTL boot evidence
  remains at commit `db06c76`; 2e23 did not rerun the hour-long Linux boot.
  The next PPA measurement must set `RVV_MISA_VECTOR=1` (and the intended
  A4/A5 flags) so synthesis does not constant-fold the vector logic away.

## Element Walker: multi-cycle indexed VRF reads for gather/slide/compress (2e24)

The cross-element framework's first shared execution engine is the **Element
Walker**, a multi-cycle state machine that assembles one 64-bit destination
beat at a time through the shared VRF read port rather than building a full
VLEN permutation crossbar.  The uop field grows to eight bits (`RVV_OP_CFG_W=8`)
so the new high-page operations live beside the existing ALU/MDU/FPU uops
without disturbing any legacy code; `gen_rvv_isa.py` pads every legacy macro to
the new width.

Instructions added to `rvv_int_isa.tbl` (`249` executable encodings):

* **Gather**: `vrgather.vv/vx/vi` and `vrgatherei16.vv`.  Index elements are
  read through `vs1` with the decoder-supplied EEW/EMUL metadata (including
  the 16-bit index group for `vrgatherei16`); scalar forms use the full
  64-bit `x[rs1]`/zero-extended immediate.  Indices `>= VLMAX` produce 0.
* **Slide**: `vslideup.vx/vi` (elements below the offset and the pre-`vstart`
  prefix stay undisturbed), `vslidedown.vx/vi` (source may run past `vl` up
  to `VLMAX-1`; values at or beyond `VLMAX` read as 0), `vslide1up.vx` and
  `vslide1down.vx` (scalar enters element 0 / element `vl-1`, and the last
  active element position follows `vl`, not `VLMAX`), plus
  `vfslide1up.vf`/`vfslide1down.vf` with the SEW-width NaN-box check
  (misboxed scalar becomes canonical qNaN at SEW).
* **Compress**: `vcompress.vm` scans source elements `[0, vl)`, reads the
  raw 128-bit mask in `vs1`, packs selected elements into destination beats
  and merges only a final partial beat with the old destination (all
  untouched bits follow the undisturbed policy).  `vl=0` writes nothing.

The shared mechanics:

* `aq_rvv_element_walker.v` uses the beat sequencer for body/v0 masks and
  destination beat coordinates, and takes the shared engine RF read port for
  one 64-bit beat per cycle (`elem_map` maps an element at any operand
  EEW/EMUL to architectural register/beat/sub-element).  The sequential
  `vcompress` path owns its own source-beat meter and destination packer.
* The engine muxes the walker onto the existing `aq_rvv_math_rf` read port
  and write port while preserving the ordinary `wb_valid/wb_tag/wb_desc/
  wb_data` record (tags advance per destination beat), the `v0` shadow write
  snoop and completion (`done`).  The normal Beat Engine queue/collector path
  is held idle for walker instructions.
* Only the low-cost per-element indexed reads and one-beat output buffer are
  added; there is no VLEN-wide permutation network.

Differential mode `a3elemwalk` in `mk_fpseq.py` / `run_a3_qemu.py` runs 30
walker cases covering all SEWs, LMUL groups (m1/m2/mf2/m8), masks/vstart,
undisturbed tails, gather out-of-range, `vslidedown` overlap (`vd==vs2`),
FP slide1 boxed/misboxed scalars and a cross-64-bit-mask `vcompress`.
The program emits a 64-bit rotate/xor hash of all spilled destination bytes in
signature words 0..1.

Unit additions in `tb_aq_rvv_math_engine` cover gather, slide up/down, slide1
up/down and compress through the full beat-sequencer/VRF path; `tb_aq_rvv_isa_tbl`
and `tb_aq_rvv_uop_map` include the new rows and high-page uops.  The p2g trap
guard tests moved to vector-FP `vfadd.vv` since vrgather now executes.

Evidence (2e24): `run_unit.sh` 78 passed / 0 failed / 0 skipped (including all
five `gen_rvv_* --check` gates).  Core lint PASS, 0 errors, 174 warnings, none
above baseline.  Full-core ON `vtb_sw1m1u1v1_464fc760` (md5
`464fc760335ff7188b8fdbd2c2a76176`): `run_a3_qemu.py --bin ...` A3 41/41
(QEMU+RTL, including `a3elemwalk`), A4 7/7, A5 10/10.  Full-core OFF
`vtb_sw1m0u0v0_a49c53fe` (md5 `a49c53feb020821c52671b05d453fa0f`) passes `run_cap_gate.py`.  Source defaults remain
`RVV_MEM_VIA_LSU=1`, `RVV_MISA_VECTOR=0`, `RVV_SCALAR_FP_UFMA=0`,
`RVV_VECTOR_FP_UFMA=0`.

## Stateful Engine: reductions, mask prefix, iota and vid (2e25)

The second cross-element mechanism is the **Stateful Engine**
(`aq_rvv_stateful_engine.v`), which keeps the small cross-beat state that does
not fit a single lane beat:

* **Integer reductions.** `vredsum/and/or/xor/minu/min/maxu/max.vs` and the
  widening `vwredsumu/vwredsum.vs` instructions consume source beats at the
  source SEW/LMUL geometry while holding the accumulator seed from `vs1[0]`
  (widened accumulator for `vwred*`).  Only element 0 of `vd` is written,
  merged into the old destination beat 0 so the remaining elements and the
  rest of the register stay undisturbed; body/mask/vstart act on source
  elements.  `vl=0`/empty body is a no-op.
* **Mask-prefix unary.** `vmsbf.m`, `vmsif.m` and `vmsof.m` preload the raw
  two-beat source mask in `vs2`, stream the beat sequencer's 64-bit active
  mask words (`body & (vm ? all : v0)`), and keep a single cross-beat
  first-hit flag.  Active bits before/at/after the first effective source bit
  produce the prefix result; inactive/tail bits keep the old destination word.
  Source bits outside the active/body mask and beyond `vl` do not seed the
  prefix, matching QEMU.
* **Iota and vid.** `viota.m` carries a running population count across
  beats; the effective source mask is `vs2 & active` when masked (matching
  QEMU's masked-prefix rule), and active destination elements receive the
  prefix count at their element index.  `vid.v` writes the zero-extended
  element index into active elements.  Both use the shared beat sequencer's
  SEW/LMUL geometry and preserve inactive/tail elements (including partial
  fractional-LMUL beats).

Instruction rows: `vred*.vs` (OPMVV funct6 0x00..0x07), `vwredsum[u].vs`
(OPIVV 0x30/0x31), `vmsbf/vmsif/vmsof/viota/vid` (OPMVV VMUNARY0 selectors
1/2/3/0x10/0x11).  The generated table now has `264` encodings after this
batch and its 8-bit high-page uops.

Engine plumbing reuses the Element Walker's shared `sp_rd_*` direct VRF read
mux and `sp_wr_*` writeback record: the engine latches the decoded
destination EEW/EMUL for the write descriptor and overrides only the beat
sequencer iteration geometry for reductions (`sew`/m1 destination walk) so
widening reductions still iterate source SEW beats.  The shared completion,
tag increment, v0-shadow snoop and flush behavior are unchanged; the normal
Beat Engine queue/collector is idle while a stateful instruction runs.

Differential mode `a3stateful` in `mk_fpseq.py` / `run_a3_qemu.py` covers 34
cases: all eight normal reductions and both widening reductions across SEWs,
LMUL groups, masks, seed values and tails, `vmsbf/vmsif/vmsof` across both
64-bit mask beats and masked/unmasked forms including beyond-`vl` source bits,
`viota` across beats/masks/fractional LMUL, and `vid` across SEWs/masks/tails
plus `vl=0`.  Its signature is the same 64-bit rotate/xor hash of spilled
destination bytes as `a3elemwalk`.

Unit additions in `tb_aq_rvv_math_engine` cover `vredsum`, `vwredsumu`,
`vmsbf`, `viota` and `vid` through the engine; `tb_aq_rvv_isa_tbl` and
`tb_aq_rvv_uop_map` include the new rows.

Evidence (2e25): 78 passed / 0 failed / 0 skipped (including all five `gen_rvv_* --check` gates). Core lint PASS, 0 errors, 174 warnings,
none above baseline.  Full-core ON `vtb_sw1m1u1v1_e10df73e` (md5 `e10df73e1722edcdb86ad8358d584dd1`): `run_a3_qemu.py --modes
a3stateful --bin ...` PASS (QEMU + RTL); full A3 42/42 (QEMU+RTL, including `a3elemwalk` and `a3stateful`), A4 7/7, A5 10/10.
Full-core OFF `vtb_sw1m0u0v0_b1b44a05` (md5 `b1b44a052de450c1686371e1f64009a3`) passes `run_cap_gate.py`.  Source defaults remain
`RVV_MEM_VIA_LSU=1`, `RVV_MISA_VECTOR=0`, `RVV_SCALAR_FP_UFMA=0`,
`RVV_VECTOR_FP_UFMA=0`.

## Review remediation: vstart legality, ISA coverage manifest, Unified FP ADD/SUB (2e26)

This step closes the two P0 review items from the 2e25 review and lands the
first P1 Unified-FP instruction group.

### P0: stateful/walker vstart legality, overlap and flush verification

* `aq_rvv_decd.v` now sets `f_vstart0_r` on every reduction class row:
  normal and widening integer reductions (`OPMVV` 0x00..0x07, `OPIVV`
  0x30/0x31) and normal/widening FP reductions (`OPFVV` 0x01/03/05/07 and
  0x31/0x33).  `C_VID` no longer requires `vstart == 0`, matching the ISA
  restart semantics measured against QEMU.  Existing guards for
  `vcompress`, `viota`, `vmsbf/vmsif/vmsof`, `vcpop/vfirst` remain.
* `tb_aq_rvv_decd` now pins every affected class at nonzero vstart:
  integer/widening/FP/widening-FP reductions, `vcompress`, `viota`,
  `vmsbf/vmsof/vmsif` trap; `vid.v`, gather and slide stay legal; reduction
  destination overlap with `vs2`/`vs1` and `vcompress` overlap with either
  source are pinned explicitly.
* `tb_aq_rvv_math_engine` adds nonzero-vstart walker tests (`vrgather`,
  `vslideup`, `vslidedown` with `vd == vs2` overlap, pre-vstart destination
  preservation), a `vid.v` nonzero-vstart restart test, and mid-operation
  flush tests for both the Element Walker (`vrgather`) and Stateful Engine
  (`vmsbf`), checking `busy`/`done`/writeback suppression and clean recovery.
* Differential rows: `a3elemwalk` is now 31 cases (adds vslidedown overlap
  with nonzero vstart), and `a3stateful` is now 36 cases (adds `vid.v` with
  nonzero vstart, including masked m2 and e16 cases).  Pins updated from
  QEMU (`a3elemwalk 35668e3b6e0c253b...`, `a3stateful 51502ba4d81b7d3a...`).

### P0: complete integer RVV ISA coverage manifest

`rvv/isa/gen_rvv_coverage.py` generates `rvv/isa/rvv_isa_coverage.md` from the
committed artifacts (no assembler) and is enforced by `gen_rvv_coverage.py
--check` in `run_unit.sh` (six `gen_rvv_* --check` gates total).  Every legal
`(form, funct6, vm, vs1)` key in `rvv_vec_sem.enc` is matched against
`rvv_int_isa.enc`; aliases count as covered only when every legal key matches
an executable row.  The manifest also expands `rvv_mem_legal.enc` to all 310
vector load/store mnemonics (the LSU path) and lists the three vset forms.

Current verdict: integer arithmetic 236 total = 229 direct + 7 alias-covered
(`vmmv.m`, `vmnot.m`, `vncvt.x.x.w`, `vneg.v`, `vnot.v`, `vwcvt.x.x.v`,
`vwcvtu.x.x.v`), 0 partial, 0 missing; integer memory 310/310; vset 3/3;
integer total 542 direct + 7 alias-covered = 549/549.  Floating-point
arithmetic is 39/103 implemented after this step (64 detailed gaps remain).

### P1: Unified FP ADD/SUB on the shared FMA core

`vfadd.vv/.vf`, `vfsub.vv/.vf` and `vfrsub.vf` are now implemented by the
shared Unified Math FMA top (`aq_rvv_fp_fma_top`), not a new datapath:

* three new 7-bit uops (`RVV_FPU_ADD` 125, `RVV_FPU_SUB` 126, `RVV_FPU_RSUB`
  127) and five executable encodings in `rvv_int_isa.tbl` (264 -> 269);
* product operand = vs1 (or the NaN-boxed FP scalar), constant 1.0 on the
  FMA b port, addend = vs2; raw `sig(a) * 1.0` is formed locally from the
  significand (`sig << (P-1)`), so no multiplier-kernel request is issued;
* `vfsub` flips the product sign, `vfrsub.vf` flips the addend sign; special
  cases (sNaN/qNaN, Inf-Inf, signed zero, subnormals), dynamic `frm`,
  per-element flags, masks, undisturbed tails and nonzero vstart all flow
  through the existing FMA special/pack/flag path;
* engine/table/uop/decoder tests updated, and `a3vtrap` now uses `vfmax.vv`
  as its legal-but-unimplemented trap target because `vfadd.vv` executes;
* new `a5add` full-core differential mode covers e16/e32/e64 `.vv/.vf`,
  `vfrsub`, NaNs, infinity, overflow/RTZ, masked and nonzero-vstart cases
  (A5 modes 10 -> 11), pinned as
  `a5add 0000a04000000000b49d016083dc16c0` / RTL-OK.

Remaining work recorded for follow-up: P1 FP MIN/MAX/CMP and sign/classify,
P2 FP conversions, DIV/SQRT/reciprocal and FP reductions/widening audit,
stateful segmented-ALU reuse, staged mask-prefix/popcount network, VLEN256
parameterization, A6 Unified RF, and RVA23 audit.  Full-core PPA is rerun in
this step with the vector path enabled (`RVV_MISA_VECTOR=1`, A4/A5 on) rather
than the constant-folded default; see below.

### Full-core PPA measurement (2e26, vector path enabled)

Measured with `FLOW=both RVV_MEM_VIA_LSU=1 RVV_MISA_VECTOR=1
RVV_SCALAR_FP_UFMA=1 RVV_VECTOR_FP_UFMA=1 run_core_ppa.sh HEAD` on the 2e26
RTL snapshot (the later documentation/manifest amend does not touch any
synthesized source).  The vector front-end is retained in this measurement
rather than constant-folded away.

| flat-flow metric | 2e26 |
|---|---:|
| LUT sites (LUT1..LUT4) | 196,773 (106 / 35,684 / 64,121 / 96,862) |
| DFF registers | 37,179 |
| MULT18X18 / MULT9X9 | 12 / 10 |
| RAM16SDP4 (LUTRAM) | 144 |
| SRAM blackboxes / bits | 17 / 583,552 |
| total mapped cells | 237,786 |
| timing proxy worst arrival | 479,756 ps |
| timing proxy Fmax | 2.08 MHz |
| timing path LUTs | 369 |
| cyclic SCCs | 8 (`[3,3,3,3,3,3,3,3]`) |

No-flatten hierarchical totals are 287,038 LUT / 40,460 DFF / 330,090
cells.  Key module attribution (recursive, nested): `aq_rvv_p2g_core_if`
84,712 LUT / 5,245 DFF, `aq_rvv_math_engine` 82,263 / 4,369,
`aq_rvv_dispatch` 82,462 / 4,779, `aq_rvv_op_collector` 5,639 / 628,
`aq_rvv_element_walker` 2,793 / 634, `aq_rvv_stateful_engine` 3,380 / 468,
`aq_rvv_shared_mdu` 16,366 / 1,120, `aq_rvv_scalar_fma` 15,370 / 283; the
three `aq_rvv_fp_fma_top` parameterizations contribute 2,687 + 9,862 + 4,809
LUT (combinational).

The vector-enabled timing proxy now reports an internal 369-LUT path from
`eng.ste.mask_buf_DFFCE_Q_63` to `eng.fp_flags_acc_DFFCE_Q_3` (2.08 MHz
proxy) and eight 3-LUT SCCs; this is a synthesis-only, pre-placement proxy
with no P&R/clock/macro claim and replaces the previous scalar-dominated
baseline path as the follow-up optimization target.

### Linux RVV rerun and expanded user-mode suite

The V-enabled Linux image was rebuilt from Linux 6.6.120 + OpenSBI v1.5 +
BusyBox 1.37.0 with the new `rvvtests.c`; `build_v.sh` now compiles the test
binary with `-ftree-vectorize` (the old `-fno-tree-vectorize` was removed).
The suite expands from 6 to 8 tests and 467 compiler-emitted vector
instructions over 28 mnemonics (314 allowed spellings from the ISA artifacts):

* `intmix`: timer-worker preemption during a loop issuing `vrgather.vv`,
  `vredsum.vs`, `vid.v`, `vmseq` and `vcompress.vm` with a loop-carried
  accumulator; verifies all four lanes equal `5*n*(n+1)/2 (mod 2^32)` after
  preemption.
* `autovec`: a noinline scalar `c[i]=a[i]+b[i]` loop compiled with
  `-ftree-vectorize`, verified to emit `vle32.v`/`vadd.vv`/`vse32.v` and
  return the exact results.  `test_crosspage` keeps its hand-written
  intrinsic form via a per-function no-tree-vectorize attribute.

QEMU system prevalidation (`-cpu rv64,v=true,zvbb=true,vlen=128,elen=64,
vext_spec=v1.0,zvfh=true`) passes all markers: `PROC32_OK`, `THREAD32_OK`,
`VFMUL_OK`, `TIMER_OK`, `INTMIX_OK`, `AUTOVEC_OK`, `SIGFRAME_OK`,
`FORKEXEC_OK`, `CROSSPAGE_OK`, `RVV_TESTS_ALL_OK`, `RVV_TESTS_RC=0`,
`RVV_TESTS_PASS`.

* Linux RTL boot (final 2e26 image): `Vsim_linux` md5
  `eb1591990b0861587dc9e9d4da00bb33`, 366,795-word `linux_boot.hex` md5
  `1709ce5c79c461933144077d85e1dcf6`, `rvvtests` md5
  `6bb0818ff87f9a3b6ffd0b0312ef1f54`, transcript `v_boot_log.txt` md5
  `c671e87fffceee3b933a916feb446537`.  OpenSBI reports `rv64imafdcvx`,
  Linux `acdfimv` / `ELF capabilities acdfimv`; UART log shows all markers
  (`PROC32_OK`, `THREAD32_OK`, `VFMUL_OK`, `TIMER_OK`, `INTMIX_OK`,
  `AUTOVEC_OK`, `SIGFRAME_OK`, `FORKEXEC_OK`, `CROSSPAGE_OK`,
  `RVV_TESTS_ALL_OK`, `RVV_TESTS_RC=0`, `RVV_TESTS_PASS`, `C906_LINUX_READY`,
  `C906_SHELL_OK`), harness `LINUX_SHELL_PASS` and
  `SIM_LINUX: PASS at cyc=24498615`.

Evidence (2e26):
* `run_unit.sh`: 79 passed / 0 failed / 0 skipped (six `gen_rvv_* --check`
  gates: `gen_rvv_isa/legal/mem/sem/mem_sem/coverage`).
* Core lint: PASS, 0 errors, 176 warnings, none above baseline.
* Full-core ON `vtb_sw1m1u1v1_6f1aac4b` (md5
  `6f1aac4bc681ce3a79a4763b39704218`): A3 42/42 (QEMU+RTL, including the
  expanded `a3elemwalk`/`a3stateful` and updated `a3vtrap`), A4 7/7,
  A5 11/11 (including new `a5add`).
* Full-core OFF `vtb_sw1m0u0v0_9ee384eb` (md5
  `9ee384ebe720cee2349bd91d5caeec91`): `run_cap_gate.py` PASS (`misa.V=0`,
  `mstatus=0x6000`, `traps=63`, `cause_sum=126`, `vs=00`).
* Source defaults remain `RVV_MEM_VIA_LSU=1`, `RVV_MISA_VECTOR=0`,
  `RVV_SCALAR_FP_UFMA=0`, `RVV_VECTOR_FP_UFMA=0`.

## FP MIN/MAX/CMP/DIV/SQRT/reciprocal/class and FP reductions (2e27)

This step completes the requested vector FP element group and FP reductions on
the shared math and stateful engines.

### Implementation

* `aq_rvv_fp_cmp_minmax.v`: combinational element compare / min / max
  (`vfmin/vfmax` with one-NaN propagation, canonical qNaN for two NaNs,
  signed-zero ordering and sNaN NV; `vmfeq/vmfne` quiet compares where
  `vmfne` is true on NaN; `vmflt/vmfle/vmfgt/vmfge` signaling compares where
  any NaN raises NV and returns false).
* `aq_rvv_fp_recip7.v`: 7-bit lookup `vfrec7`/`vfrsqrt7` following the
  Spike/SoftFloat `recip7`/`rsqrte7` exponent/significand formulation,
  including subnormal normalization, the reciprocal abnormal-overflow dynamic
  rounding boundary (`OF|NX`) and canonical NaN/DZ/NV special cases.
* `aq_rvv_fp_class.v`: 10-bit RVV `vfclass` mask.
* `aq_rvv_fp_divsqrt_lane.v`: element divider/square-root lane around
  `aq_rvv_divsqrt_core` and the FP div/sqrt tops.
* `aq_rvv_fp_div_top.v`: normalizes subnormal significands before the divider
  (with matching exponent compensation), fixing subnormal quotient rounding;
  `aq_rvv_fp_sqrt_top.v`: widens the exponent arithmetic for e16 subnormal
  square roots; both now propagate sNaN invalid flags.  Div/sqrt lane results
  convert the tops' legacy `{NX,UF,OF,DZ,NV}` bit order into the architectural
  fflags CSR order.
* `aq_rvv_math_engine.v`: new high-page 8-bit uops (`RVV_FPU_MIN..CLASS`,
  157..170) with page-safe 7-bit legacy classification; sequential element FSM
  for min/max/compare/recip/class, iterative shared-core FSM for div/sqrt,
  active-mask/tail/vstart handling, per-element fflags accumulation, and
  unary-FP descriptor-B suppression.  High-page reductions (151..156) route
  through the stateful engine.
* `aq_rvv_stateful_engine.v`: FP reductions accumulate sequentially in element
  order starting from the `vs1[0]` seed, apply the active mask, support
  widening `vfwredusum/vfwredosum` via the shared FMA cores with widened
  narrow elements, OR only active-element flags, and preserve all destination
  bits outside `vd[0]` (including `vl=0` no-op).
* `aq_rvv_p2g_top.v`: the new high-page FP uops are included in the
  `vector_fp_en` enable gate; OFF builds continue to trap them illegal.
* `rvv_int_isa.tbl` / generated table: 27 new encodings (269 -> 296):
  `vfmin/vfmax.vv/.vf`, all legal `vmfeq/ne/lt/le/gt/ge` forms,
  `vfdiv.vv/.vf`, `vfrdiv.vf`, `vfsqrt.v`, `vfrec7.v`, `vfrsqrt7.v`,
  `vfclass.v`, and all six FP reductions.  Coverage manifest regenerated:
  FP arithmetic 39 -> 66/103 implemented (0 partial), total executable rows
  296, and all six `gen_rvv_* --check` gates pass.

### Verification

* New unit benches:
  * `tb_aq_rvv_fp_cmp_minmax` — 8,304 QEMU-oracle checks across e16/e32/e64 and
    all 8 operations (including signaling/quiet NaN flag rules);
  * `tb_aq_rvv_fp_class` — 154 QEMU-oracle vectors;
  * `tb_aq_rvv_fp_recip7` — 2,760 QEMU-oracle checks including subnormal
    boundary sweeps and all five dynamic rounding modes;
  * `tb_aq_rvv_fp_divsqrt_lane` — 4,170 QEMU-oracle vectors across
    e16/e32/e64 div/sqrt, subnormal and special inputs and rounding modes.
  * Updated `tb_aq_rvv_fp_div_top` (268 vectors), `tb_aq_rvv_isa_tbl`,
    `tb_aq_rvv_uop_map` and `tb_aq_rvv_p2g_top` (OFF gate checks for new uops).
* `run_unit.sh`: 83 passed / 0 failed / 0 skipped (six `gen_rvv_* --check`
  gates included).
* Core lint: PASS, 0 errors, 203 warnings, none above baseline.
* A5 full-core QEMU differential: 18/18 modes on ON
  `vtb_sw1m1u1v1_d8e22bdf` (md5 `d8e22bdf9bdd33781a566bef8a68b2a0`),
  including the new modes:
  * `a5minmax 003c000000000000ffffffff55415400`
  * `a5cmp 00000000000000007bec3ffc650d0120`
  * `a5unary a83d000000000000f7ffffffaef59e52`
  * `a5div 003800000000000080ffff6e80e7039e`
  * `a5fred 8049000000000000933fb7c021200c01`
  * `a5fwred 0000504100000000931fb7d008252085`
  * `a5fpmask 0000803f000000005961073510005000`
  plus all prior A5 FMUL/FMA/wide/rm/mask/chain/add modes (pins unchanged).
* A4 regression: 7/7 modes; A3 regression: 42/42 modes (QEMU + RTL) on the
  same ON binary, including `a3elemwalk`, `a3stateful` and `a3vtrap`.
* Full-core OFF `vtb_sw1m0u0v0_a362b400` (md5
  `a362b400122c47fb3fb9ec11b35bb5d0`): `run_cap_gate.py` PASS
  (misa.V=0, mstatus=0x6000, traps=63, cause_sum=126, vs=00).
* Source defaults remain `RVV_MEM_VIA_LSU=1`, `RVV_MISA_VECTOR=0`,
  `RVV_SCALAR_FP_UFMA=0`, `RVV_VECTOR_FP_UFMA=0`.

## Sign injection, FP conversions, segmented ALU reduction reuse and staged mask networks (2e28)

This step completes the sign-injection and `vfcvt`/`vfwcvt`/`vfncvt`
conversion groups, reuses the segmented integer ALU for stateful reductions,
and replaces the ripple mask loops with staged log-depth networks.

### Implementation

* `aq_rvv_fp_sgnj.v`: sign-injection element result (`vfsgnj`/`vfsgnjn`/
  `vfsgnjx`, op 0/1/2); copies all non-sign bits unchanged (NaN payloads
  preserved, no flags).  `vfneg.v`/`vfabs.v` are covered as the alias
  encodings of `vfsgnjn.vv`/`vfsgnjx.vv` with `vs1 == vs2`.
* `aq_rvv_fp_int2fp.v`, `aq_rvv_fp_fp2int.v`, `aq_rvv_fp_narrow.v`:
  parameterized QEMU-oracle conversion units.  int->FP normalizes/reuses
  `norm_wide` + `pack_grad`; FP->int implements RTZ/RNU/RNE/RDN/RMM with
  NaN/`+inf` max, `-inf` min, signed/unsigned clamping and QEMU flag order;
  FP->FP narrowing uses `pack_grad` with `rod` round-to-odd overriding frm.
  Widening FP->FP reuses `aq_rvv_fp_widen_prep` directly (exact, sNaN NV).
* `aq_rvv_math_engine.v`: new high-page uops 171..194
  (`RVV_FPU_SGNJ..RVV_FPU_VFNCVTRTZXFW`).  Sign injection joins the
  element-combining FPE FSM.  Conversions use a sequential FPF FSM operating
  on one destination element per cycle with fixed width-pair converter
  instances: same-width, widening (`q0_bidx[0]` low/high source half), and
  narrowing (`{narrow_b_r, op_a}` 128-bit source window via the existing
  narrow prefetch).  Tail/mask active bits and per-element fflags are gated
  like the other FP groups.  Legacy 7-bit classifications now force
  `op7_in = 0` for high-page uops so conversion encodings cannot alias
  legacy `start_carry`/`start_*` classes (e.g. 184 vs. VSBC 56).
* `aq_rvv_stateful_engine.v`: integer reduction element updates now issue a
  callback into the math engine's shared `aq_rvv_alu`/`aq_rvv_lane`
  (ADD/AND/OR/XOR/MIN/MINU/MAX/MAXU, widening ADD at destination width) and
  width-mask the returned result; the duplicated arithmetic/comparators are
  removed.  FP reductions keep the existing FP callback.
* `aq_rvv_mask8.v` / `aq_rvv_mask64.v`: staged 8-bit and 64-bit mask
  networks.  `aq_rvv_mask8` provides a 3-level popcount tree and 8-bit
  exclusive prefix-popcount Kogge-Stone network; `aq_rvv_mask64` provides a
  6-stage Hillis-Steele prefix-OR, byte-popcount adder tree and 6-stage
  binary-search ctz.  The stateful engine uses prefix-OR for
  `vmsbf/vmsif/vmsof` and the 8-bit prefix-popcount for `viota`; the math
  engine uses the 64-bit pop/ctz for `vcpop.m`/`vfirst.m`.
* `rvv_int_isa.tbl` / generated table: 27 new encodings (296 -> 323):
  `vfsgnj/jn/jx .vv/.vf` and all 21 `vfcvt`/`vfwcvt`/`vfncvt` selectors.
  Coverage manifest regenerated: FP arithmetic 66 -> 93/103 implemented,
  2 alias-covered (`vfabs`/`vfneg`), 0 partial, 8 missing (widening FP
  add/sub), and all six `gen_rvv_* --check` gates pass.

### Verification

* New unit benches:
  * `tb_aq_rvv_fp_sgnj` — 1,566 QEMU-oracle checks across e16/e32/e64;
  * `tb_aq_rvv_fp_int2fp` — 1,520 QEMU-oracle checks across 12 width/sign/rm
    combinations;
  * `tb_aq_rvv_fp_fp2int` — 2,560 QEMU-oracle checks across 12 width/sign/rm
    combinations;
  * `tb_aq_rvv_fp_narrow` — 720 QEMU-oracle checks including ROD;
  * `tb_aq_rvv_mask64` — 6,676 exhaustive 8-bit + directed/random 64-bit
    checks for prefix OR, popcount and ctz.
  * Extended `tb_aq_rvv_math_engine` with QEMU-verified sign injection
    (`.vv`/`.vf`, scalar NaN-box), same/widen/narrow conversions, tail
    preservation, masked widening and e64 cases; extended
    `tb_aq_rvv_isa_tbl`, `tb_aq_rvv_uop_map` and `tb_aq_rvv_p2g_top` (new
    selector rows and OFF vector-FP trap gate).
* `run_unit.sh`: 88 passed / 0 failed / 0 skipped (six `gen_rvv_* --check`
  gates included).
* Core lint: PASS, 0 errors, 204 warnings, none above baseline.
* A5 full-core QEMU differential: 23/23 modes on ON
  `vtb_sw1m1u1v1_8965f72e` (md5
  `8965f72e0c37e8dd1c4ecf7e72d6bc8b`), including:
  * `a5sgnj 0080000000000000ccfe3f0000000000`
  * `a5cvts 0040000000000000e1c79f07acfb7fff`
  * `a5cvts64 000000000000e0c3000000c029e19052`
  * `a5cvtw 000080ff00000000fffefeff40000598`
  * `a5cvtn 00380000000000006fbc7f40f7defbef`
  plus all prior A5 modes (unchanged pins).
* A3 regression: 42/42 modes (QEMU + RTL) on the same ON binary, including
  `a3stateful 51502ba4d81b7d3a...` for all integer reductions, mask-prefix
  and iota flows; `a3vtrap` now uses legal `vfwadd.vv` as its unimplemented
  trap encoding (QEMU build NOPs that trap word).
* A4 regression: 7/7 modes on the same ON binary.
* Full-core OFF `vtb_sw1m0u0v0_b96d2b17` (md5
  `b96d2b1713ebaa31ae94ee91cb155daa`): `run_cap_gate.py` PASS
  (`misa.V=0`, `mstatus=0x6000`, `traps=63`, `cause_sum=126`, `vs=00`).
* Source defaults remain `RVV_MEM_VIA_LSU=1`, `RVV_MISA_VECTOR=0`,
  `RVV_SCALAR_FP_UFMA=0`, `RVV_VECTOR_FP_UFMA=0`.

## A6 Unified RF: one core-level FPR/VRF owner behind the F6 back-end (2e29)

This step moves the vector/storage register file out of `aq_rvv_math_engine`
and replaces the legacy VIDU FPR file with one core-level unified RF that
keeps the scalar FPR timing contract unchanged.

### Implementation

* `aq_rvv_unified_rf.v` (new): single physical owner for:
  * scalar FPR `f0..f31` (`32x64b`), with the legacy back-end contract:
    three combinational dispatch reads, `vec_fprd` read, single write,
    same-cycle write-through on every read port, f0/f31 ordinary registers,
    and per-register `gated_clk_cell` structure;
  * vector VRF (four 64-bit banks, 1R1W per bank, P2u folded-XOR map,
    parameterized `VLEN/NBEATS`); map rows 0..7 alias FPR, rows 8.. are the
    banked VRF rows.  Scalar FPR writes and vector VRF writes are
    simultaneous-safe because the FPR rows use per-register write enables
    and the VRF banks update only rows >= 8.
* `aq_vidu_vid_rf_backend.v`: F6 swap interface retained; inside now
  instantiates `aq_rvv_unified_rf` instead of the legacy
  `aq_vidu_vid_gpr_fp`, and gains the vector 4-bank pass-through port.
  The legacy `aq_vidu_vid_gpr_fp`/`aq_vidu_vid_gpr_reg_fp` files are no
  longer in the core filelist (kept in tree for history).
* `aq_vidu_top.v` / `aq_core.v`: the back-end instance moves from VIDU to
  core.  `aq_vidu_top` now exports `dp_gpr_fp_src0/1/2_reg` and accepts
  `gpr_fp_dp_src0/1/2_data`; the core merges the existing single FP write
  port and binds `vec_fprd_addr`/`vec_fprd_data` directly at the back-end.
* `aq_rvv_math_engine.v`: internal `aq_rvv_math_rf` instance removed; the
  engine now exposes its mapped RF 4-bank read/write port (`rf_rd_*`,
  `rf_we`, `rf_wr_*`).  The engine's existing idle/engine RF mux and
  `ext_*` memory port remain intact.  These ports are threaded through
  `aq_rvv_dispatch.v` → `aq_rvv_p2g_top.v` → `aq_rvv_p2g_core_if.v` to the
  core-level unified back-end's vector port.
* Unit benches `tb_aq_rvv_math_engine`, `tb_aq_rvv_dispatch`,
  `tb_aq_rvv_p2g_top`, `tb_aq_rvv_p2g_core_if` instantiate the reference
  `aq_rvv_math_rf` externally to preserve their previous internal-RF setup.
  `tb_aq_vidu_vid_rf_backend` is updated for the vector-port boundary.

### Verification

* New `tb_aq_rvv_unified_rf` — 29 checks covering scalar FPR write-through,
  simultaneous three-port + `vec_fprd` reads, four-bank VRF write/read with
  the folded map, simultaneous scalar FPR + vector VRF writes, vector-port
  FPR-row access and VLEN=256 row-range parameterization.  (The vector-port
  FPR-row semantics were tightened in 2e34 to break the combinational loop
  this sharing created — see below.)
* `run_unit.sh`: 89 passed / 0 failed / 0 skipped (six generated ISA gates
  included).
* Core lint: PASS, 0 errors, 204 warnings, none above baseline.
* Full-core ON `vtb_sw1m1u1v1_65e0337b` (md5
  `65e0337b9b4eb43eae337ff1af9e2031`):
  * A5 differential: 23/23 modes QEMU + RTL (including `.vf` scalar FPR
    reads, `vfmv.f.s`/`vfmv.s.f` paths and all conversion/sign modes);
  * A4 scalar FP differential: 7/7 modes QEMU + RTL;
  * A3 differential: 42/42 modes QEMU + RTL (all pins unchanged);
  * R2/R3 full-core smoke: `RVV_R2_PASS`, `RVV_R3_PASS`.
* Full-core OFF `vtb_sw1m0u0v0_f2db05cf` (md5
  `f2db05cf37f0d5563435f0b6a1e249ed`): `run_cap_gate.py` PASS
  (`misa.V=0`, `mstatus=0x6000`, `traps=63`, `cause_sum=126`, `vs=00`).
* Source defaults remain `RVV_MEM_VIA_LSU=1`, `RVV_MISA_VECTOR=0`,
  `RVV_SCALAR_FP_UFMA=0`, `RVV_VECTOR_FP_UFMA=0`.

## Widening FP add/sub reuse of the FMA add path (2e30)

This step completes the eight widening vector FP add/sub instructions by
reusing the existing widening preparation, FMA/add-sub datapath, special and
pack logic, and destination EMUL=2 beat conversion; no new large arithmetic
unit is introduced.

### Implementation

* `rvv_int_isa.tbl` / generated table: new rows `vfwadd.vv` (`func6=0x30`),
  `vfwsub.vv` (`0x32`), `vfwadd.wv` (`0x34`), `vfwsub.wv` (`0x36`) in
  OPFVV/OPFVF; `gen_rvv_isa.py` now selects `.wf` for the OPFVF `.wv` form
  (previously unallocated `.wx`).  Generated encodings: 323 -> 331, coverage
  FP arithmetic 93 -> 101 implemented + 2 aliases, 0 missing.
* `aq_rvv_cfig.h`: high-page uops `RVV_FPU_VFWADD=195`, `VFWSUB=196`,
  `VFWADDW=197`, `VFWSUBW=198`; `aq_rvv_p2g_top` bounds the vector-FP uop
  range at `VFWSUBW` so OFF builds trap them illegal.
* `aq_rvv_decd` already legalized funct6 `0x30/0x32` with destination
  EEW=2*SEW, EMUL=2*LMUL and `0x34/0x36` with the additional vs2 EEW=2*SEW,
  EMUL=2*LMUL role; `.wv/.wf` therefore arrive with vs2 already wide.
* `aq_rvv_math_engine.v`: `.vv/.vf` product operand is vs1/scalar (widened by
  the existing `wpa*` prep) and addend is vs2 (the previously FMA-only `wpb*`
  prep instances are repurposed to widen the narrow vs2 addend); `.wv/.wf`
  takes vs2 directly from the wide operand and forces `wpb` to zero so no
  spurious sNaN flag leaks.  Product b is 1.0, raw product significand follows
  the widened operand a, and `vfwsub` flips product a.  The FMA FSM skips the
  kernel request (`IDLE -> EVAL1`) for these uops.  The existing FP FMA
  top/special/pack path produces results and fflags, and existing destination
  EMUL=2 beat conversion writes vd/vd+1.

### Verification

* New engine vectors `tb/fp_wide_addsub_vectors_sv.h`: 108 vectors from an
  independent exact-rational Python IEEE model covering all eight
  instructions, e16->e32 and e32->e64 at full VLMAX (vl=8/4), all five rounding
  modes with exact ties, special values (NaN/sNaN/Inf/signed zero/subnormal),
  masked lanes, partial tails, and misboxed `.vf/.wf` scalars.
  `tb_aq_rvv_math_engine` checks every result beat and fflags word.
* `tb_aq_rvv_isa_tbl`, `tb_aq_rvv_uop_map` and `tb_aq_rvv_p2g_top` updated for
  the new uops, OPFVF `.wf` selector rows and the OFF-build vector-FP trap
  gate (`vfwadd.vv`, `vfwadd.wf`).
* `run_unit.sh`: 89 passed / 0 failed / 0 skipped; all six generated ISA
  `--check` gates pass (331 encodings).
* Core lint: PASS, 0 errors, 204 warnings, none above baseline.
* New fireplace Spike reference runner `qemu/run_a5_spike.py` and pinned
  `qemu/a5_spike_pins.txt` (QEMU 10.0.13 reports the widening ops illegal).
  Four full-core modes generated by `programs/mk_fpseq.py` (`a5wadd16`,
  `a5wadd16r`, `a5wadd32`, `a5wadd32r`) execute the same machine-code stream
  on bare-metal Spike and on the full-core RTL; all four signatures match:
  * `a5wadd16  0000404000000000f7ffbfefa1bcf756`
  * `a5wadd16r 0000803f00000000e3528e6960afb054`
  * `a5wadd32  000000000000f87ffffffdff8f351428`
  * `a5wadd32r 000000000000f03fffffffff4583a241`
  They cover all eight instructions at both width pairs, special values,
  rounding sweeps, signed zero, masked/partial-tail/nonzero-vstart lanes,
  scalar NaN-boxing and destination EMUL=2 beat stores.
* `a3vtrap` keeps the same encoding/PC/pin, now using SEW=64 (illegal for
  widening add/sub) to preserve the precise p2g vector trap target.
* Full-core ON `vtb_sw1m1u1v1_e2b8062e` (md5
  `e2b8062e548079bf739cf426fe357fa5`): A5 QEMU differential 23/23 modes,
  Spike widening modes 4/4, A4 7/7, A3 42/42, R2/R3 smoke PASS
  (`RVV_R2_PASS`, `RVV_R3_PASS`).
* Full-core OFF `vtb_sw0m0u0v0_91697d25` (md5
  `91697d2536e9d097391454ff5009ea68`): `run_cap_gate.py` PASS
  (`misa_lo=0094112d`, `mstatus=00006000`, `traps=63`, `cause_sum=126`,
  `vs=00`).
* Source defaults remain `RVV_MEM_VIA_LSU=1`, `RVV_MISA_VECTOR=0`,
  `RVV_SCALAR_FP_UFMA=0`, `RVV_VECTOR_FP_UFMA=0`.

## Area-audit-driven consolidation of the vector FP datapath (2e31)

Three duplicated blocks inside `aq_rvv_math_engine` were merged after a
synthesis area audit showed that the shared implementation is smaller.  No
instruction semantics changed: the ISA, the encodings and the uop table are
untouched (331 encodings, FP arithmetic coverage 101 implemented + 2
aliases).

### What changed

* **Compare / min-max**: the elementwise FP compare and min/max path
  (`u_fmm16/32/64`) and the FP-reduction min/max path (`u_rmm16/32/64`) used
  two separate sets of `aq_rvv_fp_cmp_minmax` comparators.  One comparator per
  width now serves both: the operands and the op code are muxed
  (`rmm_sel = st_fp_req_valid && (st_fp_req_op != 3'd0)`) and the two
  consumers read the same result.  The paths are mutually exclusive: the
  engine retires one instruction at a time, the stateful reduction opcodes
  (136..156) and the elementwise FP compare/min/max opcodes (157..170) are
  disjoint, and the stateful engine raises a reduction request only while it
  executes a reduction.  Six instances become three.
* **FP -> INT**: the seven `aq_rvv_fp_fp2int` instances (same/widen/narrow x
  three widths) become one `aq_rvv_fp_fp2int_shared`: three format adapters
  build a left-aligned significand plus an unbiased signed exponent, a 3:1
  mux feeds one format-independent 64-bit core with one `aq_rvv_round_inc`,
  and three per-destination-width clips produce the INT16/INT32/INT64 result.
* **INT -> FP**: the seven `aq_rvv_fp_int2fp` instances become one
  `aq_rvv_fp_int2fp_shared`: three source-width extenders feed one shared
  64-bit negator, one `aq_rvv_norm_wide #(.W(64), .P(53))` normalizes the
  magnitude, and three `aq_rvv_fp_pack_grad` stages pack FP16/FP32/FP64.
* The engine drives both converters with one pair of indices
  (`fcvt_src_idx`, `fcvt_dst_idx`) derived from the same/widen/narrow shape
  and the SEW, and reads the zero-extended 64-bit result plus the 5-bit
  fflags.
* `aq_rvv_fp_fp2int.v` and `aq_rvv_fp_int2fp.v` stay in the tree as the
  golden references of the two new differential testbenches.  Nothing
  instantiates them any more, so synthesis drops them.

### Area (module-isolated, identical recipe on both sides)

`read_verilog -I <rtl> <files>; hierarchy -check -top <top>; flatten;
synth_gowin -noalu -top <top>; stat`; LUT = LUT1..LUT4 sites, mux =
`MUX2_LUT5` + `MUX2_LUT6`:

| block | before | after | delta LUT | delta mux |
|-------|--------|-------|-----------|-----------|
| compare/min-max (6 -> 3 comparators) | 2,723 | 1,307 | -1,416 | -877 |
| FP -> INT (7 golden -> 1 shared) | 3,409 | 2,187 | -1,222 | -268 |
| INT -> FP (7 golden -> 1 shared) | 2,712 | 1,588 | -1,124 | -610 |
| total | 8,844 | 5,082 | -3,762 | -1,755 |

The module-isolated numbers exclude the index and operand muxing that the
engine adds around the shared blocks, so the full-core hierarchical
synthesis number below is the net claim.

### Full-core area (hierarchical synthesis)

`FLOW=hier ./run_core_ppa.sh <rev>` with the switch setting of the 2b14683
baseline (`RVV_MEM_VIA_LSU=1`, `RVV_MISA_VECTOR=1`, `RVV_SCALAR_FP_UFMA=1`,
`RVV_VECTOR_FP_UFMA=1`), so the two runs are comparable.  The measured
revision carries exactly the committed RTL of this step:

| revision | LUT | DFF | cells |
|----------|-----|-----|-------|
| 2b14683 (baseline) | 349,416 | 42,025 | 394,133 |
| 2e31 | 330,761 | 42,025 | 375,415 |
| delta | -18,655 (-5.3%) | 0 | -18,718 |

`aq_rvv_math_engine`: 138,768 -> 120,109 LUT (-18,659, -13.4%) with the
5,934 DFF unchanged.  The seven golden `aq_rvv_fp_fp2int` and
`aq_rvv_fp_int2fp` instances disappear from the hierarchy (nothing
instantiates them any more) and the shared units appear as
`aq_rvv_fp_fp2int_shared` and `aq_rvv_fp_int2fp_shared`.

### Verification

* New differential testbenches `tb/tb_aq_rvv_fp_fp2int_shared.v` (157,790
  checks) and `tb/tb_aq_rvv_fp_int2fp_shared.v` (19,358 checks).  Each
  compares the shared module bit-exactly (result and all five fflags)
  against all seven golden instances, the QEMU oracle vectors
  (`tb/fp_fp2int_vectors_sv.h`, `tb/fp_int2fp_vectors_sv.h`), directed
  specials and exact ties, and a fixed-seed xorshift64 sweep: no
  mismatches.
* `run_unit.sh`: 91 passed / 0 failed / 0 skipped; all six generated ISA
  `--check` gates pass (331 encodings).
* Core lint: PASS, 0 errors, 204 warnings, none above baseline.
* Full-core ON `vtb_sw1m1u1v1_c5d8ce2c` (md5
  `c5d8ce2ca9a9bd531a5e627af7d6a1f2`): A5 QEMU differential 23/23 modes
  (including `a5cmp`, `a5minmax`, `a5fred`, `a5fwred`, `a5cvts`, `a5cvts64`,
  `a5cvtw`, `a5cvtn`), Spike widening modes 4/4, A4 7/7, A3 42/42,
  R2/R3 smoke PASS (`RVV_R2_PASS`, `RVV_R3_PASS`).
* Full-core OFF `vtb_sw0m0u0v0_596c65a9` (md5
  `596c65a9cfa05c78a4ed5a43a2615487`): `run_cap_gate.py` PASS
  (`misa_lo=0094112d`, `mstatus=00006000`, `traps=63`, `cause_sum=126`,
  `vs=00`).
* Source defaults remain `RVV_MEM_VIA_LSU=1`, `RVV_MISA_VECTOR=0`,
  `RVV_SCALAR_FP_UFMA=0`, `RVV_VECTOR_FP_UFMA=0`.
* The R2/R3 smoke evidence is taken with the vector switch ON, as in 2e30.
  With the committed default `RVV_MISA_VECTOR=0` the vector instructions
  trap illegal, so the smoke can never observe the immediate `vset` Dirty
  retirement; the identical assertion failure was reproduced on the 2b14683
  baseline in a separate worktree and is therefore not a regression of this
  step.

### Deferred and rejected candidates

* **DIV/SQRT consolidation rejected**: only the iterative core is shareable.
  One W=108 core would need 54 cycles for FP16/FP32 (versus 12/25 today),
  plus the exact-remainder/sticky subtlety, for about 2.1k LUT (0.6% of the
  core) and a 2x..4.5x slowdown.  Measured on the real lanes: 14,935 LUT
  with three real lanes versus 9,741 LUT with the core blackboxed.
* **FMA lane merging deferred**: it halves the FP element throughput.
* **Scalar/vector FMA sharing blocked** by the legacy-exact NaN layer in
  `aq_rvv_scalar_fma` — *this diagnosis was wrong; see 2e33: the NaN
  layer costs 446 LUT, the real blockers are the cross-domain control
  protocol and the area/throughput numbers.*
* No further arithmetic consolidation is started without synthesis area
  evidence of the same kind.

## Review-gap closure: true default, strict sign-off, independent ISA compliance (2e32)

The 2e31 review left three open items that were not RTL changes: the
released default configuration was not the one the OFF cap-gate evidence
covered, the Spike runner could report success while skipping its tools or
pins, and the ISA manifest was being used as if it were an ISA behaviour
compliance test.  All three are closed here.  No RTL file is touched by
this step.

### 1. The cap gate now covers the released default, not just sw0m0u0v0

The committed source defaults are `RVV_MEM_VIA_LSU=1`, `RVV_MISA_VECTOR=0`,
`RVV_SCALAR_FP_UFMA=0`, `RVV_VECTOR_FP_UFMA=0`, i.e. the released build is
**`sw1m0u0v0`** (scalar-only, but with the new LSU path).  The earlier OFF
evidence was taken on `sw0m0u0v0`, which is not the released configuration:
it also turned the LSU path off.  The default configuration is now built and
run through the same cap gate:

* build: `regress/b.sh` with the committed defaults ->
  `BUILD_OK sw1m0u0v0 ec540273`
  (binary `smart_run/vwork/rvv/bin/vtb_sw1m0u0v0_ec540273`);
* gate: `python3 qemu/run_cap_gate.py --bin <that binary>` ->
  `capgate sig: misa_lo=0094112d mstatus=00006000 traps=63 cause_sum=126
  vs=00` and `PASS run_cap_gate: ... (63)`, exit status 0.

`misa_lo=0094112d` has the V bit clear, so the vector unit is correctly
absent from the released default while the LSU path is present.

### 2. `run_a5_spike.py --strict`: a sign-off mode that cannot silently skip

The permissive default is unchanged (missing tool -> `SKIP`, exit 0), but
`--strict` turns the runner into a sign-off check:

| condition | permissive | `--strict` |
|-----------|-----------|------------|
| `riscv64-linux-gnu-gcc` or `spike` missing | `SKIP`, exit 0 | `FAIL ... missing required tool <tool>`, exit 1 |
| pins file missing | (ignored) | `FAIL ... pins file not found`, exit 1 |
| mode has no entry in the pins file | skipped | `PIN-MISSING`, exit 1 |
| a signature word was never written by the guest | zero-filled and compared | `SIG-INCOMPLETE`, exit 1 |
| signature differs from the pin | mismatch | mismatch, exit 1 |

Signature completeness takes precedence over pin comparison: an unwritten
word is a failure of the *run*, not a pin mismatch.  Verified on the
committed tree:

* permissive: `PASS run_a5_spike: 4 Spike A5 modes (Spike + RTL)`, exit 0;
* strict: `PASS run_a5_spike strict: 4/4 modes sign-off-checked (Spike pins)`,
  exit 0;
* strict with a missing tool:
  `FAIL run_a5_spike strict: missing required tool spike (/nonexistent/spike)`,
  exit 1;
* strict with a missing pins file:
  `FAIL run_a5_spike strict: pins file not found`, exit 1;
* strict with a mode that has no pin entry: `PIN-MISSING`, exit 1.

### 3. An independent ISA behaviour-compliance battery

The ISA manifest (`rvv_int_isa.tbl` / `rvv_int_isa.enc`, the six
`gen_rvv_* --check` gates) proves that the implemented encoding set and the
execution table agree.  It says nothing about whether the *behaviour* of an
instruction is right, so a separate battery now exists:
`regress/programs/mk_isa_compliance.py` generates the programs,
`regress/qemu/run_isa_compliance.py` runs them on QEMU and on the RTL and
compares the two signatures, and `regress/qemu/isa_compliance_pins.txt`
pins the accepted signatures.

The battery covers 27 modes:

| group | modes |
|-------|-------|
| SEW | e8, e16, e32, e64 |
| FP width | e16, e32, e64 |
| LMUL | 1, 2, 4, 8 |
| EMUL | widening, narrowing |
| overlap | `vd == vs1`, `vd == vs2` |
| mask | masked, unmasked |
| tail | e8, e32 |
| `vstart` | mid-vector, `vstart >= vl` |
| FP | dynamic rounding mode, FP flags |
| traps | illegal funct6, FP with e8, vector CSR `vsoff`, read-only vector CSR |

Every mode must produce identical signatures on QEMU and on the RTL:

```
python3 qemu/run_isa_compliance.py --bin <vtb_sw1m1u1v1_c5d8ce2c> --jobs 12
... 27 modes OK ...
PASS run_isa_compliance: 27 modes (QEMU + RTL)      exit 0
```

The negative control (a corrupted copy of the pins file) is rejected with
`PIN-DIFF` and exit 1, so the battery is not vacuous.

**The manifest is not a substitute for this battery.**  The manifest is a
static coverage relation between encodings and an execution table; the
battery is a dynamic differential test of behaviour.  Both are needed, and
the remaining gap is that the battery is currently self-checking only
against QEMU: a mode where QEMU and the RTL agree on a *wrong* answer
would pass.  Closing that needs an independent (non-QEMU) oracle for the
same programs.

### Verification summary for this step

* Unit regression on the committed tree: 91 passed / 0 failed / 0 skipped,
  exit 0; the six generated ISA `--check` gates pass (331 encodings).
* Core lint: PASS, 0 errors, 204 warnings, none above baseline.
* Full-core ON `vtb_sw1m1u1v1_c5d8ce2c` (md5
  `c5d8ce2ca9a9bd531a5e627af7d6a1f2`): A5 QEMU differential 23/23,
  Spike 4/4, A4 7/7, A3 42/42, R2/R3 smoke PASS.
* Full-core default `sw1m0u0v0` `vtb_sw1m0u0v0_ec540273`: cap gate PASS.
* ISA compliance battery: 27/27 modes, QEMU and RTL signatures identical.

## Scalar/vector FMA sharing: the four-layer split, measured (2e33)

The FMA-sharing measurement changes no RTL.  It answers the question
that 2e31 left open - should the scalar FP FMA unit and the vector FP
FMA engine share their arithmetic core? - with synthesis area and scalar
critical path as the criteria, and it corrects the earlier claim about
what blocks the sharing.  The step also contains the Linux deadlock
root-cause fix (compressed `c.fld` destination decode) and its full RTL
validation, described at the end of this section.

The measurement harness is committed in `regress/fma_share/` (see its
README for the full write-up).

### What is already shared

The proposed four-layer split is

1. per-domain input semantic adapters,
2. one unified product generation layer,
3. a shareable align / add-sub / normalize / round core,
4. per-domain result and flag adapters.

Layer 2 **is already shared**: `aq_rvv_shared_mdu` serves the scalar as
client 1 and the vector engine as client 2, both fed by one
`aq_rvv_prod_kernel` (in-core 11,433 LUT / 534 DFF; the whole shared
MDU is 16,376 LUT).  What is duplicated today is layer 3, one
`aq_rvv_fp_fma_top` instance per client:

| format | instance area | instances | owner |
|--------|---------------:|----------:|-------|
| FP16 | 2,687 LUT | 2 | vector `vfp16_0/1` |
| FP32 | 4,817 LUT | 3 | scalar `ufma32`, vector `vfp32_0/1` |
| FP64 | 9,862 LUT | 2 | scalar `ufma64`, vector `vfp64` |

(in-core hierarchical areas, 2e31 `out/ppa_base/57f8419/summary.txt`.)

### The blocker was misdiagnosed

2e31 recorded that "scalar/vector FMA sharing is blocked by the
legacy-exact NaN layer in `aq_rvv_scalar_fma`".  That is **wrong**.  An
ablation of the scalar unit (module-isolated, deterministic recipe,
17,652 LUT with both cores) shows:

| variant | LUT |
|---------|---:|
| both cores, legacy-exact NaN layer | 17,652 |
| both cores, NaN layer removed | 17,206 |
| => cost of the NaN layer | **446** |
| the unit's own logic (no cores) | ~195 |

The NaN layer is layer 4, it is 446 LUT, and it stays per domain.  It
was never the reason sharing could not happen; the real reasons are the
control-protocol differences and the area/throughput numbers below.

### The measurement

Only FP64 is a candidate: the vector engine evaluates **2 FP32 elements
per beat** with two FP32 cores, so sharing the scalar's `ufma32` with
the vector would halve the vector FP32 rate; FP16 exists only in the
vector engine.

Two structures were built from the real RTL modules and synthesised
with the same recipe (`hierarchy -check; flatten; synth_gowin -noalu;
stat`):

* `proto_dup` - today's structure: the real `aq_rvv_scalar_fma` (own
  `ufma32` **and** `ufma64`) plus the vector engine's own FP64 core;
* `proto_shared` - the split candidate: the real scalar unit with its
  FP64 core removed (generated by `make_nocore.py`, nothing else
  changed) plus **one** shared core and a **registered** grant (a real
  arbitration would be a flop output, so the owner mux is one mux level
  in front of the core).

```
proto_dup     LUT= 18765 DFF=  409 mux=11769 | scalar wb flop-D= 67975 ps | vector result net=107084 ps
proto_shared  LUT= 14226 DFF=  538 mux= 7577 | scalar wb flop-D= 69056 ps | vector result net=103213 ps
shared - duplicated: LUT= -4539 DFF= +129 mux=-4192 | scalar path +1081 ps (+1.6%) | vector path -3871 ps
```

* area: **-4,539 LUT (-24.2%)** in the prototype, for 129 arbitration
  flops;
* scalar critical path (capture flop -> core -> legacy NaN layer ->
  writeback flop): **+1,081 ps (+1.6%)**, the owner mux;
* vector result path: -3,871 ps.

Scaled to the core: one in-core FP64 core instance is 9,862 LUT and the
prototype removes 4,539 LUT net for a comparable pair, i.e. about a
third of one instance, so on the 330,761-LUT 2e31 core the saving is
**~3.5k LUT, about 1.1% of the core**.

### Verdict: deferred

On the criterion that was set for it - synthesis area and scalar
critical path - the split is a marginal trade: ~1.1% of the core area
for a scalar path that grows 1.6% (and only matters if the scalar FP
path is the core's critical path at all), in exchange for a cross-domain
grant/stall protocol that does not exist today (the scalar unit is
single-outstanding with its own capture/kill/flush FSM, the vector
engine is beat-queued with a 2-beat FP32 pipeline; a shared core needs
the vector engine to stall its FP pipeline while the scalar owns the
core, and the scalar to wait for the vector lane to drain) plus FP64
throughput contention between the two domains.

A ~1% area gain does not pay for a new cross-domain stall protocol in
the scalar pipeline, so the sharing stays deferred.  If a later step
needs the area, FP64 with a registered grant is the only candidate that
does not cost throughput.

### Tooling: a mux-aware timing proxy

The PPA timing proxy ignores the wide-mux cells (`MUX2_LUT5..LUT8`)
that `synth_gowin -noalu` emits, so a path that runs through a wide
mux - the shared FPR/VRF read mux of 2e29, an owner mux in front of a
shared datapath - is invisible to it.  `core_ppa_report.py` now has an
optional `--mux-proxy` mode that includes those arcs and reports a
second timing figure (`TIMING_MUX ...`); the default output is unchanged,
so the numbers stay comparable with the 2e26 reference.  On the committed
2e30 and 2e31 flat netlists the mux-aware proxy reports the same worst
path as the default proxy (`369,298 ps` and `374,470 ps` respectively):
the wide-mux arcs are not on the scalar FMA or other critical paths of
these revisions, but the mode makes a wide-mux path visible if one ever
becomes critical.

### Tooling fix: the full-core RVV smoke needs the vector unit explicitly

`run_core_smoke.sh` builds the R2/R3 real-core RVV programs, but it did
not pass any RVV configuration to the build, so it used the source
default of `RVV_MISA_VECTOR` - which is **0** since 2e22 (the released
configuration).  With the vector unit off, the programs' `vset` is
illegal and the smoke stopped with

```
%Fatal: tb.v:2479: Assertion failed in tb: RVV smoke missed immediate vset Dirty retirement
```

i.e. the smoke gate has been red since 2e22 and the 2e23..2e32 steps
reported their R2/R3 results from a separately built full-core binary
instead of from this script.  The script now passes
`-DRVV_MISA_VECTOR=1` (overridable with `RVV_DEFS=...`) so it tests the
configuration it is meant to test.  **The source default is unchanged**
(`RVV_MEM_VIA_LSU=1`, `RVV_MISA_VECTOR=0`, `RVV_SCALAR_FP_UFMA=0`,
`RVV_VECTOR_FP_UFMA=0`): only the smoke build turns the vector unit on.

### Full-core PPA on the committed 2e30/2e31 revisions

The PPA runs use the committed revisions, not the working tree:
`FLOW=both RVV_MEM_VIA_LSU=1 RVV_MISA_VECTOR=1 RVV_SCALAR_FP_UFMA=1
RVV_VECTOR_FP_UFMA=1 ./run_core_ppa.sh 2b14683 57f8419`
(`2b14683` = 2e30, `57f8419` = 2e31).  The two flows are never mixed: the
flat flow (flatten in coarse) is the primary total and the source of the
timing JSON, the hierarchical flow (`-noflatten`) is the per-module area
table.

| revision | step | flow | LUT | DFF | cells | worst proxy path | endpoint |
|----------|------|------|----:|----:|------:|-----------------:|----------|
| `350d033` | pre-2e26 reference | flat | 196,773 | 37,179 | 237,786 | 479,756 ps | `eng.fp_flags_acc` |
| `350d033` | | hier | 287,038 | 40,460 | 330,090 | | |
| `2b14683` | 2e30 | flat | 217,426 | 38,382 | 260,154 | 369,298 ps | `aq_rvv_scalar_fma.wb_data_r` |
| `2b14683` | | hier | 349,416 | 42,025 | 394,133 | | |
| `57f8419` | 2e31 | flat | 217,030 | 38,441 | 259,595 | 374,470 ps | `aq_rvv_scalar_fma.wb_data_r` |
| `57f8419` | | hier | 330,761 | 42,025 | 375,415 | | |

The flat flow of 2e30 is 20,653 LUT (+10.5%) over the pre-2e26
reference: that is the price of the whole RVV unification work
(2e26..2e30), not of 2e31.  **2e31 itself is a net area reduction**:
-18,655 hierarchical LUT (-5.3%) at unchanged DFF count, and the whole
saving is inside `aq_rvv_math_engine` (138,768 -> 120,109 LUT).

**The two flows do not agree on the size of the 2e31 saving, and the
difference is reported here rather than hidden:**

| flow | 2e30 | 2e31 | delta |
|------|-----:|-----:|------:|
| hier (`-noflatten`) | 349,416 LUT | 330,761 LUT | **-18,655 LUT (-5.3%)** |
| flat (flatten in coarse) | 217,426 LUT | 217,030 LUT | **-396 LUT (-0.2%)** |

The reason is the one the flow documentation already states: in the
hierarchical flow each module is synthesised on its own, so the
duplicated comparator/converter logic is counted as it is written, while
in the flat flow the parent constants propagate into the (now merged)
children and ABC removes most of that duplication by itself.  The
hierarchical number is therefore the *duplication* that was removed from
the source, and the flat number is the *net* effect on the mapped
netlist.  Both are reported; they are never mixed into one claim.

### The timing proxy: the scalar path, and the mask -> FP-flags path

Per-endpoint arrival of the paths this study cares about (same proxy
model, `ppa_paths.py` on the flat JSON):

| endpoint | `350d033` (reference) | `2b14683` (2e30) | `57f8419` (2e31) |
|----------|----------------------:|------------------:|------------------:|
| `scalar_fma.wb_data_r` (scalar FP writeback) | 374,747 ps | 369,298 ps | 374,470 ps |
| `scalar_fma.wb_fflags_r` | 365,123 ps | 358,641 ps | 363,942 ps |
| `eng.fp_flags_acc` (mask -> FP flags) | 479,756 ps | 315,263 ps | 318,431 ps |
| `shared_mdu.u_div.remainder` | 167,492 ps | 170,959 ps | 167,473 ps |
| `shared_mdu.u_div.quotient` | 156,006 ps | 159,514 ps | 157,135 ps |
| unified FPR array, write side | 47,427/47,709 ps (old `vid_gpr_reg_fp`) | 48,825/49,107 ps | 49,864/50,146 ps |

* the **scalar critical path**: 2e30 made it 1.5% shorter, 2e31 gave
  1.4% of that back (+5,172 ps, 253 -> 255 LUT levels).  The end point is
  374,470 ps against the pre-2e26 reference's 374,747 ps, so **there is
  no net scalar regression against the pre-2e26 baseline**, but 2e31 is
  1.4% slower than 2e30 on this path and that is stated rather than
  rounded away.  The path structure is unchanged: the same
  `aq_rvv_scalar_fma.s0_r` launch flop, the scalar capture -> FMA core
  -> legacy NaN layer -> writeback chain;
* the **mask -> FP-flags long path is shortened, not eliminated**: it
  still starts at the same `ste.mask_buf` launch flop and is still 254
  LUT levels deep, but it is 318,431 ps against the reference's
  479,756 ps (-33.6%) and it is no longer the worst path in the core;
* the shared MDU divider is back at the reference level
  (167,473 ps vs 167,492 ps) after 2e30's +2.1%;
* the **shared FPR/VRF read mux of 2e29 is not a critical path**: no
  `unified_rf` endpoint is anywhere near the top of the arrival list.
  The worst `unified_rf` endpoint is the FPR array's own write-side
  arrival (49,864/50,146 ps), reached from the `pend_vstart` flop
  through 40 hops; on the pre-2e29 reference the same path into the old
  `vid_gpr_reg_fp` array was 47,427/47,709 ps, so the unified array
  moved **+2.4 ns** on its write path.  That path is 3.7x shorter than
  the scalar FMA critical path and it is the register file's write
  side, not the read mux, so the shared FPR/VRF read mux did not
  lengthen the scalar pipeline;
* the **shared INT2FP/FP2INT converters of 2e31 create no new long
  path**: no `int2fp`, `fp2int` or `f2i` endpoint appears in the arrival
  list at all (their outputs are consumed behind a register).

### The cyclic SCC: a pre-existing property, with the root cause

The timing proxy reports combinational SCCs and cuts them.  The
numbers are:

| revision | SCCs | nodes |
|----------|-----:|------:|
| `350d033` (pre-2e26 reference) | 8 | 3 each (24 total) |
| `2b14683` (2e30) | 1 | 7,477 |
| `57f8419` (2e31) | 1 | 7,342 |

**The SCC is not eliminated by this work and is not new.**  It is a
property of the 2e29 unified register file, verified in the RTL:

* `aq_rvv_unified_rf.v` computes the FPR read data as
  `fpr_eff_flat = fpr_we ? fpr_din_flat : fpr_q`, and
  `fpr_din_flat = scalar_hit ? fpr_wb_data : bank_wr_dat` where
  `bank_wr_dat` is the **vector** write port (`vec_wr_data`).  The
  vector read port (`rd_fpr_data0..3` -> `vec_rd_data`) reads the same
  `fpr_eff_flat`, so the vector write-through is fed back into the
  vector read port;
* `aq_rvv_op_collector.v` forwards the operands as
  `op_a/op_b/op_c = *_m ? wb_data : *_raw`, and the engine's
  `write_data`/`rf_wr_data` is combinational, so the engine output
  closes the loop back into its own operand path.

The loop is functionally dormant: the engine descriptors hardcode
`is_fp = 1'b0`, so the vector port never reads an FPR row, and the
scalar path (`fpr_wb_data`) is a flop-driven input.  It is nevertheless
a real combinational cycle in the netlist, so synthesis has to break
it, and the 7,477 nodes on the cycle are untimed by the proxy (their
arrival is cut to 0).  The 7,477 nodes are 5,343 in the engine, 2,042 in
the shared product kernel, 50 in `u_mdu`, 33 in `unified_rf` and 8 in
`x_aq_core`; **no `aq_rvv_scalar_fma` cell is on the cycle**.

The candidate fix (not applied here, because it changes RTL and this
step is a measurement step) is to bypass `fpr_eff_flat` on the vector
read port when `scalar_hit` is asserted, i.e. to feed the vector port
from `fpr_q` only and keep the same-cycle scalar write-through on the
scalar port alone.

### Linux user-program coverage: scalar FP, glibc and musl

The Linux bring-up now runs three user programs in addition to the
freestanding RVV suite, so the core is exercised by real C-library code
(`smart_run/logical/linux/`):

* `vtests/fptest_scalar.c` - freestanding (`-nostdlib`, raw syscalls)
  scalar FP test: FP64/FP32 `fmadd`/`fmsub`/`fnmadd`/`fnmsub`,
  `fdiv`/`fsqrt` (exact and inexact), the `fcvt.*` conversions,
  `fmin`/`fmax`, `fsgnj*`, `feq`/`flt`/`fle`, the five rounding modes
  through `frm`, sticky `fflags` (NX/UF/OF/DZ/NV), and a live FPR
  accumulator carried across a `sched_yield`.  Built `-march=rv64gc`
  (never `rv64gcv`) so it contains no vector instruction and also runs
  on the scalar image where `misa.V` is 0; `build_fplibs.sh` re-checks
  the disassembly for `v*` mnemonics before accepting the binary.
* `vtests/libc_prog.c` - one static C-library program, built twice:
  against glibc (`/bin/glibc_prog`) and against musl (`/bin/musl_prog`,
  `-DUSE_MUSL`), so two independent `printf`/`strtod`/libm
  implementations are exercised against the same expectations.  It
  covers `printf_fp` (`%f`,
  `%.17g`, `%e`), `strtod`/`strtof`/`strtol`/`strtoul`,
  `memcpy`/`memset`/`memmove`/`strlen`, `qsort` on ints and doubles,
  `malloc`/`realloc`/`calloc`/`free`, libm (`sqrt`, `pow`, `exp`,
  `sin`, `cos`, `log`, `fmod`) and `stdio` file I/O with a `tmpfile()`
  fallback.  Bit-exact expected values are pinned in the source.

`build_fplibs.sh` builds them into the initramfs (`build_all.sh` ->
`rootfs/bin`, `build_v.sh` -> `rootfs_v/bin`); `init` runs `fptest_scalar`
then the glibc/musl programs, while `init_v` runs `fptest_scalar`,
`rvvtests`, then the same glibc/musl block.  Both report `FP_SCALAR_RC=`,
`GCLIBC_RC=`, `MUSL_RC=` and `C906_FP_ALL_OK`/`C906_FP_ALL_FAIL`.  All
three were smoke-tested out of tree under `qemu-riscv64` before RTL use
(`FP_SCALAR_OK`, `GCLIBC_OK`, `MUSL_OK`, exit 0).

### Linux RVV suite expansion (five tests after `crosspage`)

The V-enabled `rvvtests` binary now carries five additional tests inside
the same `RVV_TESTS_ALL_OK` gate:

* `fpcov` (`FPCOV_OK`): scalar FP32/FP64 FMA, exact/inexact DIV/SQRT,
  `fcvt.s.d`/`fcvt.d.s`/`fcvt.*.w.wu.l`/`fcvt.d.w.wu.l` conversions
  (exact, inexact, overflow, underflow, out-of-range NV), all five `frm`
  rounding modes and sticky `fflags`;
* `fpvec` (`FPVEC_OK`): eight pairs of interleaved scalar and vector FP
  ops (`add.d`/`mul.d`/`fmadd.d` against `vfmacc.vv`/`vfadd.vv`/
  `vfwadd.vv`/`vfwcvt.f.f.v`) checking both result sides;
* `fpcsr` (`FPCSR_OK`): `fflags`/`frm`/`vcsr`/`vxsat` context save and
  restore across a thread switch and an async signal `rt_sigreturn`;
* `fpreempt` (`FPREEMPT_OK`): timer preemption during a live FP64
  ordered reduction (`vfredosum.vs`) loop and a widening FP add /
  conversion (`vfwadd.vv` + `vfwcvt.f.f.v`) loop, with an exact
  accumulator check;
* `fpautovec` (`FPAUTOVEC_OK`): GCC autovectorized FP64 8x8 matmul,
  8-tap FIR, FP reduction and `i32`<->`f32` conversion loops checked
  against `no-tree-vectorize` scalar references.

A second freestanding binary, `vtests/llvmautovec.c`, is built by
`clang-19` with `-mllvm -riscv-v-register-bit-width-lmul=1` and
autovectorized by LLVM: FP64 8x8 matmul, 8-tap FIR, FP reduction and
`i32`<->`f32` conversions checked against `optnone` scalar references.
LMUL is capped at 1 so clang emits only the m1 whole-register loads/stores
the core implements; its 130 vector instructions pass the same
`check_vtest_isa.py` audit against the 376 allowed spellings and include
`vfmacc.vf`, `vfmacc.vv`, `vfmul.vf`, `vfwcvt.f.x.v`, `vfcvt.f.x.v`,
`vfcvt.rtz.x.f.v` and `vfredosum.vs`.  Markers: `LLVMAUTOVEC_START`,
`LLVMAUTOVEC_OK`/`LLVMAUTOVEC_FAIL CODE=<n>`, `LLVMAUTOVEC_RC=` and
`LLVM_TESTS_PASS`/`LLVM_TESTS_FAIL`.

The final `rvvtests` binary emits 647 vector instructions over 376
spellings allowed by the ISA artifacts.  Before the decoder fix below, RTL runs reached
`FPCOV_OK`/`FPVEC_OK`/`FPCSR_OK`/`FPREEMPT_OK` and then stalled in
`vec_matmul8` (the first `fpautovec` matmul loop).  With the decoder
fixed, `vec_matmul8` passes but `fpreempt` loop B fails (rc=14); the
second RTL fix below removes the spurious LSU completion behind it.

### The RTL result: compressed c.fld destination decode fixed

Both the scalar glibc run (`check_qsort`) and the V-enabled `rvvtests`
run (`vec_matmul8`) initially stopped retiring inside a loop that executes
compressed `c.fld fa5`.  The retired-PC ring had been printed in slot
order, and `ev_pc` is `pcgen_ifpc` (fetch PC), so an earlier note blamed
the wrong path.  With the ring rotated as `(ret_pc_idx + k) & 63`
(`k=0` oldest, `k=63` newest, `HANG_DETECTED ... ring_wr=ret_pc_idx`) and
with the `HANG_WBT`/`HANG_WBT2` probes, the evidence is:

* scalar `glibc_prog`: stall PCs `0x10d3a..0x10d52` in `check_qsort`'s
  double sortedness loop; newest retired `0x10d4c`; compressed
  `c.fld fa5,0(a5)` at `0x10d4a` (encoding `0x239c`, `rd'=7` -> `f15`)
  has raw `inst[11:7]=7`.  FP WBT entry 7 is stuck with `wb=0`, `cnt=1`,
  `inst_type=VLSU`, and `split_fp` holds a VLSU-type `dst=7` instruction
  blocked by WAW.
* V-enabled `rvvtests`: newest retired `0x10eec` in `vec_matmul8`; the
  loop's compressed `c.fld fa5,8(a1)` at `0x10ee8` (encoding `0x259c`,
  `rd'=7` -> `f15`) has raw `inst[11:7]=11`.  FP WBT entry 11 is stuck
  with `wb=0`, `cnt=0`, `inst_type=VLSU`, while the write-back goes to
  entry 15; EV509 creates `dst=11/type=1`.

Root cause: `aq_idu_id_decd.v` drove the shared destination slot as
`assign x_decd_dstv_reg[4:0] = x_inst[11:7];`.  That equals the
architectural destination for 32-bit scalar FP and vector instructions,
but for 16-bit compressed FP loads `inst[11:7]` contains `rs1'`/immediate
bits instead of `rd'`.  The FP/FLSU WBT create and lookup therefore used
entry 7/11, while the actual write-back used the decoded `f15` and
cleared entry 15.  A later iteration of the loop hit the stale busy entry
(WAW; in the scalar case `cnt=1` disables the VLSU/VLSU exemption),
blocking `split_fp` and stopping dispatch/retirement.  The pending timer
interrupt could not unwedge the stalled pipeline.  This decoder bug
explains both hangs; it is unrelated to the allocator, memcpy, or the LSU
read path.

Fix in `aq_idu_id_decd.v`:

```
assign x_decd_dstv_reg[4:0] = decd_inst_vec ? x_inst[11:7] : x_decd_dstf_reg[4:0];
```

The vector destination stays raw `inst[11:7]`; all scalar FP/FLSU
consumers of the shared dispatch slot now see the architectural FPR
decoded by the existing `x_decd_dstf_reg` logic.  `tb_aq_idu_id_decd.v`
adds `c.fld` (`0x239c` -> 15, not 7) and `c.fldsp` (`0x2702` -> 14)
destination checks.  The detailed probe log and corrected ring semantics
are documented in `smart_run/logical/linux/README.md`.

### The RTL result: spurious completion at the vector request-buffer pop

After the `c.fld` decoder fix, the V-enabled `rvvtests` run passed
`FPCOV_OK`/`FPVEC_OK`/`FPCSR_OK` and failed `fpreempt` loop B with rc=14
(`FPREEMPT_FAIL`, `TEST_FAIL_CODE=0x0000000e`).  The failure was a
spurious LSU completion pulse in the vector request-buffer pop cycle.

In loop B the vector `vse64` walk had completed; in the cycle where its
request buffer entry was valid and popped (`agbuf=1`, `pop=1`, `agiv=1`,
`agdp=1`, `vsbusy=0`, `vsdone=1`), the AG pipe still presented the
buffered vector function word (`ag_pipe_func` muxes on
`ag_req_buffer_vld`) while `ag_pipe_vls=0`, so `normal_cmplt_inst` looked
like a scalar completion and raised `ag_pipe_cmplt_req`/
`ag_pipe_cmplt_normal`/`ag_pipe_cmplt_dp` (cycle 2654 in the directed
trace).  Those pulses were credited to the next, not-yet-issued `fld` at
`0x268`; EX2 latched PC `0x26c` and the timer interrupt retired at EPC
`0x26c` while the `fld` had not executed.  The eight-iteration
accumulator was `0x403d4000` instead of `0x403f8000`.  A normal `dr_2`
trace showed the same pop-cycle completion pulses without an interrupt.

Fix in `aq_lsu_ag.v` (FVLS bit `ag_req_buffer_func[11]` marks a vector
buffer entry; scalar FP carries bit 10, integer neither):

```
wire ag_vec_buffer_hold = ag_req_buffer_vld && ag_req_buffer_func[11];
assign ag_pipe_cmplt_req = ag_pipe_inst_vld && !ag_stall && !vsplit_no_inst
                           && !ag_req_buffer_expt_ff
                           && (normal_cmplt_inst && !ag_vec_buffer_hold
                               || ag_pipe_expt_vld);
assign ag_pipe_cmplt_normal = ... && normal_cmplt_inst && !ag_vec_buffer_hold;
assign ag_pipe_cmplt_dp = ag_pipe_dp_sel && !vsplit_no_inst
                          && !ag_req_buffer_expt_ff && !ag_vec_buffer_hold
                          && (!ag_pipe_vls || ag_pipe_vls_cmplt_dp);
```

The exception path stays live through `ag_pipe_expt_vld`; the vector
instruction's own handover completes on the cycle before the buffer
entry becomes valid (`ag_pipe_vls_cmplt`); scalar replay entries have
`func[11]=0` and are unaffected.

Fixed-RTL evidence: the pop cycle now has `agcpl=0 agcpln=0` and the real
`fld` at `0x268` issues and completes in the following cycle with the
trap retiring at `pc=0268 npc=026c` and `acc=0x403f8000`; a directed
timer-offset sweep `d0=1430..1470` (`N=8`, `DRE=50000`) passes all 41
points for both the full and minimal handlers; multi-tick sweeps
(`DRE=2000..5000`, `N=8`/`N=64`) pass with exact accumulator and tick
counts; the 18-case R2B table plus `bdly_v` is bit-exact (`dr_2` `0010`,
`r2` `... 0012` + `RVV_R2b_PASS`); all 45 A3 QEMU+RTL differential modes
(including `a3fpwloop`/`a3fpwirq`/`a3fpwctx`) pass.

### Final RTL result

Both final images were rebuilt with the fix and booted on the final RTL:

* scalar default `sw1m0u0v0` model with the rebuilt `work_v5` image
  (405,705 words, image md5 `c1a460058bee5aef646487cffdf0f696`, model md5
  `7d3d7f37a88aa0f86b0f780ef6354784`): `FP_SCALAR_RC=0`, `GCLIBC_RC=0`,
  `MUSL_RC=0`, `C906_FP_ALL_OK`, `C906_LINUX_READY`, `C906_SHELL_OK`,
  `LINUX_SHELL_PASS`, `SIM_LINUX: PASS at cyc=34996049`;
* V-enabled `sw1m1u1v1` model with the rebuilt `work_v5v_ll` image
  (408,779 words, image md5 `f31e1f45f8c388475befc0735e40f4ec`, model md5
  `5cf4246bb49966813b52d0d661cd9b1e`): `FP_SCALAR_RC=0`,
  `RVV_TESTS_RC=0`/`RVV_TESTS_PASS` (all thirteen test groups; every
  expected marker emitted: `PROC32_OK`, `THREAD32_OK`, `VFMUL_OK`,
  `TIMER_OK`, `INTMIX_OK`, `AUTOVEC_OK`, `SIGFRAME_OK`, `FORKEXEC_OK`,
  `CROSSPAGE_OK`, `FPCOV_OK`, `FPVEC_OK`, `FPCSR_OK`, `FPREEMPT_OK`,
  `FPAUTOVEC_OK`, including `vec_matmul8`), `LLVMAUTOVEC_OK`,
  `LLVMAUTOVEC_RC=0`, `LLVM_TESTS_PASS`, `GCLIBC_RC=0`, `MUSL_RC=0`,
  `C906_FP_ALL_OK`, `C906_LINUX_READY`, `C906_SHELL_OK`,
  `LINUX_SHELL_PASS`, `SIM_LINUX: PASS at cyc=42694777`.

### 2e33 verification summary

* Unit regression: 91 passed / 0 failed / 0 skipped, including the six
  `gen_rvv_* --check` gates and the new decoder compressed-load checks.
* ISA artifacts regenerated with `RVV_LLVM_MC=llvm-mc-19`: all six
  `gen_rvv_* --check` gates pass and the committed tables are unchanged.
  `gen_rvv_legal.py` and `gen_rvv_mem.py` now drop the leading `.text`
  section directive that llvm-mc-19 prints before disassembled
  instructions (it is not one of the swept encodings), so the sweep
  alignment check accepts both llvm-mc builds.
* Core lint: PASS, 0 errors, 204 warnings, none above baseline.
* Directed differential: all 45 A3 QEMU+RTL modes pass, including the new
  `a3fpwloop`/`a3fpwirq`/`a3fpwctx` loop-B rows (pinned in
  `qemu/a3_ref_pins.txt`); the 18-case R2B table reproduces its pins and
  `bdly_v` is `000f`; directed timer-offset and multi-tick loop-B probes
  pass with the exact accumulator (details above).
* Full-core smoke: `RVV_R2_PASS` and `RVV_R3_PASS` via
  `run_core_smoke.sh` (which builds with `-DRVV_MISA_VECTOR=1`; source
  defaults remain `RVV_MEM_VIA_LSU=1`, `RVV_MISA_VECTOR=0`,
  `RVV_SCALAR_FP_UFMA=0`, `RVV_VECTOR_FP_UFMA=0`).
* Linux RTL: both the scalar-default and V-enabled full boots pass the
  scalar-FP, glibc, musl, RVV and LLVM-autovectorized suites and reach
  the shell.  The 2e33 V image was prevalidated under `qemu-system-riscv64`
  through `LLVMAUTOVEC_OK`/`LLVM_TESTS_PASS`, `GCLIBC_OK`, `MUSL_OK` and
  `C906_FP_ALL_OK`.
* PPA: the committed 2e30 vs 2e31 full-core numbers above come from the
  required `FLOW=both RVV_MEM_VIA_LSU=1 RVV_MISA_VECTOR=1
  RVV_SCALAR_FP_UFMA=1 RVV_VECTOR_FP_UFMA=1 ./run_core_ppa.sh 2b14683
  57f8419` run.  The 2e33 RTL fixes (decoder destination select and AG
  completion gating) add no arithmetic or shared datapath and make no
  area/throughput claim beyond fixing the deadlock and the preemption
  failure.

## RVV combinational-loop elimination, illegal-FPR-row semantics, and AXI store-error delivery (2e34)

This step removes the two RVV combinational loops reported by Verilator
(UNOPTFLAT) and by the yosys PPA flow (cyclic SCCs) at the RTL level, splits
the FPR read-port semantics so no vector path can recreate them, and closes
the long-standing AXI store-response-error XFAIL.  No timing constraints or
false paths are used; the feedback itself is gone from the netlist.

### Combinational-loop elimination

Two loops existed:

* `aq_rvv_math_engine.eng.wb_data`: the collector's operand-output
  forwarding muxes fed `op_a/b/c` combinationally from `wb_data`, while the
  engine wrote back lane results whose operands came from those same
  outputs.  Analysis showed the muxes were dynamically dead on every legal
  schedule: a normal writeback always carries the consuming slot's own tag
  (`wb_tag = col_op_tag` on pop), so the "different tag" forward path could
  never forward meaningful data, and special (walker/stateful) writebacks
  use `sp_wr_data` with disjoint opcodes.  The muxes are removed; operand
  outputs are the registered collector storage only.  The clocked-capture
  forwarding (operands not yet collected when the writeback arrives) is
  unchanged and remains the correct and only forwarding mechanism.  A
  `$fatal` tripwire in the engine asserts that a special-op writeback never
  coincides with collector consumption, keeping the proof honest if
  scheduling ever changes.
* `aq_rvv_beat_seq.bs_v0_rbank`: the v0 shadow read-bank decode lived inside
  the large sequential-state `always@(*)` block and fed back through the
  beat FSM.  `v0_rbank` is now a continuous assignment independent of that
  block.

Verification: `verilator --lint-only` **without** `-Wno-UNOPTFLAT` reports
neither loop any more; the only remaining UNOPTFLAT warnings are the
pre-existing upstream `aq_idu_id_decd`/`btb_pcgen_tar_pc`/PLIC logic, which
are out of scope and unchanged.

### FPR read-port semantics split (unified RF)

`aq_rvv_unified_rf` now implements the split contract:

| port | semantics |
|------|-----------|
| scalar FPR reads (3 dispatch ports + `vec_fprd`) | legacy same-cycle write-through, unchanged |
| vector RF access of FPR rows (rows 0..7) | committed `fpr_q` only, never the write-through bypass |
| vector VRF reads (rows >= 8) | existing per-bank reads, unchanged |
| vector RAW forwarding | the collector's clocked capture, unchanged |

Vector writes to FPR rows are architecturally illegal (no operand
descriptor can name them: the engine hardwires the FPR-opcode bit to 0 and
every RF map marks rows 0..7 non-vector); they are now **dropped** rather
than aliased into the FPR.  `ASSERT_EN`-parameterised, per-bank-enable
qualified `$fatal` assertions fire on any illegal vector access of an FPR
row; the unit bench probes the documented committed-read/dropped-write
behavior on an `ASSERT_EN=0` instance.  The assertions sit under
`` `ifndef SYNTHESIS`` and the PPA export already strips `$fatal`, so they
are synthesis-safe.

The per-register clock-gating regression is fixed at the same time: each
FPR again has its own `gated_clk_cell` with the per-register write enable
as `local_en` (mandatory because the RTL gated cell is a transparent
latch), and each register is a generate-local `q` to avoid multidriven
nets.

### AXI store/AMO access faults (XFAIL closed)

`pad_biu_bresp` was generated by `axi2ahb.v` but never consumed, so store
SLVERR/DECERR responses raised no exception.  Now:

* `aq_biu_write_channel` keeps the full AW address of every outstanding
  write in a 16-entry array indexed by write-table slot (the slot travels
  in awid/bid[3:0]).  When a B response with `bresp[1]` (SLVERR/DECERR)
  returns for a still-valid entry, a one-cycle `wrt_err_vld` pulse carries
  the faulting address upward.  The capture is set at the B-acceptance
  edge — which `write_channel_clk_en` always ticks — so no clock-gating
  corner can lose it; BID sanity assertions guard the slot indexing.
* The pulse is plumbed `aq_biu_top` -> `openC906` -> `aq_top` -> `aq_core`
  -> `aq_lsu_top` into `aq_lsu_dc`, which merges store errors into the
  existing asynchronous exception mailbox: imprecise store/AMO access
  fault, mcause 7, mtval = write address.  A coincident load error wins,
  matching the retire cause priority; vector stores share the same
  imprecise path (no vstart semantics exist for asynchronous errors).
* `aq_rtu_retire`'s async-ack gate is corrected: it no longer acks — and
  thereby silently drops — a mailbox error when an interrupt or a pending
  debug breakpoint outranks the async exception in the taken-trap mux.
  This pre-existing hole affected the load error path as well.

Test rows `m6axist`/`m6axivst` re-pin from the `bad0` no-trap sentinel to
real imprecise-trap signatures and are normal PASS, not XFAIL.  Because
the trap is imprecise, their handlers resume at a fixed continuation
(`_m4_handler_cont`) instead of `mepc+skip`.  Observed on
`vtb_sw1m1u1v1_23d75441`:

* `m6axist  = 0007 0000 0068 0000 0000 1f02 0000 0000 | dst2010=c0 00 00 00`
* `m6axivst = 0007 0000 00a0 0000 0000 1f02 0000 0000 | dst2010=c0 00 00 00`

(cause 7, mtval `0x1f020000`, mepc = imprecise retiring pc).  Control rows
`m6axild`/`m6axivld` keep their exact old pins (`0005`/`0060`,
`0005`/`0090`), and the interrupt rows `m6irqmid`/`m6irqstore`/`m6irqmask`
keep theirs including under `+RVV_AXI_RAND`.  `r2b_caseset.md` and
`r2b_beat_delivery.md` are updated.

### 2e34 verification summary

* Unit regression: 91 passed / 0 failed / 0 skipped, with the collector
  bench rewritten to the no-combinational-forwarding contract (clocked
  capture persists after writeback withdrawal) and the unified-RF bench
  covering committed-read/dropped-write on the ASSERT_EN=0 instance.
* Verilator lint without `-Wno-UNOPTFLAT`: both RVV loops gone; only
  pre-existing upstream UNOPTFLAT logic remains.  `run_core_lint.sh`:
  PASS, 0 errors, 204 warnings, none above baseline.
* Full-core smoke: `RVV_R2_PASS` and `RVV_R3_PASS` on the final RTL.
* Directed differential on `vtb_sw1m1u1v1_23d75441`: A3 45/45, A4 7/7,
  A5 23/23 QEMU+RTL modes — every pin unchanged.
* Source defaults remain `RVV_MEM_VIA_LSU=1`, `RVV_MISA_VECTOR=0`,
  `RVV_SCALAR_FP_UFMA=0`, `RVV_VECTOR_FP_UFMA=0`.

## FP FMA core pipelining at the wide-adder boundary (2e35)

First pass-4 timing optimization.  On the loop-free 2e34 netlist the
yosys/Gowin proxy (pre-placement, ABC LUT4) measured the worst
combinational path at 419076ps / 284 LUT4s, dominated by the FP FMA
column: the isolated FP64 core alone is 294 LUTs deep (align 18 + add 45 +
normalize 90 + pack 33 + special/far/mux logic), and every FP FMA beat ran
operand gating -> widen-prep -> the full column -> same-cycle writeback
and flag accumulation in one cycle.

Cut selection was empirical: probe wrappers around each candidate half
showed that cutting after the wide adder leaves balanced stages of 66 and
118 LUTs, both well under the next-deepest core logic (the idu integer
path at ~239ns proxy).  The cut lands inside `aq_rvv_fma_wide` at the
wide-adder output; `aq_rvv_fp_fma_top` carries the control the post-cut
logic needs across the same boundary.  There is no valid bit -- the core
has fixed latency 1 and every owner accounts for it:

* Vector FMA beats: operands enter the column in FP_EVAL1/FP_EVAL2; the
  new FP_WB1/FP_WB2 states are the consume points where the pop and the
  exactly-once-per-beat flag accumulation happen.  e16 keeps its two-pass
  structure with `fp_pair2` spanning EVAL2+WB2.
* FP reductions: the zero-latency combinational callback became
  fixed-latency-1.  The stateful engine issues in ST_RED_ELEM and consumes
  in the new ST_RED_WAIT; the math engine registers the request fields so
  the operand muxes, wide-prep and result selects stay aligned.  beat_ack
  fires exactly once per beat regardless of element activity.  Integer
  reductions are unchanged.
* Scalar uFMA: ST_PIPE1 sits between the kernel response and writeback;
  kill semantics are preserved.

Cost: +1 cycle per FP FMA beat, per FP reduction element, per scalar uFMA
operation -- throughput latency only, no semantic change.  fpcomb (min/
max/cmp/rec7/rsqrt7/class), fpdivsqrt and fpcvt are iterative with their
own registered results and are untouched.  Dead flag logic (`fp_fl_beat`,
`fp_fl01_r`) was removed; new tripwires cover pop-state legality,
reduction/FMA exclusivity, back-to-back reduction requests and collector
operand lifetime in the WB states.

### 2e35 verification summary

* Unit regression 91/0/0 (fma_top/fma_wide benches retimed one cycle;
  scalar_fma bench is latency-tolerant, unchanged).
* Full-core smoke `RVV_R2_PASS`/`RVV_R3_PASS`; core lint PASS (0 errors,
  204 warnings, none above baseline); unwaived-UNOPTFLAT lint still shows
  zero RVV reports.
* QEMU differentials on `vtb_sw1m1u1v1_f7528267` (ON configuration):
  A3 45/45, A4 7/7, A5 23/23 -- every pin unchanged.
* PPA on the committed 2e35 revision (same flow, same ON configuration,
  same pre-placement ABC-LUT4 proxy): worst path **419076ps/284 LUTs ->
  255280ps/174 LUTs (-39% depth), cyclic SCCs stay 0**, area cost +648
  LUT-sites (+0.3%) and +1166 flops (+3%) for the pipeline registers.

### Residual worst-path structure after 2e35

The FP-column depth is gone; what remains is a three-way tie at the
legacy scalar core's own budget:

* ~255ns: the FP-column INPUT path (collector operand registers ->
  engine operand muxing/widen-prep/negate -> FMA stage-1 boundary
  registers).  Registering the column inputs instead would cut this to
  ~150ns but costs another cycle of FMA latency and only helps if the
  next class is fixed too.
* ~241ns: the writeback -> collector RAW-forwarding capture chain
  (operand registers -> lane ALU -> merge/mux chain -> same-cycle
  forwarding into collector capture).  Pipelining it is
  throughput-limiting by construction.
* ~235ns: the pre-existing upstream idu integer path -- the legacy core
  budget this work cannot cross.

2e35 therefore stops here: the RVV-induced timing cliff (2x deeper than
the rest of the core) is eliminated and the vector unit now sits within
~7% of the legacy scalar budget; closing the residual ~20ns means
trading FP/chain throughput for a sub-8% proxy gain, which is not
justified for this correctness-first configuration.

## FMA column input-operand registering (2e36)

User-approved continuation of pass 4.  Launch-aware attribution (the PPA
reporter's per-endpoint launch resolution was fixed for this step) split
the 2e35 residual worst path into its true components:

* 255ns/174 LUTs input path: `col.s_data -> ufma.sum_r` -- the operand
  mux chain (scalar broadcast, acc/add routing, half selects) plus the
  66-LUT FMA stage-1 compute inside one FP_EVAL1 cycle.
* 241ns FP writeback path: `ufma.sum_r -> col.s_data` -- stage-2
  normalization/pack (~118 LUTs, irreducible this cycle), width-mode
  result muxing, merge/mask muxes and the collector forwarding capture.
* 235ns pre-existing upstream idu integer path -- the legacy core budget.

The writeback chain is stage-2-depth-bound: closing it means either
another pipeline stage (+1 cycle per beat, throughput-negative) or
writeback-mux restructuring for a sub-8% proxy gain.  Neither is
justified, so 2e35+2e36 is the timing terminal state: the vector unit
sits at parity with the scalar core it ships in.

The input path, however, yielded to a zero-cost trick.  The collector
contract (`op_valid = op_has & op_done`) makes operand values invariant
from the cycle the FP sequence leaves FP_IDLE until the beat pops --
the pre-2e36 design already relied on that by consuming operands
combinationally several cycles into the sequence.  2e36 captures
`fp_pa`/`fp_pb`/`fp_addend` into registers at exactly that IDLE-departure
edge.  Everything downstream -- kernel significand packing, widening
prep, e16 pair selects, narrow half selects, reduction overlay, sign
flips -- moves behind the registers through the same wires, so the
FP_EVAL1 compute cycle now starts register-to-register.  `fp_prod_r`
was already registered at the same edge class; reduction operands are
stateful-engine registers already; the scalar uFMA instance feeds its
own core and is unaffected.  Cost: +192 flops, zero latency or
throughput change anywhere.

### 2e36 verification summary

* Unit regression 91/0/0; full-core smoke `RVV_R2_PASS`/`RVV_R3_PASS`;
  core lint PASS (0 errors, 204 warnings, none above baseline).
* QEMU differentials on `vtb_sw1m1u1v1_7936e614` (ON configuration):
  A3 45/45, A4 7/7, A5 23/23 -- every pin unchanged.
* PPA on the committed revision: worst moves off the input path entirely
  -- no `sum_r` endpoint remains in the top 40 -- and lands on the FP
  writeback chain at 275987ps/197 LUTs (the chain re-mapped deeper than
  2e35's 241ns on identical writeback logic; the per-bit normalize depth
  is data-shaped and ABC-sensitive).  The writeback chain's composition
  analysis (143-184 of 197 nodes inside the FMA normalize) is what
  exposed the serial LZC as the dominant depth, fixed in 2e37.

## Tree-structured wide LZC (2e37)

The writeback-chain decomposition showed 143-184 of its ~197 nodes inside
the FMA core's post-adder normalization, and component probing isolated
the cause exactly: the barrel align + slice/sticky is ~10 LUTs deep while
`aq_rvv_lzc_wide` -- the leading-zero count feeding the barrel -- is 134
LUTs deep for W=162.  The original implementation is a serial scan of
per-bit conditional increments: a linear-depth structure no mapper can
rebalance, and the single deepest module-level structure in the core.

2e37 replaces it with a logarithmic binary-search tree (pad to 2^CW,
then CW levels of upper-half reduction and keep/shift on the remaining
window).  Measured depth for W=162 drops 134 -> 16 LUT4s.  Pure drop-in:
same parameters, ports and semantics, so every user benefits -- the FMA
column normalize and the fpdivsqrt/int2fp/sqrt iterative paths.

Correctness evidence: yosys SAT miter proof on the W=36/CW=6 shape (no
counterexample; the search structure is width-generic) plus randomized
(20k+) and exhaustive single-hit-position simulation across all
instantiated shapes (162/8, 72/7, 36/6) and both modes, bit-identical
to the serial implementation including the all-target input.

### 2e37 verification summary

* Unit regression 91/0/0; full-core smoke `RVV_R2_PASS`/`RVV_R3_PASS`;
  core lint PASS (0 errors, 204 warnings, none above baseline).
* QEMU differentials on `vtb_sw1m1u1v1_1e18e8e9` (ON configuration):
  A3 45/45, A4 7/7, A5 23/23 -- every pin unchanged.
* PPA on the committed revision: worst path **275987ps/197 LUTs ->
  187858ps/126 LUTs**, cyclic SCCs still 0.  The writeback chain
  (`ufma.sum_r -> col.s_data`) drops entirely out of the top 200
  endpoints; the residual worst is the FMA stage-1 input path at 188ns
  against the 172ns legacy idu budget visible in the same netlist --
  the vector unit is no longer the timing owner of this core.  Area also
  improves: LUT-sites 223268 -> 221727 (below the 2e34 loop-free baseline
  of 222832 despite all added pipeline registers) since the tree LZC is
  much smaller than the serial scan it replaced.

### Pass-4 arc (2e34 baseline -> 2e37)

| revision | worst path | cyclic SCCs | notes |
|---|---|---|---|
| 2e34 (71ed0a5) | 419076ps / 284 LUTs | 0 | loop-free baseline |
| 2e35 (098452b) | 255280ps / 174 LUTs | 0 | FMA column pipelined at the wide adder |
| 2e36 (0e6a35c) | 275987ps / 197 LUTs | 0 | input operands registered at sequence entry; writeback chain exposed |
| 2e37 (631793c) | 187858ps / 126 LUTs | 0 | tree LZC; writeback chain below top-200 |

Total depth reduction 55% with exactly one added cycle per FP FMA beat /
reduction element / scalar uFMA operation (2e35); 2e36 and 2e37 are
latency-neutral retiming and logic restructuring.  The residual 188ns
input path is dominated by irreducible stage-1 align+add depth; closing
the last ~9% to the scalar budget would need another pipeline stage,
which trades throughput for a proxy gain inside the measurement noise --
pass 4 ends here.
