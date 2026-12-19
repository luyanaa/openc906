# R2b: putting the RVV 1.0 memory unit on the real LSU

Status: the whole path is built and behind one switch.  `rvv_mem_via_lsu = 1'b0`
in `aq_core` today, so a vector access is still the 0.7.1 memory unit's and every
expression reduces to the historical one term for term; turning the switch on
hands the same instruction to the LSU, whose vector side is then driven by
`aq_rvv_lsu_seq` (instruction-level) and `aq_rvv_lsu_beat` (element-level).
Nothing below is inferred: each claim names the file and line it was read out
of.

## What the two memory paths are today

| path | front end | where the data comes from |
|---|---|---|
| scalar | `idu_lsu_ex1_*` into `aq_lsu_top` | AG -> DTLB/PMP -> D-cache / store buffer -> BIU |
| RVV 1.0 (`aq_rvv_mem_unit`) | `rvv_mem_issue` from IDU | its own `mem_req/addr/wdata/wstrb` port, bound in the smoke environment to `aq_rvv_sim_mem` (`smart_run/logical/common/tr_axi_interconnect.v:805`), a private 64Kx64 array |

So a vector `vle32.v` cannot see a scalar `sw`, and a scalar `lw` cannot see a
vector `vse32.v`.  `aq_rvv_sim_mem.v` is a behavioural RAM with no MMU, no PMP and
no cache.

## The integration surface that already exists

The original C906 had an RVV 0.7.1 vector LSU, and its LSU-facing machinery is
still in the tree:

* `aq_lsu_top` carries the whole vector handshake as ports:
  `vlsu_lsu_wdata`, `vlsu_lsu_src2_reg`, `vlsu_lsu_src2_depd`,
  `vlsu_lsu_data_vld`, `vlsu_lsu_data_shift`, `vlsu_lsu_fwd_*`
  (requests from the vector side, `lsu/rtl/aq_lsu_top.v:203-215`) and
  `lsu_vlsu_data`, `lsu_vlsu_bytes_vld`, `lsu_vlsu_data_vld`,
  `lsu_vlsu_data_grant`, `lsu_vlsu_expt_vld`, `lsu_vlsu_dc_*`, `lsu_vlsu_sew`,
  `lsu_vlsu_split_last`, `lsu_vlsu_st_expt`, `lsu_vlsu_vl_update`,
  `lsu_vlsu_vl_upval` (responses to it, `lsu/rtl/aq_lsu_top.v:161-183`).
* Those responses come from the **AG**, not from a stub:
  `lsu_vlsu_data`, `lsu_vlsu_bytes_vld`, `lsu_vlsu_data_vld`,
  `lsu_vlsu_data_grant`, `lsu_vlsu_dc_create_vld` are connected at
  `lsu/rtl/aq_lsu_top.v:1469-1475`, inside the `aq_lsu_ag` instance that starts at
  `:1105`.
* The AG really does vector splitting: `vsplit_acc_cnt`, `vsplit_last`,
  `first_no_mask_cnt`, `wdata_shift_for_vlsu` at `lsu/rtl/aq_lsu_ag.v:1496-1499`,
  `:1649`, `:1659-1670`.  VL update on fault is there too
  (`ag_dc_vlsu_vl_update`, `ag_dc_vlsu_vl_upval`).
* The existing vector client is `aq_vlsu_top` (`lsu/rtl/aq_vlsu_top.v`), which is
  instantiated by the old VPU (`vdsp/rtl/aq_vpu_top.v:680`).  It is driven by a
  VPU command interface: `vpu_vlsu_ex1_lsu_inst_vld`, `vpu_group_3_xx_ex1_func`,
  `_sel`, `_srcv1`, `_srcv2`, `_srcv2_ready`, `_vreg`.

Two cautions, both verified rather than assumed:

* the interface is 0.7.1-shaped, and its size side was **removed** rather than
  left thin.  `aq_lsu_ag` hardwires the whole vector split block to constants
  (`vsplit_on = 1'b0`, `vsplit_access_size = 4'b0`, `vsplit_acc_cnt = 4'b0`,
  `vsplit_last = 1'b0`, `ag_pipe_vls = 1'b0`), so the AG has no element size, no
  element sequencer and no vector instruction at all.  `vlsu_lsu_st_sew` does
  not appear anywhere inside `lsu/rtl` except the port list -- it is a dangling
  input.
* correction to an earlier version of this note: the two-bit `sew` field is not
  the problem.  The dispatch payload has always carried `DIS_INT_VSEW` as two
  bits filled from `cp0_idu_vsew[1:0]`, and over the four legal widths that
  encoding is injective (00/01/10/11 = 8/16/32/64 bits).  What was missing was a
  **decoder**: the only two places that looked at `ag_pipe_sew` spelled out
  BYTE/HALF/WORD by hand, so e64 fell into a default arm.  That is now
  `aq_lsu_vsew_dec` (see README), and it is exhaustive-tested.
* nothing in the RVV 1.0 path touches any of it: `aq_rvv_mem_unit` talks only to
  `mem_*`.

## The two ways to do R2b, and what each costs

**A. Drive `aq_vlsu_top` from the RVV 1.0 unit.**  Keep the 0.7.1 VLSU as the
element sequencer and replace its VPU command side with a sequencer fed by our
unit.  Cheapest in RTL, inherits the VTB / align buffers / segmented machinery,
but inherits 0.7.1 limits as well: two-bit SEW, `nf`-based segmentation, and a
handshake whose store-side selectors are already dead in this fork.  It also
means the architecture's tail/mask/vstart policy has to be expressed in 0.7.1
terms, which is exactly where the two specs differ.

**B. Write a thin new VLSU-facing sequencer (`aq_rvv_lsu_if.v`) that speaks the
`vlsu_lsu_*` / `lsu_vlsu_*` handshake directly.**  The AG does the address
generation, splitting, DTLB/PMP and cache access, and returns one beat at a time;
the new sequencer supplies store data, counts elements, and owns restart.  More
RTL, but the policy (mask, tail, vstart, EEW/EMUL per operand) stays in RVV 1.0
terms, which is what the rest of this work is written in.

B is what the earlier review asked for -- "decompose vector access into internal
memory micro-ops the existing LSU can execute, sharing AG, DTLB, PMP, cache and
store buffer" -- and it is the option this note recommends.

## What is already in place

* `aq_lsu_vsew_dec` -- SEW to element size/alignment/mask/store-shift, all four
  widths including e64, exhaustive-tested.
* `aq_lsu_vsplit` -- the element sequencer, property-tested over
  (sew x vl x vstart x base offset).
* `aq_lsu_ag` -- element size, alignment, byte-valid mask, store-data shift and
  `ag_pipe_vls` all come from those two blocks.  `vlsu_vs_start` is tied low in
  `aq_lsu_top`, so the vector path is *reachable and unexercised* rather than
  absent.
* `aq_rvv_lsu_seq` -- the core-side sequencer for one access: vl/vstart, element
  progress, the RF-side element indices, and `vl_upval` on a fault.  Tested
  against a behavioural model of the AG, instantiated in `aq_core` next to
  `aq_rvv_mem_unit`, and in `C906_asic_rtl.fl`.
* `aq_lsu_top` exposes `vlsu_vl` / `vlsu_vs_start` / `vlsu_vs_ack` /
  `vlsu_vstart` as ports; the four `8'd0` / `1'b0` / `1'b0` / `7'd0` ties that
  used to sit on the AG instance are gone and `aq_core` drives them.
  `assign rvv_lsu_seq_start = 1'b0` is the whole of the "inert" part.

### Step 2a: the IDU can hand the EX1 slot to the LSU

The hook was already there and unused.  `aq_rvv_decd` classifies every legal
vector load/store as `EU_VLSU` (`rvv/rtl/aq_rvv_decd.v:783`), and the EU mux in
`aq_idu_id_ctrl.v:565-573` keeps the VLSU bit while also setting the VEC bit.
`EU_LSU_SEL` and `EU_VLSU_SEL` are the same bit (5), so `ex1_eu_sel[EU_LSU_SEL]`
is already 1 for those instructions; what excluded the LSU was the
`!ex1_eu_sel[EU_VEC_SEL]` term repeated in `idu_lsu_ex1_sel`, `idu_lsu_ex1_dp_sel`
and `idu_lsu_ex1_gateclk_sel`.

`rvv_mem_via_lsu` is a new IDU input that resolves the ownership the other way:
one `wire rvv_lsu_owns_ex1` feeds all three LSU selects, the two vector selects
(`_sel`, `_dp_sel`) and the vector gate clock are suppressed for it, and
`ctrl_ex1_eu_full` stops asking `vidu_idu_vec_full` about an instruction the
vector unit will not receive.  With the input low every expression reduces to
the historical one term for term, which is why the smoke is unchanged.

It is tied to `1'b0` in `aq_core` because two of the three things the LSU then
needs do not exist yet: the store data still has to arrive from the VRF through
the `vlsu_lsu_wdata` family instead of `src2`, and the load data still has to
reach the VRF instead of a GPR.  Turning it on today is not "partly working", it
is wrong in a silent way, and the smoke says so:
with `rvv_mem_via_lsu = 1'b1` and nothing else changed, `RVV_R2` fails with
`out0=0 out1=0` -- the vector unit is no longer issued, so the loads never reach
the VRF, while the LSU services the same instruction as a single 8-byte scalar
access.  That failure is the negative control for this step: it is the proof
that the switch moves ownership rather than decorating a signal.

| gate | with `rvv_mem_via_lsu = 0` | with `1` |
|---|---|---|
| `run_core_lint.sh` | 0 errors, 238 gated warnings, none above baseline | not run |
| `run_core_smoke.sh` | `RVV_R2_PASS`, `RVV_R3_PASS` | `RVV_R2_FAIL` (expected) |
| `run_unit.sh` | 72 passed | not run |

### Step 2b: one element on the LSU's store-data port

The store-data side is not a new interface to design; it is one that `aq_lsu_dc`
already consumes and the 0.7.1 VLSU already drove.  What the LSU does with it is
four lines:

```
vlsu_create_wdata_en = dc_stage_vld & dc_vfls & !dc_wdata_vld
                       & vlsu_lsu_data_vld            (aq_lsu_dc.v:1521)
dc_st_data_shift     = dc_data_shift + vlsu_fwd_data_shift   (:1848)
dc_st_wdata          = vlsu_create_wdata_en ? vlsu_lsu_wdata : dc_st_data_reg (:1574)
dc_src2_reg          = vlsu_create_wdata_en ? vlsu_lsu_src2_reg : dc_src2_reg (:1577)
```

So the vector side owns three things per beat: the data, the element's byte
offset inside the doubleword, and the forwarding key (`src2_reg`).  The LSU adds
the offset to the address shift and rotates the data itself, which means the
data has to be valid for *every* rotation -- that is why the 0.7.1 align buffer
fills the whole doubleword before handing a narrow element over
(`aq_vlsu_st_align_buffer.v:396-410`).

`aq_rvv_lsu_wdata` is that last step, one element at a time:

| output | value |
|---|---|
| `lsu_wdata` | the element replicated to fill 64 bits (e8 x8, e16 x4, e32 x2, e64 x1) |
| `lsu_data_shift` | `(ele * element_bytes) mod 8` |
| `elem_mask` | the element's byte lanes after that shift |
| `lsu_data_vld`, `lsu_src2_reg`, `lsu_src2_depd` | straight through from the RF side |

`ele` is the architectural element index, not an index inside the remaining
work, so a store re-executed after a fault with a different `vstart` computes
the same offset for the same element.  The offset is relative to a beat base and
is therefore exact for an 8-byte-aligned vector base; a misaligned base shifts
every element by the same amount and that belongs to the AG's
`ag_dc_vlsu_wdata_shift`, not to this block.

`tb_aq_rvv_lsu_wdata` pins four claims over (sew x ele 0..15): every byte lane
carries a byte of the element, rotating by `lsu_data_shift` puts the element's
own bytes first, the shift is `(ele*bytes) mod 8`, and `elem_mask` has exactly
the element's lanes with a popcount equal to the element size -- 950 checks.
Negative control: presenting one copy of the element and zeros elsewhere (what
forgetting that the LSU rotates looks like) fails 342 of them, and e64 still
passes, which is the signature of a replication error rather than a mapping one.

### Step 2c: one loaded element back into the vector RF

The load direction needs no shifting on this side either, and for the same
reason: `aq_lsu_ag` already placed the byte mask.

```
access_bytes_vld         = ag_pipe_bytes_vld & bytes_vld_vmask  (:1474)
ag_pipe_access_bytes_vld = ag_pipe_addr[3] ? {bytes,8'b0} : {8'b0,bytes}  (:1479)
```

So `lsu_vlsu_bytes_vld` is absolute lanes of the 64-bit beat, split by the
address bit that selects the half.  What the LSU cannot know is which vector
register and which 64-bit half the element belongs to, and which bytes of that
doubleword must survive.

`aq_rvv_lsu_merge` answers both, as arithmetic on the element index instead of a
case on the width:

```
off    = ele * SEW          (bytes from the start of the group)
reg    = vd + off / 16      (16 bytes per vector register)
in_reg = off mod 16
bank   = in_reg / 8         (which 64-bit half)
wr     = per byte: ld_bytes[b] ? ld_data[b] : old_dw[b]
```

Two mistakes are worth naming because the code around this is full of them.
`aq_rvv_mem_unit` merges at 32-bit granularity
(`{loaded_elem, old_beat[31:0]}`, `aq_rvv_mem_unit.v:69`), which is correct for
the single SEW that unit supports and wrong for every other one -- hence
`ele * SEW` and not `ele`.  And the merge is a byte mask, not a width case, so
the same expression covers e8..e64 and also covers a partially valid beat, which
is what a fault or a misaligned base leaves behind.

`wr_en` is `ld_vld` and nothing else, and `wr_data` is defined to be `old_dw`
when `ld_vld` is low: the write is already gated, but a caller that forgets the
gate then still cannot corrupt the RF.  That distinction cost a test: the first
version merged `ld_bytes` unconditionally, which is harmless in hardware and
wrong as a contract, and `tb_aq_rvv_lsu_merge` says so.

`tb_aq_rvv_lsu_merge` pins the address arithmetic and the merge over
(sew x ele 0..127 x every third vd x {full element, one-byte partial beat}) --
146434 checks.  `ele` reaches 127 because LMUL 8 at e8 is 128 elements, so the
test covers the register index wrapping at 32 as well as the half selection.
Negative control: taking the bank from `ele[1]` instead of from the byte offset
(the natural mistake, and the one that only shows up for e32 and wider) fails
4224 checks.

### Step 2d: the LSU's own word for "this is a vector access"

Handing the instruction to the LSU is not enough, and this is where forcing
`rvv_mem_via_lsu` on without more failed: everything the LSU does differently for
a vector access is gated on two bits of the EX1 `func` payload.

```
parameter FFLS = 10;  parameter FVLS = 11;      (aq_lsu_dc.v:1436)
dc_vls      <= ag_ptw_func[FVLS];                (:1457)
dc_fls      <= ag_ptw_func[FFLS];
dc_vfls      = dc_vls | dc_fls;                  (:1475)
```

