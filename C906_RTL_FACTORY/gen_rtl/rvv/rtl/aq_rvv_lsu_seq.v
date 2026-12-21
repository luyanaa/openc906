//======================================================================
// aq_rvv_lsu_seq.v -- one vector access, walked one doubleword beat at a time
//
// This block is the only place the elements of a vector access are counted.
//
//   S_IDLE    a vector access starts; the AG is asked to create its buffer entry
//   S_WAITENG the instruction is accepted, the first RF read waits for the engine
//   S_REQ     read the beat's doubleword out of the RF (aq_rvv_lsu_rw)
//   S_HOLD    store: present the beat until the STB accepts it (store_accepted)
//   S_NEXT    the beat is done; acknowledge the AG, next beat
//
// A beat is one doubleword, and it carries up to per_beat elements:
//
//   per_beat = 8/4/2/1 for e8/e16/e32/e64    (elements in a doubleword)
//   slot     = (ele - vstart) mod per_beat   (the slot this beat starts in)
//   n        = min(per_beat - slot, vl - ele)
//
// That is the unit the rest of the path works in, and it is not a choice this
// block makes: the AG addresses a vector access at the doubleword base
// (ag_dc_addr[3:0] = hint_addr_low, aq_lsu_ag.v:1769), its byte-valid mask is
// the beat's lanes (vsew_lane_mask), and the DC takes one LFB entry and one
// reply per access.  Walking one element per access made three of those four
// disagree: elements past the low lanes arrived with a zero mask, so their
// stores wrote nothing (measured 161:b v=0 for the element at offset 4).
//
// The store data is therefore the beat's doubleword as it comes out of the RF,
// unshifted (the elements are already in their slots) and masked by the beat's
// lanes, and a load merges the delivered doubleword into the same lanes.  One
// RF read, and for a load one RF read-modify-write pair, per beat.
//
// Everything is in architectural element numbers (vstart..vl-1), so a store
// re-executed after a fault fetches the element it fetched the first time, and
// vl_upval is the first element that was NOT completed.
//
// The base is assumed doubleword aligned (the AG's beat_shift is fixed at 0 for
// the same reason); a misaligned base needs the beat walk to start at the
// alignment, not at vstart.
//
// M3 (2e2): element walk.  For masked (vm=0), strided (mop=10) and indexed
// (mop=01/11) accesses each element has its own address and the contiguous
// doubleword beat is not the unit of work: one beat is one element slot from
// vstart to vl-1 (the AG's splitter is told elem_mode and steps one element
// per ack; the seq acks masked-off slots too, without a memory access).  The
// per-element byte offset from the instruction base is computed here and
// handed to the AG (seq_elem_offset), so the base stays rs1 and the AG's own
// +8 beat stepping is bypassed:
//
//   masked unit-stride   offset = ele * EEW
//   strided              offset = ele * stride          (stride = x[rs2], signed)
//   indexed              offset = zero_ext(index[ele])  (vs2, index EEW)
//
// The memory element width (sew) is the instruction's EEW for unit/strided
// and vtype's SEW for indexed (the indexed instruction width sizes the index
// operand, not the data); the RF data layout still uses that same sew, so the
// rw merge still addresses element `ele` at ele*sew.  Masked slots: v0's bit
// for element i is bit i of the 128-bit v0 register (two 64-bit RF beats),
// read once at walk start through the same external RF port (aux reads).
// Indexed offsets are read one element at a time from vs2 through that port
// before each element's access (the index-supply contract: the sequencer owns
// the read order, the index is zero-extended to XLEN by the element width,
// and the data access follows only after the offset is in hand).  Disabled
// slots (mask bit 0) never read vs2 and never touch memory.
//
// The element data path reuses aq_rvv_lsu_rw one element at a time: a load
// merges the delivered element (DC returns it at lane 0, rotated by the
// access address's low bits) into the RF doubleword at the element's slot
// using rw's beat_shift (= the slot's byte offset within the doubleword) and
// a relative byte mask; a store presents the element right-justified from
// rw's ele_data and the DC rotates it to the access's lanes.
//======================================================================
`timescale 1ns/1ps
module aq_rvv_lsu_seq(
    input             rvv_clk,
    input             cpurst_b,
    input             flush,
    // issue
    input             start,
    // Nothing of the previous access is left in the AG's vector pipe.  The start
    // above is one cycle wide and comes from the IDU's EX1 accept, so it cannot
    // be retried: an access whose pulse arrives while the AG is still finishing
    // the one before it would be silently dropped (measured: the second
    // consecutive vle32.v).  So the access is captured here and the walk fires on
    // this instead.
    input             ag_idle,
    // The vector engine has no writeback in flight.  The RF port is shared, and
    // this access reads it from the LSU's EX1 slot, so nothing else orders the
    // read against the engine's writes (measured: vse32.v read v8[0] before
    // vadd.vi had written it).
    input             eng_idle,
    input             store,
    // M6 (2e5): base address low bits.  The beat walk assumes a doubleword-
    // aligned base (its lane/beat geometry is counted from element 0); a
    // naturally aligned but non-doubleword-aligned base must use the per-
    // element walk, whose address is element-exact and whose AG check still
    // traps truly non-naturally-aligned EEW accesses.
    input      [2:0]  base_low,
    input      [1:0]  sew,
    input      [7:0]  vl,
    input      [6:0]  vstart,
    input      [4:0]  vd,
    // M3 (2e2): per-form descriptor fields for the element walk.
    input             masked,     // vm==0: v0 mask in force
    input             strided,    // mop==2'b10: stride = x[rs2]
    input             indexed,    // mop==2'b01/2'b11: vs2 holds byte offsets
    input      [1:0]  idx_sew,    // index EEW (the instruction's width)
    input      [4:0]  idx_vs2,    // vs2 index register group
    input      [63:0] stride,     // signed byte stride (strided forms)
    // M5 (2e4): segment descriptor.  `seg` is the decoded segment form
    // (excluding whole-register and mask-memory forms, whose nf bits mean the
    // register count); `nf` is the raw NFIELDS-1 field; `vlmax` is the
    // committed vtype's VLMAX (elements per LMUL group at SEW).
    input             seg,
    input      [2:0]  nf,
    input      [7:0]  vlmax,
    // M4 (2e3): the instruction's fault-only-first bit, its PC captured at the
    // accept strobe, and the fault packet that rides the DA exception pulse.
    input             fof,
    input      [39:0] inst_pc,
    input      [4:0]  expt_cause,
    input      [39:0] expt_tval,
    // 2e6: an enabled interrupt is pending from CP0.  If it arrives while a
    // walk is active, abort at the next incomplete element and raise the
    // normal trap packet; the RTU pairs the pending interrupt vector with the
    // trap packet's captured PC/vstart so the handler can resume at vstart.
    input             int_pending,
    // AG side
    output            seq_start,
    output     [7:0]  seq_vl,
    output     [6:0]  seq_vstart,
    // M0 (2dz): the captured EEW, the third field of the captured access the
    // two above already carry.  The AG's request-buffer create is its reader
    // (ag_sew's vector arm, aq_lsu_ag.v:756), strobed by this block's own
    // fire, so the whole memory path -- the split's layout, the lane mask,
    // the DC -- runs at the size this access was captured with, and no live
    // vtype read remains in it.
    output     [1:0]  seq_sew,
    // M3 (2e2): element-walk mode and the current element's byte offset from
    // the instruction base.  seq_elem_mode is valid on the fire cycle (as the
    // pending access's mode) and for the whole walk; seq_elem_offset is held
    // stable while a beat is requested and is 0 outside the access phase.
    output            seq_elem_mode,
    output     [63:0] seq_elem_offset,
    output reg        seq_ack,
    // The beat handshake with the AG and the DC.
    //   beat_req   this beat's access may be created now
    //   beat_tag   this beat's identity; the DC latches it with the access
    //   stage_busy the DC stage is occupied by some access
    //   stage_tag  ... and this is which one it is
    //   beat_create an access was created in the previous cycle
    output            beat_req,
    output            beat_store,
    output     [10 :0]  beat_tag,
    input      [10 :0]  stage_tag,
    input             beat_create,
    input             stage_busy,
    input      [63:0] lsu_data,
    input      [7:0]  lsu_bytes_vld,
    input             lsu_data_vld,
    input      [10 :0]  lsu_data_tag,
    input             lsu_expt_vld,
    // M6 (2e5): the exception's own beat identity.  The DC only raises the
    // vector-owned, tag-matched pulse, and this check is a second guard so a
    // foreign/stale fault can never abort a live walk.
    input      [10 :0]  expt_tag,
    output            lsu_stall,
    // RF external port
    output            rd_en,
    output     [4:0]  rd_reg,
    output            rd_bank,
    input      [63:0] rd_dw,
    output            we,
    output     [4:0]  wr_reg,
    output            wr_bank,
    output     [63:0] wr_dw,
    output     [7:0]  wr_bytes,
    // LSU store-data side
    output            st_vld,
    output     [63:0] st_wdata,
    output     [3:0]  st_shift,
    output     [4:0]  st_reg,
    output     [7:0]  st_bytes,
    // store_accepted: this beat's STB entry exists (store_data_taken, the old
    // st_ack, only said the DC had latched the doubleword)
    input             st_accepted,
    // status
    output            req_pend,
    output reg        busy,
    output reg        done,
    output reg        trap,
    // 2dn: the handover window -- strobe->fire (fire is the access's own
    // counter tick, so pend spans it however long the AG took to free) plus
    // the first walk cycle.  aq_core qualifies it with rvv_mem_via_lsu and
    // passes it to the bju as rvv_lsu_ex1_arrival: inside the window the
    // release cycle folds the pc counter AND selects the first post-handover
    // consumer, so the bju forces the vec op's 4-byte inc and serves that
    // consumer the post-fold pc.  (An IDU-dispatch stall through this window
    // was tried as B1 and falsified: the four d0-v2 failures were
    // byte-identical with it, so EX1 is NOT dispatch-held here.)
    output            handover,
    // 2do: the deficit window -- this access is released while an older
    // engine op still owes its completion, so the release fold consumed that
    // op's retire slot and the bju's counter sits one vec-len below any
    // same-cycle reader's true pc.  S_WAITENG is entered only when the engine
    // was busy at the release (in-order issue makes that op program-older),
    // and !eng_idle drops the flag the cycle the straggler completes: the
    // state itself lags that edge by one cycle (measured, rvc d1 v2: the
    // reader one cycle past the fold would over-correct without the term).
    // aq_core qualifies it with rvv_mem_via_lsu and routes it to the bju as
    // rvv_lsu_ex1_drift.
    output            drift,
    output     [7:0]  vl_upval,
    // M4 (2e3): the fault packet for the architectural path, the walk's local
    // abort (AG/vsplit/rw), and the fault-only-first vl update.
    output reg [4:0]  trap_cause,
    output reg [39:0] trap_tval,
    output     [39:0] inst_pc_out,
    output            seq_abort,
    output reg        fof_vl_we,
    output reg [7:0]  fof_vl_data
);
    // ---- the captured access --------------------------------------------
    reg        pend_vld;
    reg        start_consumed; // one instruction, one acceptance
    reg [4:0]  pend_vd;
    reg        pend_store;
    reg [1:0]  pend_sew;
    reg [7:0]  pend_vl;
    reg [6:0]  pend_vstart;
    // M3 (2e2): per-form capture for the element walk.
    reg        pend_masked;
    reg        pend_strided;
    reg        pend_indexed;
    reg [1:0]  pend_idx_sew;
    reg [4:0]  pend_idx_vs2;
    reg [63:0] pend_stride;
    // M5 (2e4): segment capture (effective field count and vtype VLMAX).
    reg        pend_seg;
    reg [2:0]  pend_nf;
    reg [2:0]  pend_base_off;
    reg [7:0]  pend_vlmax;
    // M4 (2e3): the accepted access's fault-only-first bit and its PC.
    reg        pend_fof;
    reg [39:0] pend_pc;
    reg [39:0] pc_r;
    reg        fof_r;
    reg        busy_q;         // 2dn: one cycle behind busy, for the walk edge
    assign req_pend = pend_vld;
    // 2dn: fire retires the access (pend clears exactly there), so pend_vld is
    // high on the tick itself, and busy && !busy_q is the first walk cycle.
    assign handover = pend_vld || (busy && !busy_q);
    // The element walk is selected by the form: masked (vm=0), strided,
    // indexed, or segment.  A masked whole/mask-memory access is illegal at
    // decode; the remaining non-element forms are unmasked unit-stride,
    // whole-register (own EVL) and unmasked FOF, and keep the doubleword beat
    // walk.
    wire       pend_elem_walk = pend_masked | pend_strided | pend_indexed
                              | pend_seg | (pend_base_off != 3'b000);
    // M5 (2e4): effective field count is NFIELDS for a segment and 1 for every
    // other form (whole-register nf bits count registers, not fields).
    wire [3:0] pend_nf_eff = pend_seg ? ({1'b0, pend_nf} + 4'd1) : 4'd1;
    localparam [3:0] S_IDLE = 4'd0, S_REQ = 4'd1, S_ELEM = 4'd2,
                     S_HOLD = 4'd3, S_NEXT = 4'd4, S_WAITENG = 4'd5,
                     S_PREP = 4'd6, S_PREP_STR = 4'd7, S_SLOT = 4'd8,
                     S_AUX_REQ = 4'd9, S_AUX_WAIT = 4'd10;

    reg [3:0]  state;
    reg [7:0]  ele;          // first element of the beat in flight
    reg [7:0]  vl_r;

    // M3 (2e2): element-walk state.
    reg        elem_walk_r;
    reg        masked_r;
    reg        strided_r;
    reg        indexed_r;
    reg [1:0]  idx_sew_r;
    reg [4:0]  idx_vs2_r;
    reg [63:0] stride_r;
    reg [6:0]  vstart_r;
    // M5 (2e4): segment walk state.  `ele` stays the architectural tuple index
    // (vl/vstart/mask/FOF/trap units); `fld` indexes the fields inside it.
    reg        seg_r;
    reg [2:0]  nf_r;
    reg [7:0]  vlmax_r;
    reg [2:0]  fld;
    reg [63:0] cur_off;      // strided: ele*stride; indexed: zero-ext index[ele]
    reg [63:0] v0_lo;        // mask bits 0..63  (v0 RF beat 0)
    reg [63:0] v0_hi;        // mask bits 64..127 (v0 RF beat 1)
    reg [1:0]  mask_step;    // 0/1 read beat 0/1, 2 done
    reg        stride_done;  // vstart*stride accumulated
    reg [6:0]  prep_cnt;
    reg        aux_is_mask;  // aux RF read: 1 = v0 mask beat, 0 = vs2 index
    reg [1:0]  aux_sew_r;
    reg [7:0]  aux_ele_r;
    reg [4:0]  aux_vd_r;

    // 2do: see the port comment above.  Entered the cycle after the release
    // fold (the release cycle itself is the 2dn arrival window), held through
    // the straggler's completion cycle inclusive.
    assign drift = (state == S_WAITENG) && !eng_idle;

    reg [1:0]  sew_r;
    reg        store_r;
    reg [4:0]  vd_r;
    reg        data_seen;    // this beat's doubleword is out of the RF
    reg        beat_created; // this beat's access has been created (sticky)
    reg [63:0] pres_data;    // the beat's doubleword, for the store data path
    reg [10 :0]  beat_no;      // beats acknowledged so far

    // ---- M5 (2e4): segment field/RF coordinates ----------------------------
    wire [3:0] nf_eff_r  = seg_r ? ({1'b0, nf_r} + 4'd1) : 4'd1;
    wire [2:0] last_fld  = seg_r ? nf_r : 3'd0;
    // Data elements per 128-bit register at this access's EEW.
    wire [7:0] eew_per_reg = 8'd16 >> sew_r;
    // Field stride in data-EEW elements: for EMUL>=1 each field group is
    // VLMAX elements wide (== EMUL * eew_per_reg); for fractional EMUL each
    // field starts in the next register, using only its low EMUL*VLEN bits.
    wire [7:0] field_step = (vlmax_r > eew_per_reg) ? vlmax_r
                                                     : eew_per_reg;
    wire [10:0] rf_ele_prod = {8'b0, fld} * {3'b0, field_step};
    wire [10:0] rf_ele_sum  = {3'b0, ele} + rf_ele_prod;
    wire [7:0]  rf_ele      = rf_ele_sum[7:0];

    // ---- the beat in flight ----------------------------------------------
    // Combinatorial from the registered element, so it is stable for the whole
    // beat: `ele` only moves in S_NEXT.
    wire [7:0] perb     = 8'd8 >> sew_r;                 // 8/4/2/1
    // The element's own slot inside its doubleword, counted from element 0 of
    // the group -- not from vstart.  `ele` is already the absolute element, and
    // the register file places element i at i*EEW/8 whatever the access address
    // was, so subtracting vstart here both mis-names the doubleword and makes a
    // beat that starts mid-doubleword look aligned.  The memory axis is the
    // other coordinate system: it is `slot0 + i` (aq_lsu_vsplit), and it is the
    // base's low bits, not vstart, that shift it.
    wire [7:0] slot_b   = rf_ele & (perb - 8'd1);
    wire [7:0] room_b   = vl_r - ele;
    wire [7:0] cap_b    = perb - slot_b;
    wire [7:0] n_b      = (cap_b < room_b) ? cap_b : room_b;
    // the doubleword's own first element: what the RF port has to be addressed
    // with, since the beat's byte offset inside the bank must be 0
    wire [7:0] beat_ele = ele - slot_b;
    wire [7:0] lanes_b  = n_b << sew_r;
    wire [7:0] shift_b  = slot_b << sew_r;
    // the beat's byte lanes inside the doubleword: n elements from the slot
    wire [7:0] lane     = (lanes_b == 8'd0) ? 8'h00
                        : ((8'hff >> (8'd8 - lanes_b)) << shift_b);

    // ---- M3 (2e2): element-walk derived values ---------------------------
    // The element's byte offset inside its RF doubleword (rw's beat_shift
    // wants it: the delivered element is rotated to lane 0 and belongs at
    // this slot).  shift_b = (ele mod per_beat) * EEW, already in 0..7.
    wire [2:0]  shift_b3   = shift_b[2:0];
    // The element's own bytes as a right-justified mask (1,3,0f,ff for
    // e8..e64): rw's ld_bytes is indexed element-relative (bi - boff).
    wire [7:0]  elem_mrel  = (sew_r == 2'd0) ? 8'h01 :
                             (sew_r == 2'd1) ? 8'h03 :
                             (sew_r == 2'd2) ? 8'h0f : 8'hff;
    // v0's mask bit for element i is bit i of the 128-bit mask register:
    // bits 0..63 in RF beat 0 (v0_lo), 64..127 in beat 1 (v0_hi).
    wire        mask_bit   = ele[6] ? v0_hi[ele[5:0]] : v0_lo[ele[5:0]];
    wire        slot_active = !masked_r || mask_bit;
    // Byte offset of this element from the instruction base.  Unit-stride
    // segments lay each tuple's fields contiguously: slot = ele*NFIELDS+fld.
    // Strided/indexed tuples keep cur_off as the tuple's own byte offset and
    // add the field's EEW offset inside the segment.
    wire [11:0] tuple_flat  = ({4'b0, ele} * {8'b0, nf_eff_r})
                            + {9'b0, fld};
    wire [63:0] seg_unit_off = {52'b0, tuple_flat} << sew_r;
    wire [63:0] fld_byte_off = {61'b0, fld} << sew_r;
    wire [63:0] elem_off_now = (strided_r || indexed_r)
                             ? (cur_off + fld_byte_off)
                             : seg_unit_off;
    // The offset is presented only while the element's access is in flight;
    // the AG's MMU sees the base alone in every other cycle.
    wire        elem_req_phase = (state == S_REQ) || (state == S_ELEM)
                                 || (state == S_HOLD);

    // The AG captures the instruction's own fields into its request buffer on the
    // cycle this pulse is high, so it has to be the cycle the access is
    // dispatched, not a cycle later: a cycle later the IDU has moved on and
    // every beat is addressed at 0.
    // Capture on the accept strobe, fire when the AG is free.  One access at a
    // time: the core also holds the IDU off while this is pending or running.
    wire fire = pend_vld && (state == S_IDLE) && !busy && ag_idle;
    assign seq_start  = fire && (pend_vl > {1'b0, pend_vstart});

    // M5 (2e4): the AG's splitter counts flat element slots; architectural
    // vl/vstart count whole segments.  Compute wide and keep the latched
    // values stable for the whole walk (vsplit reads them continuously).
    wire [11:0] pend_seg_vl = {4'b0, pend_vl} * {8'b0, pend_nf_eff};
    wire [11:0] pend_seg_vs = {5'b0, pend_vstart} * {8'b0, pend_nf_eff};
    assign seq_vl     = pend_seg ? pend_seg_vl[7:0] : pend_vl;
    assign seq_vstart = pend_seg ? pend_seg_vs[6:0] : pend_vstart;
    assign seq_sew    = pend_sew;
    assign seq_elem_mode   = fire ? pend_elem_walk : elem_walk_r;
    assign seq_elem_offset = (elem_walk_r && elem_req_phase) ? elem_off_now
                                                              : 64'd0;
    assign vl_upval   = ele;
    // M4 (2e3): a DA fault pulse is the walk's last event either way: the AG's
    // request buffer / splitter and the RF rw engine must be released on the
    // same edge the sequencer leaves the walk (the architectural flush only
    // arrives later, and a fault-only-first partial completion never flushes).
    // seq_abort is combinational in the pulse's own cycle; the registered
    // trap / done and the fault packet are presented the cycle after.
    // 2e7: an interrupt is accepted only at an architectural element commit
    // boundary: beat walk S_REQ between beats (ele already advanced by n_b)
    // and element walk S_SLOT with fld == 0 (before the first field of a
    // segment tuple / before a masked/strided/indexed element).  In S_NEXT
    // the element has been written back (or accepted by the STB) but ele/fld
    // have not updated yet; aborting there would repeat a committed element
    // on resume.  In S_ELEM/S_HOLD/aux states an access is in flight.  Hold
    // int_pending until the boundary so vstart always names the first
    // incomplete element and no committed side effect is replayed.
    wire int_boundary = busy &&
                        ((!elem_walk_r && (state == S_REQ)) ||
                         ( elem_walk_r && (state == S_SLOT) && (fld == 3'd0)));
    wire int_hit = int_pending && int_boundary;
    assign seq_abort  = (expt_hit || int_hit) && (state != S_IDLE);
    assign inst_pc_out = pc_r;

    // ---- the beat handshake ----------------------------------------------
    // vlsu_create_wdata_en (aq_lsu_dc.v:1526) includes dc_stage_vld, so a vector
    // store's data is only absorbed while its access is in the DC stage.  Data
    // presented before that is taken by the previous beat's access; data
    // presented after the stage has emptied is taken by nobody.
    // Occupancy is not identity.  Two vector accesses back to back hand the DC
    // stage over without it ever emptying, so "the stage is busy" cannot say
    // whether the access in it is this beat's: measured, the second vle32.v sat
    // in the stage with pa unchanged, this walk never saw a free stage, and the
    // store that followed never left.  The beat number travels into the DC with
    // its access and comes back with the stage, so the question has an answer.
    assign beat_tag   = beat_no;
    wire   stage_mine = stage_busy && (stage_tag == beat_no);
    // Store data is offered only while the stage holds *this beat's* access, and
    // not in a create cycle: the DC clears dc_wdata_vld when it creates an access
    // and takes a vector store's data afterwards (aq_lsu_dc.v:1592, :1551), so
    // data offered in the create cycle is dropped on the floor -- measured, the
    // access then sits in the stage for ever with wdv=0.  Offering it while the
    // stage holds *another* access is the other half of the same mistake: that is
    // how a beat's store data was absorbed by the previous beat's store.
    assign st_vld     = store_r && data_seen && stage_mine && !beat_create;
    // One create per beat: stage_mine is a condition, not an event, so the
    // create has to be latched or beat_req pulses again the cycle the stage
    // empties and the same beat is accessed a second time.  In element-walk
    // mode a beat is requested only from the element's own access phase --
    // never while the mask/index/stride setup or a masked-off slot is being
    // stepped (those cycles still ack the splitter, without touching memory).
    // stage_mine also suppresses the request: the cycle after a create the
    // stage already holds this beat (tag match) but beat_created has not yet
    // latched, and a second create in that cycle would allocate a duplicate
    // LFB entry for the same beat (measured: two LFB entries per beat, one
    // per cycle, with the second reply arriving long after the walk).
    assign beat_req   = busy && !beat_created && !stage_mine
                        && (!store_r || data_seen)
                        && (!elem_walk_r || elem_req_phase)
                        && !int_hit;
    assign beat_store = store_r;

    // ---- one beat through the RF port ------------------------------------
    // One delivery per access, and the delivery names itself: lsu_data_tag is
    // the beat number this walk wrote into the access at create, latched by
    // the DC with the access and returned with the data, so data and
    // attribution are one thing.  Attribution by position -- the Nth delivery
    // is the Nth beat's -- was measured wrong (the second load's walk saw
    // replays of the previous access's last beat before its own reply), and
    // trial_ok's live-stage check could not tell a reply that arrives after
    // the stage moved on from one that belongs to the beat in it.  A reply
    // that is not this beat's is captured under its own tag and never
    // consumed: the walk merges only the delivery whose tag is the beat it is
    // waiting for.
    reg  [63:0] beat_data_r;
    reg  [10 :0]  beat_idx_r;       // the beat this doubleword belongs to
    reg         beat_ok_r;        // beat_idx_r/beat_data_r are meaningful
    reg         lsu_data_vld_q;   // the previous cycle's delivery level
    wire        beat_hit = beat_ok_r && (beat_idx_r == beat_no);
    // M6 (2e5): only this beat's own exception can abort/complete the walk.
    wire        expt_hit = lsu_expt_vld && (expt_tag == beat_no);
    // FOF may absorb only a synchronous memory-access fault from a non-first
    // element; debug-watchpoint cancel (cause 0 here) and any non-memory
    // exception keep their normal trap semantics.
    wire        expt_fof_mem = (expt_cause == 5'd4) || (expt_cause == 5'd5)
                            || (expt_cause == 5'd6) || (expt_cause == 5'd7)
                            || (expt_cause == 5'd13) || (expt_cause == 5'd15);

    // Store acceptance is per beat and sticky: store_accepted is high the
    // cycle the STB takes this beat's create-or-merge request, and latching
    // it here means a one-cycle level cannot be missed while the walk is a
    // beat behind looking at it.  The beat is done when an entry holds it,
    // not when the DC latched the doubleword.
    reg         st_accepted_r;

    wire        rw_busy, rw_done, rw_ele_vld;
    wire [63:0] rw_ele_data;
    wire [63:0] rw_beat_dw;

    // M3 (2e2): one rw engine serves three requesters -- the data beat (beat
    // walk or element walk), and the aux element reads the element walk
    // needs: v0's two 64-bit mask beats at walk start, and one vs2 index
    // element before each indexed access.  Aux reads use rw's store-mode
    // request: it returns the element right-justified in rw_ele_data
    // (zero-extended by the element width) and the raw doubleword in
    // rw_beat_dw.
    // The aux coordinates stay selected through S_AUX_WAIT as well: rw's
    // rd_reg/rd_bank are combinational from its inputs and the RF read is
    // combinational, so the read address must be held through the S_RD cycle
    // (which the seq spends in S_AUX_WAIT).  The req_vld pulse itself is only
    // S_AUX_REQ: a level would re-start rw the cycle its done pulse arrives in
    // S_IDLE.
    wire        aux_phase     = (state == S_AUX_REQ) || (state == S_AUX_WAIT);
    wire        aux_req_pulse = (state == S_AUX_REQ);
    wire        rw_req_vld    = (state == S_REQ) || aux_req_pulse;
    wire        rw_req_store  = aux_phase ? 1'b1 : store_r;
    wire [1:0]  rw_req_sew    = aux_phase ? aux_sew_r : sew_r;
    wire [7:0]  rw_req_ele    = aux_phase ? aux_ele_r
                                          : (elem_walk_r ? rf_ele : beat_ele);
    wire [4:0]  rw_req_vd     = aux_phase ? aux_vd_r : vd_r;
    wire [7:0]  rw_ld_bytes   = elem_walk_r ? elem_mrel : lane;
    wire [2:0]  rw_beat_shift = elem_walk_r ? shift_b3 : 3'b000;

    aq_rvv_lsu_rw u_rw (
        .rvv_clk  (rvv_clk), .cpurst_b (cpurst_b), .flush (flush | seq_abort),
        .req_vld  (rw_req_vld), .req_store (rw_req_store),
        .sew      (rw_req_sew), .ele (rw_req_ele), .vd (rw_req_vd),
        .ld_data  (beat_data_r), .ld_bytes (rw_ld_bytes), .ld_vld (beat_hit),
        .beat_shift (rw_beat_shift),
        .rd_en    (rd_en), .rd_reg (rd_reg), .rd_bank (rd_bank), .rd_dw (rd_dw),
        .we       (we), .wr_reg (wr_reg), .wr_bank (wr_bank),
        .wr_dw    (wr_dw), .wr_bytes (wr_bytes),
        .ele_data (rw_ele_data), .ele_vld (rw_ele_vld),
        .beat_dw  (rw_beat_dw),
        .busy     (rw_busy), .done (rw_done)
    );

    // A beat-walk store presents the beat's doubleword whole: the elements
    // are already in their slots, so the shift is 0 and the mask is the
    // beat's lanes.  An element-walk store presents one element at lane 0
    // (rw_ele_data) -- the DC rotates it to the access's own lanes -- and
    // the element's bytes are its low EEW lanes.
    assign st_wdata = pres_data;
    assign st_shift = 4'b0;
    assign st_reg   = vd_r;
    assign st_bytes = elem_walk_r ? elem_mrel : lane;

    // No beat of either kind may be issued in the cycle the acknowledgement
    // pulse is high: the sequencer's ack is what installs the next beat's
    // offset (aq_lsu_vsplit's offset_up), and an AG create in that same cycle
    // samples the offset before it lands.
    assign lsu_stall = busy && seq_ack;

    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            state <= S_IDLE; seq_ack <= 1'b0;
            busy <= 1'b0; done <= 1'b0; trap <= 1'b0;
            busy_q <= 1'b0;
            pend_vld <= 1'b0; pend_vd <= 5'd0; pend_store <= 1'b0;
            pend_sew <= 2'd0; pend_vl <= 8'd0; pend_vstart <= 7'd0;
            pend_masked <= 1'b0; pend_strided <= 1'b0; pend_indexed <= 1'b0;
            pend_idx_sew <= 2'd0; pend_idx_vs2 <= 5'd0; pend_stride <= 64'd0;
            pend_seg <= 1'b0; pend_nf <= 3'd0; pend_vlmax <= 8'd0;
            pend_base_off <= 3'd0;
            pend_fof <= 1'b0; pend_pc <= 40'd0; pc_r <= 40'd0; fof_r <= 1'b0;
            trap_cause <= 5'd0; trap_tval <= 40'd0;
            fof_vl_we <= 1'b0; fof_vl_data <= 8'd0;
            start_consumed <= 1'b0;
            ele <= 8'd0; vl_r <= 8'd0;
            sew_r <= 2'd0; store_r <= 1'b0; vd_r <= 5'd0;
            pres_data <= 64'b0; data_seen <= 1'b0; beat_created <= 1'b0;
            beat_data_r <= 64'b0; beat_idx_r <= 11'b0;
            beat_ok_r <= 1'b0; lsu_data_vld_q <= 1'b0;
            st_accepted_r <= 1'b0;
            beat_no <= 11'b0;
            elem_walk_r <= 1'b0; masked_r <= 1'b0; strided_r <= 1'b0;
            indexed_r <= 1'b0; idx_sew_r <= 2'd0; idx_vs2_r <= 5'd0;
            stride_r <= 64'd0; vstart_r <= 7'd0; cur_off <= 64'd0;
            seg_r <= 1'b0; nf_r <= 3'd0; vlmax_r <= 8'd0; fld <= 3'd0;
            v0_lo <= 64'd0; v0_hi <= 64'd0;
            mask_step <= 2'd0; stride_done <= 1'b0; prep_cnt <= 7'd0;
            aux_is_mask <= 1'b0; aux_sew_r <= 2'd0;
            aux_ele_r <= 8'd0; aux_vd_r <= 5'd0;
        end
        else if (flush) begin
            state <= S_IDLE; seq_ack <= 1'b0;
            busy <= 1'b0; done <= 1'b0; trap <= 1'b0;
            pend_vld <= 1'b0;
            start_consumed <= 1'b0;
            data_seen <= 1'b0; beat_created <= 1'b0;
            st_accepted_r <= 1'b0;
            fof_vl_we <= 1'b0;
            fld <= 3'd0;
            // P0-1 review: a flushed walk may have a beat whose memory
            // response is still outstanding (the LFB entry keeps its tag).
            // Advance the generation so the next access starts on a fresh
            // tag; an old delivery then names a beat that no longer exists
            // instead of colliding with the next instruction's beat 0.
            beat_no <= (beat_no == 11'd2046) ? 11'd0 : beat_no + 11'd1;
        end
        else begin
            seq_ack <= 1'b0;
            if (expt_hit && (state != S_IDLE)) begin
                // fault: stop where we are.  `ele` is the first element that was
                // not completed, which is exactly the resume point.
                // M4 (2e3): take the beat identity out of the reply stream and
                // consume the fault here -> one packet.  Fault-only-first with a
                // non-zero element index completes normally and reports the new
                // vl only for synchronous memory causes; every other fault
                // (including a debug-watchpoint cancel, cause 0) traps with the
                // latched cause/address,
                // the instruction's captured PC and the resume element.
                beat_ok_r   <= 1'b0;
                data_seen   <= 1'b0;
                beat_created <= 1'b0;
                st_accepted_r <= 1'b0;
                beat_no <= (beat_no == 11'd2046) ? 11'd0 : beat_no + 11'd1;
                busy  <= 1'b0;
                state <= S_IDLE;
                if (fof_r && (ele != 8'd0) && expt_fof_mem) begin
                    done        <= 1'b1;
                    fof_vl_we   <= 1'b1;
                    fof_vl_data <= ele;
                end
                else begin
                    trap       <= 1'b1;
                    trap_cause <= expt_cause;
                    trap_tval  <= expt_tval;
                end
            end
            else if (int_hit) begin
                // Interrupt at an architectural element boundary: preserve
                // vstart through vl_upval = ele (already updated past every
                // committed element) and let the pending interrupt vector
                // (RTU retire_int_inst) carry the architectural cause.  Clear
                // the in-flight beat state and release the walk/AG on the
                // same edge as a synchronous fault.
                beat_ok_r   <= 1'b0;
                data_seen   <= 1'b0;
                beat_created <= 1'b0;
                st_accepted_r <= 1'b0;
                beat_no <= (beat_no == 11'd2046) ? 11'd0 : beat_no + 11'd1;
                busy  <= 1'b0;
                state <= S_IDLE;
                trap       <= 1'b1;
                trap_cause <= 5'd0;
                trap_tval  <= 40'd0;
            end
            else begin
                // the access's own fields, at the cycle the IDU is giving it to
                // the LSU -- they name the instruction only then
                if (start && !pend_vld && !busy && (state == S_IDLE)
                    && !start_consumed) begin
                    pend_vld     <= 1'b1;
                    pend_vd      <= vd;
                    pend_store   <= store;
                    pend_sew     <= sew;
                    pend_vl      <= vl;
                    pend_vstart  <= vstart;
                    pend_masked  <= masked;
                    pend_strided <= strided;
                    pend_indexed <= indexed;
                    pend_idx_sew <= idx_sew;
                    pend_idx_vs2 <= idx_vs2;
                    pend_stride  <= stride;
                    pend_seg     <= seg;
                    pend_nf      <= nf;
                    pend_vlmax   <= vlmax;
                    pend_base_off <= base_low;
                    pend_fof     <= fof;
                    pend_pc      <= inst_pc;
                end
                // One instruction fires exactly one walk.  `start` is a level
                // here -- it stays high for as long as the instruction sits in
                // the LSU's EX1 slot, and nothing in the slot's release path
                // is ordered against this block -- so without the consumed
                // flag every return to S_IDLE re-accepted and re-fired the
                // walk.  Measured: vs8r.v fired nine walks and a plain vse8.v
                // fired two, the count a race against the slot's release, and
                // the later fires walked with the slot's fields already dead
                // (the vl2re8/vs8r hangs).  The flag sets at the fire itself,
                // so a flush that clears the pending capture before it fired
                // can still accept again, and it clears when start drops: the
                // drop is the only proof the instruction left the slot, and a
                // later rise is then a genuinely new acceptance.
                if (fire)
                    start_consumed <= 1'b1;
                if (!start)
                    start_consumed <= 1'b0;
                lsu_data_vld_q <= lsu_data_vld;
            busy_q <= busy;
                // this beat's access exists from the cycle the stage is ours
                if (stage_mine)
                    beat_created <= 1'b1;
                // this beat's store was accepted by the STB: latch it, so the
                // advance below cannot miss a one-cycle level
                if (stage_mine && st_accepted)
                    st_accepted_r <= 1'b1;
                // a delivery is a pulse, one per access, carrying its beat's
                // identity: capture data and tag together and consume on tag
                // match (beat_hit), never by position.  A pulse whose tag is
                // not the beat in flight is a late reply for an earlier beat
                // (the duplicated-entry hazard); it is dropped here so it
                // cannot overwrite a fresh capture either.
                if (lsu_data_vld && !lsu_data_vld_q && !expt_hit
                    && (state != S_IDLE)
                    && (lsu_data_tag == beat_no)) begin
                    beat_data_r <= lsu_data;
                    beat_idx_r  <= lsu_data_tag;
                    beat_ok_r   <= 1'b1;
                end
                case (state)
                S_IDLE: begin
                    done <= 1'b0; trap <= 1'b0; fof_vl_we <= 1'b0;
                    if (fire) begin
                        pend_vld <= 1'b0;
                        sew_r    <= pend_sew;
                        store_r  <= pend_store;
                        vd_r     <= pend_vd;
                        vl_r     <= pend_vl;
                        pc_r     <= pend_pc;
                        fof_r    <= pend_fof;

                        ele      <= {1'b0, pend_vstart};
                        beat_ok_r  <= 1'b0;
                        // M3 (2e2): beat_no is NOT reset per access.  It is
                        // the beat identity carried into the DC stage and the
                        // LFB entry; a late reply from the previous access's
                        // duplicate LFB entry used to collide with the next
                        // access's beat 0 (both tag 0) and be consumed by it
                        // (measured in maskm: vle8 beat 0 took the vlm load's
                        // 0x8005 doubleword).  A monotonic 0..2046 tag makes
                        // the delivery name its own beat across accesses.
                        st_accepted_r <= 1'b0;
                        data_seen <= 1'b0;
                        beat_created <= 1'b0;
                        // M3 (2e2): latch the element-walk descriptor.
                        elem_walk_r <= pend_elem_walk;
                        masked_r    <= pend_masked;
                        strided_r   <= pend_strided;
                        indexed_r   <= pend_indexed;
                        idx_sew_r   <= pend_idx_sew;
                        idx_vs2_r   <= pend_idx_vs2;
                        stride_r    <= pend_stride;
                        seg_r       <= pend_seg;
                        nf_r        <= pend_nf;
                        vlmax_r     <= pend_vlmax;
                        fld         <= 3'd0;
                        vstart_r    <= pend_vstart;
                        cur_off     <= 64'd0;
                        v0_lo       <= 64'd0;
                        v0_hi       <= 64'd0;
                        mask_step   <= 2'd0;
                        stride_done <= (pend_vstart == 7'd0);
                        prep_cnt    <= 7'd0;
                        // vl <= vstart is a vector access with nothing to do: it
                        // retires without a beat and never touches memory
                        if (pend_vl > {1'b0, pend_vstart}) begin
                            busy      <= 1'b1;
                            state     <= eng_idle
                                         ? (pend_elem_walk ? S_PREP : S_REQ)
                                         : S_WAITENG;
                        end
                        else begin
                            busy  <= 1'b0;
                            done  <= 1'b1;
                            state <= S_IDLE;
                        end
                    end
                end
                S_WAITENG: begin
                    // the instruction is accepted and the walk is armed; only the
                    // port is held, so the AG sees no beat request and the DC
                    // stays idle while we wait
                    if (eng_idle)
                        state <= elem_walk_r ? S_PREP : S_REQ;
                end
                // ---- M3 (2e2): element walk states -----------------------
                S_PREP: begin
                    // Mask bits and the strided starting offset are read /
                    // accumulated before the first slot.  The v0 register is
                    // read as two ordinary 64-bit RF beats (reg 0, ele 0/8 at
                    // sew 0), the same port the beats use.
                    if (masked_r && (mask_step != 2'd2)) begin
                        aux_is_mask <= 1'b1;
                        aux_sew_r   <= 2'd0;
                        aux_ele_r   <= (mask_step == 2'd0) ? 8'd0 : 8'd8;
                        aux_vd_r    <= 5'd0;
                        state       <= S_AUX_REQ;
                    end
                    else if (strided_r && !stride_done) begin
                        prep_cnt <= 7'd0;
                        state    <= S_PREP_STR;
                    end
                    else begin
                        state <= S_SLOT;
                    end
                end
                S_PREP_STR: begin
                    // ele starts at vstart: stride-offset = vstart * stride,
                    // accumulated one addition per pre-start element (negative
                    // strides are two's-complement mod 2^64, as addresses are).
                    cur_off  <= cur_off + stride_r;
                    prep_cnt <= prep_cnt + 7'd1;
                    if ((prep_cnt + 7'd1) == vstart_r) begin
                        stride_done <= 1'b1;
                        state       <= S_SLOT;
                    end
                end
                S_SLOT: begin
                    // One element slot.  Masked-off slots are acknowledged (so
                    // the AG's splitter steps past them) but never request a
                    // memory access; an active indexed slot reads its vs2
                    // offset first; everything else goes straight to its RF +
                    // memory beat.
                    if (ele >= vl_r) begin
                        busy  <= 1'b0;
                        done  <= 1'b1;
                        state <= S_IDLE;
                    end
                    else if (!slot_active) begin
                        state <= S_NEXT;
                    end
                    else if (indexed_r && (fld == 3'd0)) begin
                        aux_is_mask <= 1'b0;
                        aux_sew_r   <= idx_sew_r;
                        aux_ele_r   <= ele;
                        aux_vd_r    <= idx_vs2_r;
                        state       <= S_AUX_REQ;
                    end
                    else begin
                        state <= S_REQ;
                    end
                end
                S_AUX_REQ: begin
                    // one cycle wide request into rw (aux_* select the port);
                    // rw_ld_bytes / beat_shift are inert in its store mode.
                    state <= S_AUX_WAIT;
                end
                S_AUX_WAIT: begin
                    if (rw_done) begin
                        if (aux_is_mask) begin
                            if (mask_step == 2'd0)
                                v0_lo <= rw_beat_dw;
                            else
                                v0_hi <= rw_beat_dw;
                            mask_step <= mask_step + 2'd1;
                            state     <= S_PREP;
                        end
                        else begin
                            // zero-extended to XLEN by the index element's own
                            // width (rw masks ele_data to the element and the
                            // shift leaves the upper bits zero).
                            cur_off <= rw_ele_data;
                            state   <= S_REQ;
                        end
                    end
                end
                S_REQ: begin
                    // one cycle wide: req_vld is a request, not a level.  Held
                    // high, rw starts the same beat again the cycle it finishes.
                    state <= S_ELEM;
                end
                S_ELEM: begin
                    if (rw_done) begin
                        if (store_r) begin
                            // beat walk: the whole doubleword in its slots;
                            // element walk: one element right-justified.
                            pres_data <= elem_walk_r ? rw_ele_data : rw_beat_dw;
                            data_seen <= 1'b1;
                            state     <= S_HOLD;
                        end
                        else begin
                            state <= S_NEXT;
                        end
                    end
                end
                S_HOLD: begin
                    // store_accepted: this beat's STB entry exists -- the
                    // request was taken by create or merge, with address, data
                    // and byte enables complete, and no expt pending
                    // (dc_stb_req demands !dc_expt_vld, so a store with a sync
                    // permission exception is never accepted here: the trap
                    // path flushes the walk instead).  The old advance was on
                    // store_data_taken -- the DC latching the doubleword --
                    // which let the walk finish with the last beat's entry
                    // uncreated: a fence or a read-back behind the walk went
                    // through before the store did (the fence family's 0bad
                    // read-backs).
                    if (st_accepted_r) begin
                        data_seen <= 1'b0;
                        state     <= S_NEXT;
                    end
                end
                S_NEXT: begin
                    seq_ack   <= 1'b1;
                    data_seen <= 1'b0;
                    beat_created <= 1'b0;
                    st_accepted_r <= 1'b0;
                    // 0..2046, skipping 0x7ff (the DC's non-vector stage-tag
                    // sentinel is 11'h7ff, so no beat may carry it).  The
                    // legal RVV bound EMUL*NFIELDS<=8 gives vl*NFIELDS <=
                    // 8*VLEN/EEW = 128 slots at VLEN=128/EEW=8, so 2047
                    // values leave plenty of headroom and no single legal
                    // access can reuse a tag; the flush branch below advances
                    // the generation so aborted outstanding responses cannot
                    // collide with the next instruction either.
                    beat_no   <= (beat_no == 11'd2046) ? 11'd0 : beat_no + 11'd1;
                    if (elem_walk_r) begin
                        // One flat slot done (active or masked-off): ack.  A
                        // segment's field counter advances first; the tuple
                        // index and the strided tuple offset advance only
                        // after the segment's last field.
                        if (strided_r && (fld == last_fld))
                            cur_off <= cur_off + stride_r;
                        if (fld < last_fld) begin
                            fld   <= fld + 3'd1;
                            state <= S_SLOT;
                        end
                        else if ((ele + 8'd1) >= vl_r) begin
                            busy  <= 1'b0;
                            done  <= 1'b1;
                            ele   <= vl_r;
                            fld   <= 3'd0;
                            state <= S_IDLE;
                        end
                        else begin
                            ele   <= ele + 8'd1;
                            fld   <= 3'd0;
                            state <= S_SLOT;
                        end
                    end
                    else if ((ele + n_b) >= vl_r) begin
                        busy  <= 1'b0;
                        done  <= 1'b1;
                        // vl_upval is the first element NOT completed
                        ele   <= vl_r;
                        state <= S_IDLE;
                    end
                    else begin
                        ele   <= ele + n_b;
                        state <= S_REQ;
                    end
                end
                default: state <= S_IDLE;
                endcase
            end
        end
    end
endmodule
