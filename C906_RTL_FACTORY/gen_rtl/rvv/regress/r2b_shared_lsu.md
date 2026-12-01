# R2b: putting the RVV 1.0 memory unit on the real LSU

Status: step 1 is in.  The AG's vector side is now driven by the core's
sequencer, with `seq_start` tied low, so the path exists and is inert.  Nothing
below is inferred: each claim names the file and line it was read out of.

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

Still missing, in order: making `rvv_lsu_seq_start` a real issue -- a vector
memory instruction has to take the LSU EX1 slot instead of `rvv_mem_issue`, which
also means `idu_lsu_ex1_vsew`/`vlmul` must be populated from the RVV decoder and
not from the 0.7.1 `cp0_idu_vsew[1:0]` view -- and the beat replay protocol on top
of the AG's existing split update.  `aq_rvv_mem_unit` keeps its private port until
that is done, so the R2/R3 smoke programs are unaffected either way.

Gates for the wiring step: `run_core_lint.sh` (0 errors, 589 warnings, none above
baseline), `run_core_smoke.sh` (`RVV_R2_PASS`, `RVV_R3_PASS`) and `run_unit.sh`
(67 passed).  Negative controls: the previous `aq_lsu_top.v` gives four
`%Error-PINNOTFOUND` at `aq_core.v:1870-1873`, and renaming `seq_ack` moves
`PINMISSING` from 8 to 9.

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