`dc_vfls` is what selects the per-element byte enables, the store-data port, the
absence of a GPR writeback (`dc_data_vld` excludes `dc_vfls`, `:2220`) and the
`lsu_vlsu_*` outputs.  A vector instruction whose func lacks FVLS is serviced as
one wide scalar access, which is exactly the `out0=0 out1=0` RVV_R2 reported.

The 0.7.1 encoder for those funcs is still in the tree, per width, per access
pattern and per direction (`aq_idu_cfig.h:534-575`), so `aq_rvv_lsu_func` maps
RVV 1.0 onto it rather than inventing a second convention:

```
func[14:12] = mop  000 unit, 001 strided, 010 indexed, 100 fault-only-first
func[11]    = FVLS = 1
func[10]    = FFLS = 0
func[3:2]   = width = sew (B H W E)
func[1]     = signed = 0
func[0]     = store
```

Four decisions worth naming.

`signed` is held at 0 because RVV loads place the element as it is in memory; the
0.7.1 signed forms exist because that VLSU produced extended data for the VPU.

Fault-only-first, whole-register and mask forms are **not** access patterns: RVV
keeps `mop` at unit-stride for all three and puts the distinction in `lumop`
(10000, 01000, 01011), which is what `rvv/isa/gen_rvv_mem_sem.py:23-28` says
outright.  So the block takes `lumop` as an input and decides those three codes
before it looks at `mop`.

The two middle `mop` codes are the other way round from the LSU's, and that is
the bug this step produced.  RVV is 00 unit, **10 strided**, **01/11 indexed**;
the LSU's func is 000 unit, 001 strided, 010 indexed.  The first version assumed
RVV 01 meant strided, and `tb_aq_rvv_lsu_func` -- which did compare against the
`FUNC_VL*` macros -- picked its case labels from the same assumption, so module
and bench agreed and both were wrong.  The fix came from wiring it up and
reading the family table in the oracle instead of trusting the argument names.

The width was the vtype SEW when this step landed; the "same by definition"
reading that justified it was never true -- the decoder accepts EEW != SEW
for the unit forms (tb_aq_rvv_decd.v:592-625) -- and M2 (2e1) moved the func
width to the instruction's own EEW, which is what the mnemonic encodes.

`tb_aq_rvv_lsu_func` now has two independent ties: the 20-bit func against the
`aq_idu_cfig.h` macros, and the family against the oracle's mop/lumop table --
175 checks on top of the FVLS/FFLS/direction/width invariants.  Negative
controls: `signed` held at 1 fails 35, exchanging the strided and indexed codes
fails 18 while unit-stride keeps passing.

### Step 2e: the IDU actually produces that func

`aq_idu_id_decd` instantiates the mapping block next to the RVV decoder and uses
it for the `func` field of the vector dispatch payload:

```
x_decd_func = vec_lsu_sel ? vec_lsu_func
                          : (vec_is_vset ? vset func : vec_func);
```

`vec_lsu_sel` is `vec_lsu_load | vec_lsu_store`, both already produced by
`aq_rvv_decd` and until now unused.  The field reaches the LSU through
`dp_dis_int_inst_data[DIS_INT_FUNC]` -> `ex1_int_inst_data` ->
`idu_lsu_ex1_func` -> `ag_ptw_func[FVLS]`, which is the whole chain the dc looks
at.

Narrowing the change to that field was deliberate: `DIS_VEC_FUNC` also feeds
`aq_vidu_vid_dp_fp`, but only for the legacy FP-vector path, and that path
already computes its store marker as `EU_VLSU && func[FUNC_STORE_SEL]`
(`aq_vidu_vid_dp_fp.v:280`) -- which is exactly what the new encoding supplies.
So the vector unit keeps seeing what it saw before only for FP; for a memory op
it now sees a `func` whose store bit means the same thing.

`tb_aq_idu_id_decd` asserted the old micro-op word for `vle32.v` and `vse8.v`;
those two expectations are now `FUNC_VLWU` and `FUNC_VSB`, and they are the only
end-to-end check of this step until `rvv_mem_via_lsu` is flipped -- the LSU never
receives a vector op while the switch is low, so nothing downstream can observe
the func yet.

### Step 2f: the sequencer starts, and one element goes through the RF port

`rvv_lsu_seq_start` is no longer tied low.  It is

```verilog
wire rvv_lsu_ex1_vec  = idu_lsu_ex1_sel && idu_lsu_ex1_func[11];   // FVLS
assign rvv_lsu_seq_start = rvv_lsu_ex1_vec && !rvv_lsu_seq_busy;
assign rvv_lsu_seq_store = idu_lsu_ex1_func[0];
```

i.e. the trigger is the LSU's own view of the EX1 op -- `idu_lsu_ex1_sel` for the
cycle it takes the op, `func[FVLS]` for "this is a vector access", `func[0]` for
the direction -- rather than the opcode of an instruction that may already have
moved on.  The `!busy` term edge-qualifies the pulse: a second start in the
middle of an access would restart it.

`aq_rvv_lsu_rw` is the third piece behind the switch: one element through the
RF's external port, one read and at most one write, with the latency the
existing client assumes (enable in one cycle, data in the next,
`aq_rvv_mem_unit.v:109-130`).

| state | what happens |
|---|---|
| IDLE | `req_vld` asserts `rd_en` for `rd_reg`/`rd_bank` |
| RD | the port returns data |
| RESP | store: `ele_data` = the element cut out of the doubleword, right justified; load: `we` with the byte-mask merge |

`off = ele * SEW` a third time, so an element re-executed after a fault reads the
doubleword it read before.  `tb_aq_rvv_lsu_rw` drives a behavioural RF with a
byte pattern per (register, bank, byte) and checks the extraction, the merge, the
read and write addresses, the one-cycle action and the flush, 10882 checks.
Negative control: shifting the element out by `off[4:2]` instead of `off[2:0]`
fails 130.

The block is instantiated in `aq_core` and the switch is still low, so the core
behaviour is unchanged by construction (see step 2g for the wiring); the point of
landing it separately is that the flip then has no untested logic behind it.

Still missing, in order: making `rvv_lsu_seq_start` a real issue -- a vector
memory instruction has to take the LSU EX1 slot instead of `rvv_mem_issue`, which
also means `idu_lsu_ex1_vsew`/`vlmul` must be populated from the RVV decoder and
not from the 0.7.1 `cp0_idu_vsew[1:0]` view -- and the beat replay protocol on top
of the AG's existing split update.  `aq_rvv_mem_unit` keeps its private port until
that is done, so the R2/R3 smoke programs are unaffected either way.

Gates for the wiring step: `run_core_lint.sh` (0 errors, 238 gated warnings, none
above baseline), `run_core_smoke.sh` (`RVV_R2_PASS`, `RVV_R3_PASS`) and `run_unit.sh`
(67 passed).  Negative controls: the previous `aq_lsu_top.v` gives four
`%Error-PINNOTFOUND` at `aq_core.v:1870-1873`, and renaming `seq_ack` moves
`PINMISSING` from 8 to 9.

`run_core_lint.sh` had a hole until step 2a: it only matched `^%Error-<CODE>`,
so a Verilator error printed as a bare `%Error:` (a duplicate declaration, for
example) passed the gate while the log said `Exiting due to 4 error(s)`.  Both
forms are matched now, and the closing summary line is excluded by name.

`TIMESCALEMOD` is not gated.  It says "this module has no timescale while the
testbench does", so every new RTL file adds one for a reason that has nothing to
do with its design -- it moved 589 -> 590 -> 591 with two harmless files before
this was fixed.  Drift like that would hide a real regression, so the code is
excluded from the histogram and its count is printed instead.  The gated set is
238 warnings: CASEINCOMPLETE 2, CMPCONST 3, IMPLICIT 15, MULTIDRIVEN 13,
PINMISSING 8, UNSIGNED 5, WIDTHEXPAND 171, WIDTHTRUNC 21.

### Step 2g: the walker's two ports, wired

`aq_rvv_lsu_beat` is instantiated in `aq_core` and reaches the RF and the LSU's
store-data side.  Both connections needed a translation, and both translations
are the kind that compiles either way.

**The element port is not the RF port, and `bank` means two different things.**
`aq_rvv_lsu_merge` computes, for element `ele`:

```
off    = ele * SEW
reg    = vd + off / 16
in_reg = off mod 16
bank   = in_reg / 8          which 64-bit half of that register
```

That `bank` is a *beat*, not a bank.  The RF's bank is the folded-XOR of the
register's own address bits (`rvv/rtl/aq_rvv_math_rf_map.v:16-17`):

```
bank = vreg[1:0] ^ vreg[3:2] ^ {1'b0,vreg[4]} ^ beat
row  = 8 + vreg[4:2]*NBEATS + beat
```

and the port wants one word, not one doubleword
(`aq_rvv_mem_unit.v:109-110`):

```
rf_rd_en  = 4'b0001 << bank
rf_rd_row = {18'b0, row} << (bank*6)
```

So the walker hands down `(reg, beat)` and two `aq_rvv_math_rf_map` instances --
one for the read, one for the write -- produce the bank and row, and the 64-bit
doubleword it wanted is `rvv_unit_ext_rd_data[bank*64 +: 64]`.  An adapter
written from the names alone, wiring `merge.bank` straight to `rf_rd_en`, lands
in a register that has nothing to do with the access; nothing in a unit test of
`merge` or of `rw` would notice, because both are self-consistent.

**The store-data port is four signals, and three of them go away.**  While the
walker owns the port there is no VPU register file to read a source from and no
later VPU instruction to forward from, so

| LSU input | walker | why |
|---|---|---|
| `vlsu_lsu_data_vld`, `_wdata`, `_data_shift`, `_src2_reg` | driven per element | `aq_rvv_lsu_wdata` owns the replication and the shift |
| `vlsu_lsu_src2_depd` | `1'b0` | the data is here already, `dc_st_wdata_ready` should not wait |
| `vlsu_lsu_fwd_vld`, `_fwd_data`, `_fwd_dest_reg` | `0` | nothing on the VPU side can forward into this path |

The legacy VPU keeps the port when the switch is low: its eight connections were
renamed to `vpu_vlsu_*` nets and the port is a mux of the two.  Renaming the
*port* names instead of the nets is the mistake to avoid here and it is not a
subtle one -- `%Error-PINNOTFOUND` at all eight lines.

**The sequencer's `seq_ack` was undriven.**  Step 1 declared it and tied it to
the sequencer, and nothing drove it, so the wire was floating and lint said
nothing.  It is now the walker's per-element acknowledgement: the sequencer
counts acknowledgements, the walker counts elements, both start at `vstart` and
stop at `vl`, so they cannot drift apart.

**The switch is a net, not a literal.**  `assign rvv_mem_via_lsu = 1'b0;` Three
separate decisions read it -- the issue gate (`rvv_mem_issue && !rvv_mem_via_lsu`,
so a vector access is issued to exactly one of the two engines), the RF port mux,
and the store-data mux -- and a literal in one place and a name in another is how
they stop agreeing.

#### One item of the plan turned out to be wrong

Gating the RTU bridge's `.inst_done` with `!rvv_mem_via_lsu` was on the list and
is **not** in the change.  With `rvv_mem_issue` gated, a vector memory op never
enters `aq_rvv_math_engine`, so `rvv_unit_inst_done` cannot fire for one and there
is nothing to suppress.  Gating it there would instead stop *arithmetic* vector
instructions from retiring, because that OR is what retires them.  The double
count the item was guarding against does not exist; the OR of the two `done`
signals is the whole of the completion ownership.

#### Widths that only became visible when the modules went live

Three sloppy widths inside the new blocks had been invisible because Verilator
does not lint the inside of a module nothing instantiates.  All three are now
explicit: the RF row's `+ beat` term, `lsu_data_shift = {1'b0, off[2:0]}`, and
`ele <= {1'b0, vstart}` (vstart is 7 bits, the walk register is 8).  A fourth,
in `aq_lsu_vsew_dec`'s element mask, came out of the same sweep.  `WIDTHEXPAND`
went 173 -> 171 and the baseline records it.

#### Gates

`run_unit.sh` 72 passed; `run_core_lint.sh` 0 errors, 238 gated warnings, none
above baseline; `run_core_smoke.sh` `RVV_R2_PASS` and `RVV_R3_PASS` (re-run after
step 2h, same result).
Negative control: flip the switch to `1'b1`, rebuild, and `RVV_R2_FAIL
out0=0000000000000000 out1=0000000000000000`.  A mux tree that reached nothing
would pass in both positions; it does not.

### Step 2h: the sequencer names the next beat's address

Step 2g left the walk in two pieces that only agreed by luck: the walker counted
elements from `vstart`, the AG had its own sequence, and nothing tied "this
element" to "this address".  A vector access could put one element's data at
another element's address, which is not partly working, it is silently wrong.

What the AG actually has is one request-buffer entry that it re-runs, with the
address decomposed as `ag_addr = ag_pipe_src0_data + ag_pipe_addr_offset`
(`aq_lsu_ag.v:1298`) and both halves written back through
`split_update_base`/`split_update_offset` (`:913-922`, `:1321-1326`).  In the
original tree the deleted 0.7.1 split block fed exactly those: `vsplit_base_up`,
`vsplit_offset_up`, `vsplit_up_offset`.  They were tied to `1'b0` in this fork,
so the AG's vector address never moved.

`aq_lsu_vsplit` drives them now:

```
step      = (ele_next - first_ele) * sew        bytes this beat consumed
up_offset = cons + step                         measured from the base
base_up   = beat_ack && cons == 0               install the base once
offset_up = beat_ack && step != 0 && !last
```

Four things about that are worth stating, because each is a way to be wrong.

`step` is the elements the beat **covered**, not `acc_cnt`, which is the slot it
started in.  `acc_cnt` says what a misaligned base wasted; using it as the stride
makes the walk land one element early, which reads like an off-by-one in the
address and is not one.  Negative control: substituting `acc_cnt` fails 8395
checks.

The base is installed once, on the first beat, and `up_offset` is always measured
from it.  Writing the base every beat also works arithmetically and turns every
beat into a dependence on the base request-buffer entry.  Negative control:
`base_up = 1'b0` fails 1536.

`offset_up` is suppressed on the last beat, so the buffer entry is not advanced
past work that does not exist.

`up_offset` is measured in bytes from the access's first element, so a re-executed
access after a fault produces the same sequence from a different `vstart`: the
fault case is a restart, not a new mechanism.

`tb_aq_lsu_vsplit` models the AG's `ag_base`/`ag_off` pair and the writeback, and
checks the property that closes the gap -- **after every beat the address the AG
would use is the address of the element the sequencer says comes next** -- over
(sew x vl 0..17 x vstart x base offset 0..7), on top of the element coverage,
`last`, `acc_cnt` and beat count it already checked.  It also pins `base_up` to
exactly the first beat and forbids `offset_up` on the last.

That the AG now follows the sequencer instead of itself is the precondition for
the switch, not the switch: the addresses agree, but nothing yet presents an
element on `vlsu_lsu_*` at the cycle the AG's DC stage wants it, and the beat
replay is still the AG's own `unalign` path rather than a protocol the walker
drives.  `rvv_mem_via_lsu` stays at 0 until that is closed.

### Step 2i: the AG's beat replay gets its create pulse and its throttle

Step 2h made the two sequences agree.  It did not make the AG able to run a beat,
and reading the loop shows the replay mechanism was already there, complete, with
two of its inputs tied off:

```
ag_req_buffer_create_vld = ... || ag_vsplit_start && !vsplit_finish_once
                                  && !vsplit_on                 (aq_lsu_ag.v:829-833)
ag_pipe_inst_vld         = ag_inst_vld || ag_req_buffer_vld     (:999)
ag_pipe_addr_offset      = ag_req_buffer_vld_rep2
                           ? ag_req_buffer_src1_data : ...      (:1074)
ag_pipe_last_inst        = ... || vsplit_last                   (:836-838)
ag_req_buffer_pop_vld    = ... && ag_pipe_last_inst             (:842-843)
ag_self_stall            = ... || vsplit_stall || ...           (:1105-1113)
```

So one request-buffer entry is re-run every cycle at the current offset, and it is
popped exactly when `vsplit_last` says the vector is done.  `ag_vsplit_start` was
`1'b0`, which means the entry was never created: a vector access could not have
produced a single beat no matter what else was wired.  `vsplit_stall` was `1'b0`
too, so nothing could hold the AG off while the consumer worked a beat.

Both are driven now:

| signal | driven by |
|---|---|
| `ag_vsplit_start` | `vlsu_vs_start`, the same pulse that starts the element sequencer |
| `vsplit_stall` | `vlsu_vs_stall`, a new port up through `aq_lsu_top` from `aq_rvv_lsu_beat.lsu_stall` |

One pulse starts both halves of the access because they have to agree about which
element is first; starting them separately would be two places to get that wrong.

`lsu_stall` is `(state == S_REQ) || (state == S_WAIT)`: the walker is at the RF
port and cannot take a beat, so the AG must not advance the element offset under
a read that has not finished.  Idle is 0, so a walker nobody started never
throttles the AG -- which is what keeps the switch-off core identical.

`tb_aq_rvv_lsu_beat` checks both directions of it: `lsu_stall` must never assert
while the walker is idle or after it is done, and it must be held for at least two
cycles per element (the RF read and its wait).  129 checks.  Negative controls:
`lsu_stall = 1'b0` fails 12, `1'b1` fails 16.

The store side is *not* closed by this.  `aq_lsu_dc.v:1521` wants the element's
data at its own DC stage (`vlsu_create_wdata_en` needs `vlsu_lsu_data_vld`), and
the walker presents it for one cycle from `S_PUSH`; there is no signal coming back
that says the AG took it.  Worse, `aq_rvv_lsu_rw` merges the loaded data *inside*
its own run, so for a load the merge happens before the beat's data has arrived.
That is a contract change in `aq_rvv_lsu_rw` -- read during the beat, merge when
`ld_vld` arrives -- not a wire, and it is the next piece.

### Step 2j: read during the beat, merge when the beat arrives

`aq_rvv_lsu_rw` merged the loaded data inside its own three-cycle run, i.e. it
assumed the beat's data was already on `ld_data` when it read the RF.  Nothing
guarantees that: the read is issued when the element starts and the data comes
back from the AG later.  The unit test could not see it because it held `ld_data`
constant for the whole test.

The contract is now explicit:

```
S_IDLE   -> rd_en for the element
S_RD     -> the port returns the doubleword
S_RESP   -> store: present the element, done
            load : beat already here -> merge (port data)  -> S_WR
                   beat not here yet -> S_MERGE
S_MERGE  -> wait for ld_vld, merge against the latched read -> S_WR
S_WR     -> we, done
```

Three things fell out of writing it down.

**`we` is registered, so `wr_dw` cannot be combinational.**  The first version
kept `wr_dw` as a wire selected by the current state; the RF reads it on the edge
`we` goes high, by which time the state has moved on and the wire had followed it.
The unit test caught it as *wrong bytes merged*, not as a timing problem, because
the port model had moved to the next pattern.  The merged doubleword is a register
now, written the cycle before the enable.

**The merge has to exist twice**, once against the port's data (beat already
there) and once against the latched read (beat late), because the beat's data and
the read's data are only valid in the same cycle in one of those two cases.  Both
expressions are the same per-byte rule; what differs is which doubleword the
`ld_bytes` lanes are merged into.

**The test was not discriminating and had to be rewritten.**  The first version of
the late-beat case compared only the bytes `ld_bytes` selects -- which are
`ld_data` in every version of the block, so both negative controls passed it.  It
also moved the RF port before the block had latched the read, so it was partly
testing its own corruption.  The case now waits through the latch, perturbs the
port only afterwards, and checks every one of the eight bytes against either the
beat's data or the *read's* data.

`tb_aq_rvv_lsu_rw` 11536 checks (was 10882).  Negative controls, each failing with
its own message: merging into the port value instead of the latched read fails
with `merge did not keep the old doubleword's byte`; merging in S_RESP without
waiting fails with `wrote while the beat was missing`.

#### And the throttle had to stop applying to loads

Step 2i throttled the AG for the whole RF read, which deadlocks a load: the read
cannot finish until the beat's data arrives, and the beat cannot be issued until
the read finishes.  `lsu_stall` is now `busy && store_r && state != S_PUSH` -- a
store is throttled until its data exists, a load is never throttled, because its
read and its beat are independent.  `tb_aq_rvv_lsu_beat` checks both directions
(129 checks); the negative control that throttles loads fails with `load throttled
the AG for 16 cycles`.

### Step 2k: a store is presented, then taken

Step 2j left the store presenting its element for one cycle out of `S_PUSH` with
nothing coming back.  One cycle is the wrong shape for a port the AG reads when it
gets to it, and the acknowledgement was in the wrong place too: `ele_ack` was
`rw_done`, which for a store fires when the element has been *cut out of the
register*, before any store has happened -- so the AG's element offset advanced
while the store had not.  Two separate bugs that look like one.

Both are closed:

```
pres_vld/pres_data   rw's one-cycle element is latched and held
st_vld               = pres_vld            (held until taken)
lsu_stall            = busy && store_r && !pres_vld
ele_ack              = store_r ? st_ack : rw_done
S_PUSH               waits for st_ack when storing
```

`st_ack` is `lsu_vlsu_dc_create_vld` from the dc, which is the same condition as
`vlsu_create_wdata_en` (`aq_lsu_dc.v:1521`) -- the cycle the LSU actually built the
store data from the vector side.  So the throttle now releases exactly when the
data exists, and the element is acknowledged exactly when it was taken.

`tb_aq_rvv_lsu_beat` drives `st_ack` the way the AG does -- one cycle after the
data appears -- and checks three things it could not check before: the data is
presented for two cycles per element (presented, then taken), never for one, and
never at all on a load; and a store element is never acknowledged in a cycle where
it was not presented.  145 checks, up from 129.  Negative controls: presenting from
`rw_ele_vld` (a one-cycle pulse, the old shape) fails with `store data presented
for 4 cycles over 4 elements (want 8)`; never releasing the presentation fails the
throttle, the presentation count and the pulse count.

### Decision: one element walker, in the sequencer

Three attempts to close the loop all failed in the same place, and the place is
the same every time: `aq_rvv_lsu_seq` and `aq_rvv_lsu_beat` each implement a walk
over the elements of one vector access.  Whichever one is authoritative, the
other still counts, so the two disagree about

* who owns the element index (the AG's offset advances on an ack the walker
  produces, the walker advances on data the AG produces);
* how many acks one beat deserves (the AG re-issues a beat until it is
  acknowledged, so a second counter works that beat twice);
* when an instruction is finished (the walker's `done` is per element, the
  instruction's is per access).

The evidence, from the switch-on trace at `2a9b11f` and after:

```
[W4]  vl=4 upval=0 vstart=0 beat_busy=1 stall=1 ack=0 ld_vld=0   the sequencer's
[W19] vl=4 upval=0 vstart=0 beat_busy=1 stall=1 ack=1 ld_vld=0   index never moves
```

`vl_upval` is `vstart + ele`, so `ele` never advanced for the whole access while
the walker's own acks were pulsing.

**The sequencer is the one that stays.**  It already has the interface a single
walker needs -- `st_ele`, `ld_ele`, `st_req`, `ld_we`, `ld_data`, `ld_bytes`,
`vl_upval` -- and it is the block that has to know `vstart`, `vl` and the fault
resume point anyway.  `aq_rvv_lsu_beat.v` goes away, and with it the second
counter, the second ack source and the `ele_abs` export that existed only to keep
them in step.

What moves into `aq_rvv_lsu_seq`:

| piece | where it goes |
|---|---|
| the element pipeline (RF read, cut out for a store, merge for a load) | inline, the `aq_rvv_lsu_rw` instance it already describes by contract |
| the store-data presentation and its one-taken-per-element handshake | inline, driving `aq_rvv_lsu_wdata` and `lsu_vlsu_dc_create_vld` |
| the element index | stays, it is already there |
| the AG handshake (`vlsu_vs_start` / `vs_ack` / `vs_stall`, beat boundaries) | stays |

The one property to assert in the merged block, and it is the one both attempts
failed: for `(sew, vl, vstart)`, the elements it works are exactly
`vstart .. vl-1`, each once, and the number of AG acks equals the number of
beats, not the number of elements.

`aq_rvv_lsu_rw` and `aq_rvv_lsu_wdata` stay as they are: they are per element by
construction and each is separately tested (`tb_aq_rvv_lsu_rw` 11536 checks,
`tb_aq_rvv_lsu_wdata` 950).

### Step 2l: the first flip attempt, and three things it found

The switch went to 1 for the first time and the acceptance program
(`smart_run/tests/cases/ISA/ISA_VECTOR/RVV_R2b`) was run.  It does not pass yet,
but it is no longer a guess about what is wrong: the trace pins three separate
defects, two of which are now fixed.

The case is worth describing first, because it is also the negative control.  The
program stores 0x11/0x22/0x33/0x44 with four scalar `sw`, reads them with
`vle32.v`, does `vadd.vi 1`, writes with `vse32.v`, and then *checks with four
scalar `lw`*, only storing a signature word if every compare passed.  With the
switch at 0 the vector side still writes its private RAM, so the `lw`s read zero
and the program deliberately fails.  With the switch at 1 it must pass.  Nothing
in the test can be satisfied by the vector unit agreeing with itself.

**1. The launch pulse was one cycle late (fixed).**  The AG captures an
instruction into its replay buffer on the cycle `vlsu_vs_start` is high and
addresses every later beat out of that buffer
(`aq_lsu_ag.v:830`, `:919`, `:1073`, `:1077`).  `aq_rvv_lsu_seq` was registering
`seq_start` inside `S_IDLE`, so the capture happened one cycle after the IDU had
moved on and `ag_src0_data`/`ag_create_offset` came back as zero -- every beat
addressed at 0, the DTLB never resolved, and the AG stalled forever with
`ag_req_buffer_vld` held, which in turn held `lsu_idu_full` at 1.  `seq_start` is
now combinational in the cycle `start` is high.  `tb_aq_rvv_lsu_seq` checks it on
every launch, and the negative control (tying `seq_start` low) gives 416 errors
of 5784 checks.

**2. The store-data acknowledgement was the wrong signal (fixed).**  The
sequencer waited for `lsu_vlsu_dc_create_vld`, which is
`dc_inst_vld & dc_vls & dc_ld_inst` (`aq_lsu_dc.v:1611`) -- it says a vector
*load* is in the DC and never asserts for a store.  The 0.7.1 contract is:

| signal | direction | meaning |
|---|---|---|
| `vlsu_lsu_data_vld`/`wdata`/`src2_reg` | VLSU -> LSU | store data is presented |
| `lsu_vlsu_data_grant` | LSU -> VLSU | that data has been taken (`dc_data_grant`, `:1605`) |
| `lsu_vlsu_data_vld`/`data`/`bytes_vld` | LSU -> VLSU | load data comes back |
| `lsu_vlsu_dc_create_vld` | LSU -> VLSU | a vector load is in DC, with its sew/nf/split info |

So `st_ack` is `lsu_vlsu_data_grant`.  The sequencer also had an output named
`lsu_data_grant` driving a net that went nowhere; it is deleted -- the grant is
the LSU's to give, not ours to invent.

**3. The base address never reaches the LSU (open).**  With 1 and 2 in, the trace
shows the AG receiving `ag_src0_data = 0` and `ag_src1_data = 0x1000` for
`vle32.v v8,(a0)` -- the base register's *value* arrives in the **src1** slot and
src0 is zero, so `ag_addr = src0 + offset` is still 0.  The opcode of a vector
load/store is `0000111`/`0100111`, which is LOAD-FP/STORE-FP in the base ISA, so
the IDU decodes it as an FP load with `EU_VEC_SEL` also set, and only the RVV
decoder knows that the field it calls the offset is rs1.  `ag_create_offset`
(`aq_lsu_ag.v:1298`) takes src1 raw for `func[11] && func[12]` -- FVLS and
mop[0], i.e. strided/indexed -- but for unit-stride it takes the masked, shifted
scalar immediate, which is meaningless for a vector op.

That fix belongs on the IDU side, not in the AG: a vector access has to present
rs1 as its base operand the way a scalar load does, so that `ag_src0_data` is the
address and the scalar offset behind it is zero.  In the RVV decoder's own model
the base *is* on src1 (`aq_rvv_decd.v:1055`, `C_LOAD: src1_r = 1'b1 // rs1 base
address`), but `aq_idu_id_decd.v:621` hands a vector op `inst[24:20]` -- vs2, or
the stride register for `mop=10` -- as src0 and ignores the base entirely.  Two
lines close it: `src0_r = 1'b1` for `C_LOAD`/`C_STORE` in `aq_rvv_decd.v`, and
`x_decd_src0_reg = inst[19:15]` when the vector op is a load or store.

With that in, `ag_src0_data` is 0x1000 and `ag_addr` is 0x1000, the AG accepts the
access (`ag_stall` 0 on the dispatch cycle, request buffer created, `vsplit_busy`
next cycle) and the walk enters `S_ELEM` -- which is where it now stops: the DC
takes the request and never gives the beat back, `dc_ag_stall` held from then on.
Two candidates to look at next, both visible in this tree:

* `vsplit_up_offset` (`aq_lsu_ag.v:1591`) is still `64'b0`, so even if beat 0 came
  back, beat 1 would be issued at the same address.  It has to be
  `(ele_next - first_ele) * sew` as the comment above it says.
* `ag_pipe_access_size` for a vector access is `vsplit_access_size` (2 elements x
  4 bytes = 8 for this access) while `bytes_vld_vmask` is one element
  (`vsew_elem_mask` = 0x0f).  The two disagree about how much of the doubleword
  this request covers; the DC's split accounting reads both.

Gates after 1 and 2, switch still 0: lint 0 errors / 238 warnings none above
baseline, unit 71 passed, smoke RVV_R2_PASS + RVV_R3_PASS, sequencer tb 5784
checks.  `run_core_smoke.sh` runs R2 and R3 by default; the R2b case is opt-in
with `RVV_CASES=RVV_R2b` until the switch can stay at 1.

### Step 2m: the blocker is the testbench's memory path, not the vector path

With the base fixed the access is accepted and the walk reaches `S_ELEM`, and the
DC then never returns the beat.  Before changing anything else, the same thing was
tried with **no vector access at all**:

```
sw  t0, 0(a0)      # 0x1000 <- 0x77
lw  t1, 0(a0)      # read it back
bne t1, t2, fail
sw  t3, 0(a2)      # 0x3000 <- signature
```

That program reproduces it.  Only the `vsetvli` in it is a vector instruction, and
nothing else about it is R2b's.  Measured, with `+RVV_DBG`:

| observation | value |
|---|---|
| `RTL_MEM` at 0x1000 after the run | `77 00 00 00` -- the first store landed |
| `RTL_MEM` at 0x3000 after the run | all zero -- the store *after the load* did not |
| AXI write bursts in the whole run | exactly one, at ~11.49us, before the load |
| AXI read bursts | 2106, continuing to the end of the run |
| the core | reached the code after the load (the 0x3000 store is issued and the DC goes idle) |

So `sw; lw; sw` loses the second store in the smart_run SoC testbench, with no
vector instruction involved.  Neither R2 nor R3 ever had a scalar load in it --
they only ever store and branch -- which is why nothing caught this earlier.  It
also means the freeze at `vle32.v` was never the vector path's: the first vector
load is the first *read of data* this testbench has ever been asked to do, and it
lands in the same hole.

This is the blocker for any end-to-end acceptance program, and it is in the
environment, not in the RTL under test.  Two ways forward, in order:

1. Fix the smart_run path: find why a store that follows a load never reaches the
   store buffer / AXI (`biu_lsu_no_op` stays 1, `axvalid` never rises again),
   and add a scalar `sw; lw; sw` case to the smoke so it stays fixed.
2. Only then re-run `RVV_CASES=RVV_R2b` with the switch on.

The vector-side change that was made while chasing this is in the tree and is
independent of it: the AG issues **one element per request** -- `access_size` is
`vsew_elem_bytes`, the byte mask is one element's lanes at `ag_addr[2:0]`, the
store data is one element already shifted and the load merge is one element's
bytes -- so `aq_lsu_vsplit` advances one element per acknowledgement and
`aq_rvv_lsu_seq` acknowledges once per element, not once per doubleword.  Before
that, `vsplit` skipped `per_beat - 1` elements per beat: the address advanced by
`n * sew` with `n = per_beat - slot` while the access only ever covered one
element.  The vector byte mask also now applies to loads, which need it as much
as stores do (`ag_dc_bytes_vld` used to have an `ag_pipe_inst_st` qualifier), and
`vsplit_up_offset` no longer has a second constant driver overriding the
sequencer's next-beat offset.

### Step 2n: the store buffer leaked the last store, and that was the blocker

The "store after a scalar load never lands" symptom of step 2m was not a load
problem and not a vector problem.  It is the store buffer's write-combining
state:

    aq_lsu_stb_entry  STB_IDLE -> (create, ca & !lock) -> STB_MERGE -> STB_WBUS

A cacheable store parks in `STB_MERGE` and leaves it only on
`stb_merge_finish_x | bytes_vld_allone`, that is, when a partner store to the
other half of the same 128-bit line arrives, or when the buffer is drained from
outside (a `fence`/`sync`, an `icc` sync, a load that hits the buffer, or the
buffer becoming full).  `stb_pop_merge_finish = stb_one_entry_left | stb_full`,
and `stb_one_entry_left` was written as

    assign stb_one_entry_left = stb_create_ptr[1:0] == stb_pop_ptr[1:0];

which is true when the buffer is *empty* or *full*, not when one entry is left.
A store that is alone in the buffer therefore never sees a finish signal, never
sets `stb_entry_biu_req`, and is never presented on the bus.  Nothing downstream
can notice: the entry is valid, `lsu_rtu_no_op` is 1, the instruction has long
since retired.

Measured, before the fix, with the opt-in traces (`+RVV_DBG4`, `+RVV_DBG5`), on a
program with no vector access at all:

    11475000  entry0 = STB_WBUS, AW 0x1000 out            # first store
    11995000  dc_stb_req=1, entry1 created                # second store
    12005000  entry1 = STB_MERGE, e1pa=3000, e1bv=f, and then nothing, forever
              cptr=2 pptr=1 one=0 full=0 popfin=0 mfin=0  # <- the missing finish

`RTL_MEM` at 0x1000 held 0x77, at 0x3000 held 0.  A second program with two
back-to-back stores and no load lost *both* stores; a third with a `fence` after
the last store also lost it, because the fence completes on
`lfb_xx_idle & icc_xx_idle & stb_xx_idle & vb_xx_idle` (aq_lsu_top.v:2339), which
does not include the AG -- the fence is acknowledged one cycle *before* the store
reaches the DC, so it drains a buffer that does not contain the store yet.  That
ordering hole (`lsu_cp0_fence_ack` ignoring `ag_xx_no_op`/`dc_xx_no_op`) is still
open and is recorded here rather than fixed: with the drain fixed below, the
acceptance program no longer depends on it.

The fix releases the oldest entry as soon as no other valid entry can be its
128-bit partner, which is the condition the wait was for:

    wire [DEPTH-1:0] stb_merge_partner = stb_entry_vld & ~stb_pop_sel &
        {entry3_pa[39:4] == pop_pa[39:4], ... entry0_pa[39:4] == pop_pa[39:4]};
    assign stb_one_entry_left = stb_entry_vld[stb_pop_ptr] & ~(|stb_merge_partner);

All three probe programs then write both addresses (`0x77` at 0x1000, `0x5a5a` at
0x3000), including the two-store and fence variants that previously lost
everything, and the R2b acceptance program's four scalar stores land
(`src 1000: 11 22 33 44`).

#### Still missing before the switch can go on

The element/address agreement (2h), the replay entry and throttle (2i), the
read/merge split (2j), the store handshake (2k), the launch cycle (2l-1), the
grant direction (2l-2), the IDU's operand slots (2l-3), the per-request
granularity (2m) and the store-buffer drain (2n) are closed.

### Step 2o: the 0.7.1 VPU was holding the DC in reply

With the switch on, the vector load reached the DC and the DC accepted it
(`dc_cur_state` DCS, `dc_vls` 1, `ag_pipe_vls` 1, `vsplit_busy` 1), and then the
DC oscillated DCS -> REPLY -> DCS forever with no LFB entry ever created, no bus
read for 0x1000 ever issued (`x_axi_slave128.araddr_s0` only ever showed fetch
lines) and `lsu_vlsu_data_vld` never rising.

The reply came from `dc_ld_reply`'s last term, `dc_vfls & vlsu_buf_stall`.  The
0.7.1 VPU still owns that net and reports a stall whenever *its* VLSU buffer has
something outstanding; with the switch on it is no longer the block that
services the access, so its buffer never drains and the stall sticks.  One
element is accepted, replied, re-presented, and the walk never moves.  The switch
now selects the stall the same way it selects the rest:

    assign vlsu_buf_stall = rvv_mem_via_lsu ? 1'b0 : vlsu_buf_stall_vpu;

With that, the load's whole return path works:

    12065000  dc DCS, dc_vls 1
    12075000  LFB entry 0 created (e0=1)
    12095000  lsu_biu_arvalid, AXI read of 0x1000 issued
    12105000  LFB entry filled (e0=4)
    12155000  lfb_dc_data_vld
    12165000  lsu_vlsu_data_vld + da_inst_vld     <- the beat reaches the vector side
    12205000  seq ack, next element

and the sequencer acks eight elements (four for `vle32.v`, four for `vse32.v`),
ending with `vsplit_last` at 18.86us.

### Step 2p: the acknowledgement cycle cannot also present the next beat

Tracing the walk element by element (`+RVV_DBG7`, which prints `dc_pa` and the
AG's `vsplit_up_offset`/`ag_pipe_sew`/`vsew_elem_bytes`) showed the offsets were
computed correctly -- `sew` 2, `vsew_elem_bytes` 4, `vsplit_up_offset` 4 then 8 --
but the DC's accesses were 0x1000, 0x1008: the next beat was presented in the
same cycle the acknowledgement that installs its offset was high, so the AG
sampled `ag_pipe_addr_offset` before it landed and every other element was
addressed at the previous element's address.  The sequencer now holds the AG off
for that one cycle:

    assign lsu_stall = busy && ((store_r && !pres_vld) || seq_ack);

With that, the load walks 0x1000, 0x1004, 0x1008, 0x100c -- all four elements,
each at its own address, each with its own LFB access.

Still open, measured in the same run:

* the vector store's walk reaches 0x2000 and 0x2008 but not 0x2004/0x200c, so
  two of its four beats are still mis-addressed and `R2B dst 2000` stays zero.
  The store's beats are taken (`vlsu_create_wdata_en`, `dc_st_wdata_ready`) but
  the walk does not advance by one element between them.
* the load is walked a second time afterwards (0x1000/0x1008, nine accesses
  each), which is the DC/AG replay loop of step 2n coming back once the
  sequencer has finished -- the instruction is not retired after the last
  element.

Two more facts from the flip attempt, both measured:

* R2 and R3 fail with the switch on (`RVV_R2_FAIL out0=0`, `RVV_R3_FAIL beat=0
  got=0`).  Their operands are preloaded into the private `RVV_MEM` by the
  testbench, and a vector load with the switch on reads system memory instead.
  They have to be ported to seed their data with scalar stores into `RTL_MEM`
  before the switch can stay on; the switch is back at 0 so the tree is green.
* `idu_lsu_ex1_vsew`/`vlmul` still come from the 0.7.1 `cp0_idu_vsew[1:0]` view
  instead of from the RVV decoder, so the walker's element size and the AG's are
  fed from two different places.  Then `idu_lsu_ex1_vsew`/`vlmul`, which still come from the 0.7.1
`cp0_idu_vsew[1:0]` view instead of from the RVV decoder -- the walker's element
size and the AG's are then fed from two different places.  After the flip: mask
and tail, `vstart` on a restart, and the acceptance program.

## First slice (R2b-1 / R2b-2)

1. `aq_rvv_lsu_if.v`: one outstanding element, unit-stride, naturally aligned,
   LMUL=1 scalar `SEW` in {8,16,32,64}, unmasked.  Present a request, receive one
   64-bit beat plus `expt_vld`, return `done`/`trap`.  This is where the sequencer
   already is; what is missing is the request side, not the beat side.
2. `aq_rvv_mem_unit` drives it instead of `mem_*`; the VRF read/merge logic it
   already has stays.
3. The smoke program asserts both directions, at real addresses:
   `sw`/`sw` -> `vsetivli` -> `vle32.v` -> `vadd.vi` -> `vse32.v` -> `lw`/`lw`.
4. `aq_rvv_sim_mem` is deleted from the smoke environment, so the test cannot
   pass through the private RAM.

Then, in order: EEW 8/16/64, all legal LMUL/EMUL, mask and vstart, whole-register
load/store (needed by any context save), page/PMP fault with restart, strided and
indexed, segmented and fault-only-first, and beat coalescing.

## What must not change

The vector instruction still retires as one architectural instruction: splitting
it into element accesses must not create extra RTU retire events.  That is the
property to assert in the smoke (`rtu` retire count for the program), not to
assume.

## Step 2q -- the AG was walking in the wrong element size, and the beat handshake that is still missing

Two blockers were root-caused with `+RVV_DBG8/10/11` traces on `RVV_R2b`.  The
first is fixed; the second is written down here with the measurements that prove
it, because the first cut of the fix changes the load walk and needs another
pass.

### Fixed: a vector access must not take its SEW from the EX1 slot

`aq_lsu_ag.v` had

    assign ag_sew[1:0] = idu_lsu_ex1_vsew[1:0];

`idu_lsu_ex1_vsew` is `DIS_INT_VSEW`, filled from `cp0_idu_vsew[1:0]` for the
*scalar* issue slot (`aq_idu_id_dp.v:476`, "legacy VPU view").  A vector access
issued from the RVV side does not own that slot, so it read whatever the last
scalar instruction left there.  Measured, before the fix, on the `vse32.v`:
`pipe=3 buf=3 ag=3` (e64) while the sequencer used `sew_r=2` (e32), so

* the walk advanced 8 bytes per element instead of 4 -- accesses at 0x2000 and
  0x2008 only, 0x2004 and 0x200c never issued;
* the sequencer still shifted each element's data by its position inside the
  doubleword, so element 1's beat was presented against 0x2000 (`shift=4
  bytes=f0`) while its own access did not exist yet.

That combination is why `dst` stayed zero: the first element's data went out,
element 1's data was taken by the *previous* element's access, and element 2 and
3 followed the same pattern.

Fix: `aq_lsu_top`/`aq_lsu_ag` take a new input `vlsu_lsu_vsew`, driven in
`aq_core.v` from `cp0_idu_vsew[1:0]` (the RVV vtype, which the decoder and the
beat sequencer already use), and

    assign ag_sew[1:0] = (vlsu_vs_start | vsplit_busy) ? vlsu_lsu_vsew[1:0]
                                                      : idu_lsu_ex1_vsew[1:0];

so the EX1 field still serves scalar accesses and only vector accesses switch.
After the fix the same trace reads `pipe=2 buf=2 ag=2` and the walk visits
`off=0, 4, 8, c` (store) and 0x1000/0x1004/0x1008/0x100c (load).

Negative control: the same program before the change is the failing trace above
(`RVV_R2B_FAIL dest=00 00 00 00 00`), i.e. the test discriminates this fix.

### Still missing: one dispatched beat per element, and data only after the access exists

Even with the SEW correct the store walk does not retire, and the trace says why:

    cycle      event  dc_pa  ele  shift  bytes
    18645000   CREA   1008   0    0      f      <- the store's first create
    18655000   TAKE+CREA 2000 0   0      f      <- element 0: create and data together
    18715000   TAKE   2000   1    4      f0     <- element 1's data, create=0
    18725000   CREA   2000   1    4      f0     <- element 1's access, no data left
    ...
    18865000   CREA   1008   4    0      f      <- an access for element 4, which does not exist

and then the machine stops issuing anything at all: `dc_cur_state=2` forever,
`dc_stage_pipedown=0`, `dc_stb_req=0`, while `ag_pipe_inst_vld=1` and
`ag_self_stall=0`.  The DC is holding one store access that will never be given
data, and the LSU -- scalar loads included -- is blocked behind it.

Three facts from the traces that the next pass has to build on:

* `ag_dc_inst_vld_dp` is a *level* while the request-buffer entry is replayed,
  so it cannot be used as "this element's beat was dispatched".  The event that
  says an access exists is the DC's own `ag_dc_create_vld`
  (`= dc_stage_pipedown & ag_ptw_vld_dp`).  The saved patch exports it from
  `aq_lsu_dc` as `dc_ag_create_vld`; that export is the right signal and should
  be kept, the tree does not carry it yet.
* `dc_stb_req` cannot stand in for it: it is gated by `dc_st_inst`, and a vector
  store is marked by `ag_vfls`, not by the scalar store bit (`dc_st_inst=0`,
  `dc_vfls=1` on a genuine `vse32.v`).
* the sequencer must not present an element's data before the access that
  consumes it exists.  A grant alone (`lsu_vlsu_data_grant`) is not a transfer:
  it is high while the DC merely waits, so `pres_vld && grant` is the take.

The work-in-progress patch is `/grid/yanlu_tmp/r2b_wip_beat_handshake.patch`:
`beat_req`/`beat_disp` on `aq_rvv_lsu_seq`, `S_WAIT` between the RF read and the
store-data presentation, `lsu_stall = busy && (seq_ack || disp_seen)`, and in the
AG `vsplit_no_inst = (vsplit_busy || vec_rb) && !vlsu_beat_req` with `vec_rb` a
register set by `vlsu_vs_start` and cleared by `ag_req_buffer_pop_vld`.  With it
the store stops being dispatched early, but the *load* walk then dispatches
element 1 at offset 0 again (a duplicate of element 0's address), so the offset
install in `aq_lsu_vsplit` and the new `disp_seen` phase interact and that is
where the next pass starts.

### Probe lesson

`$time` in `smart_run/logical/tb/tb.v` is in the module's timescale unit (ns)
while `%0t` prints at the precision (ps).  A time window written from a `%0t`
reading (`$time >= 18835000`) therefore never fires; divide by 1000.

### The DC's store-data window, measured

The first cut of the beat handshake above was taken further on a branch of its
own and measured; it does not converge yet, but it pins down what the store path
has to satisfy.  Everything below is from `+RVV_DBG8/10` traces of `RVV_R2b`
with `rvv_mem_via_lsu = 1`.

The take condition is

    vlsu_create_wdata_en = dc_stage_vld & dc_vfls & !dc_wdata_vld
                           & vlsu_lsu_data_vld            (aq_lsu_dc.v:1526)

so the data is only absorbed while the access is **in the DC stage**.  What the
traces show, cycle by cycle, for `vse32.v v8,(a1)` (base 0x2000, e32, vl=4):

| order tried | what happened |
|---|---|
| data presented as soon as the RF read lands (the committed behaviour) | element 1's data is taken by element 0's access: `TAKE 0x2000 ele=1` while `create=0`, then element 1's own create has nothing left |
| data presented only after `dc_stage_busy` rising (create first) | element 0 works (`TAKE` in the create cycle), element 1's access is created while its RF read still runs, the DC leaves the stage (`dc_stage_vld 1->0`) with `dc_wdata_vld=0`, and the data then lands on an empty stage and is taken by nobody |
| request held until the RF read lands (`beat_req &= data_seen`) | no access is created at all for the store -- the RF read does not complete while `lsu_stall` (which is `vsplit_stall` => `ag_self_stall`) is held.  That is the next thing to look at: either the RF port is blocked by the stall, or `S_REQ`/`S_ELEM` never runs because of it |

Two facts worth keeping:

* `dc_ag_create_vld` (`= dc_stage_pipedown & ag_ptw_vld_dp`) is a **level**: it is
  high for every cycle the DC spends idle with a beat presented.  Any handshake
  that latches "dispatched" from it closes the request before an access exists.
  The unambiguous edge is `dc_stage_vld` going 0 -> 1.
* `ag_dc_inst_vld_dp` is `ag_ptw_vld_dp` in the DC, and `ag_ptw_vld_dp` has
  exactly one consumer, `ag_dc_create_vld` (:1448).  So it *can* be gated by the
  sequencer's request without disturbing anything else -- unlike
  `vsplit_no_inst`, which feeds both `ag_dc_inst_vld` and `ag_dc_inst_vld_dp` and
  therefore also drops the access's validity.

The branch is saved as `/grid/yanlu_tmp/r2b_wip2.patch` (585 lines): sequencer
`beat_req`/`beat_disp`/`data_seen`/`disp_seen` with `st_vld = store_r &
st_fmt_vld & (!stage_busy | disp_seen)`, the take (`dc_vlsu_wdata_take`) as the
acknowledgement, `dc_stage_busy` and `dc_ag_create_vld` exported from the DC,
and the create gated by the sequencer's request on both `ag_dc_inst_vld` and
`ag_dc_inst_vld_dp`.  With it the load walk is exact (four elements, offsets
0/4/8/c) and element 0 of the store is written; the missing piece is the window
between the RF read and the create.

### Step 2t -- the store walk works now; the data is stale, and that is a VRF hazard

The beat handshake above was carried to the point where the store path is
architecturally correct and the remaining defect is upstream of the LSU.
Measured with `+RVV_DBG8` on `RVV_R2b` (`vse32.v v8,(a1)`, base 0x2000, e32):

    16675000 TAKE dcpa=2000 ele=0          0x2000
    16735000 CREA dcpa=2000 ele=1 off=4     0x2004
    16755000 TAKE dcpa=2000 ele=1
    16815000 CREA dcpa=2000 ele=2 off=8     0x2008
    16835000 TAKE dcpa=2008 ele=2
    16895000 CREA dcpa=2008 ele=3 off=c     0x200c
    16915000 TAKE dcpa=2008 ele=3

All four elements are created and taken at the right addresses and byte lanes,
one access each, and the line is written to the bus once (awvalid/wvalid/bvalid
at 16965000..16985000).  `RTL_MEM` still reads zero, and `+RVV_DBG12` says why:
the data handed to the STB is zero --

    16685000 S stbr=1 pa=2000 bv=f wdvf=1 stw=0000000000000000 vlw=0000000000000000

`+RVV_DBG13` then shows the vector RF read returning the *pre-add* value, and the
add's result arriving two elements later:

    16585000 R rden=1 bank=0 row=c dw=0000000000000011     <- store reads v8[0] = 0x11
    16705000 R rden=1 bank=0 row=c dw=0000000100000012     <- vadd.vi result 0x12 lands later

so the element presented to the LSU is stale (or zero), and v8's upper element of
each bank is 1 rather than 0x23/0x45, i.e. the add itself read a half-updated
register.  That is a read/write hazard on the vector RF between the ALU writeback
and the LSU's per-element read, not an LSU defect: `rvv_seq_rd_en` and the
engine's writeback are not ordered by anything today (`aq_core.v:2767` reads
`rvv_unit_ext_rd_data` straight through).

Two smaller things seen on the way, both now fixed in the saved patch:

* the AG popped its replay entry on `vsplit_last` while the last element was still
  waiting to be dispatched, so `ag_pipe_dp_sel` fell to 0 (the scalar issue slot
  is empty for a vector access) and the last element could never be created: the
  entry must only be popped in the cycle its beat is created (`vec_pop_ok`).
* `ag_pipe_inst_st = ag_pipe_func[0]` is the *scalar* slot's store bit, so a
  `vse32.v` reached the DC with `dc_st_inst=0, dc_vfls=1`.  It takes the
  sequencer's `beat_store` now, the same way `ag_sew` takes `vlsu_lsu_sew`.

Saved as `/grid/yanlu_tmp/r2b_wip3.patch` (554 lines).  With it the load walk and
the store walk are both exact; what is left is ordering the vector RF read
against the vector ALU's writeback.
## Step 2u -- the RF port contract, measured cycle by cycle

The remaining "the store data is stale" turned out to be four separate defects
in how the vector RF port is used, all found by probing the R2b walk rather than
by reading the code.  Each one is measured, fixed, and covered by a unit test
that fails when the fix is reverted.

### 1. The RF read is valid only in the cycle its enable is high

`aq_core` gates the port with `rvv_ext_rd_en = rvv_seq_rd_en ? (4'b0001 << bank)
: 0`, so `rvv_unit_ext_rd_data` is zero once the one-cycle enable drops.
`aq_rvv_lsu_rw` merged in `S_RESP`, one cycle after the enable, and read zero:

```
12225  S_RD    rd_dw = 0000000000000011      (ele1 reads the beat)
12255  S_WR    wdw   = 0000002200000000      (the low half was merged from 0)
```

so element 1's write wiped element 0's.  The doubleword is now latched in `S_RD`
(`rd_lat`) and both the merge and the store extraction work from the latch.

### 2. The RF write has no byte enables

`rvv_ext_we` is one bit per bank (`aq_core.v:2766`); there is no byte-enable
port, so `wr_bytes` is documentation only.  A write of `0x00000022_00000000`
replaces the whole doubleword.  Every write is therefore a complete merged word,
and the merge must always include the bytes the element does not own.

### 3. `ele_mask` was a byte enable used as a bit mask

```
wire [7:0]  sel      = 8'hff >> (8 - (4'd1 << sew));   // byte enables
wire [63:0] ele_mask = {56'b0, sel};                   // ... used as bits
```

For e32 that masks to `0xf`, so the element `0x00000012` became `0x00000002` and
the store presented `0x00000002_00000002`.  Memory got `01 00 00 03 00` instead
of `12 00 00 23 00`.  `ele_mask` is now the element's own bits; `sel` stays the
byte enable and is what `aq_rvv_lsu_wdata` rotates.

### 4. The load merge put every element in bank bytes 0..3

`ld_bytes` is relative to the *element* (`0fh` for every e32 element) while
`ld_data` is the doubleword at its own byte positions, so
`merged[b] = ld_bytes[b] ? ld_data[b] : rd_dw[b]` sent every element to the low
half and left the high half of each bank unwritten (post-add `v8` was
`{0x00000001, 0x00000012}` per bank).  The merge now puts element byte `j` at
bank byte `boff + j`, taken from beat byte `boff + j - beat_shift`:

```
12255  wdw = 0000002200000011     (ele1: both halves, one complete word)
16545  wdw = 0000000000000033     (ele2, its own beat at last)
```

`beat_shift` is the byte offset of the beat's *first* element, which is what the
DC aligns the doubleword to (`data_align` rotates by `data_shift[2:0]` of the
access in the align stage when the beat registers).  With the vector base 8-byte
aligned it is 0; `aq_lsu_vsplit` already carries `base_off(ag_addr[2:0])`, so an
unaligned base needs that value plumbed here.

### 5. Deliveries have to be paired with elements, not with levels

The DC presents one doubleword per element access, but the delivery lands after
that element has finished, and the byte mask is non-zero only on the one that
first carries the beat:

```
ele0  dvld=1 dabytes=0f dada=<0x1000>     ele1  dvld=1 dabytes=0f dada=<same>
ele2  dvld=1 dabytes=00 dada=<stale>      ele3  dvld=1 dabytes=0f dada=<0x1008>
```

So "the level is high", "the level just rose" and "the mask has bytes" all
mis-attribute it.  Each element creates exactly one access and each access
produces exactly one delivery, in order, so the Nth delivery belongs to the Nth
element after `vstart`: the sequencer counts deliveries, keeps the index the
latched doubleword belongs to, and an element merges only when that index is its
own.  Every access here is element sized, so the element's own `sel` bytes are
the mask (`aq_rvv_lsu_wdata` and the merge both want that).

### 6. Two slot-identity bugs on the store side

* `rvv_lsu_seq_store = idu_lsu_ex1_func[0]` is the *scalar* slot's store bit, so
  `vse32.v` walked as a load.  It decodes the vector instruction's opcode now
  (`0100111`).
* the DC takes an access's identity out of the func (`dc_vls <=
  ag_ptw_func[FVLS]`, `dc_st_inst = !dc_func[3] & dc_func[0]`) and the AG drove
  it straight from the slot, which is stale for a replayed beat: every store
  element reached the DC with `vfls=0 sti=0`, so `vlsu_create_wdata_en` never
  fired and `dc_stb_req` never asked for anything.  The AG overlays FVLS and the
  direction from `vlsu_beat_store` while `ag_pipe_vls` is set.

### 7. The replay entry has to pop after the walk, not before it

`vec_pop_ok = !(vsplit_busy || vec_rb) || ag_dc_inst_vld` can never become true
again once the walk's last element is acked (`vsplit_busy` has fallen, `vec_rb`
is still set, and the create pulse is long gone), so `ag_req_buffer_vld` stayed
high, `lsu_idu_full` stuck at 1 and the *next* vector access never got the LSU's
EX1 slot: `rvv_lsu_seq_req=0`, `idu_lsu_ex1_sel=0`, nothing issued.  The last
element's acknowledgement is latched and re-arms the pop.

## What is still missing

With all of the above the walk is exact in both directions and the data is
correct, but one ordering defect remains and it is the last thing between this
and `RVV_R2b_PASS`:

* **the vector RF read is not ordered against the vector engine's writeback.**
  Measured: `vse32.v` read `v8[0]` before `vadd.vi` had written it and got
  `0x00000011`, while `v8[1]` read 120 cycles later was correct, so memory ended
  up `11 00 00 23 00` where it should be `12 00 00 23 00`.  Gating the walk on
  `rvv_vec_score_ok` does not help (it is already 1: `rvv_unit_inst_done` is
  earlier than the last writeback), and gating on `!rvv_unit_busy` deadlocks --
  `rvv_unit_busy` is 1 for as long as the access itself sits in EX1, which is a
  different meaning.  The next step is a real interlock between the engine's
  write port and the sequencer's read/write pair, and the honest statement of it
  belongs with the switch.

Because of that the switch `rvv_mem_via_lsu` stays **0** in the committed tree:
every block above is fixed and unit tested, the sequencer is simply never
started, and `R2`/`R3` keep taking their operands from the vector side's own
simulation RAM.  Turning the switch on needs that rework (scalar stores seed the
operands into the shared address space) plus the interlock above.

## Step 2v -- the engine interlock, and the switch turned on for the first time

### The interlock (fixed here)

Step 2u ended with "the vector RF read is not ordered against the vector
engine's writeback".  The reason `!rvv_unit_busy` could not be used as the
*dispatch* gate is that `rvv_unit_busy` is high for as long as the vector access
itself sits in the LSU's EX1 slot -- i.e. for the whole time the access that is
being gated has not been taken yet, so gating on it deadlocks (measured:
`req=0 iss=0 ready=1` for 200us).

So the wait goes *inside* the sequencer, where the instruction has already been
accepted and only the RF port is held:

    S_IDLE --start--> eng_idle ? S_REQ : S_WAITENG
    S_WAITENG: if (eng_idle) state <= S_REQ;

`aq_core` drives `eng_idle` from `!rvv_unit_busy`, which is exactly the "no
writeback in flight" fact the read has to be ordered against.  The unit test has
a directed case for it (arm the walk with `eng_idle = 0`, hold it, then let it
go) and the negative control -- putting `state <= S_REQ` back -- fails it:

    FAIL the RF while the engine was busy: sew=2 vl=2 vs=0 store=0 n_ack=0 n_st=0 n_rd=1
    FAIL: aq_rvv_lsu_seq 1 errors of 6277 checks

With the gate: `PASS aq_rvv_lsu_seq 6277 checks`.

### The switch on, measured

`rvv_mem_via_lsu = 1` for one build, R2b's program
(`sw x4 -> vsetvli -> vle32.v -> vadd.vi -> vse32.v -> lw x4`):

    R2B src 1000: 11 22 33 44 | 00 00 00 00
    R2B dst 2000: 12 00 23 00
    R2B sig 3000: 0000 0000 0000 0000 vs=11

The source is the *scalar* stores' data, read by a vector load through the real
LSU, D-cache and address space -- that half of R2b works now, and it is the first
time it has.  What is still wrong is the layout of the walk, and the three
defects below are what `+RVV_DBG22` / `+RVV_DBG23` measured.

### 1. `bytes_vld` is zero for every element that is not in the low lanes

    ag_dc_bytes_vld = ag_pipe_vls ? ag_pipe_bytes_vld & bytes_vld_vmask
                                  : ag_pipe_bytes_vld;

`bytes_vld_vmask` is `vsew_elem_mask`, built at `ag_addr[2:0]` (correct: the
element's own lanes), but `ag_pipe_bytes_vld` is built from the *low end* of the
doubleword (0x0f for a 4-byte access).  ANDing the two gives 0 for an element at
offset 4, which is what the DC then registers:

    12235000 ... pa=1000 bv=0 ...     <- element 1 at 0x1004
    12345000 ... pa=1008 bv=f ...     <- element 2 at 0x1008

A store with `dc_bytes_vld = 0` writes nothing, which is why the destination has
only every other element in it.

### 2. the DC's address for a vector access is the *beat* base, not the element

    assign ag_dc_addr[3:0] = ag_pipe_unit_stride ? hint_addr_low[3:0]
                                                : ag_pipe_addr[3:0];

and `hint_addr_low` clears the low three bits (`max_access_size` = DWORD).  So
the DC sees `dc_pa = 0x1000` for both element 0 (offset 0) and element 1 (offset
4); which byte lanes the element occupies is carried *only* by `bytes_vld` and
by `data_shift`.  The element-per-access model this sequencer walks in has to
say that explicitly and currently does not.

### 3. `vlsu_buf_stall` = 0 removes the only wakeup a vector load has

    assign dc_ld_reply  = ... | dc_vfls & vlsu_buf_stall;
    assign dc_wakeup_imm = dc_st_inst & !dc_st_wdata_ready |
                           dc_ld_inst & dc_vfls & vlsu_buf_stall;

With the switch on the 0.7.1 VPU no longer drains its own buffer, so its stall
was tied low -- and that is half of the vector load's reply/wakeup pair.  In
parallel, `lfb_dc_uncmplt_vreg` is a *global* OR over the LFB entries
(`|dc_hit_lfb_vreg`, "some entry holds a live vector load"), so a cache-hit
vector access can be told to freeze without any entry of its own to wake it:

    12345000 D st=1 reply=1 ...      <- created, forced to reply
    12355000 D st=2 reply=1 wkup=0   <- FRZ, and it stays there forever

Measured: the third element's access (0x1008) never gets a wakeup, the walk
never gets its delivery, and the vector load only ends because the program's
next instruction eventually retires.  Element 3 is then never issued at all:
`vsplit_last` had already fired, so the AG wrapped its address to 0 while the
sequencer still had one element to store (`stt=3`, `addr=0`, `breq=1` forever).

### What this means for the next step

An element per access fights the AG/DC plumbing, which is beat oriented:
address aligned to the doubleword, `bytes_vld` a beat lane mask, `data_shift`
the element's slot inside the beat, and one LFB entry per vector access.  The
next step is therefore beat granularity, which is what `aq_lsu_vsplit`'s
`per_beat` was for:

    n(i)        = min(per_beat - slot(i), rem - i)     elements this beat
    step        = n << log2(elem_bytes)
    bytes_vld   = lane mask of those n elements at slot(i)
    st data     = the beat's doubleword, shift 0
    load merge  = copy the beat's n elements in one RF read/write pair

With that the walk is two accesses for `vl=4, e32` (0x1000 and 0x1008) instead
of four, `bytes_vld` is never zero, and `vsplit_last` fires on the beat that
really ends the vector.

## Step 2w -- the sequencer walks beats, and two AG liveness bugs it exposed

### What changed

`aq_rvv_lsu_seq` counted elements; it now counts beats, because that is what the
path around it works in (one AG access = one doubleword, the mask is that beat's
lanes, one DC reply per access):

    per_beat = 8/4/2/1 for e8/e16/e32/e64
    slot     = (ele - vstart) mod per_beat
    n        = min(per_beat - slot, vl - ele)

per beat: one RF read (`aq_rvv_lsu_rw`, addressed with the *doubleword's* first
element so the byte offset inside the bank is 0), and for a load one
read-modify-write pair over the beat's lanes; for a store the beat's doubleword
as it comes out of the RF, unshifted, masked with the beat's lanes (the elements
are already in their slots).  `aq_rvv_lsu_wdata` is no longer instantiated by the
walk -- its element-level formatting is the thing the beat replaces.

Unit test: 6877 checks over (sew, vl, vstart, store).  The properties are the
beat ones: the beats start at vstart and cover vstart..vl-1 exactly once, one
`seq_ack` and one presentation per beat, `vl <= vstart` retires with no beat, and
the presented mask/shift are the beat's.  Negative controls: forcing `n = 1`
gives "2 RF beats for 1 beats" from the first case, and using the element mask
for `st_bytes` fails "store mask 01 is not the beat's lanes 03".

### Two AG bugs the beat walk exposed

**1. the replay entry popped without a beat being presented.**
`vec_pop_ok` accepted `ag_dc_inst_vld` alone, which is "the AG *could* present a
beat", not "it is presenting one".  A store reads the beat out of the VRF before
it asks for the beat, so there are cycles where the entry was popped in that
gap: measured, the second beat of a `vse32.v` was created with `pa = 0` (`+RVV_DBG24`: `pop=1`
in a cycle with `breq=0`), because base and offset had both fallen back to the
live IDU slot that no longer exists.  The vector arm now requires
`vlsu_beat_req`.

**2. `vec_last_acked` outlived its access.**
It was cleared only by the pop, so it stayed set across accesses and satisfied
`vec_pop_ok` for the next access's beats -- the same premature pop, one
instruction later (`+RVV_DBG24`: `la=1` three cycles before the first beat of
the store was even requested).  It is now also cleared by `vlsu_vs_start`.

### Measured with the switch on

    R2B src 1000: 11 22 33 44 | 00 00 00 00
    R2B dst 2000: 12 23 12 23
    R2B sig 3000: 0000 0000 0000 0000 vs=11

The vector load still reads the scalar stores' data out of the shared address
space, and now the **first beat of the store lands byte-exactly**: `0x12` and
`0x23` at 0x2000 and 0x2004, from `v8[0]=0x11, v8[1]=0x22` after `vadd.vi`.  No
earlier version got a second element into its slot.

### The one remaining blocker: the second beat of a line reads the first half

    +RVV_DBG15  12275000 L pa=1008 rawdata=… shift=8 dcdshift=8 rshift=8 bv=ff size=2
    +RVV_DBG22  12275000 A … lv=1 ld=00000011 …

`ld` for the access at 0x1008 is the line's *first* doubleword, so the store then
writes `12 23` again at 0x2008 instead of `34 45`.  The cause is in the LFB, not
in the walk:

    assign lfb_dc_data = ldbus[`LSU_LD_ADDR_3] ? rdata[127:64] : rdata[63:0];

`LD_ADDR_3` is latched **per LFB entry**.  The first beat's miss fills the line
and the entry keeps `ADDR_3 = 0`; the second beat's access to the same line hits
that entry (`lfb_dc_hit_idx`) and is answered with the entry's half.  The
`data_shift` that would have said "8 bytes in" (= `ag_addr[3:0]`, measured 8) is
applied as a 64-bit rotate (`data_shift[2:0]`), which cannot move a byte across
the half boundary, so nothing corrects it.

That is C906's own LFB behaviour, and it wants a decision rather than a patch:
either the LFB answers a hit with the *requesting* access's `ADDR_3` (one line,
two halves, per-reply selection), or a vector access may only ever take one
doubleword per line while its entry is live -- which would mean the beat walk has
to interleave the walk to different lines, i.e. reorder, and that is worse.
The first is the honest fix and it is one signal: select with `dc_pa[3]` on the
reply path instead of the entry's latched bit.

## Step 2x -- review decisions, and the fence acknowledgement fixed

### Decisions taken from the review (recorded so they are not re-litigated)

**The LFB reply path is not switched to the live `dc_pa[3]`.**  An LFB reply is
asynchronous: the data returns when it returns, and the DC stage may by then be
working on a different access.  Selecting the 64-bit half with the *current*
address would fix this RVV case and break the scalar non-blocking load that the
same reply is owed to.  The identity of a *cache line* and the identity of the
*load request waiting for it* are two things, and the fix has to keep them apart:

| plan | what it does | when |
|---|---|---|
| LFB0 | wait for the previous refill to complete; the next beat re-accesses the cache | the functional baseline for R2b |
| LFB1 | request-specific half selection carried in the entry | performance, later |
| LFB2 | several waiters per line, each with its own half and byte mask | later, with the generator |
| live `dc_pa[3]` | global replacement of the reply select | rejected |

**`vstart` and the RF beat address are two coordinate systems.**  `aq_rvv_lsu_seq`
currently derives the RF doubleword from the element index *relative to vstart*
(`rel & (per_beat-1)`), so for `e32, vl=4, vstart=1` it computes `ele=1 ->
slot=0 -> beat_ele=1`, i.e. a full-doubleword access starting at element 1, which
is not an RF beat boundary and whose byte offset inside the bank is 4, not 0 --
exactly what the module's own comment says must not happen.  The two must be
derived separately:

    rf_offset  = i * EEW/8                      (element index, absolute)
    mem_beat   = (base + i * EEW/8) rounded down to 8 bytes

and `aq_lsu_vsplit` has the same defect from the other side: it computes the
memory slot from `slot0 + ele_idx` (vstart-relative), which only coincides with
the address-based slot when `vstart * EEW` is a multiple of 8.

**One beat descriptor as the contract.**  The AG (`ele_idx`, `cons`, `slot_i`) and
the sequencer (`ele`, `beat_no`, `slot_b`) must not each derive the beat boundary
-- they will disagree exactly where the base or vstart is not beat aligned.  The
intended interface:

    first_element, element_count, mem_address,
    mem_byte_enable, rf_byte_enable, last

**The sequencer's trap path is not architectural yet.**  `rvv_lsu_seq_trap` and
`rvv_lsu_seq_vl_upval` are produced but the bridge still takes the old simulation
memory unit's `rvv_mem_trap`, and a plain OR is wrong because the old path reports
it as an illegal instruction.  Page/access fault cause, `mtval`/`stval`, partial
completion of `vstart`, and clearing `vstart` on normal completion all belong to
that path.

**Response attribution is bring-up grade.**  `lsu_data_vld && !lsu_data_vld_q`
plus a delivery counter requires a low cycle between replies and assumes every
reply belongs to the current walk.  The target interface is
`resp_valid/ready/owner/tag/data/byte_mask/fault`; one outstanding vector request
is fine until then.

### Fixed here: the fence acknowledgement did not look at in-flight accesses

    assign lsu_cp0_fence_ack = lfb_xx_idle & icc_xx_idle & stb_xx_idle & vb_xx_idle;

Four queues, and nothing else.  A store that has been dispatched but has not
reached the STB yet is in neither of them -- it is in the AG's pipe or in the DC
stage -- so the fence could be acknowledged before that store existed and then be
overtaken by it.  This is the scalar core, not RVV, and it is a P0 for the same
reason the last STB fix was: ordering is what everything later (RVV/scalar
ordering, RVWMO, AMO/LR/SC, cache management, non-blocking LSU) stands on.

The ack now also requires the DC stage empty and the AG's pipe empty, and holds
for two consecutive quiet cycles:

    wire lsu_fence_quiet = lfb_xx_idle & icc_xx_idle & stb_xx_idle & vb_xx_idle
                         & dc_xx_no_op & ag_xx_no_op & biu_lsu_no_op;
    assign lsu_cp0_fence_ack = lsu_fence_quiet & lsu_fence_quiet_q;

`biu_lsu_no_op` is added because `lsu_cp0_sync_ack` -- the stronger statement the
core already trusts for `fence.i`/`sfence`-class ordering -- includes it and the
fence ack did not.  The extra cycle costs one cycle per fence and closes the
hand-off cycle in which an access leaves the AG pipe and has not yet appeared in
the DC stage, which checking the two levels in the same cycle cannot.

## Step 2y -- the register offset and the memory beat are two coordinates (item 4.1)

A vector walk carries three quantities that look like one.  They are not:

    rf_offset(i) = i * EEW / 8                 position in the register group
    mem_byte(i)  = base_off + i * EEW         position in the access's range
    beat(i)      = mem_byte(i) / 8            the doubleword to touch

`rf_offset` depends on the element index alone and knows nothing about the
address; `beat` is where the address puts the element.  Both sequencers used one
number for both, and counted the element from `vstart` instead of from element 0
of the group:

    aq_lsu_vsplit.v:  slot_i = (slot0_b + ele_idx) % per_b     ele_idx relative to vstart
    aq_rvv_lsu_seq.v: slot_b = (ele - vs_r) & (perb - 1)       same mistake, core side

With `SEW=32, vl=4, vstart=1` the first beat was taken at `slot 0`, so the beat
covering element 1 was addressed as if it started at a doubleword boundary: the
register file places element 1 at bytes 4..7 of the group's first doubleword, and
a beat that thinks it starts at slot 0 reads element 0.

**What changed.**

* `aq_lsu_vsplit` indexes by the absolute element: `ele_idx` is initialised to
  `vstart`, the beat's element count is `min(per_beat - slot(i), vl - i)`, and
  `last` is `i + n(i) >= vl`.
* The memory axis advances one doubleword per beat, always: `step = 8`, not
  `n * EEW`.  Those two are equal only when the beat is full *and* the base is
  doubleword aligned, which is exactly the case that hid the difference.
* Element `vstart` can sit in a later doubleword than element 0 (a misaligned
  base with a vstart past the boundary), so the first beat cannot use the
  instruction's own offset.  `start_off = 8*(mem_byte(vstart)/8) - base_off` is
  the distance to the containing doubleword, 0 while `vstart` is still inside the
  doubleword the access address sits in.  `aq_lsu_ag` adds it in place of
  `ag_offset_aft_shift` for the first beat and installs it into the request
  buffer entry as the access is created, so every later beat, which runs out of
  that entry, already carries its own offset.
* `aq_rvv_lsu_seq` derives its slot the same way, `slot_b = ele & (per_beat-1)`,
  and `vs_r` is gone: nothing in the block needs `vstart` any more, because every
  index it uses is absolute.

**Evidence.**

`tb_aq_lsu_vsplit` is exhaustive over (sew, vl, vstart, base offset) and checks
the properties rather than golden vectors: the beats cover `[vstart, vl)` by
absolute index with no gap and no repeat, `acc_cnt` is the element's own slot,
the beat's address is the doubleword holding its first element, `base_up` fires
once, `offset_up` moves the address when the beat starts mid-doubleword, and
`start_off` is the distance to the containing doubleword.  The AG's own address
model is reproduced in the testbench, so a missing `start_off` shows up as a beat
issued at the wrong doubleword.

Negative controls, run by compiling the old behaviour back in:

| variant | result |
|---|---|
| absolute element index replaced by `vstart`-relative | 105304 failures |
| `start_off` forced to 0 (instruction offset only) | 964 failures |
| both | 106268 failures |
| neither | PASS |

`tb_aq_rvv_lsu_seq` models the beat walk the same way (6997 checks) and fails 501
times with the relative slot restored, first at `sew=2 vl=17 vstart=15`.

The three gates stay green: `unit regression: 71 passed, 0 failed`, `PASS core
lint (0 errors, 238 warnings, none above baseline)`, `RVV_R2_PASS` + `RVV_R3_PASS`.

## Step 2z -- LFB0: what the probes show, and why it is not in the tree yet

The second beat of `R2b` still reads the first doubleword of its line, so the
destination ends up as `12 23 12 23` where `12 23 34 45` is correct.  The review
asked for LFB0 (wait for the fill, then re-access the cache) rather than
selecting the reply half from the live `dc_pa[3]`, because a reply belongs to the
request that created the entry.

Two additions were tried and taken back out again, because neither changed a
single byte of the result:

* masking the LFB's DC-side hit (`lfb_dc_hit_idx`, `lfb_dc_uncmplt_vreg`) with
  "the entry's address bit 3 equals this request's", plus `!mismatch` on the three
  `dc_ld_reply` terms that can serve a vector load from a fill;
* holding the next beat until the fill buffer is empty (`lfb_xx_idle` into
  `beat_req`), which is LFB0 stated directly.

What the opt-in probes (`+RVV_DBG25`, `+RVV_DBG26`, both added here) show for the
current tree:

    beat 0  pa=1000  entry created, `dvld=1 lsel=1` -> delivery, entry pops
    beat 1  pa=1008  miss + queue hit (`idx=1`) -> accepted on the spot
            `dvld=1 lsel=1 data=0000_0022_0000_0011`   <- the *low* doubleword

so the beat is not being served by the cache and not by the entry that carries
its own half either: it is served by a fill whose `LD_ADDR_3` says 0 while the
request's `dc_pa[3]` says 1.  `+RVV_DBG26` shows a second entry (`ent=0x02`)
appearing around the time the first one pops, with `wb` set for both, which
points at a prefetch entry (`lfb_create_pf = !dc_sel`) rather than at the vector
beat's own fill.

That is a different defect from the one the review described, and it is the one
the review's other point predicts: until a response carries the identity of the
request it answers (`resp_owner`/`resp_tag`, item 4.4), "the line is in the
cache", "someone is waiting for the line" and "this reply is mine" cannot be
separated, and every fix is a guess about which entry the DC happened to hit.
The next step is therefore to name the entry in the probe (index, `ldbus`
`LD_ADDR_3`, `create_pf`) and to tag deliveries by owner, rather than to keep
adjusting the reply select.

## Step 2aa -- the fill buffer's identity was the line, not the request (R2b passes)

`RVV_R2b_PASS`, destination `12 23 34 45`, `sig` word `5a5a` -- with
`rvv_mem_via_lsu = 1`.  Two defects in the fill buffer's entry explain every
symptom the review attributed to the 128-bit reply split, and one of them also
changes what the right fix is.

### 1. A vector load "hit" every vector entry, whatever line it was for

    assign dc_hit_lfb_vreg_x  = lfb_entry_vld & lfb_ld & lfb_vls & !lfb_pf;

No address term at all.  Its siblings compare (`dc_hit_lfb_idx_x` compares the
line index, `dc_hit_lfb_addr_x` compares `pa[21:6]`), so this one was almost
certainly meant to as well: as written, a vector beat merges into whichever vector
fill happens to be in flight and takes that line's data.  It now requires the same
line index.

This guard is not what makes `R2b` pass -- the run is identical with it removed --
and that is recorded here rather than left implicit: it is the one vector hit
signal that did not compare addresses, and merging into an unrelated line is a
wrong-data path no current test reaches.

### 2. The half came from the entry's creating address, but the walk's beats do
###    not all want that half

    lfb_entryx_ldbus[`LSU_LD_ADDR_3] = lfb_pa[3];

The AXI response is one 128-bit beat holding both doublewords of the line, and
`ldbus[LSU_LD_ADDR_3]` says which half this request gets -- taken from the address
that *created* the entry.  A vector walk issues several beats against one line:
the beat that created the entry wants its own half, and the next beat wants the
other one, so it is served the creating beat's doubleword.  That is exactly what
`+RVV_DBG27` shows:

    create entry for pa=0x1000   (crtpa3=0)
    delivery to the same beat    data=0000_0022_0000_0011   low half, correct
    beat pa=0x1008 hits it       data=0000_0022_0000_0011   low half, WRONG

The entry now carries the identity of the request it is serving: `lfb_dc_a3` is
latched from the creating address and updated by whichever request merges into the
entry afterwards, and the split uses that instead of `lfb_pa[3]`.  One register is
enough because the DC serves one request at a time.

### Why this is not LFB0

The review proposed LFB0 -- wait for the refill, then re-access the cache, where
`dc_pa[3]` picks the half -- and rejected selecting from the live `dc_pa[3]` in
the reply path.  Both parts of that are right, but LFB0 cannot work in this
configuration, and `+RVV_DBG28` says why:

    pa=1000 ca=1 hit_raw=0 hit=0 miss=1 dcen=0

`cp0_lsu_dcache_en` is 0, so `dc_cache_hit = dc_cache_hit_raw & cp0_lsu_dcache_en`
is zero for every access: the DC never reads the cache, and the fill buffer is the
only data source.  "Wait for the fill and re-read the cache" would wait forever.
So the per-request half is a functional requirement here, not the LFB1
performance step; LFB1's full form (several waiters per line, each with its own
half and tag) is still what replaces this single register when the walk can have
more than one request outstanding.

`RVV_DBG27` also shows the duplicate create that made the wrong half visible in
the first place: beat 0 is created at 12065000, its data is delivered at 12155000,
entry 0 pops at 12165000, and the *same* access is created again at 12175000
(`reqvld` pulses, `crtpa3=0`).  That replay is what puts an entry with the low
half in the way of the high-half beat.  It is a separate defect (the DC re-executes
a beat that has already been replied to) and it wants item 4.4's response identity
to be fixed properly; the fix above makes the half independent of it.

## Step 2ab -- what stands between R2b passing and the switch being the only path

`rvv_mem_via_lsu = 1` makes `RVV_R2b` pass (`dst 12 23 34 45`, `sig 5a5a`).  It
does not yet make the rest of the gate pass, and the reason is worth writing down
because it is not the fill buffer.

`RVV_R2` fails with the switch on: `2000=00 00 00 00`.  The vector store writes
nothing, and `+RVV_DBG8` shows why -- the walk itself is wrong for that program's
form of the instruction:

    vsetvli x0, t0, e32, m1   (R2)      vs    vsetivli ..., e32, m1, tu, mu  (R2b)
    vle32.v v1, 0(a0)                   vle32.v v8, (a0)

    create dcpa=0000 ele=0  ...          <- several beats addressed at 0
    create dcpa=1000 ele=0
    create dcpa=1000 ele=2 off=8         <- offset 8 computed but not applied
    create dcpa=1008 ele=4 bytes=00      <- one beat past vl = 4

Three separate observations: beats addressed at 0 before the access gets its
base, a beat whose replay offset is 8 while the address stays 0x1000, and a beat
beyond `vl`.  R2b's program shows none of them because it uses `vsetivli` with
`tu, mu` and a single vector access, so the R2b pass says the beat protocol works
for one access; it does not say the AG applies the replay offset for every form of
the instruction, nor that the walk stops at `vl`.

Moving R2/R3 onto one address space is therefore two things, and only the second
is mechanical:

* the operand image at 0x1000/0x1010/0x1020 has to be in system memory and the
  result check has to read system memory (0x2000, in `RTL_MEM.ramN` byte lanes).
  This was written and is what turns R2's failure into a readable one;
* the walk has to be right for `vsetvli`-form accesses and it has to stop at `vl`.
  Until it is, the switch stays 0 in the committed tree and R2/R3 continue to run
  against the vector side's own array, which is the honest state: one address
  space is proven for the R2b program, not yet for the others.

## Step 2ac -- two vector accesses in a row are what the beat handshake cannot do

With the switch on, R2's failure is not the walk and not the fill buffer.  Moving
the operand image into system memory (0x1000/0x1010, checked through
`RTL_MEM.ramN`) shows the first load working end to end:

    beat 0  addr=1000  delivered ld=00000001   element 0 = 1
    beat 1  addr=1008  delivered              element 2 = 3
    store   addr=2000  completes, 2000 = 01 02 03 04

The destination is `01 02 03 04` -- the *loaded* values, not the sum.  R2 has two
`vle32.v` before the `vadd.vv`; the second one never finishes.  `+RVV_DBG22`
shows its access sitting in the DC stage for good while the store walks:

    13925000 A stt=1 ... addr=2000 | pa=1010 bv=f sv=1 cr=0 stageb=1
    (pa stays 1010 through the whole store walk)

so `v2` is 0 at the add and `v3` = `v1`.  `RVV_R2b` passes because it has a single
load, and a single access never has to share the stage with the one before it.

The beat handshake is the reason.  Each beat's "my access now exists" is
`disp_seen`, a rising edge of `dc_stage_busy`; the intended signal is
`beat_disp`, and `beat_disp` is `dc_ag_create_vld`, which **has no driver at all**
in `aq_lsu_dc.v` -- the sequencer has been watching a constant since the block was
written.  Wiring it to `ag_dc_create_vld` (the documented meaning: an access is
being created this cycle) makes it rise, but it is a level that is also high while
the DC idles between accesses and while `ag_ptw_pa` is still 0, so latching it for
`disp_seen` closes `beat_req` before the request was ever made -- measured as
`ds=1 pa=0 stageb=0 breq=0` held forever from the first beat.

A store may not be created while the stage holds the previous access either, and
gating `beat_req` on an idle stage for stores does fix the store (the run above
writes 0x2000 correctly).  It does not fix the second load, which needs the stage
for itself and gets no reply for the access that is already there.

None of these three attempts is in the tree: each was tried on top of the switch
and each leaves at least one vector access unserved, and a change that cannot be
shown to fix or to preserve anything does not belong in it.

The conclusion is the one the fill buffer already taught: the sequencer is
inferring "the access in the DC stage is mine" from the stage's *occupancy*, and
occupancy is not ownership.  Two accesses in a row make the difference visible.
What the block needs is the identity of the access it presented --
`resp_owner`/`resp_tag` in item 4.4's terms -- and then `disp_seen`, `st_vld` and
the reply attribution all become comparisons against a tag instead of guesses
about edges and levels.  That is the next piece of R2b, and it is a better use of
the next round than another permutation of the handshake's boolean conditions.

### Step 2ad: the beat handshake gets an identity (and what it does not fix)

The guess above is gone.  The DC now carries the beat number that created the
access it holds, and the sequencer asks "is the stage **mine**", not "is the
stage busy":

| signal | where | meaning |
|---|---|---|
| `vlsu_beat_tag[7:0]` | seq -> `aq_lsu_top` -> DC | this beat's identity (`beat_no`) |
| `dc_stage_tag[7:0]` | DC register | the identity of the access in the stage, latched with `dc_pa` on `ag_dc_create_vld` (`8'hff` for a warm-up access, a value no beat in flight can hold) |
| `vlsu_stage_tag[7:0]` | DC -> seq | ... read back |
| `vlsu_beat_create` | DC -> seq | an access was created in the previous cycle |

`dc_ag_create_vld` -- the level the sequencer used to watch, undriven since the
block was written -- is deleted rather than resurrected: it cannot answer the
question.  What replaced it in the sequencer:

```
beat_tag   = beat_no;
stage_mine = stage_busy && (stage_tag == beat_no);
beat_req   = busy && !beat_created && (!store_r || data_seen);
st_vld     = store_r && data_seen && stage_mine && !beat_create;
```

Three of those conditions were measured, not guessed:

* `beat_created` has to be *sticky*.  `stage_mine` is a condition, so if it were
  used directly `beat_req` pulses again the cycle the stage empties and the same
  beat is accessed twice (the sequencer's own unit test counts the requests:
  101 requests for 2 beats).
* `st_vld` may not fire in a create cycle.  `aq_lsu_dc.v:1592` clears
  `dc_wdata_vld` on every create (`<= !ag_vfls`), so a vector store whose data is
  taken in the same cycle it is created loses it; the access then sits in the
  stage for ever (`wdv=0 wdvf=0 swr=0`, `dc_st_reply` looping through two states,
  `pa=2000` unchanged).  Offering the data one cycle later is the DC's protocol.
* `beat_create` has to be **registered**.  Taken combinationally from the DC it
  closes `reply -> pipedown -> create -> st_vld -> vlsu_create_wdata_en ->
  dc_wdata_vld_final -> reply`, and Verilator stops with "Active region did not
  converge".

Evidence:

* `tb_aq_rvv_lsu_seq` (6997 checks) passes, and fails with 3787 errors when the
  modelled DC labels its stage with the wrong tag -- the test does depend on the
  identity, not just on the handshake's shape.
* `RVV_R2b` still passes with the switch on: `dst 2000: 12 23 34 45`,
  `sig 3000: 5a5a`, `RVV_R2b_PASS`.
* The negative control -- `stage_mine = stage_busy`, i.e. the old occupancy test
  compiled back in -- *also* passes `RVV_R2b`.  That is the honest measurement:
  a single vector load never has to share the stage, so this test cannot tell the
  two apart.  The identity is justified by the second-access case below and by the
  unit test, not by R2b.

#### Two accesses back to back still fail, for a different reason

The smoke program was extended (kept outside the tree, `~/rvv_tmp/rvv_r2b_two.S`,
`~/rvv_tmp/inst_r2b_two.pat`) to two source groups, two destinations and

```
    vsetvli zero, t0, e32, m1, ta, ma
    vle32.v  v8, (a0)          # 0x1000
    vle32.v  v9, (a3)          # 0x1010   back to back
    vadd.vi  v8, v8, 1
    vadd.vi  v9, v9, 1
    vse32.v  v8, (a1)          # 0x2000
    vse32.v  v9, (a4)          # 0x2010   back to back
```

The walker now gets the *first* group right end to end (both loads deliver
`0x00000011` / `0x00000033`, both stores retire, `0x2000 = 12 23 34 45`), and the
second group fails.  The trace names the reason, and it is not identity:

```
17365000 stt=3 bn=1 ... addr=2008  pa=2000  cr=1   <- last beat of the first store
17375000 stt=3 bn=1 ... addr=0     pa=2008         <- buffer popped: the AG's
                                                     address falls back to the
                                                     (long gone) IDU slot
17395000 stt=4 bn=1 ... addr=0     pa=2008         <- walked, done
   ... 190 cycles of vadd.vi ...
19295000 stt=1 bn=0 bcr=0 breq=0   pa=2010 bv=f sv=1 cr=0   <- an access at the
                                                     *next* instruction's address,
                                                     one element wide, already in
                                                     the stage, created by nobody
                                                     this walk asked for
19335000 stt=3 bn=0 bcr=0 dsn=1 breq=1 ...   forever
```

So a stray access is created with a one-element mask at `0x2010` -- the address of
the *second* store, i.e. the instruction sitting in the IDU slot -- during the
window when the previous walk has finished and the next one has not started.  Its
tag belongs to the previous walk's beat, so `stage_mine` is false for the new
walk's beat 0, and the new walk waits for a stage that will never be free.

That is Step 2 and Step 3 of the plan, not item 4.4: a vector access may not be
created out of the IDU slot at all.  `ag_dc_inst_vld_dp` is still
`ag_pipe_dp_sel && !vsplit_no_inst && (!(vsplit_busy || vec_rb) || vlsu_beat_req)`,
so with `vsplit_busy` low between walks (and `vec_rb` the only thing left) an
access can go out for an instruction the sequencer has not begun.  The fix is the
one already written down: the vector side presents a beat only when the sequencer
asks for one (`vlsu_beat_req`) *and* the AG's replay entry belongs to the walk in
flight -- the IDU slot must not be able to create a vector access on its own.

#### Step 2ae: what the stray create costs, and the two gates that are not it

`DBG31` (a probe on `ag_dc_inst_vld_dp`) shows the stray create directly.  In the
cycle the walk's last element is acknowledged, `vsplit_busy`, `vec_rb` and
`vlsu_beat_req` are **all low** while the AG still presents the instruction in its
pipe -- because the entry is popped in that same cycle:

```
17375000 B cr=0 pinst=1 rbv=0 pop=0 vls=1 brq=1 vbusy=1 vrb=0 | pipa=2010 pa=2008 stag=1
17425000 B cr=1 pinst=1 rbv=0 pop=0 vls=0 brq=0 vbusy=0 vrb=0 | pipa=2000 pa=2008 stag=1 stt=0 bn=2
```

so the access is presented with `ag_pipe_vls = vsplit_busy = 0`, i.e. as a
**scalar-looking** access: scalar address, scalar mask, scalar func.  For the
first walk of a program that is benign by luck -- the next instruction's create
overwrites the stage -- but the last vector instruction of a program has no next
instruction to displace it, so it clogs the stage for good.

Two gates were tried on top of the identity commit, both measured, neither kept:

| attempt | what it did | measurement |
|---|---|---|
| `ag_dc_inst_vld` **and** `ag_dc_inst_vld_dp` gated on `(!vec_beat_owned \|\| vlsu_beat_req)` with `vec_beat_owned = vsplit_busy \| vec_rb \| vec_last_acked \| vlsu_vs_start` | no vector access created without the sequencer asking | the second group works, but the machine then re-presents the *scalar* signature store for ever (`cr=1 pipa=3000 pa=0` every cycle from 22605000 to the watchdog).  `ag_dc_inst_vld` also feeds `vec_pop_ok`, so gating it moves the request-buffer pop: nothing is popped, nothing retires |
| same gate on `ag_dc_inst_vld_dp` **only** (its only consumer is `ag_dc_create_vld`, per the comment already in the file) | create timing only | the scalar side recovers and the program reaches its fail path again (`sig 3000: fbad`), but the first store now writes `12 23 12 23`: both beats present the first doubleword, so the beat-0 create/data pairing moved |

Neither is in the tree.  What they establish is the shape of the real fix:

* the create must be authorized by the sequencer for a vector access, and
  `ag_dc_inst_vld_dp` is the only signal that can carry that authorization without
  disturbing the pop;
* but "is this presentation a vector access" cannot be answered from
  `vsplit_busy`/`vec_rb`/`vec_last_acked` -- `vec_rb` is a per-beat pulse pair and
  `vsplit_busy` falls before the entry is popped.  The AG needs one explicit
  fact -- *this pipe slot holds a vector access, from its dispatch until its entry
  is popped* -- and it needs to be a real state, not an OR of four windows;
* and once the create is re-timed, the store-data pairing (`st_vld`) has to be
  re-measured: with the create moved, the first store's second beat presented the
  first beat's doubleword (`dst 2000 = 12 23 12 23`), which is the same
  "occupancy is not identity" question one level down, now between `data_seen`
  and the beat whose access is in the stage.

So the next piece is a small, explicit "vector access in flight" state in the AG
(set on `vlsu_vs_start`, cleared when the access's entry is popped and its last
element was acknowledged) with `ag_pipe_vls` taking its value from it -- that, and
not another permutation of the four OR terms above.

#### Step 2af: the explicit state is the right shape, and it exposes the offset race

Two more runs, both with the same `vec_acc_vld` state (`vlsu_vs_start` sets it,
`vsplit_done && !vsplit_busy && !ag_req_buffer_vld` or flush clears it) gating the
create only:

| # | create gate | first store (`0x2000`) | second store (`0x2010`) | program |
|---|---|---|---|---|
| C | `(!vec_acc_vld \|\| vlsu_beat_req)` | `12 23 34 45` correct | stray access at `pa=0x2010 bv=f` was still there, tag 2, walk stuck in `stt=1 breq=0 cr=0` | no signature, watchdog |
| D | `(!(vec_acc_vld \|\| vlsu_vs_start) \|\| vlsu_beat_req)` | `12 23 12 23` -- both beats at `pa=0x2000` | -- | no signature, watchdog |

**C** shows the state is the right shape: with it, the first group's store is
correct again (attempt B's `12 23 12 23` is gone), because `vec_rb` and
`vec_last_acked` no longer disturb mid-walk creates.  What C missed is the cycle
`vlsu_vs_start` itself: `vec_acc_vld` rises *at* that edge, so the dispatch cycle
is still ungated and that is where the stray access at `0x2010` came from.

**D** closes that window and the stray is gone -- but now the *first* store loses
its second beat: both beats are created at `pa=0x2000`.  That is the offset race
the sequencer already knows about (`lsu_stall = busy && seq_ack`, "the ack is what
installs the next beat's offset and an AG create in that same cycle samples it
before it lands"), only now it is the create *after* the ack that samples the
address the AG installed for the *previous* beat: with the create no longer
level-driven, `beat_req` rises in the first cycle of `S_REQ`, which is exactly the
cycle the entry still carries the old address.

So the remaining work is the beat descriptor contract (item 4.2), and it now has a
precise, minimal form:

* the sequencer's `beat_req` must mean "this beat's address is installed and ready
  to be created", not merely "I want a beat".  Either `aq_lsu_vsplit` reports
  `addr_ready` (its `offset_up`/`base_up` landed) and the sequencer waits for it
  before raising `beat_req`, or the AG latches the beat address into the entry one
  cycle earlier than the create.
* the create gate from C/D is the right authorization and is kept for that next
  round: `ag_dc_inst_vld_dp && (!(vec_acc_vld || vlsu_vs_start) || vlsu_beat_req)`.

Both C and D are outside the tree; the RTL is at `9adabca`'s state.

#### Step 2ag: the stray access has a name -- it is the IDU slot presenting a vector op

`DBG32` (state, `beat_req`, `ag_pipe_dp_sel`, `ag_req_buffer_vld_rep2`, the entry's
`src1_data`, `ag_pipe_addr`, `vsplit_offset_up/base_up/up_offset`, create, `dc_pa`)
run with D's create gate answers where the stray access comes from, and it is not
the sequencer at all:

```
17105000 P stt=2 bn=1 breq=0 | dp=0 rbv2=0 off=0 addr=0    | up=0 bup=0 upof=10 | cr=0 pa=1010
17405000 P stt=5 bn=0 breq=0 | dp=1 rbv2=1 off=0 addr=2000 | up=0 bup=0 upof=8  | cr=0 pa=1010
```

* The beat address does not come from the entry at all in the failing cycles:
  `rbv2=0`, the entry is not valid, and `ag_pipe_addr` is 0 (`addr=0`).  The
  address the DC ends up with is `pa=0x1010` -- the *instruction's* address out of
  the IDU slot.
* `vsplit_up_offset` is already the right value (8 for the store walk at 0x2000, 10
  for the load at 0x1000) and `vsplit_offset_up` is low in the whole window, so the
  sequencer is not the one supplying the address: the AG's presentation mux is
  falling back to the IDU slot.

The mux is named in the file: `ag_pipe_dp_sel = ag_dp_sel || ag_req_buffer_vld`
(:1063) and `ag_pipe_inst_vld = ag_inst_vld || ag_req_buffer_vld` (:1065).  When
the replay entry is not valid but the IDU is issuing, the AG presents the IDU's
slot -- and a vector load/store **is still issued into the LSU's EX1 slot**, so
that presentation becomes a memory access for the instruction itself, at the
instruction's own address, with `ag_pipe_vls = vsplit_busy = 0` (a scalar-looking
access).  That is the stray: not a beat, and not the sequencer's.

So the create gate cannot be the fix, and the experiments say why:

| attempt | result |
|---|---|
| gate the create on `beat_req` (C, D) | the timer simply moved: the walk then takes the IDU-slot address instead of its own (`pa=0x1010` for what should be `0x1008`), because with the create waiting, `rbv2` falls and `ag_pipe_dp_sel` is left standing on `ag_dp_sel` |

The fix belongs one level up, and there are two equivalent places to put it:

* the IDU should not issue a vector load/store into the LSU's EX1 slot at all -- the
  sequencer dispatches those accesses (`rvv_mem_issue`, aq_core.v:2546) and the AG
  only ever needs the replay entry for them; or
* the AG should not present the IDU slot for a vector op, which it can tell from the
  instruction's own func (`ag_pipe_func[FVLS] | ag_pipe_func[FFLS]`), i.e.

  ```
  wire idu_vls_present = ag_dp_sel && (ag_pipe_func[FVLS] | ag_pipe_func[FFLS]);
  assign ag_dc_inst_vld_dp = ag_pipe_dp_sel && !vsplit_no_inst
                           && (!(vec_acc_vld || vlsu_vs_start || idu_vls_present)
                               || vlsu_beat_req);
  ```

  with `vec_acc_vld` as in Step 2af, and the first beat then addressed from
  `vsplit_start_off` (which the AG already computes for `ag_pipe_vls &&
  vsplit_first_beat`) rather than from the IDU slot.

The second is the smaller change and does not touch the IDU, but it is only correct
if the first beat's address really can come from `vsplit_start_off` in that cycle --
that is the thing to verify first, and it is why this is written down rather than
committed.

#### Step 2ah: a vector access is presented only by the sequencer (committed)

`aq_lsu_ag.v` now has one explicit fact about the pipe slot and uses it to decide
who may present a vector access:

```
reg vec_acc_vld;                 // set by vlsu_vs_start
    ... clear on flush
      || (vsplit_done && !vsplit_busy && !ag_req_buffer_vld)   // walk over, entry gone
      || (ag_inst_vld && !(ag_func[11] | ag_func[10]))         // a scalar op is here
wire idu_vls_present  = ag_dp_sel && (ag_func[11] | ag_func[10]);   // FVLS|FFLS
wire vector_beat_only = vec_acc_vld || vlsu_vs_start || idu_vls_present;

assign ag_dc_inst_vld_dp = ag_pipe_dp_sel && !vsplit_no_inst
                         && (!vector_beat_only || vlsu_beat_req);
```

`ag_dc_inst_vld` (the non-dp one) is deliberately left as it was: it also feeds
`vec_pop_ok`, and gating it starved the pop (Step 2ae).  Nothing here can affect a
scalar access -- `vector_beat_only` needs a vector marker -- which is why the gates
with `rvv_mem_via_lsu = 1'b0` are unchanged.  The third clear term is measured, not
decorative: with only the walk-end term the single-access `RVV_R2b` finished its
store correctly and then hung with a missing signature, because `vec_acc_vld` was
still set and every scalar create was blocked by its own request gate.

What it fixes (measured, switch on):

| case | before | after |
|---|---|---|
| stray access after the last beat of a walk | created at the *next* instruction's address as a scalar-looking access (`pa=0x1010`, `bv=f`, tag 2), clogging the DC stage | gone: `cr=0` in those cycles, no access is created without `vlsu_beat_req` |
| beat address of the second beat | stuck at the base (`pa=0x2000` twice, `dst 2000 = 12 23 12 23`) | advances: `pa=0x2000` then `pa=0x2008` |
| `RVV_R2b` (one vector load, one vector store) | PASS | still PASS (`dst 2000: 12 23 34 45`, `sig 3000: 5a5a`) |
| two accesses back to back | first group correct, second group blocked for ever | first group's store writes `12 23 12 23` -- see below |

Gates with the switch off, i.e. as committed: `run_unit.sh` 71 passed / 0 failed,
`run_core_lint.sh` PASS (0 errors), `run_core_smoke.sh` `RVV_R2_PASS` +
`RVV_R3_PASS` (rc=0).

#### The next defect: beat 1's store data is beat 0's doubleword

`DBG34` (state, `beat_ele`, `pres_data`, `rw_beat_dw`, `st_wdata`, `st_bytes`, the
handshake and the DC's stage) on the two-access program:

```
17575000 R stt=3 bn=0 ele=0 bele=0 ... stv=1 stak=1 | sb=1 stag=0 dtag=0 pa=2000 | pres=0000...0012_0023 rwdw=...0012_0023
17635000 R stt=3 bn=1 ele=2 bele=2 ... breq=1 dsn=1 | sb=0 stag=0 dtag=0 cr=1 pa=2000 | pres=0000...0012_0023 rwdw=...0012_0023
17655000 R stt=3 bn=1 ele=2 bele=2 ... stv=1 stak=1 | sb=1 stag=1 dtag=1 pa=2008 | pres=0000...0012_0023 rwdw=...0012_0023
```

`beat_ele` is right (2), the beat's address is right (0x2008), the tag matches, the
handshake is clean -- and `rw_beat_dw` never changed: the read for the second
doubleword returned the first one.  With the *single-access* program the same beat
reads the second bank correctly (`0x2008` gets `34 45`), so this is a timing
interaction with the preceding vector access, not a static addressing error.

Where to look next: `aq_rvv_lsu_rw`'s port cycle.  `rd_reg = vd + off[10:4]`,
`rd_bank = off[3]` (`off = ele << sew`), so the second doubleword is bank 1 of the
same register, and `rd_lat <= rd_dw` is taken in `S_RD`.  The probe to add is
`rd_en/rd_reg/rd_bank/rd_dw` around 17605..17630, plus whether the engine is using
the same port in that window -- the vector RF port is shared and the sequencer only
waits for the engine at the *start* of a walk (`S_WAITENG`), not between beats.

### Correction (step 2ai): the RF read is not at fault, the response is

`+RVV_DBG36` (every delivery the sequencer sees) settles it.  On the two-access
program the second beat's response arrives **twice**:

```
17215000 D deliv=1 data=0000002200000011 dcpa=1010 bv=ff   <- stale, same data as beat 0
17325000 D deliv=2 data=0000006600000055 dcpa=1010 bv=ff   <- correct, 1100 ns later
```

The stale one is taken (it is next in order), so `v8` beat 1 gets beat 0's payload and
every later stage is consistent with it.  The RF port addressing, `rd_lat`,
`rw_beat_dw` and `beat_ele` are all correct; the doubleword handed over was wrong.
Both deliveries carry the beat's own address, so a consumer-side address guard cannot
filter the stale one -- the LFB must not assert `data_vld` against a previous line's
`rdata`.  Details and the LFB0 plan: `r2b_beat_delivery.md`.
