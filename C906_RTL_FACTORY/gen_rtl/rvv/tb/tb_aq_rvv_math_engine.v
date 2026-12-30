`timescale 1ns/1ps
`include "aq_rvv_cfig.h"
`include "aq_rvv_op_desc.vh"
`include "fp_wide_addsub_vectors_sv.h"
//------------------------------------------------------------------------------
// P2g-1 integrated math-engine slice test
//   beat seq -> operand collector -> Math RF -> lane/ALU -> masked writeback
//   e8/e32 ALU, vstart/tail, v0 mask, LMUL2 group addressing, vl=0
//------------------------------------------------------------------------------
module tb_aq_rvv_math_engine;
localparam VLEN=128, NBEATS=2, ROW_W=6, TAG_W=8;
reg clk, cpurst_b, flush, start;
reg [7:0] op; reg [2:0] sew; reg [7:0] vl; reg [6:0] vstart; reg [2:0] vlmul;
reg scalar_en; reg [63:0] scalar;
reg vm; reg [4:0] vd,vs2,vs1; reg [1:0] vxrm; reg [2:0] frm_val;
reg test_vm; reg [63:0] test_v0;
reg [2:0] vd_eew,vd_emul,vs2_eew,vs2_emul,vs1_eew,vs1_emul;
wire start_ready,busy,done,exc; wire [1:0] exc_code;
reg [3:0] ext_we; reg [23:0] ext_wr_row; reg [255:0] ext_wr_data;
reg [3:0] ext_rd_en; reg [23:0] ext_rd_row; wire [255:0] ext_rd_data;
reg ext_v0_we; reg [1:0] ext_v0_beat; reg [63:0] ext_v0_data;
wire vxsat_set; wire fflags_set; wire [4:0] fflags_data;
wire wb_valid; wire [TAG_W-1:0] wb_tag;
wire [`RVV_OP_W-1:0] wb_desc; wire [63:0] wb_data;
wire scalar_wb_vld, scalar_wb_fp; wire [4:0] scalar_wb_reg; wire [63:0] scalar_wb_data;


// A6: engine RF is external to the engine; this bench keeps the old
// internal-RF behavior by instantiating the reference banked model.
wire [3:0] rf_rd_en, rf_we;
wire [4*ROW_W-1:0] rf_rd_row, rf_wr_row;
wire [255:0] rf_rd_data, rf_wr_data;
aq_rvv_math_engine #(.VLEN(VLEN),.NBEATS(NBEATS),.ROW_W(ROW_W),.TAG_W(TAG_W)) dut(
    .rvv_clk(clk), .cpurst_b(cpurst_b), .flush(flush), .start(start),
    .op(op), .sew(sew), .vl(vl), .vstart(vstart), .vlmul(vlmul), .vm(vm),
    .vd_eew(vd_eew), .vd_emul(vd_emul),
    .vs2_eew(vs2_eew), .vs2_emul(vs2_emul),
    .vs1_eew(vs1_eew), .vs1_emul(vs1_emul),
    .vxrm(vxrm), .frm(frm_val),
    .scalar_en(scalar_en), .scalar(scalar),
    .mdu_req_valid(), .mdu_req_ready(1'b0), .mdu_req_op(), .mdu_req_sew(),
    .mdu_req_a(), .mdu_req_b(), .mdu_req_c(),
    .mdu_resp_valid(1'b0), .mdu_resp_ready(), .mdu_resp_data(64'b0),
    .vf_req_valid(), .vf_req_ready(1'b0), .vf_req_mode(), .vf_req_a(), .vf_req_b(),
    .rf_rd_en(rf_rd_en), .rf_rd_row(rf_rd_row), .rf_rd_data(rf_rd_data),
    .rf_we(rf_we), .rf_wr_row(rf_wr_row), .rf_wr_data(rf_wr_data),
    .vf_resp_valid(1'b0), .vf_resp_ready(), .vf_resp_prod(128'b0),
    .vd(vd), .vs2(vs2), .vs1(vs1), .start_ready(start_ready), .busy(busy), .done(done),
    .vxsat_set(vxsat_set), .fflags_set(fflags_set), .fflags_data(fflags_data),
    .exc(exc), .exc_code(exc_code),
    .wb_valid(wb_valid), .wb_tag(wb_tag), .wb_desc(wb_desc), .wb_data(wb_data),
    .scalar_wb_vld(scalar_wb_vld), .scalar_wb_fp(scalar_wb_fp),
    .scalar_wb_reg(scalar_wb_reg), .scalar_wb_data(scalar_wb_data),
    .ext_we(ext_we), .ext_wr_row(ext_wr_row), .ext_wr_data(ext_wr_data),
    .ext_rd_en(ext_rd_en), .ext_rd_row(ext_rd_row), .ext_rd_data(ext_rd_data),
    .ext_v0_we(ext_v0_we), .ext_v0_beat(ext_v0_beat), .ext_v0_data(ext_v0_data));
aq_rvv_math_rf #(.VLEN(VLEN), .NBEATS(NBEATS), .ROWS(8+8*NBEATS), .ROW_W(ROW_W))
  test_rf (
  .rvv_clk(clk), .rd_en(rf_rd_en), .rd_row(rf_rd_row), .rd_data(rf_rd_data),
  .we(rf_we), .wr_row(rf_wr_row), .wr_data(rf_wr_data));


reg [63:0] rf_mem [0:31][0:1];
reg [63:0] got;
integer errors, cyc, n, max_q;

task set_md; input [2:0] s; input [2:0] lm;
  begin
    vd_eew = s; vd_emul = lm;
    vs2_eew = s; vs2_emul = lm;
    vs1_eew = s; vs1_emul = lm;
  end
endtask

function [1:0] fbank; input [4:0] r; input [1:0] bt;
  begin fbank = r[1:0] ^ r[3:2] ^ {1'b0,r[4]} ^ {1'b0,bt[0]}; end
endfunction
function [5:0] frow; input [4:0] r; input [1:0] bt;
  begin frow = 8 + r[4:2]*NBEATS + bt; end
endfunction

task ext_write; input [4:0] r; input [1:0] bt; input [63:0] d;
  reg [1:0] bk; reg [5:0] rw;
  begin
    bk=fbank(r,bt); rw=frow(r,bt);
    @(negedge clk);
    ext_we=4'b0001<<bk; ext_wr_row={18'b0,rw}<<(bk*ROW_W);
    ext_wr_data=64'b0; ext_wr_data[bk*64 +:64]=d;
    @(posedge clk); #1; ext_we=0;
  end
endtask
task ext_read; input [4:0] r; input [1:0] bt; output [63:0] d;
  reg [1:0] bk; reg [5:0] rw;
  begin
    bk=fbank(r,bt); rw=frow(r,bt);
    ext_rd_en=4'b0001<<bk; ext_rd_row={18'b0,rw}<<(bk*ROW_W);
    #1; d=ext_rd_data[bk*64 +:64]; ext_rd_en=0;
  end
endtask
task load_all;
  integer rr,bb; reg [7:0] pat;
  begin
    for(rr=0;rr<32;rr=rr+1) for(bb=0;bb<2;bb=bb+1) begin
      pat = 8'h11 + rr*2 + bb; rf_mem[rr][bb] = {8{pat}};
      ext_write(rr[4:0],bb[1:0],rf_mem[rr][bb]);
    end
  end
endtask


// The fixed-point ops are checked with one repeated operand, so each beat has
// a single expected pattern and no reference model is needed: the numbers
// below are what spike returned for the same vtype and vxrm.
// Which elements may raise vxsat.  The contract is the same one the writeback
// follows -- masked-off, tail and pre-vstart elements are not written, so they
// are not committed and must not set the flag -- and the expectations are
// spike's, measured with vxsat cleared before each run:
//
//   saturating element active          1
//   saturating element in the tail     0
//   saturating element masked off      0
//   vl = 0                             0 (and the flag keeps its old value)
task check_satcommit;
  input [255:0] nm; input [2:0] sw; input [7:0] l; input m;
  input [63:0] v0w, a0w, a1w, bw; input exp_sat;
  begin
    load_all();
    ext_write(5'd12, 2'd0, a0w); ext_write(5'd12, 2'd1, a1w);
    ext_write(5'd4,  2'd0, bw);  ext_write(5'd4,  2'd1, bw);
    if (!m) begin
      @(negedge clk); ext_v0_we=1; ext_v0_beat=2'd0; ext_v0_data=v0w;
      @(posedge clk); #1; ext_v0_we=0;
      @(negedge clk); ext_v0_we=1; ext_v0_beat=2'd1; ext_v0_data=v0w;
      @(posedge clk); #1; ext_v0_we=0;
    end
    while (!start_ready) @(negedge clk);
    @(negedge clk); start=1; op=`RVV_ALU_SADDU; sew=sw; vl=l; vstart=7'd0;
    vlmul=3'd0; vm=m; vd=5'd8; vs2=5'd12; vs1=5'd4;
    set_md(sw, 3'd0);
    @(posedge clk); #1; start=0;
    cyc=0;
    while (!done && cyc<400) begin @(posedge clk); #1; cyc=cyc+1; end
    if (!done) begin $display("FAIL satcommit timeout %0s", nm); errors=errors+1; end
    if (vxsat_set !== exp_sat) begin
      $display("FAIL %0s vxsat=%b exp=%b", nm, vxsat_set, exp_sat); errors=errors+1;
    end
    while (busy) @(posedge clk);
  end
endtask

task check_fp;
  input [255:0] nm; input [5:0] o; input [2:0] sw; input [1:0] vx;
  input [63:0] av, bv, exp; input exp_sat;
  reg [63:0] got; integer i;
  begin
    load_all();
    ext_write(5'd12, 2'd0, av); ext_write(5'd12, 2'd1, av);
    ext_write(5'd4,  2'd0, bv); ext_write(5'd4,  2'd1, bv);
    while (!start_ready) @(negedge clk);
    @(negedge clk); start=1; op=o; sew=sw; vl=8'd16; vstart=7'd0;
    vlmul=3'd0; vm=1'b1; vd=5'd8; vs2=5'd12; vs1=5'd4; vxrm=vx;
    set_md(sw, 3'd0);
    @(posedge clk); #1; start=0;
    cyc=0;
    while (!done && cyc<400) begin @(posedge clk); #1; cyc=cyc+1; end
    if (!done) begin $display("FAIL fp timeout %0s", nm); errors=errors+1; end
    if (vxsat_set !== exp_sat) begin
      $display("FAIL %0s vxsat=%b exp=%b", nm, vxsat_set, exp_sat); errors=errors+1;
    end
    for (i=0;i<2;i=i+1) begin
      ext_read(5'd8, i[1:0], got);
      if (got !== exp) begin
        $display("FAIL %0s beat=%0d got=%h exp=%h", nm, i, got, exp); errors=errors+1;
      end
    end
    while (busy) @(posedge clk);
    vxrm = 2'd0;
  end
endtask

// A5 vector FP: vfmul/vfmacc families through the local kernel c2 and the
// fp_fma_top column.  Operands are one repeated 64-bit pattern per beat; the
// expectations are the IEEE double/single results computed by hand/python.
task check_vfp;
  input [255:0] nm; input [6:0] o; input [2:0] sw;
  input [63:0] av, bv, cv, exp;
  input [4:0] exp_fl;
  reg [63:0] got; integer i;
  begin
    load_all();
    ext_write(5'd12, 2'd0, av); ext_write(5'd12, 2'd1, av);   // vs2
    ext_write(5'd4,  2'd0, bv); ext_write(5'd4,  2'd1, bv);   // vs1
    ext_write(5'd8,  2'd0, cv); ext_write(5'd8,  2'd1, cv);   // vd-old
    while (!start_ready) @(negedge clk);
    @(negedge clk); start=1; op=o; sew=sw; vl=(sw==3'd3)?8'd2:(sw==3'd2)?8'd4:8'd8; vstart=7'd0;
    vlmul=3'd0; vm=1'b1; vd=5'd8; vs2=5'd12; vs1=5'd4; vxrm=2'd0;
    set_md(sw, 3'd0);
    @(posedge clk); #1; start=0;
    cyc=0;
    while (!done && cyc<600) begin @(posedge clk); #1; cyc=cyc+1; end
    if (!done) begin $display("FAIL vfp timeout %0s", nm); errors=errors+1; end
    if (!fflags_set) begin
      $display("FAIL %0s fflags_set missing", nm); errors=errors+1;
    end
    if (fflags_data !== exp_fl) begin
      $display("FAIL %0s fflags=%h exp=%h", nm, fflags_data, exp_fl); errors=errors+1;
    end
    for (i=0;i<2;i=i+1) begin
      ext_read(5'd8, i[1:0], got);
      if (got !== exp) begin
        $display("FAIL %0s beat=%0d got=%h exp=%h", nm, i, got, exp); errors=errors+1;
      end
    end
    while (busy) @(posedge clk);
  end
endtask

// widening variant: vd is wide (vd_eew=sew+1), sources narrow; the
// destination element count per beat halves, so vl counts WIDE elements
// and the two 64-bit destination beats hold vl=4 wide elements (e32 out)
// or vl=2 (e64 out).
task check_vfpw;
  input [255:0] nm; input [6:0] o; input [2:0] sw;
  input [63:0] av, bv, cv, exp;
  input [4:0] exp_fl;
  reg [63:0] got; integer i;
  begin
    load_all();
    ext_write(5'd12, 2'd0, av); ext_write(5'd12, 2'd1, av);   // vs2 narrow
    ext_write(5'd4,  2'd0, bv); ext_write(5'd4,  2'd1, bv);   // vs1 narrow
    ext_write(5'd8,  2'd0, cv); ext_write(5'd8,  2'd1, cv);   // vd-old wide
    while (!start_ready) @(negedge clk);
    @(negedge clk); start=1; op=o; sew=sw;
    vl=(sw==3'd2)?8'd2:8'd4; vstart=7'd0;
    vlmul=3'd0; vm=1'b1; vd=5'd8; vs2=5'd12; vs1=5'd4; vxrm=2'd0;
    // metadata: narrow sources, wide destination
    vd_eew=sw+3'd1; vd_emul=3'd1;
    vs2_eew=sw; vs2_emul=3'd0; vs1_eew=sw; vs1_emul=3'd0;
    @(posedge clk); #1; start=0;
    cyc=0;
    while (!done && cyc<600) begin @(posedge clk); #1; cyc=cyc+1; end
    if (!done) begin $display("FAIL vfpw timeout %0s", nm); errors=errors+1; end
    if (fflags_data !== exp_fl) begin
      $display("FAIL %0s fflags=%h exp=%h", nm, fflags_data, exp_fl); errors=errors+1;
    end
    for (i=0;i<2;i=i+1) begin
      ext_read(5'd8, i[1:0], got);
      if (got !== exp) begin
        $display("FAIL %0s beat=%0d got=%h exp=%h", nm, i, got, exp); errors=errors+1;
      end
    end
    while (busy) @(posedge clk);
  end
endtask

// .vf form: the scalar replaces vs1, replicated per element after the
// NaN-box check at SEW width.  sw selects the width, sc is the raw
// 64-bit scalar as it arrives from the FPR readout.
task check_vfpvf;
  input [255:0] nm; input [6:0] o; input [2:0] sw;
  input [63:0] av, sc, cv, exp;
  input [4:0] exp_fl;
  reg [63:0] got; integer i;
  begin
    load_all();
    ext_write(5'd12, 2'd0, av); ext_write(5'd12, 2'd1, av);   // vs2
    ext_write(5'd8,  2'd0, cv); ext_write(5'd8,  2'd1, cv);   // vd-old
    while (!start_ready) @(negedge clk);
    @(negedge clk); start=1; op=o; sew=sw;
    vl=(sw==3'd3)?8'd2:(sw==3'd2)?8'd4:8'd8; vstart=7'd0;
    vlmul=3'd0; vm=1'b1; vd=5'd8; vs2=5'd12; vs1=5'd4; vxrm=2'd0;
    scalar_en=1'b1; scalar=sc;
    set_md(sw, 3'd0);
    @(posedge clk); #1; start=0; scalar_en=1'b0;
    cyc=0;
    while (!done && cyc<600) begin @(posedge clk); #1; cyc=cyc+1; end
    if (!done) begin $display("FAIL vfpvf timeout %0s", nm); errors=errors+1; end
    if (fflags_data !== exp_fl) begin
      $display("FAIL %0s fflags=%h exp=%h", nm, fflags_data, exp_fl); errors=errors+1;
    end
    for (i=0;i<2;i=i+1) begin
      ext_read(5'd8, i[1:0], got);
      if (got !== exp) begin
        $display("FAIL %0s beat=%0d got=%h exp=%h", nm, i, got, exp); errors=errors+1;
      end
    end
    while (busy) @(posedge clk);
  end
endtask


//------------------------------------------------------------------
// 2e28 vector FP conversion / sign-injection engine checks.
// Source vs2 beats are s0/s1 (and v10/v11 group beats for narrow:
// s0,s1 = v10 beats, s2,s3 = v11 beats).  For same-width sign
// injection s2/s3 carry the vs1 register beats.
//------------------------------------------------------------------
task check_cvt;
  input [255:0] nm;
  input [7:0] o;
  input [2:0] sw;
  input [7:0] l;
  input [2:0] de, dem, se, sem;
  input [2:0] frmv;
  input [63:0] s0, s1, s2, s3;
  input [63:0] d0, d1, d2, d3;
  input [63:0] e0, e1, e2, e3;
  input [4:0] ef;
  input sen;
  input [63:0] sc;
  reg [63:0] got;
  begin
    load_all();
    ext_write(5'd8, 2'd0, d0); ext_write(5'd8, 2'd1, d1);
    ext_write(5'd9, 2'd0, d2); ext_write(5'd9, 2'd1, d3);
    ext_write(5'd10, 2'd0, s0); ext_write(5'd10, 2'd1, s1);
    ext_write(5'd11, 2'd0, s2); ext_write(5'd11, 2'd1, s3);
    ext_write(5'd12, 2'd0, s2); ext_write(5'd12, 2'd1, s3);
    if (!test_vm) begin
      @(negedge clk); ext_v0_we=1; ext_v0_beat=2'd0; ext_v0_data=test_v0;
      @(posedge clk); #1; ext_v0_we=0;
      @(negedge clk); ext_v0_we=1; ext_v0_beat=2'd1; ext_v0_data=64'd0;
      @(posedge clk); #1; ext_v0_we=0;
    end
    while (!start_ready) @(negedge clk);
    @(negedge clk);
    start=1; op=o; sew=sw; vl=l; vstart=7'd0; vlmul=3'd0; vm=test_vm;
    vd=5'd8; vs2=5'd10; vs1=5'd12; vxrm=2'd0; frm_val=frmv;
    scalar_en=sen; scalar=sc;
    vd_eew=de; vd_emul=dem; vs2_eew=se; vs2_emul=sem;
    vs1_eew=se; vs1_emul=sem;
    @(posedge clk); #1; start=0; scalar_en=1'b0;
    cyc=0;
    while (!done && cyc<800) begin @(posedge clk); #1; cyc=cyc+1; end
    if (!done) begin
      $display("FAIL cvt %0s timeout", nm); errors=errors+1;
      while (busy) @(posedge clk);
    end else begin
      if (!fflags_set) begin
        $display("FAIL cvt %0s fflags_set missing", nm); errors=errors+1;
      end
      if (fflags_data !== ef) begin
        $display("FAIL cvt %0s fflags=%h exp=%h", nm, fflags_data, ef);
        errors=errors+1;
      end
      ext_read(5'd8, 2'd0, got);
      if (got !== e0) begin
        $display("FAIL cvt %0s v8b0 got=%h exp=%h", nm, got, e0);
        errors=errors+1;
      end
      ext_read(5'd8, 2'd1, got);
      if (got !== e1) begin
        $display("FAIL cvt %0s v8b1 got=%h exp=%h", nm, got, e1);
        errors=errors+1;
      end
      ext_read(5'd9, 2'd0, got);
      if (got !== e2) begin
        $display("FAIL cvt %0s v9b0 got=%h exp=%h", nm, got, e2);
        errors=errors+1;
      end
      ext_read(5'd9, 2'd1, got);
      if (got !== e3) begin
        $display("FAIL cvt %0s v9b1 got=%h exp=%h", nm, got, e3);
        errors=errors+1;
      end
      n = n + 1;
      wait_idle();
    end
  end
endtask


//------------------------------------------------------------------
// 2e30 widening FP add/sub engine checks: 108 vectors from the
// independent exact-rational oracle, covering all 8 instructions,
// e16->e32 and e32->e64, rounding modes, tails, masks and NaN-boxing.
//------------------------------------------------------------------
task check_wide_addsub_vectors;
  integer ci;
  reg [7:0]  top, tvl;
  reg [2:0]  tsew, tde, tdem, tse, tsem, ts1e, tfrm;
  reg        tvm, tsen;
  reg [63:0] tv0, tsc, gotw;
  begin
    for (ci = 0; ci < WAN; ci = ci + 1) begin
      load_all();
      ext_write(5'd8, 2'd0, WA_D0[ci*64 +: 64]);
      ext_write(5'd8, 2'd1, WA_D1[ci*64 +: 64]);
      ext_write(5'd9, 2'd0, WA_D2[ci*64 +: 64]);
      ext_write(5'd9, 2'd1, WA_D3[ci*64 +: 64]);
      ext_write(5'd10, 2'd0, WA_S2_0[ci*64 +: 64]);
      ext_write(5'd10, 2'd1, WA_S2_1[ci*64 +: 64]);
      ext_write(5'd11, 2'd0, WA_S2_2[ci*64 +: 64]);
      ext_write(5'd11, 2'd1, WA_S2_3[ci*64 +: 64]);
      ext_write(5'd12, 2'd0, WA_S1_0[ci*64 +: 64]);
      ext_write(5'd12, 2'd1, WA_S1_1[ci*64 +: 64]);
      top  = WA_OP[ci*8 +: 8];
      tsew = WA_SEW[ci*3 +: 3];
      tvl  = WA_VL[ci*8 +: 8];
      tvm  = WA_VM[ci];
      tv0  = WA_V0[ci*64 +: 64];
      tfrm = WA_FRM[ci*3 +: 3];
      tsen = WA_SEN[ci];
      tsc  = WA_SC[ci*64 +: 64];
      tde  = WA_DEEW[ci*3 +: 3];
      tdem = WA_DEMUL[ci*3 +: 3];
      tse  = WA_SEEW[ci*3 +: 3];
      tsem = WA_SEMUL[ci*3 +: 3];
      ts1e = WA_S1EW[ci*3 +: 3];
      if (!tvm) begin
        @(negedge clk); ext_v0_we=1; ext_v0_beat=2'd0; ext_v0_data=tv0;
        @(posedge clk); #1; ext_v0_we=0;
        @(negedge clk); ext_v0_we=1; ext_v0_beat=2'd1; ext_v0_data=64'd0;
        @(posedge clk); #1; ext_v0_we=0;
      end
      while (!start_ready) @(negedge clk);
      @(negedge clk);
      start=1; op=top; sew=tsew; vl=tvl; vstart=7'd0; vlmul=3'd0; vm=tvm;
      vd=5'd8; vs2=5'd10; vs1=5'd12; vxrm=2'd0; frm_val=tfrm;
      scalar_en=tsen; scalar=tsc;
      vd_eew=tde; vd_emul=tdem; vs2_eew=tse; vs2_emul=tsem;
      vs1_eew=ts1e; vs1_emul=3'd0;
      @(posedge clk); #1; start=0; scalar_en=1'b0;
      cyc=0;
      while (!done && cyc<800) begin @(posedge clk); #1; cyc=cyc+1; end
      if (!done) begin
        $display("FAIL wideadd %0d op=%0d timeout", ci, top); errors=errors+1;
        while (busy) @(posedge clk);
      end else begin
        if (!fflags_set) begin
          $display("FAIL wideadd %0d op=%0d fflags_set missing", ci, top); errors=errors+1;
        end
        if (fflags_data !== WA_EF[ci*5 +: 5]) begin
          $display("FAIL wideadd %0d op=%0d sew=%0d fflags=%h exp=%h",
                   ci, top, tsew, fflags_data, WA_EF[ci*5 +: 5]); errors=errors+1;
        end
        ext_read(5'd8, 2'd0, gotw);
        if (gotw !== WA_E0[ci*64 +: 64]) begin
          $display("FAIL wideadd %0d op=%0d v8b0 got=%h exp=%h", ci, top, gotw, WA_E0[ci*64 +: 64]);
          errors=errors+1;
        end
        ext_read(5'd8, 2'd1, gotw);
        if (gotw !== WA_E1[ci*64 +: 64]) begin
          $display("FAIL wideadd %0d op=%0d v8b1 got=%h exp=%h", ci, top, gotw, WA_E1[ci*64 +: 64]);
          errors=errors+1;
        end
        ext_read(5'd9, 2'd0, gotw);
        if (gotw !== WA_E2[ci*64 +: 64]) begin
          $display("FAIL wideadd %0d op=%0d v9b0 got=%h exp=%h", ci, top, gotw, WA_E2[ci*64 +: 64]);
          errors=errors+1;
        end
        ext_read(5'd9, 2'd1, gotw);
        if (gotw !== WA_E3[ci*64 +: 64]) begin
          $display("FAIL wideadd %0d op=%0d v9b1 got=%h exp=%h", ci, top, gotw, WA_E3[ci*64 +: 64]);
          errors=errors+1;
        end
        n = n + 1;
        wait_idle();
      end
    end
  end
endtask

task wait_idle;
  integer wc;
  begin
    wc=0;
    while (!done && wc<500) begin @(posedge clk); #1; wc=wc+1; end
    if (!done) begin $display("FAIL timeout wait_idle"); errors=errors+1; end
    while (busy) begin @(posedge clk); #1; end
  end
endtask

task run_compare;
  integer bb,e,base; reg [63:0] expmask, av, bv, got; reg sv;
  reg [63:0] nw, expw;
  begin
    load_all();
    while (!start_ready) @(negedge clk);
    @(negedge clk);
    start=1; op=5'd8; sew=3'd0; vl=8'd16; vstart=7'd0; vlmul=3'd0; vm=1;
    vd=5'd0; vs2=5'd8; vs1=5'd12;
    @(posedge clk); #1; start=0;
    wait_idle();
    // build expected mask word from the two e8 beats; each beat reads the
    // current destination mask word, so apply beat0 then beat1.
    expmask=rf_mem[0][0];
    for (bb=0;bb<2;bb=bb+1) begin
      base=bb*8;
      for (e=0;e<8;e=e+1) begin
        av=rf_mem[8][bb]; bv=rf_mem[12][bb];
        sv = ($signed(av[e*8 +:8]) < $signed(bv[e*8 +:8]));
        expmask[base+e] = sv;
      end
    end
    ext_read(5'd0,1'd0,got);
    if (got !== expmask) begin
      $display("FAIL compare mask got=%h exp=%h",got,expmask); errors=errors+1;
    end else n=n+1;
    // compare wrote v0; a masked add must consume the v0 shadow result
    while (!start_ready) @(negedge clk);
    @(negedge clk);
    start=1; op=5'd0; sew=3'd0; vl=8'd16; vstart=7'd0; vlmul=3'd0; vm=0;
    vd=5'd4; vs2=5'd8; vs1=5'd12;
    @(posedge clk); #1; start=0;
    wait_idle();
    for (bb=0;bb<2;bb=bb+1) begin
      expw=rf_mem[4][bb];
      nw=elem_op(5'd0,3'd0,rf_mem[8][bb],rf_mem[12][bb]);
      base=bb*8;
      for (e=0;e<8;e=e+1) if (expmask[base+e]) expw[e*8 +:8]=nw[e*8 +:8];
      ext_read(5'd4,bb[1:0],got);
      if (got !== expw) begin
        $display("FAIL compare-follow add beat %0d got=%h exp=%h",bb,got,expw); errors=errors+1;
      end else n=n+1;
    end
  end
endtask

task run_exception;
  begin
    // unsupported slide op: exception, no busy/done
    @(negedge clk);
    start=1; op=5'd20; sew=3'd0; vl=8'd16; vstart=0; vlmul=0; vm=1;
    vd=5'd1; vs2=5'd2; vs1=5'd3;
    @(posedge clk); #1; start=0;
    if (!exc || exc_code !== 2'd1 || busy) begin
      $display("FAIL unsupported op exc=%b code=%0d busy=%b",exc,exc_code,busy); errors=errors+1;
    end else n=n+1;
    // start while busy: start_ready low, exception code 2, execution continues
    while (!start_ready) @(negedge clk);
    @(negedge clk);
    start=1; op=5'd0; sew=3'd0; vl=8'd16; vstart=0; vlmul=0; vm=1;
    vd=5'd1; vs2=5'd2; vs1=5'd3;
    @(posedge clk); #1; start=0;
    repeat (3) @(posedge clk); #1;
    if (!busy || start_ready) begin
      $display("FAIL busy interlock busy=%b ready=%b",busy,start_ready); errors=errors+1;
    end
    @(negedge clk); start=1; @(posedge clk); #1; start=0;
    if (!exc || exc_code !== 2'd2) begin
      $display("FAIL start-while-busy exc=%b code=%0d",exc,exc_code); errors=errors+1;
    end
    wait_idle();
  end
endtask

function [63:0] elem_op; input [4:0] o; input [2:0] s; input [63:0] a,b;
  integer i; reg [7:0] x8,y8; reg [15:0] x16,y16; reg [31:0] x32,y32;
  begin
    elem_op=64'b0;
    case(s)
    3'd0: for(i=0;i<8;i=i+1) begin
      x8=a[i*8 +:8]; y8=b[i*8 +:8];
      elem_op[i*8 +:8] = (o==5'd0)?(x8+y8):((o==5'd1)?(x8-y8):(x8&y8));
    end
    3'd1: for(i=0;i<4;i=i+1) begin
      x16=a[i*16 +:16]; y16=b[i*16 +:16];
      elem_op[i*16 +:16] = (o==5'd0)?(x16+y16):((o==5'd1)?(x16-y16):(x16&y16));
    end
    3'd2: for(i=0;i<2;i=i+1) begin
      x32=a[i*32 +:32]; y32=b[i*32 +:32];
      elem_op[i*32 +:32] = (o==5'd0)?(x32+y32):((o==5'd1)?(x32-y32):(x32&y32));
    end
    default: ;
    endcase
  end
endfunction

task run_case; input [4:0] o; input [2:0] s; input [7:0] l;
  input [6:0] vs; input [2:0] lm; input m; input [4:0] d,s2,s1;
  input [63:0] v0w;
  integer off,bb,e,ec,base,el; reg act; reg [63:0] expw, nw, av, bv; reg [63:0] got;
  begin
    load_all();
    if (!m) begin
      @(negedge clk); ext_v0_we=1; ext_v0_beat=0; ext_v0_data=v0w;
      @(posedge clk); #1; ext_v0_we=0;
    end
    max_q=0;
    while (!start_ready) @(negedge clk);
    @(negedge clk);
    start=1; op=o; sew=s; vl=l; vstart=vs; vlmul=lm; vm=m;
    set_md(s, lm);
    vd=d; vs2=s2; vs1=s1;
    @(posedge clk); #1; start=0;
    cyc=0;
    while (!done && cyc<400) begin @(posedge clk); #1; cyc=cyc+1; end
    if (!done) begin $display("FAIL timeout op=%0d sew=%0d",o,s); errors=errors+1; end
    while (busy) begin @(posedge clk); #1; end
    ec = (s==0)?8:((s==1)?4:((s==2)?2:1));
    for(off=0;off<(1<<lm);off=off+1) begin
      for(bb=0;bb<2;bb=bb+1) begin
        expw=rf_mem[d+off][bb];
        nw=elem_op(o,s,rf_mem[s2+off][bb],rf_mem[s1+off][bb]);
        base=((off*2)+bb)*ec;
        for(e=0;e<ec;e=e+1) begin
          el=base+e;
          act=(el>=vs)&&(el<l)&&(m?1'b1:((v0w>>el)&1'b1));
          if (act) begin
            case(s)
            3'd0: expw[e*8 +:8]=nw[e*8 +:8];
            3'd1: expw[e*16+:16]=nw[e*16+:16];
            3'd2: expw[e*32+:32]=nw[e*32+:32];
            default: expw=nw;
            endcase
          end
        end
        ext_read(d+off,bb,got);
        if (got !== expw) begin
          $display("FAIL op=%0d sew=%0d vd=%0d off=%0d beat=%0d got=%h exp=%h",o,s,d,off,bb,got,expw);
          errors=errors+1;
        end
      end
    end
  end
endtask

// A0 descriptor/writeback protocol:
//  - vd==vs2 overlap is legal and must read the old source on every beat;
//    the engine's own writeback carries the same beat tag and must not be
//    forwarded back onto that source;
//  - each beat exposes one tagged writeback record whose destination
//    descriptor is v8/beat N, use=1, is_fp=0 with A0-default eew/emul;
//  - tags are unique and consecutive per pushed beat.
task check_wb_overlap;
  input [255:0] nm;
  input [7:0] l;
  integer bb,e,base,cyc2,nb,got_beats;
  reg [63:0] nw, expw, got;
  reg [7:0] t0;
  begin
    load_all();
    while (!start_ready) @(negedge clk);
    @(negedge clk);
    start=1; op=5'd0; sew=3'd0; vl=l; vstart=7'd0; vlmul=3'd0; vm=1'b1;
    vd=5'd8; vs2=5'd8; vs1=5'd4; vxrm=2'd0;
    @(posedge clk); #1; start=0;
    cyc2=0; nb=0;
    while (!done && cyc2<400) begin
      @(negedge clk);
      if (wb_valid) begin
        if (nb==0) t0=wb_tag;
        else if (wb_tag !== (t0 + nb[7:0])) begin
          $display("FAIL %0s tag=%0d exp=%0d", nm, wb_tag, t0 + nb[7:0]);
          errors=errors+1;
        end
        if (wb_desc !== `RVV_WB_DESC(1'b0, 5'd8, nb[1:0], 3'd0, 3'd0)) begin
          $display("FAIL %0s wb_desc=%h beat=%0d", nm, wb_desc, nb);
          errors=errors+1;
        end
        nw = elem_op(5'd0, 3'd0, rf_mem[8][nb[1:0]], rf_mem[4][nb[1:0]]);
        expw = rf_mem[8][nb[1:0]];
        base = nb*8;
        for (e=0;e<8;e=e+1)
          if ((base+e) < l) expw[e*8 +:8] = nw[e*8 +:8];
        if (wb_data !== expw) begin
          $display("FAIL %0s wb_data beat=%0d got=%h exp=%h", nm, nb, wb_data, expw);
          errors=errors+1;
        end
        nb = nb + 1;
      end
      @(posedge clk); #1; cyc2 = cyc2 + 1;
    end
    if (!done) begin $display("FAIL %0s timeout", nm); errors=errors+1; end
    got_beats = (l + 8'd7) >> 3;
    if (nb != got_beats) begin
      $display("FAIL %0s wb count=%0d exp=%0d", nm, nb, got_beats); errors=errors+1;
    end
    while (busy) @(posedge clk);
    // verify the actual RF writeback agrees with the tagged record
    for (bb=0;bb<got_beats;bb=bb+1) begin
      nw = elem_op(5'd0, 3'd0, rf_mem[8][bb], rf_mem[4][bb]);
      expw = rf_mem[8][bb];
      base = bb*8;
      for (e=0;e<8;e=e+1)
        if ((base+e) < l) expw[e*8 +:8] = nw[e*8 +:8];
      ext_read(5'd8, bb[1:0], got);
      if (got !== expw) begin
        $display("FAIL %0s rf beat=%0d got=%h exp=%h", nm, bb, got, expw);
        errors=errors+1;
      end
    end
    n=n+1;
  end
endtask

// A1 per-operand eew/emul metadata through the beat sequencer, queue and
// tagged writeback record for a same-width operation.  e8/m2 exercises the
// non-zero emul field and group register/beat mapping; e32/m1 exercises a
// non-zero eew field.  (e8/m1 unchanged wb_desc is pinned by check_wb_overlap
// above.)
task check_wb_meta_same;
  input [255:0] nm;
  input [2:0] sw, lm;
  input [7:0] l;
  input [4:0] d, s2, s1;
  integer bb, e, off, bank, ec, base, el, cyc2, nb, got_beats, epb;
  reg [63:0] nw, expw, got;
  reg [7:0] t0;
  reg [4:0] er;
  reg [1:0] eb;
  begin
    load_all();
    while (!start_ready) @(negedge clk);
    @(negedge clk);
    start=1; op=5'd0; sew=sw; vl=l; vstart=7'd0; vlmul=lm; vm=1'b1;
    vd=d; vs2=s2; vs1=s1; vxrm=2'd0;
    set_md(sw, lm);
    @(posedge clk); #1; start=0;
    cyc2=0; nb=0;
    while (!done && cyc2<400) begin
      @(negedge clk);
      if (wb_valid) begin
        if (nb==0) t0=wb_tag;
        else if (wb_tag !== (t0 + nb[7:0])) begin
          $display("FAIL %0s tag=%0d exp=%0d", nm, wb_tag, t0 + nb[7:0]);
          errors=errors+1;
        end
        off  = nb >> 1;
        bank = nb & 1;
        er   = d + off;
        eb   = bank[1:0];
        if (wb_desc !== `RVV_WB_DESC(1'b0, er, eb, sw, lm)) begin
          $display("FAIL %0s wb_desc=%h beat=%0d exp reg=%0d beat=%0d eew=%0d emul=%0d",
                   nm, wb_desc, nb, er, eb, sw, lm);
          errors=errors+1;
        end
        nw = elem_op(5'd0, sw, rf_mem[s2+off][bank], rf_mem[s1+off][bank]);
        expw = rf_mem[d+off][bank];
        ec = (sw==3'd0)?8:((sw==3'd1)?4:((sw==3'd2)?2:1));
        base = (off*2 + bank)*ec;
        for (e=0;e<ec;e=e+1) begin
          el = base + e;
          if (el < l) begin
            case (sw)
            3'd0: expw[e*8 +:8] = nw[e*8 +:8];
            3'd1: expw[e*16 +:16] = nw[e*16 +:16];
            3'd2: expw[e*32 +:32] = nw[e*32 +:32];
            default: expw = nw;
            endcase
          end
        end
        if (wb_data !== expw) begin
          $display("FAIL %0s wb_data beat=%0d got=%h exp=%h", nm, nb, wb_data, expw);
          errors=errors+1;
        end
        nb = nb + 1;
      end
      @(posedge clk); #1; cyc2 = cyc2 + 1;
    end
    if (!done) begin $display("FAIL %0s timeout", nm); errors=errors+1; end
    epb = (sw==3'd0)?8:((sw==3'd1)?4:((sw==3'd2)?2:1));
    got_beats = (l + epb - 1) / epb;
    if (nb != got_beats) begin
      $display("FAIL %0s wb count=%0d exp=%0d", nm, nb, got_beats); errors=errors+1;
    end
    while (busy) @(posedge clk);
    // verify the RF writes landed on the per-register beats in wb_desc
    for (bb=0;bb<got_beats;bb=bb+1) begin
      off = bb >> 1; bank = bb & 1;
      nw = elem_op(5'd0, sw, rf_mem[s2+off][bank], rf_mem[s1+off][bank]);
      expw = rf_mem[d+off][bank];
      ec = (sw==3'd0)?8:((sw==3'd1)?4:((sw==3'd2)?2:1));
      base = (off*2 + bank)*ec;
      for (e=0;e<ec;e=e+1) begin
        el = base + e;
        if (el < l) begin
          case (sw)
          3'd0: expw[e*8 +:8] = nw[e*8 +:8];
          3'd1: expw[e*16 +:16] = nw[e*16 +:16];
          3'd2: expw[e*32 +:32] = nw[e*32 +:32];
          default: expw = nw;
          endcase
        end
      end
      eb = bank[1:0];
      ext_read(d+off, eb, got);
      if (got !== expw) begin
        $display("FAIL %0s rf beat=%0d got=%h exp=%h", nm, bb, got, expw);
        errors=errors+1;
      end
    end
    n=n+1;
  end
endtask

// Mixed destination/source EEW: vadd at SEW=16/m1 with an e16/m1 destination
// and e8/m1 sources, vl=8.  The e16 destination has two 64-bit beats; both
// beats are supplied by source beat 0 (four e8 elements per e16 beat in the
// beat-rate sense, one e8 beat spans both destination beats).  The writeback
// descriptors must carry destination eew=1/emul=0, and the lane still
// computes at the instruction SEW=16 from the source beat 0 data.
task check_md_mixed;
  integer bb, nb, cyc2;
  reg [63:0] expw, got;
  reg [7:0] t0;
  reg [1:0] eb;
  begin
    load_all();
    while (!start_ready) @(negedge clk);
    @(negedge clk);
    start=1; op=5'd0; sew=3'd1; vl=8'd8; vstart=7'd0; vlmul=3'd0; vm=1'b1;
    vd=5'd4; vs2=5'd8; vs1=5'd12; vxrm=2'd0;
    vd_eew=3'd1; vd_emul=3'd0;            // destination e16/m1
    vs2_eew=3'd0; vs2_emul=3'd0;          // sources e8/m1
    vs1_eew=3'd0; vs1_emul=3'd0;
    @(posedge clk); #1; start=0;
    cyc2=0; nb=0;
    while (!done && cyc2<400) begin
      @(negedge clk);
      if (wb_valid) begin
        if (nb==0) t0=wb_tag;
        else if (wb_tag !== (t0 + nb[7:0])) begin
          $display("FAIL mixed md tag=%0d exp=%0d", wb_tag, t0 + nb[7:0]);
          errors=errors+1;
        end
        eb = nb[1:0];
        if (wb_desc !== `RVV_WB_DESC(1'b0, 5'd4, eb, 3'd1, 3'd0)) begin
          $display("FAIL mixed md wb_desc=%h beat=%0d", wb_desc, nb);
          errors=errors+1;
        end
        expw = elem_op(5'd0, 3'd1, rf_mem[8][0], rf_mem[12][0]);
        if (wb_data !== expw) begin
          $display("FAIL mixed md wb_data beat=%0d got=%h exp=%h", nb, wb_data, expw);
          errors=errors+1;
        end
        nb = nb + 1;
      end
      @(posedge clk); #1; cyc2 = cyc2 + 1;
    end
    if (!done) begin $display("FAIL mixed md timeout"); errors=errors+1; end
    if (nb != 2) begin $display("FAIL mixed md beat count=%0d exp=2", nb); errors=errors+1; end
    while (busy) @(posedge clk);
    expw = elem_op(5'd0, 3'd1, rf_mem[8][0], rf_mem[12][0]);
    for (bb=0;bb<2;bb=bb+1) begin
      ext_read(5'd4, bb[1:0], got);
      if (got !== expw) begin
        $display("FAIL mixed md rf beat=%0d got=%h exp=%h", bb, got, expw);
        errors=errors+1;
      end
    end
    n=n+1;
  end
endtask

// Compare-mask destination descriptors: both e8/m1 compare beats write the
// mask word of vd (reg=vd, beat=mask bank 0) and carry the vd metadata.
task check_wb_compare_md;
  integer bb, e, base, nb, cyc2;
  reg [63:0] expmask, av, bv, got;
  reg sv;
  reg [7:0] t0;
  begin
    load_all();
    while (!start_ready) @(negedge clk);
    @(negedge clk);
    start=1; op=`RVV_ALU_SLT; sew=3'd0; vl=8'd16; vstart=7'd0; vlmul=3'd0; vm=1'b1;
    vd=5'd0; vs2=5'd8; vs1=5'd12; vxrm=2'd0;
    set_md(3'd0, 3'd0);
    @(posedge clk); #1; start=0;
    cyc2=0; nb=0;
    while (!done && cyc2<400) begin
      @(negedge clk);
      if (wb_valid) begin
        if (nb==0) t0=wb_tag;
        else if (wb_tag !== (t0 + nb[7:0])) begin
          $display("FAIL compare md tag=%0d exp=%0d", wb_tag, t0 + nb[7:0]);
          errors=errors+1;
        end
        if (wb_desc !== `RVV_WB_DESC(1'b0, 5'd0, 2'd0, 3'd0, 3'd0)) begin
          $display("FAIL compare md wb_desc=%h beat=%0d", wb_desc, nb);
          errors=errors+1;
        end
        nb = nb + 1;
      end
      @(posedge clk); #1; cyc2 = cyc2 + 1;
    end
    if (!done) begin $display("FAIL compare md timeout"); errors=errors+1; end
    if (nb != 2) begin $display("FAIL compare md beat count=%0d exp=2", nb); errors=errors+1; end
    while (busy) @(posedge clk);
    expmask = rf_mem[0][0];
    for (bb=0;bb<2;bb=bb+1) begin
      base = bb*8;
      for (e=0;e<8;e=e+1) begin
        av = rf_mem[8][bb]; bv = rf_mem[12][bb];
        sv = ($signed(av[e*8 +:8]) < $signed(bv[e*8 +:8]));
        expmask[base+e] = sv;
      end
    end
    ext_read(5'd0, 1'd0, got);
    if (got !== expmask) begin
      $display("FAIL compare md mask got=%h exp=%h", got, expmask);
      errors=errors+1;
    end
    n=n+1;
  end
endtask

//------------------------------------------------------------------
// A3 mixed-width helpers
//------------------------------------------------------------------
task a3_launch;
  input [7:0] o; input [2:0] sw, lm;
  input [2:0] de, se, s1e;
  input [2:0] dem, s2m, s1m;
  input [7:0] l; input [6:0] vs; input m;
  input [4:0] d, s2, s1;
  input [1:0] vx; input sen; input [63:0] sc;
  begin
    while (!start_ready) @(negedge clk);
    @(negedge clk);
    start=1; op=o; sew=sw; vl=l; vstart=vs; vlmul=lm; vm=m;
    vd=d; vs2=s2; vs1=s1; vxrm=vx; scalar_en=sen; scalar=sc;
    vd_eew=de; vd_emul=dem; vs2_eew=se; vs2_emul=s2m;
    vs1_eew=s1e; vs1_emul=s1m;
    @(posedge clk); #1; start=0;
  end
endtask

task a3_wait;
  integer wc;
  begin
    wc=0;
    while (!done && wc<1200) begin @(posedge clk); #1; wc=wc+1; end
    if (!done) begin $display("FAIL a3 timeout"); errors=errors+1; end
  end
endtask

// read a 128-bit register group as two 64-bit beats (vreg is aligned base)
task read_beats; input [4:0] r; input [1:0] nb; output [63:0] b0, b1;
  begin
    ext_read(r, 2'd0, b0);
    ext_read(r, 2'd1, b1);
  end
endtask

task chk_result2;
  input [255:0] nm;
  input exp_sat;
  input [63:0] e0, e1;
  begin
    if (vxsat_set !== exp_sat) begin
      $display("FAIL %0s vxsat=%b exp=%b", nm, vxsat_set, exp_sat);
      errors = errors + 1;
    end
    ext_read(5'd8, 2'd0, got);
    if (got !== e0) begin
      $display("FAIL %0s beat0 got=%h exp=%h", nm, got, e0);
      errors = errors + 1;
    end
    ext_read(5'd8, 2'd1, got);
    if (got !== e1) begin
      $display("FAIL %0s beat1 got=%h exp=%h", nm, got, e1);
      errors = errors + 1;
    end
    wait_idle();
  end
endtask

task chk_satv;
  input [255:0] nm; input exp_sat;
  begin
    if (vxsat_set !== exp_sat) begin
      $display("FAIL %0s vxsat=%b exp=%b", nm, vxsat_set, exp_sat);
      errors = errors + 1;
    end
  end
endtask
task chk_beat_at;
  input [255:0] nm; input [4:0] r; input [1:0] bt; input [63:0] exp;
  begin
    ext_read(r, bt, got);
    if (got !== exp) begin
      $display("FAIL %0s r=%0d beat=%0d got=%h exp=%h", nm, r, bt, got, exp);
      errors = errors + 1;
    end
  end
endtask

//------------------------------------------------------------------
// Integer mask-logical, merge, and move engine checks
//------------------------------------------------------------------
task int_set_regs;
  input [63:0] d0, d1, a0, a1, b0, b1;
  begin
    ext_write(5'd8,  2'd0, d0); ext_write(5'd8,  2'd1, d1);
    ext_write(5'd12, 2'd0, a0); ext_write(5'd12, 2'd1, a1);
    ext_write(5'd4,  2'd0, b0); ext_write(5'd4,  2'd1, b1);
  end
endtask

task int_load_v0;
  input [63:0] b0, b1;
  begin
    @(negedge clk); ext_v0_we=1; ext_v0_beat=2'd0; ext_v0_data=b0;
    @(posedge clk); #1; ext_v0_we=0;
    @(negedge clk); ext_v0_we=1; ext_v0_beat=2'd1; ext_v0_data=b1;
    @(posedge clk); #1; ext_v0_we=0;
  end
endtask

task int_masklog;
  input [255:0] nm;
  input [6:0] o;
  input [2:0] sw;
  input [7:0] l;
  input [6:0] vs;
  input [63:0] e0, e1;
  begin
    int_set_regs(64'hAAAA_AAAA_AAAA_AAAA, 64'h1111_1111_1111_1111,
                 64'hF0F0_F0F0_0F0F_0F0F, 64'h0F0F_0F0F_0F0F_0F0F,
                 64'hFF00_FF00_00FF_00FF, 64'h00FF_00FF_00FF_00FF);
    a3_launch(o, sw, 3'd0,
               sw, sw, sw, 3'd0, 3'd0, 3'd0,
               l, vs, 1'b1, 5'd8, 5'd12, 5'd4,
               2'd0, 1'b0, 64'd0);
    a3_wait();
    chk_result2(nm, 1'b0, e0, e1);
  end
endtask

task int_masklog_noop;
  input [255:0] nm;
  input [7:0] l;
  input [6:0] vs;
  begin
    int_set_regs(64'hAAAA_AAAA_AAAA_AAAA, 64'h1111_1111_1111_1111,
                 64'hF0F0_F0F0_0F0F_0F0F, 64'h0F0F_0F0F_0F0F_0F0F,
                 64'hFF00_FF00_00FF_00FF, 64'h00FF_00FF_00FF_00FF);
    a3_launch(`RVV_ALU_VMAND, 3'd0, 3'd0,
              3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0,
              l, vs, 1'b1, 5'd8, 5'd12, 5'd4,
              2'd0, 1'b0, 64'd0);
    a3_wait();
    chk_beat_at(nm, 5'd8, 2'd0, 64'hAAAA_AAAA_AAAA_AAAA);
    chk_beat_at(nm, 5'd8, 2'd1, 64'h1111_1111_1111_1111);
    wait_idle();
  end
endtask

// Mask-logical result into vd=0 must update both the RF mask word and the
// dedicated v0 shadow beat by beat (bit tails preserved from the old v0/RF).
task int_masklog_vd0;
  begin
    int_set_regs(64'hAAAA_AAAA_AAAA_AAAA, 64'h1111_1111_1111_1111,
                 64'hF0F0_F0F0_0F0F_0F0F, 64'h0F0F_0F0F_0F0F_0F0F,
                 64'hFF00_FF00_00FF_00FF, 64'h00FF_00FF_00FF_00FF);
    ext_write(5'd0, 2'd0, 64'h9999_9999_9999_9999);
    ext_write(5'd0, 2'd1, 64'hBBBB_BBBB_BBBB_BBBB);
    int_load_v0(64'hDEAD_BEEF_DEAD_BEEF, 64'hCAFE_BABE_CAFE_BABE);
    a3_launch(`RVV_ALU_VMAND, 3'd0, 3'd0,
              3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0,
              8'd80, 7'd0, 1'b1, 5'd0, 5'd12, 5'd4,
              2'd0, 1'b0, 64'd0);
    a3_wait();
    chk_beat_at("masklog vd0 rf b0", 5'd0, 2'd0, 64'hF000_F000_000F_000F);
    chk_beat_at("masklog vd0 rf b1", 5'd0, 2'd1, 64'hBBBB_BBBB_BBBB_000F);
    if (dut.v0sh.v0[0] !== 64'hF000_F000_000F_000F) begin
      $display("FAIL masklog vd0 shadow b0 got=%h exp=F000F000000F000F",
               dut.v0sh.v0[0]);
      errors=errors+1;
    end
    if (dut.v0sh.v0[1] !== 64'hBBBB_BBBB_BBBB_000F) begin
      $display("FAIL masklog vd0 shadow b1 got=%h exp=BBBBBBBBBBBB000F",
               dut.v0sh.v0[1]);
      errors=errors+1;
    end
    wait_idle();
  end
endtask

task int_merge_e8;
  input [255:0] nm; input sen; input [63:0] sc;
  input [63:0] e0, e1;
  begin
    int_set_regs(64'hAAAA_AAAA_AAAA_AAAA, 64'hBBBB_BBBB_BBBB_BBBB,
                 64'h0123_4567_89AB_CDEF, 64'h1122_3344_5566_7788,
                 64'hFEDC_BA98_7654_3210, 64'h99AA_BBCC_DDEE_FF00);
    int_load_v0(64'h0000_0000_0000_03A5, 64'b0);
    a3_launch(`RVV_ALU_MERGE, 3'd0, 3'd0,
              3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0,
              8'd10, 7'd2, 1'b0, 5'd8, 5'd12, 5'd4,
              2'd0, sen, sc);
    a3_wait();
    chk_result2(nm, 1'b0, e0, e1);
  end
endtask

task int_merge_e32;
  input [255:0] nm; input sen; input [63:0] sc;
  input [63:0] e0, e1;
  begin
    int_set_regs(64'hAAAA_AAAA_AAAA_AAAA, 64'hBBBB_BBBB_BBBB_BBBB,
                 64'h0123_4567_89AB_CDEF, 64'h1122_3344_5566_7788,
                 64'hFEDC_BA98_7654_3210, 64'h99AA_BBCC_DDEE_FF00);
    int_load_v0(64'h0000_0000_0000_0002, 64'b0);
    a3_launch(`RVV_ALU_MERGE, 3'd2, 3'd0,
              3'd2, 3'd2, 3'd2, 3'd0, 3'd0, 3'd0,
              8'd3, 7'd1, 1'b0, 5'd8, 5'd12, 5'd4,
              2'd0, sen, sc);
    a3_wait();
    chk_result2(nm, 1'b0, e0, e1);
  end
endtask

task int_move_e8;
  input [255:0] nm; input sen; input [63:0] sc;
  input [63:0] e0, e1;
  begin
    int_set_regs(64'hAAAA_AAAA_AAAA_AAAA, 64'hBBBB_BBBB_BBBB_BBBB,
                 64'h0123_4567_89AB_CDEF, 64'h1122_3344_5566_7788,
                 64'hFEDC_BA98_7654_3210, 64'h99AA_BBCC_DDEE_FF00);
    int_load_v0(64'b0, 64'b0);
    a3_launch(`RVV_ALU_MV, 3'd0, 3'd0,
              3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0,
              8'd10, 7'd2, 1'b1, 5'd8, 5'd12, 5'd4,
              2'd0, sen, sc);
    a3_wait();
    chk_result2(nm, 1'b0, e0, e1);
  end
endtask

//------------------------------------------------------------------
// A5 FP scalar move / merge checks
//   vfmv.v.f: NaN-boxed scalar broadcast on active elements; tail and
//   pre-vstart elements keep old vd; e64 carries the raw 64-bit scalar.
//   vfmerge.vfm: v0=1 selects the scalar broadcast, v0=0 selects vs2;
//   tail and pre-vstart elements keep old vd.  Neither changes fflags,
//   but both pulse fflags_set and carry zero flag data.
//------------------------------------------------------------------
task fp_move_merge;
  input [255:0] nm;
  input [6:0] o;
  input [2:0] sw;
  input [7:0] l;
  input [6:0] vs;
  input m;
  input sen;
  input [63:0] sc;
  input [63:0] d0, d1, a0, a1;
  input [63:0] v0b0, v0b1;
  input [63:0] e0, e1;
  begin
    int_set_regs(d0, d1, a0, a1,
                 64'h1111_2222_3333_4444, 64'h5555_6666_7777_8888);
    if (!m) int_load_v0(v0b0, v0b1);
    a3_launch(o, sw, 3'd0,
              sw, sw, sw, 3'd0, 3'd0, 3'd0,
              l, vs, m, 5'd8, 5'd12, 5'd4,
              2'd0, sen, sc);
    a3_wait();
    if (!fflags_set) begin
      $display("FAIL %0s fflags_set missing", nm); errors=errors+1;
    end
    if (fflags_data !== 5'b0) begin
      $display("FAIL %0s fflags=%h exp=0", nm, fflags_data); errors=errors+1;
    end
    chk_result2(nm, 1'b0, e0, e1);
  end
endtask

initial begin
  clk=0; cpurst_b=0; flush=0; start=0; op=0; sew=0; vl=0; vstart=0; vlmul=0; vm=1; vxrm=0; frm_val=0;
  vd=0; vs2=0; vs1=0; scalar_en=1'b0; scalar=64'b0;
  vd_eew=0; vd_emul=0; vs2_eew=0; vs2_emul=0; vs1_eew=0; vs1_emul=0;
  ext_we=0; ext_wr_row=0; ext_wr_data=0;
  ext_rd_en=0; ext_rd_row=0; ext_v0_we=0; ext_v0_beat=0; ext_v0_data=0; errors=0; n=0; max_q=0;
  repeat(3) @(posedge clk); cpurst_b=1; repeat(2) @(posedge clk);

  $display("P2g-1: e8 add, LMUL1, vl16, unmasked");
  run_case(5'd0,3'd0,8'd16,7'd0,3'd0,1'b1,5'd4,5'd8,5'd12,64'b0);
  $display("P2g-1: e8 add, LMUL1, vl16, vstart5, v0 mask");
  run_case(5'd0,3'd0,8'd16,7'd5,3'd0,1'b0,5'd4,5'd8,5'd12,64'hF0F0_F0F0_F0F0_F0F0);
  $display("P2g-1: e32 sub, LMUL1, vl4, unmasked");
  run_case(5'd1,3'd2,8'd4,7'd0,3'd0,1'b1,5'd1,5'd2,5'd3,64'b0);
  $display("P2g-1: e8 and, LMUL2, vl32, group addressing");
  run_case(5'd2,3'd0,8'd32,7'd0,3'd1,1'b1,5'd4,5'd8,5'd12,64'b0);
  $display("P2g-1: vl0 no-op");
  run_case(5'd0,3'd0,8'd0,7'd0,3'd0,1'b1,5'd4,5'd8,5'd12,64'b0);

  $display("A0: vd==vs2 tagged writeback full beats");
  check_wb_overlap("wb overlap full", 8'd16);
  $display("A0: vd==vs2 tagged writeback partial/tail beat");
  check_wb_overlap("wb overlap tail", 8'd4);

  $display("A1: e8/m2 and e32/m1 wb_desc metadata fields");
  check_wb_meta_same("wb meta e8/m2", 3'd0, 3'd1, 8'd32, 5'd4, 5'd8, 5'd12);
  check_wb_meta_same("wb meta e32/m1", 3'd2, 3'd0, 8'd4, 5'd4, 5'd8, 5'd12);
  $display("A1: mixed destination/source EEW descriptors");
  check_md_mixed();
  $display("A1: compare-mask destination descriptor");
  check_wb_compare_md();

  $display("P2g-2: compare mask -> v0 shadow -> masked add");
  run_compare();
  $display("P2g-2: exception/interlock");
  run_exception();

  //------------------------------------------------------------------
  // vxsat: one sticky event per instruction, reported with done
  //
  // The value checks are the lane's clamp cases carried up to the engine, so
  // what is under test here is the reporting: the bit must be raised once, in
  // the same cycle as done, and must not be raised by an instruction that
  // stayed in range -- nor by one that was flushed before it finished.
  //------------------------------------------------------------------
  check_sat("vsaddu e8 carries", `RVV_ALU_SADDU, 3'd0,
            64'hf0f0_f0f0_f0f0_f0f0, 64'h2020_2020_2020_2020,
            64'hffff_ffff_ffff_ffff, 1'b1);
  check_sat("vsadd e8 positive overflow", `RVV_ALU_SADD, 3'd0,
            64'h7f7f_7f7f_7f7f_7f7f, 64'h0101_0101_0101_0101,
            64'h7f7f_7f7f_7f7f_7f7f, 1'b1);
  check_sat("vsaddu e8 in range", `RVV_ALU_SADDU, 3'd0,
            64'h0101_0101_0101_0101, 64'h0101_0101_0101_0101,
            64'h0202_0202_0202_0202, 1'b0);
  check_sat("vssubu e8 borrow", `RVV_ALU_SSUBU, 3'd0,
            64'h0101_0101_0101_0101, 64'h0202_0202_0202_0202,
            64'h0, 1'b1);
  check_sat("vssub e8 clamps to min", `RVV_ALU_SSUB, 3'd0,
            64'h8080_8080_8080_8080, 64'h0101_0101_0101_0101,
            64'h8080_8080_8080_8080, 1'b1);

  //------------------------------------------------------------------
  // fixed-point scaling shifts and averaging through the whole slice
  //
  // spike's values again, now read back through the RF: the opcode has to
  // survive the collector, the lane and the writeback, and the sticky report
  // has to come out of a non-adding operation.
  //------------------------------------------------------------------
  check_fp("vsaddu e8 anchor", `RVV_ALU_SADDU, 3'd0, 2'd0,
           64'hf0f0_f0f0_f0f0_f0f0, 64'h2020_2020_2020_2020,
           64'hffff_ffff_ffff_ffff, 1'b1);
  check_fp("vssrl e8 0x83 rnu", `RVV_ALU_SSRL, 3'd0, 2'd0,
           64'h8383_8383_8383_8383, 64'h0101_0101_0101_0101,
           64'h4242_4242_4242_4242, 1'b0);
  check_fp("vssrl e8 0x83 rdn", `RVV_ALU_SSRL, 3'd0, 2'd2,
           64'h8383_8383_8383_8383, 64'h0101_0101_0101_0101,
           64'h4141_4141_4141_4141, 1'b0);
  // a rounding carry-out wraps and leaves vxsat alone: spike reads 0x00 and
  // vxsat = 0 here, with the flag cleared first
  check_fp("vssra e8 0xff rnu wraps", `RVV_ALU_SSRA, 3'd0, 2'd0,
           64'hffff_ffff_ffff_ffff, 64'h0101_0101_0101_0101,
           64'h0000_0000_0000_0000, 1'b0);
  check_fp("vaaddu e8 1+0 rnu", `RVV_ALU_VAADDU, 3'd0, 2'd0,
           64'h0101_0101_0101_0101, 64'h0000_0000_0000_0000,
           64'h0101_0101_0101_0101, 1'b0);
  check_fp("vaadd e8 7f+7f rnu", `RVV_ALU_VAADD, 3'd0, 2'd0,
           64'h7f7f_7f7f_7f7f_7f7f, 64'h7f7f_7f7f_7f7f_7f7f,
           64'h7f7f_7f7f_7f7f_7f7f, 1'b0);
  check_fp("vasub e8 80-1 rnu", `RVV_ALU_VASUB, 3'd0, 2'd0,
           64'h8080_8080_8080_8080, 64'h0101_0101_0101_0101,
           64'hc0c0_c0c0_c0c0_c0c0, 1'b0);
  check_fp("vssrl e16 0x8001 rne", `RVV_ALU_SSRL, 3'd1, 2'd1,
           64'h8001_8001_8001_8001, 64'h0001_0001_0001_0001,
           64'h4000_4000_4000_4000, 1'b0);

  //------------------------------------------------------------------
  // only committed elements raise vxsat
  //------------------------------------------------------------------
  check_satcommit("sat active",     3'd0, 8'd8,  1'b1, 64'b0,
                  64'hffff_ffff_ffff_ffff, 64'hffff_ffff_ffff_ffff,
                  64'h0101_0101_0101_0101, 1'b1);
  check_satcommit("sat in the tail", 3'd0, 8'd8, 1'b1, 64'b0,
                  64'h0101_0101_0101_0101, 64'hffff_ffff_ffff_ffff,
                  64'h0101_0101_0101_0101, 1'b0);
  check_satcommit("sat masked off",  3'd0, 8'd16, 1'b0, 64'b0,
                  64'hffff_ffff_ffff_ffff, 64'hffff_ffff_ffff_ffff,
                  64'h0101_0101_0101_0101, 1'b0);
  check_satcommit("sat masked on",   3'd0, 8'd16, 1'b0, 64'hffff_ffff_ffff_ffff,
                  64'hffff_ffff_ffff_ffff, 64'hffff_ffff_ffff_ffff,
                  64'h0101_0101_0101_0101, 1'b1);
  check_satcommit("sat with vl=0",   3'd0, 8'd0,  1'b1, 64'b0,
                  64'hffff_ffff_ffff_ffff, 64'hffff_ffff_ffff_ffff,
                  64'h0101_0101_0101_0101, 1'b0);

  // a flushed instruction must not raise it
  load_all();
  ext_write(5'd12, 2'd0, 64'hf0f0_f0f0_f0f0_f0f0);
  ext_write(5'd4,  2'd0, 64'h2020_2020_2020_2020);
  while (!start_ready) @(negedge clk);
  @(negedge clk); start=1; op=`RVV_ALU_SADDU; sew=3'd0; vl=8'd8;
  vstart=7'd0; vlmul=3'd0; vm=1'b1; vd=5'd8; vs2=5'd12; vs1=5'd4;
  @(posedge clk); #1; start=0;
  flush=1; @(posedge clk); #1; flush=0;
  if (vxsat_set) begin
    $display("FAIL a flushed saturating op raised vxsat"); errors=errors+1;
  end
  for (n = 0; n < 20; n = n + 1) begin
    @(posedge clk); #1;
    if (vxsat_set) begin
      $display("FAIL vxsat after flush at cycle %0d", n); errors=errors+1;
      n = 20;
    end
  end
  // a flushed instruction never reports done, so drain on busy only
  while (busy) @(posedge clk);

  //------------------------------------------------------------------
  // Integer mask-logical, merge, and move (qemu-verified semantics)
  //------------------------------------------------------------------
  $display("INT: mask-logical .mm all ops, vl80 vstart6");
  int_masklog("vmand vl80 vs6",  `RVV_ALU_VMAND, 3'd0, 8'd80, 7'd6,
             64'hf000_f000_000f_002a, 64'h1111_1111_1111_000f);
  int_masklog("vmnand vl80 vs6", `RVV_ALU_VMNAND, 3'd0, 8'd80, 7'd6,
             64'h0fff_0fff_fff0_ffea, 64'h1111_1111_1111_fff0);
  int_masklog("vmandn vl80 vs6", `RVV_ALU_VMANDN, 3'd0, 8'd80, 7'd6,
             64'h00f0_00f0_0f00_0f2a, 64'h1111_1111_1111_0f00);
  int_masklog("vmxor vl80 vs6",  `RVV_ALU_VMXOR, 3'd0, 8'd80, 7'd6,
             64'h0ff0_0ff0_0ff0_0fea, 64'h1111_1111_1111_0ff0);
  int_masklog("vmor vl80 vs6",   `RVV_ALU_VMOR, 3'd0, 8'd80, 7'd6,
             64'hfff0_fff0_0fff_0fea, 64'h1111_1111_1111_0fff);
  int_masklog("vmnor vl80 vs6",  `RVV_ALU_VMNOR, 3'd0, 8'd80, 7'd6,
             64'h000f_000f_f000_f02a, 64'h1111_1111_1111_f000);
  int_masklog("vmorn vl80 vs6",  `RVV_ALU_VMORN, 3'd0, 8'd80, 7'd6,
             64'hf0ff_f0ff_ff0f_ff2a, 64'h1111_1111_1111_ff0f);
  int_masklog("vmxnor vl80 vs6", `RVV_ALU_VMXNOR, 3'd0, 8'd80, 7'd6,
             64'hf00f_f00f_f00f_f02a, 64'h1111_1111_1111_f00f);
  $display("INT: mask-logical ignores SEW/LMUL (e64), vl64, no-op cases");
  int_masklog("vmxnor e64 vl80 vs6", `RVV_ALU_VMXNOR, 3'd3, 8'd80, 7'd6,
             64'hf00f_f00f_f00f_f02a, 64'h1111_1111_1111_f00f);
  int_masklog("vmand vl64 vs0", `RVV_ALU_VMAND, 3'd0, 8'd64, 7'd0,
             64'hf000_f000_000f_000f, 64'h1111_1111_1111_1111);
  int_masklog("vmand vl100 vs70", `RVV_ALU_VMAND, 3'd0, 8'd100, 7'd70,
             64'hAAAA_AAAA_AAAA_AAAA, 64'h1111_111f_000f_0011);
  int_masklog_noop("masklog vl0 no-op", 8'd0, 7'd0);
  int_masklog_noop("masklog vstart==vl no-op", 8'd8, 7'd8);
  $display("INT: mask-logical vd=0 updates v0 shadow");
  int_masklog_vd0();

  $display("INT: merge/move e8 vl10 vstart2");
  int_merge_e8("vmerge.vvm e8", 1'b0, 64'd0,
               64'hFE23_BA67_8954_AAAA, 64'hBBBB_BBBB_BBBB_FF00);
  int_merge_e8("vmerge.vxm e8", 1'b1, 64'h0000_0000_0000_005A,
               64'h5A23_5A67_895A_AAAA, 64'hBBBB_BBBB_BBBB_5A5A);
  int_merge_e8("vmerge.vim e8", 1'b1, 64'hFFFF_FFFF_FFFF_FFF0,
               64'hF023_F067_89F0_AAAA, 64'hBBBB_BBBB_BBBB_F0F0);
  int_merge_e32("vmerge.vvm e32", 1'b0, 64'd0,
                64'hFEDC_BA98_AAAA_AAAA, 64'hBBBB_BBBB_5566_7788);
  int_merge_e32("vmerge.vxm e32", 1'b1, 64'h0000_0000_CAFE_BABE,
                64'hCAFE_BABE_AAAA_AAAA, 64'hBBBB_BBBB_5566_7788);
  int_merge_e32("vmerge.vim e32", 1'b1, 64'hFFFF_FFFF_FFFF_FFFD,
                64'hFFFF_FFFD_AAAA_AAAA, 64'hBBBB_BBBB_5566_7788);
  int_move_e8("vmv.v.v e8", 1'b0, 64'd0,
              64'hFEDC_BA98_7654_AAAA, 64'hBBBB_BBBB_BBBB_FF00);
  int_move_e8("vmv.v.x e8", 1'b1, 64'h0000_0000_0000_003C,
              64'h3C3C_3C3C_3C3C_AAAA, 64'hBBBB_BBBB_BBBB_3C3C);
  int_move_e8("vmv.v.i e8", 1'b1, 64'h0000_0000_0000_000F,
              64'h0F0F_0F0F_0F0F_AAAA, 64'hBBBB_BBBB_BBBB_0F0F);

  $display("INT: FP scalar move/merge e16/e32/e64");
  fp_move_merge("vfmv.v.f e32 boxed vstart1", `RVV_FPU_VFMV, 3'd2,
                8'd4, 7'd1, 1'b1, 1'b1, 64'hFFFF_FFFF_4010_0000,
                64'hDEAD_BEEF_CAFE_BABE, 64'h1111_2222_3333_4444,
                64'h0123_4567_89AB_CDEF, 64'h1122_3344_5566_7788,
                64'd0, 64'd0,
                64'h4010_0000_CAFE_BABE, 64'h4010_0000_4010_0000);
  fp_move_merge("vfmv.v.f e32 misbox", `RVV_FPU_VFMV, 3'd2,
                8'd4, 7'd0, 1'b1, 1'b1, 64'h0000_0000_4010_0000,
                64'hDEAD_BEEF_CAFE_BABE, 64'h1111_2222_3333_4444,
                64'h0123_4567_89AB_CDEF, 64'h1122_3344_5566_7788,
                64'd0, 64'd0,
                64'h7FC0_0000_7FC0_0000, 64'h7FC0_0000_7FC0_0000);
  fp_move_merge("vfmv.v.f e16 boxed vl6", `RVV_FPU_VFMV, 3'd1,
                8'd6, 7'd0, 1'b1, 1'b1, 64'hFFFF_FFFF_FFFF_4000,
                64'hDEAD_BEEF_CAFE_BABE, 64'h1111_2222_3333_4444,
                64'h0123_4567_89AB_CDEF, 64'h1122_3344_5566_7788,
                64'd0, 64'd0,
                64'h4000_4000_4000_4000, 64'h1111_2222_4000_4000);
  fp_move_merge("vfmv.v.f e16 misbox", `RVV_FPU_VFMV, 3'd1,
                8'd8, 7'd0, 1'b1, 1'b1, 64'h0000_0000_0000_4000,
                64'hDEAD_BEEF_CAFE_BABE, 64'h1111_2222_3333_4444,
                64'h0123_4567_89AB_CDEF, 64'h1122_3344_5566_7788,
                64'd0, 64'd0,
                64'h7E00_7E00_7E00_7E00, 64'h7E00_7E00_7E00_7E00);
  fp_move_merge("vfmv.v.f e64 raw vstart1", `RVV_FPU_VFMV, 3'd3,
                8'd2, 7'd1, 1'b1, 1'b1, 64'h4002_0000_0000_0000,
                64'hDEAD_BEEF_CAFE_BABE, 64'h1111_2222_3333_4444,
                64'h0123_4567_89AB_CDEF, 64'h1122_3344_5566_7788,
                64'd0, 64'd0,
                64'hDEAD_BEEF_CAFE_BABE, 64'h4002_0000_0000_0000);
  fp_move_merge("vfmerge.vfm e32 boxed", `RVV_FPU_VFMERGE, 3'd2,
                8'd3, 7'd1, 1'b0, 1'b1, 64'hFFFF_FFFF_4010_0000,
                64'hDEAD_BEEF_CAFE_BABE, 64'h1111_2222_3333_4444,
                64'h0123_4567_89AB_CDEF, 64'h1122_3344_5566_7788,
                64'h0000_0000_0000_0002, 64'd0,
                64'h4010_0000_CAFE_BABE, 64'h1111_2222_5566_7788);
  fp_move_merge("vfmerge.vfm e32 misbox", `RVV_FPU_VFMERGE, 3'd2,
                8'd4, 7'd0, 1'b0, 1'b1, 64'h0000_0000_4010_0000,
                64'hDEAD_BEEF_CAFE_BABE, 64'h1111_2222_3333_4444,
                64'h0123_4567_89AB_CDEF, 64'h1122_3344_5566_7788,
                64'h0000_0000_0000_0005, 64'd0,
                64'h0123_4567_7FC0_0000, 64'h1122_3344_7FC0_0000);
  fp_move_merge("vfmerge.vfm e16 boxed", `RVV_FPU_VFMERGE, 3'd1,
                8'd8, 7'd0, 1'b0, 1'b1, 64'hFFFF_FFFF_FFFF_4000,
                64'hDEAD_BEEF_CAFE_BABE, 64'h1111_2222_3333_4444,
                64'h1111_2222_3333_4444, 64'h5555_6666_7777_8888,
                64'h0000_0000_0000_00A5, 64'd0,
                64'h1111_4000_3333_4000, 64'h4000_6666_4000_8888);
  fp_move_merge("vfmerge.vfm e16 misbox", `RVV_FPU_VFMERGE, 3'd1,
                8'd8, 7'd0, 1'b0, 1'b1, 64'h0000_0000_0000_4000,
                64'hDEAD_BEEF_CAFE_BABE, 64'h1111_2222_3333_4444,
                64'h1111_2222_3333_4444, 64'h5555_6666_7777_8888,
                64'h0000_0000_0000_00A5, 64'd0,
                64'h1111_7E00_3333_7E00, 64'h7E00_6666_7E00_8888);
  fp_move_merge("vfmerge.vfm e64 raw", `RVV_FPU_VFMERGE, 3'd3,
                8'd2, 7'd0, 1'b0, 1'b1, 64'h4002_0000_0000_0000,
                64'hDEAD_BEEF_CAFE_BABE, 64'h1111_2222_3333_4444,
                64'h0123_4567_89AB_CDEF, 64'h1122_3344_5566_7788,
                64'h0000_0000_0000_0001, 64'd0,
                64'h4002_0000_0000_0000, 64'h1122_3344_5566_7788);

  //------------------------------------------------------------------
  // A3: mixed-width operations (expected values measured on qemu 10)
  //------------------------------------------------------------------
  $display("A3: widening add/sub vv/vx/wv/wx");
  load_all();
  ext_write(5'd2, 2'd0, 64'h4433807fff020180);
  ext_write(5'd4, 2'd0, 64'h050403020180ff01);
  a3_launch(`RVV_ALU_WADD, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vwadd.vv", 1'b0, 64'h0000ff820000ff81, 64'h00490037ff830081);

  load_all();
  ext_write(5'd2, 2'd0, 64'h4433807fff020180);
  ext_write(5'd4, 2'd0, 64'h050403020180ff01);
  a3_launch(`RVV_ALU_WADDU, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vwaddu.vv", 1'b0, 64'h0100008201000081, 64'h0049003700830081);

  load_all();
  ext_write(5'd2, 2'd0, 64'h4433807fff020180);
  ext_write(5'd4, 2'd0, 64'h050403020180ff01);
  a3_launch(`RVV_ALU_WSUB, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vwsub.vv", 1'b0, 64'hfffe00820002ff7f, 64'h003f002fff7d007d);

  load_all();
  ext_write(5'd2, 2'd0, 64'h4433807fff020180);
  ext_write(5'd4, 2'd0, 64'h050403020180ff01);
  a3_launch(`RVV_ALU_WSUBU, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vwsubu.vv", 1'b0, 64'h00feff82ff02007f, 64'h003f002f007d007d);

  // scalar forms: x[rs1] low SEW bits sign/zero extended to 2*SEW
  load_all();
  ext_write(5'd2, 2'd0, 64'h4433807fff020180);
  a3_launch(`RVV_ALU_WADD, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd128);
  a3_wait();
  chk_result2("vwadd.vx", 1'b0, 64'hff7fff82ff81ff00, 64'hffc4ffb3ff00ffff);

  load_all();
  ext_write(5'd2, 2'd0, 64'h4433807fff020180);
  a3_launch(`RVV_ALU_WADDU, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd128);
  a3_wait();
  chk_result2("vwaddu.vx", 1'b0, 64'h017f008200810100, 64'h00c400b3010000ff);

  load_all();
  ext_write(5'd2, 2'd0, 64'h4433807fff020180);
  a3_launch(`RVV_ALU_WSUB, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd128);
  a3_wait();
  chk_result2("vwsub.vx", 1'b0, 64'h007f008200810000, 64'h00c400b3000000ff);

  load_all();
  ext_write(5'd2, 2'd0, 64'h4433807fff020180);
  a3_launch(`RVV_ALU_WSUBU, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd128);
  a3_wait();
  chk_result2("vwsubu.vx", 1'b0, 64'h007fff82ff810000, 64'hffc4ffb30000ffff);

  // .wv forms: vs2 is already 2*SEW, only vs1 widens
  load_all();
  ext_write(5'd2, 2'd0, 64'hffff341200010080);
  ext_write(5'd2, 2'd1, 64'habcd020180007fff);
  ext_write(5'd4, 2'd0, 64'h050403020180ff01);
  a3_launch(`RVV_ALU_WADDW, 3'd0, 3'd0, 3'd1, 3'd1, 3'd0, 3'd1, 3'd1, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vwadd.wv", 1'b0, 64'h0000339200000081, 64'habd2020580038001);

  load_all();
  ext_write(5'd2, 2'd0, 64'hffff341200010080);
  ext_write(5'd2, 2'd1, 64'habcd020180007fff);
  ext_write(5'd4, 2'd0, 64'h050403020180ff01);
  a3_launch(`RVV_ALU_WADDUW, 3'd0, 3'd0, 3'd1, 3'd1, 3'd0, 3'd1, 3'd1, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vwaddu.wv", 1'b0, 64'h0000349201000081, 64'habd2020580038001);

  load_all();
  ext_write(5'd2, 2'd0, 64'hffff341200010080);
  ext_write(5'd2, 2'd1, 64'habcd020180007fff);
  ext_write(5'd4, 2'd0, 64'h050403020180ff01);
  a3_launch(`RVV_ALU_WSUBW, 3'd0, 3'd0, 3'd1, 3'd1, 3'd0, 3'd1, 3'd1, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vwsub.wv", 1'b0, 64'hfffe34920002007f, 64'habc801fd7ffd7ffd);

  load_all();
  ext_write(5'd2, 2'd0, 64'hffff341200010080);
  ext_write(5'd2, 2'd1, 64'habcd020180007fff);
  ext_write(5'd4, 2'd0, 64'h050403020180ff01);
  a3_launch(`RVV_ALU_WSUBUW, 3'd0, 3'd0, 3'd1, 3'd1, 3'd0, 3'd1, 3'd1, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vwsubu.wv", 1'b0, 64'hfffe3392ff02007f, 64'habc801fd7ffd7ffd);

  // .wx scalar forms
  load_all();
  ext_write(5'd2, 2'd0, 64'hffff341200010080);
  ext_write(5'd2, 2'd1, 64'habcd020180007fff);
  a3_launch(`RVV_ALU_WADDW, 3'd0, 3'd0, 3'd1, 3'd1, 3'd0, 3'd1, 3'd1, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd128);
  a3_wait();
  chk_result2("vwadd.wx", 1'b0, 64'hff7f3392ff810000, 64'hab4d01817f807f7f);

  load_all();
  ext_write(5'd2, 2'd0, 64'hffff341200010080);
  ext_write(5'd2, 2'd1, 64'habcd020180007fff);
  a3_launch(`RVV_ALU_WADDUW, 3'd0, 3'd0, 3'd1, 3'd1, 3'd0, 3'd1, 3'd1, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd128);
  a3_wait();
  chk_result2("vwaddu.wx", 1'b0, 64'h007f349200810100, 64'hac4d02818080807f);

  load_all();
  ext_write(5'd2, 2'd0, 64'hffff341200010080);
  ext_write(5'd2, 2'd1, 64'habcd020180007fff);
  a3_launch(`RVV_ALU_WSUBW, 3'd0, 3'd0, 3'd1, 3'd1, 3'd0, 3'd1, 3'd1, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd128);
  a3_wait();
  chk_result2("vwsub.wx", 1'b0, 64'h007f349200810100, 64'hac4d02818080807f);

  load_all();
  ext_write(5'd2, 2'd0, 64'hffff341200010080);
  ext_write(5'd2, 2'd1, 64'habcd020180007fff);
  a3_launch(`RVV_ALU_WSUBUW, 3'd0, 3'd0, 3'd1, 3'd1, 3'd0, 3'd1, 3'd1, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd128);
  a3_wait();
  chk_result2("vwsubu.wx", 1'b0, 64'hff7f3392ff810000, 64'hab4d01817f807f7f);

  // vwsll: vector/scalar/immediate shift, zero extension to 2*SEW
  load_all();
  ext_write(5'd2, 2'd0, 64'h0200aa5501ff7f80);
  ext_write(5'd4, 2'd0, 64'h070f020100080f03);
  a3_launch(`RVV_ALU_VWSLL, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vwsll.vv", 1'b0, 64'h0001ff0080000400, 64'h0100000002a800aa);

  load_all();
  ext_write(5'd2, 2'd0, 64'h0200aa5501ff7f80);
  a3_launch(`RVV_ALU_VWSLL, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd19);
  a3_wait();
  chk_result2("vwsll.vx", 1'b0, 64'h000807f803f80400, 64'h00100000055002a8);

  load_all();
  ext_write(5'd2, 2'd0, 64'h0200aa5501ff7f80);
  a3_launch(`RVV_ALU_VWSLL, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd31);
  a3_wait();
  chk_result2("vwsll.vi", 1'b0, 64'h8000800080000000, 64'h0000000000008000);

  // extensions vf2/vf4/vf8 (fractional source EMUL)
  load_all();
  ext_write(5'd2, 2'd0, 64'hfe00810201ff7f80);
  a3_launch(`RVV_ALU_VZEXT, 3'd1, 3'd0, 3'd1, 3'd0, 3'd1, 3'd0, 3'd7, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vzext.vf2", 1'b0, 64'h000100ff007f0080, 64'h00fe000000810002);

  load_all();
  ext_write(5'd2, 2'd0, 64'hfe00810201ff7f80);
  a3_launch(`RVV_ALU_VSEXT, 3'd1, 3'd0, 3'd1, 3'd0, 3'd1, 3'd0, 3'd7, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vsext.vf2", 1'b0, 64'h0001ffff007fff80, 64'hfffe0000ff810002);

  load_all();
  ext_write(5'd2, 2'd0, 64'hfe00810201ff7f80);
  a3_launch(`RVV_ALU_VZEXT, 3'd2, 3'd0, 3'd2, 3'd0, 3'd2, 3'd0, 3'd6, 3'd0,
            8'd4, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vzext.vf4", 1'b0, 64'h0000007f00000080, 64'h00000001000000ff);

  load_all();
  ext_write(5'd2, 2'd0, 64'hfe00810201ff7f80);
  a3_launch(`RVV_ALU_VSEXT, 3'd2, 3'd0, 3'd2, 3'd0, 3'd2, 3'd0, 3'd6, 3'd0,
            8'd4, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vsext.vf4", 1'b0, 64'h0000007fffffff80, 64'h00000001ffffffff);

  load_all();
  ext_write(5'd2, 2'd0, 64'hfe00810201ff7f80);
  a3_launch(`RVV_ALU_VZEXT, 3'd3, 3'd0, 3'd3, 3'd0, 3'd3, 3'd0, 3'd5, 3'd0,
            8'd2, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vzext.vf8", 1'b0, 64'h0000000000000080, 64'h000000000000007f);

  load_all();
  ext_write(5'd2, 2'd0, 64'hfe00810201ff7f80);
  a3_launch(`RVV_ALU_VSEXT, 3'd3, 3'd0, 3'd3, 3'd0, 3'd3, 3'd0, 3'd5, 3'd0,
            8'd2, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vsext.vf8", 1'b0, 64'hffffffffffffff80, 64'h000000000000007f);

  //------------------------------------------------------------------
  // A3: vsmul, widening multiply and widening multiply-add
  //------------------------------------------------------------------
  $display("A3: vsmul vv/vx with rounding and saturation");
  load_all();
  ext_write(5'd2, 2'd0, 64'h807fff01c0407f80);
  ext_write(5'd4, 2'd0, 64'h7f02ffff40407f80);
  a3_launch(`RVV_ALU_VSMUL, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_satv("vsmul.vv rnu", 1'b1);
  chk_beat_at("vsmul.vv rnu", 5'd8, 2'd0, 64'h81020000e0207e7f);
  wait_idle();

  load_all();
  ext_write(5'd2, 2'd0, 64'h807fff01c0407f80);
  ext_write(5'd4, 2'd0, 64'h7f02ffff40407f80);
  a3_launch(`RVV_ALU_VSMUL, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd3, 1'b0, 64'd0);
  a3_wait();
  chk_satv("vsmul.vv rod", 1'b1);
  chk_beat_at("vsmul.vv rod", 5'd8, 2'd0, 64'h810101ffe0207f7f);
  wait_idle();

  load_all();
  ext_write(5'd2, 2'd0, 64'h807fff01c0407f80);
  a3_launch(`RVV_ALU_VSMUL, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'h80);
  a3_wait();
  chk_satv("vsmul.vx -128", 1'b1);
  chk_beat_at("vsmul.vx -128", 5'd8, 2'd0, 64'h7f8101ff40c0817f);
  wait_idle();

  load_all();
  ext_write(5'd2, 2'd0, 64'h807fff01c0407f80);
  a3_launch(`RVV_ALU_VSMUL, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'h40);
  a3_wait();
  chk_satv("vsmul.vx +64", 1'b0);
  chk_beat_at("vsmul.vx +64", 5'd8, 2'd0, 64'hc0400001e02040c0);
  wait_idle();

  // vsmul at e16 (4 elements) and e64 (2 elements): the MDU returns low/high
  // halves of 2*SEW, and the lane rounds before clipping to signed SEW.
  load_all();
  ext_write(5'd2, 2'd0, 64'hc00040007fff8000);
  ext_write(5'd4, 2'd0, 64'h400040007fff8000);
  a3_launch(`RVV_ALU_VSMUL, 3'd1, 3'd0, 3'd1, 3'd1, 3'd1, 3'd0, 3'd0, 3'd0,
            8'd4, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_satv("vsmul e16 rnu", 1'b1);
  chk_beat_at("vsmul e16 rnu", 5'd8, 2'd0, 64'he00020007ffe7fff);
  wait_idle();

  load_all();
  ext_write(5'd2, 2'd0, 64'h8000000000000000);
  ext_write(5'd2, 2'd1, 64'h7fffffffffffffff);
  ext_write(5'd4, 2'd0, 64'h8000000000000000);
  ext_write(5'd4, 2'd1, 64'h7fffffffffffffff);
  a3_launch(`RVV_ALU_VSMUL, 3'd3, 3'd0, 3'd3, 3'd3, 3'd3, 3'd0, 3'd0, 3'd0,
            8'd2, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_satv("vsmul e64 rnu", 1'b1);
  chk_result2("vsmul e64 rnu", 1'b1,
              64'h7fffffffffffffff, 64'h7ffffffffffffffe);

  $display("A3: widening multiply vv/vx");
  load_all();
  ext_write(5'd2, 2'd0, 64'hfe0155aa027fff80);
  ext_write(5'd4, 2'd0, 64'h807fee1103ff0280);
  a3_launch(`RVV_MDU_WMULU, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vwmulu.vv", 1'b0, 64'h00067e8101fe4000, 64'h7f00007f4f060b4a);

  load_all();
  ext_write(5'd2, 2'd0, 64'hfe0155aa027fff80);
  ext_write(5'd4, 2'd0, 64'h807fee1103ff0280);
  a3_launch(`RVV_MDU_WMULSU, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vwmulsu.vv", 1'b0, 64'h00067e81fffec000, 64'hff00007f4f06fa4a);

  load_all();
  ext_write(5'd2, 2'd0, 64'hfe0155aa027fff80);
  ext_write(5'd4, 2'd0, 64'h807fee1103ff0280);
  a3_launch(`RVV_MDU_WMUL, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vwmul.vv", 1'b0, 64'h0006ff81fffe4000, 64'h0100007ffa06fa4a);

  load_all();
  ext_write(5'd2, 2'd0, 64'hfe0155aa027fff80);
  a3_launch(`RVV_MDU_WMULU, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'hfe);
  a3_wait();
  chk_result2("vwmulu.vx", 1'b0, 64'h01fc7e02fd027f00, 64'hfc0400fe5456a8ac);

  load_all();
  ext_write(5'd2, 2'd0, 64'hfe0155aa027fff80);
  a3_launch(`RVV_MDU_WMULSU, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'hfe);
  a3_wait();
  chk_result2("vwmulsu.vx", 1'b0, 64'h01fc7e02ff028100, 64'hfe0400fe5456aaac);

  load_all();
  ext_write(5'd2, 2'd0, 64'hfe0155aa027fff80);
  a3_launch(`RVV_MDU_WMUL, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'hfe);
  a3_wait();
  chk_result2("vwmul.vx", 1'b0, 64'hfffcff0200020100, 64'h0004fffeff5600ac);

  // 16-element widening multiply spans both destination registers (4 beats)
  load_all();
  ext_write(5'd2, 2'd0, 64'hfe0155aa027fff80);
  ext_write(5'd2, 2'd1, 64'h8483828140302010);
  ext_write(5'd4, 2'd0, 64'h807fee1103ff0280);
  ext_write(5'd4, 2'd1, 64'hc0b0a09008070605);
  a3_launch(`RVV_MDU_WMULU, 3'd0, 3'd1, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd16, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_satv("vwmulu vl16", 1'b0);
  chk_beat_at("vwmulu vl16 b0", 5'd8, 2'd0, 64'h00067e8101fe4000);
  chk_beat_at("vwmulu vl16 b1", 5'd8, 2'd1, 64'h7f00007f4f060b4a);
  chk_beat_at("vwmulu vl16 b2", 5'd9, 2'd0, 64'h0200015000c00050);
  chk_beat_at("vwmulu vl16 b3", 5'd9, 2'd1, 64'h63005a1051404890);
  wait_idle();

  $display("A3: widening multiply-add vv/vx");
  load_all();
  ext_write(5'd2, 2'd0, 64'hfe0155aa027fff80);
  ext_write(5'd4, 2'd0, 64'h807fee1103ff0280);
  ext_write(5'd8, 2'd0, 64'hffff7fff00010000);
  ext_write(5'd8, 2'd1, 64'h56780ff0f00f1234);
  a3_launch(`RVV_MDU_WMACCU, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vwmaccu.vv", 1'b0, 64'h0005fe8001ff4000, 64'hd578106f3f151d7e);

  load_all();
  ext_write(5'd2, 2'd0, 64'hfe0155aa027fff80);
  ext_write(5'd4, 2'd0, 64'h807fee1103ff0280);
  ext_write(5'd8, 2'd0, 64'hffff7fff00010000);
  ext_write(5'd8, 2'd1, 64'h56780ff0f00f1234);
  a3_launch(`RVV_MDU_WMACC, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vwmacc.vv", 1'b0, 64'h00057f80ffff4000, 64'h5778106fea150c7e);

  // vwmaccsu.vv syntax is vd, vs1(signed), vs2(unsigned); the RTL vs2 field
  // carries the unsigned vector register and vs1 carries the signed one.
  load_all();
  ext_write(5'd2, 2'd0, 64'hfe0155aa027fff80);
  ext_write(5'd4, 2'd0, 64'h807fee1103ff0280);
  ext_write(5'd8, 2'd0, 64'hffff7fff00010000);
  ext_write(5'd8, 2'd1, 64'h56780ff0f00f1234);
  a3_launch(`RVV_MDU_WMACCSU, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd4, 5'd2, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vwmaccsu.vv", 1'b0, 64'h0005fe80ffffc000, 64'h5578106f3f150c7e);

  load_all();
  ext_write(5'd2, 2'd0, 64'hfe0155aa027fff80);
  ext_write(5'd8, 2'd0, 64'hffff7fff00010000);
  ext_write(5'd8, 2'd1, 64'h56780ff0f00f1234);
  a3_launch(`RVV_MDU_WMACCU, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'hfe);
  a3_wait();
  chk_result2("vwmaccu.vx", 1'b0, 64'h01fbfe01fd037f00, 64'h527c10ee4465bae0);

  load_all();
  ext_write(5'd2, 2'd0, 64'hfe0155aa027fff80);
  ext_write(5'd8, 2'd0, 64'hffff7fff00010000);
  ext_write(5'd8, 2'd1, 64'h56780ff0f00f1234);
  a3_launch(`RVV_MDU_WMACC, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'hfe);
  a3_wait();
  chk_result2("vwmacc.vx", 1'b0, 64'hfffb7f0100030100, 64'h567c0feeef6512e0);

  load_all();
  ext_write(5'd2, 2'd0, 64'hfe0155aa027fff80);
  ext_write(5'd8, 2'd0, 64'hffff7fff00010000);
  ext_write(5'd8, 2'd1, 64'h56780ff0f00f1234);
  a3_launch(`RVV_MDU_WMACCSU, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'hfe);
  a3_wait();
  chk_result2("vwmaccsu.vx", 1'b0, 64'hfffb7f01fe03ff00, 64'h547c0feeef6510e0);

  load_all();
  ext_write(5'd2, 2'd0, 64'hfe0155aa027fff80);
  ext_write(5'd8, 2'd0, 64'hffff7fff00010000);
  ext_write(5'd8, 2'd1, 64'h56780ff0f00f1234);
  a3_launch(`RVV_MDU_WMACCUS, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'hfe);
  a3_wait();
  chk_result2("vwmaccus.vx", 1'b0, 64'h01fbfe01ff038100, 64'h547c10ee4465bce0);

  //------------------------------------------------------------------
  // A3: narrowing shifts and clips (.wv/.wx/.wi)
  //------------------------------------------------------------------
  $display("A3: narrowing vnsrl/vnsra/vnclip vv/vx/vi");
  load_all();
  ext_write(5'd2, 2'd0, 64'hff8000ffabcd1234);
  ext_write(5'd2, 2'd1, 64'hffff000180007fff);
  a3_launch(`RVV_ALU_VNSRL, 3'd0, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd4);
  a3_wait();
  chk_beat_at("vnsrl.wi 4", 5'd8, 2'd0, 64'hff0000fff80fbc23);
  wait_idle();

  load_all();
  ext_write(5'd2, 2'd0, 64'hff8000ffabcd1234);
  ext_write(5'd2, 2'd1, 64'hffff000180007fff);
  a3_launch(`RVV_ALU_VNSRA, 3'd0, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd12);
  a3_wait();
  chk_beat_at("vnsra.wi 12", 5'd8, 2'd0, 64'hff00f807ff00fa01);
  wait_idle();

  load_all();
  ext_write(5'd2, 2'd0, 64'hff8000ffabcd1234);
  ext_write(5'd2, 2'd1, 64'hffff000180007fff);
  a3_launch(`RVV_ALU_VNSRL, 3'd0, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd16);
  a3_wait();
  chk_beat_at("vnsrl.wi 16->0", 5'd8, 2'd0, 64'hff0100ff80ffcd34);
  wait_idle();

  load_all();
  ext_write(5'd2, 2'd0, 64'hff8000ffabcd1234);
  ext_write(5'd2, 2'd1, 64'hffff000180007fff);
  a3_launch(`RVV_ALU_VNSRA, 3'd0, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd31);
  a3_wait();
  chk_beat_at("vnsra.wi 31->15", 5'd8, 2'd0, 64'hff00ff00ff00ff00);
  wait_idle();

  load_all();
  ext_write(5'd2, 2'd0, 64'hff8000ffabcd1234);
  ext_write(5'd2, 2'd1, 64'hffff000180007fff);
  a3_launch(`RVV_ALU_VNCLIPU, 3'd0, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd4);
  a3_wait();
  chk_satv("vnclipu.wi 4", 1'b1);
  chk_beat_at("vnclipu.wi 4", 5'd8, 2'd0, 64'hff00ffffff10ffff);
  wait_idle();

  load_all();
  ext_write(5'd2, 2'd0, 64'hff8000ffabcd1234);
  ext_write(5'd2, 2'd1, 64'hffff000180007fff);
  a3_launch(`RVV_ALU_VNCLIP, 3'd0, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd4);
  a3_wait();
  chk_satv("vnclip.wi 4 rnu", 1'b1);
  chk_beat_at("vnclip.wi 4 rnu", 5'd8, 2'd0, 64'h0000807ff810807f);
  wait_idle();

  load_all();
  ext_write(5'd2, 2'd0, 64'hff8000ffabcd1234);
  ext_write(5'd2, 2'd1, 64'hffff000180007fff);
  a3_launch(`RVV_ALU_VNCLIP, 3'd0, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd0);
  a3_wait();
  chk_satv("vnclip.wi 0", 1'b1);
  chk_beat_at("vnclip.wi 0", 5'd8, 2'd0, 64'hff01807f807f807f);
  wait_idle();

  load_all();
  ext_write(5'd2, 2'd0, 64'hff8000ffabcd1234);
  ext_write(5'd2, 2'd1, 64'hffff000180007fff);
  a3_launch(`RVV_ALU_VNCLIP, 3'd0, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd3, 1'b1, 64'd4);
  a3_wait();
  chk_satv("vnclip.wi 4 rod", 1'b1);
  chk_beat_at("vnclip.wi 4 rod", 5'd8, 2'd0, 64'hff01807ff80f807f);
  wait_idle();

  load_all();
  ext_write(5'd2, 2'd0, 64'hff8000ffabcd1234);
  ext_write(5'd2, 2'd1, 64'hffff000180007fff);
  a3_launch(`RVV_ALU_VNSRL, 3'd0, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd12);
  a3_wait();
  chk_beat_at("vnsrl.wx 12", 5'd8, 2'd0, 64'h0f0008070f000a01);
  wait_idle();

  load_all();
  ext_write(5'd2, 2'd0, 64'hff8000ffabcd1234);
  ext_write(5'd2, 2'd1, 64'hffff000180007fff);
  a3_launch(`RVV_ALU_VNCLIP, 3'd0, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd12);
  a3_wait();
  chk_satv("vnclip.wx 12", 1'b0);
  chk_beat_at("vnclip.wx 12", 5'd8, 2'd0, 64'h0000f8080000fb01);
  wait_idle();

  // .wv shift operand from a narrow vector beat
  load_all();
  ext_write(5'd2, 2'd0, 64'hff8000ffabcd1234);
  ext_write(5'd2, 2'd1, 64'hffff000180007fff);
  ext_write(5'd4, 2'd0, 64'h080107030f000c04);
  a3_launch(`RVV_ALU_VNSRA, 3'd0, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_beat_at("vnsra.wv", 5'd8, 2'd0, 64'hff0000fffffffa23);
  wait_idle();

  load_all();
  ext_write(5'd2, 2'd0, 64'hff8000ffabcd1234);
  ext_write(5'd2, 2'd1, 64'hffff000180007fff);
  ext_write(5'd4, 2'd0, 64'h080107030f000c04);
  a3_launch(`RVV_ALU_VNCLIP, 3'd0, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_satv("vnclip.wv", 1'b1);
  chk_beat_at("vnclip.wv", 5'd8, 2'd0, 64'h0001807f007ffb7f);
  wait_idle();

  // VL=16 narrow across a two-register source group (two dest beats)
  load_all();
  ext_write(5'd2, 2'd0, 64'hff8000ffabcd1234);
  ext_write(5'd2, 2'd1, 64'hffff000180007fff);
  ext_write(5'd3, 2'd0, 64'h4444333322221111);
  ext_write(5'd3, 2'd1, 64'h0101fefe7f7f8080);
  a3_launch(`RVV_ALU_VNSRA, 3'd0, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0,
            8'd16, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd4);
  a3_wait();
  chk_satv("vnsra vl16", 1'b0);
  chk_beat_at("vnsra vl16 b0", 5'd8, 2'd0, 64'hff0000fff80fbc23);
  chk_beat_at("vnsra vl16 b1", 5'd8, 2'd1, 64'h10eff70844332211);
  wait_idle();

  // SEW=16 narrowing (source e32)
  load_all();
  ext_write(5'd2, 2'd0, 64'habcdef0112345678);
  ext_write(5'd2, 2'd1, 64'h800000007fffffff);
  a3_launch(`RVV_ALU_VNSRA, 3'd1, 3'd0, 3'd1, 3'd2, 3'd1, 3'd0, 3'd1, 3'd0,
            8'd4, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd20);
  a3_wait();
  chk_satv("vnsra e16", 1'b0);
  chk_beat_at("vnsra e16", 5'd8, 2'd0, 64'hf80007fffabc0123);
  wait_idle();

  load_all();
  ext_write(5'd2, 2'd0, 64'habcdef0112345678);
  ext_write(5'd2, 2'd1, 64'h800000007fffffff);
  a3_launch(`RVV_ALU_VNCLIP, 3'd1, 3'd0, 3'd1, 3'd2, 3'd1, 3'd0, 3'd1, 3'd0,
            8'd4, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd12);
  a3_wait();
  chk_satv("vnclip e16", 1'b1);
  chk_beat_at("vnclip e16", 5'd8, 2'd0, 64'h80007fff80007fff);
  wait_idle();

  // SEW=32 narrowing (source e64)
  load_all();
  ext_write(5'd2, 2'd0, 64'h123456789abcdef0);
  ext_write(5'd2, 2'd1, 64'h8000000000000001);
  a3_launch(`RVV_ALU_VNSRA, 3'd2, 3'd0, 3'd2, 3'd3, 3'd2, 3'd0, 3'd1, 3'd0,
            8'd2, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd36);
  a3_wait();
  chk_satv("vnsra e32", 1'b0);
  chk_beat_at("vnsra e32", 5'd8, 2'd0, 64'hf800000001234567);
  wait_idle();

  load_all();
  ext_write(5'd2, 2'd0, 64'h123456789abcdef0);
  ext_write(5'd2, 2'd1, 64'h8000000000000001);
  a3_launch(`RVV_ALU_VNSRL, 3'd2, 3'd0, 3'd2, 3'd3, 3'd2, 3'd0, 3'd1, 3'd0,
            8'd2, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd36);
  a3_wait();
  chk_satv("vnsrl e32", 1'b0);
  chk_beat_at("vnsrl e32", 5'd8, 2'd0, 64'h0800000001234567);
  wait_idle();

  load_all();
  ext_write(5'd2, 2'd0, 64'h123456789abcdef0);
  ext_write(5'd2, 2'd1, 64'h8000000000000001);
  a3_launch(`RVV_ALU_VNCLIP, 3'd2, 3'd0, 3'd2, 3'd3, 3'd2, 3'd0, 3'd1, 3'd0,
            8'd2, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd36);
  a3_wait();
  chk_satv("vnclip e32 36", 1'b0);
  chk_beat_at("vnclip e32 36", 5'd8, 2'd0, 64'hf800000001234568);
  wait_idle();

  load_all();
  ext_write(5'd2, 2'd0, 64'h123456789abcdef0);
  ext_write(5'd2, 2'd1, 64'h8000000000000001);
  a3_launch(`RVV_ALU_VNCLIP, 3'd2, 3'd0, 3'd2, 3'd3, 3'd2, 3'd0, 3'd1, 3'd0,
            8'd2, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd31);
  a3_wait();
  chk_satv("vnclip e32 31", 1'b1);
  chk_beat_at("vnclip e32 31", 5'd8, 2'd0, 64'h800000002468acf1);
  wait_idle();

  // A3 narrow saturation follows the committed/active elements only.
  $display("A3: narrow masked/tail/vstart commit and vstart phase");
  load_all();                                  // v8 old = 0x2121...
  ext_write(5'd2, 2'd0, 64'hff8000ffabcd1234);
  ext_write(5'd2, 2'd1, 64'hffff000180007fff);
  @(negedge clk); ext_v0_we=1; ext_v0_beat=2'd0; ext_v0_data=64'hcc;
  @(posedge clk); #1; ext_v0_we=0;
  a3_launch(`RVV_ALU_VNCLIP, 3'd0, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0,
            8'd8, 7'd0, 1'b0, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd4);
  a3_wait();
  chk_satv("vnclip masked sat off", 1'b0);
  chk_beat_at("vnclip masked sat off", 5'd8, 2'd0, 64'h00002121f8102121);
  wait_idle();

  // tail: only the first two elements are in the body; element 2 would saturate
  load_all();
  ext_write(5'd2, 2'd0, 64'h1234123400800080);  // bytes 00 80 00 80 34 12 34 12
  ext_write(5'd2, 2'd1, 64'hffff000180007fff);
  a3_launch(`RVV_ALU_VNCLIP, 3'd0, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0,
            8'd2, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd4);
  a3_wait();
  chk_satv("vnclip tail sat off", 1'b0);
  chk_beat_at("vnclip tail sat off", 5'd8, 2'd0, 64'h2121212121210808);
  wait_idle();

  load_all();
  ext_write(5'd2, 2'd0, 64'h1234123400800080);
  ext_write(5'd2, 2'd1, 64'hffff000180007fff);
  a3_launch(`RVV_ALU_VNCLIP, 3'd0, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0,
            8'd3, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd4);
  a3_wait();
  chk_satv("vnclip vl3 sat on", 1'b1);
  chk_beat_at("vnclip vl3 sat on", 5'd8, 2'd0, 64'h21212121217f0808);
  wait_idle();

  // vstart inside the destination beat: only active elements 4..7 commit
  load_all();
  ext_write(5'd2, 2'd0, 64'hff8000ffabcd1234);
  ext_write(5'd2, 2'd1, 64'hffff000180007fff);
  a3_launch(`RVV_ALU_VNCLIP, 3'd0, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0,
            8'd8, 7'd4, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b1, 64'd4);
  a3_wait();
  chk_satv("vnclip vstart4", 1'b1);
  chk_beat_at("vnclip vstart4", 5'd8, 2'd0, 64'h0000807f21212121);
  wait_idle();

  // vstart mid-group on widening add: first destination beat skipped, the
  // converter has to feed phase 1 and discard phase 0.
  load_all();
  ext_write(5'd2, 2'd0, 64'h4433807fff020180);
  ext_write(5'd4, 2'd0, 64'h050403020180ff01);
  a3_launch(`RVV_ALU_WADD, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd4, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_satv("vwadd vstart4", 1'b0);
  chk_beat_at("vwadd vstart4 b0 preserved", 5'd8, 2'd0, 64'h2121212121212121);
  chk_beat_at("vwadd vstart4 b1", 5'd8, 2'd1, 64'h00490037ff830081);
  wait_idle();

  // flush mid A3 clears the converter/state and the next instruction runs
  load_all();
  ext_write(5'd2, 2'd0, 64'h4433807fff020180);
  ext_write(5'd4, 2'd0, 64'h050403020180ff01);
  while (!start_ready) @(negedge clk);
  @(negedge clk);
  start=1; op=`RVV_ALU_WADD; sew=3'd0; vl=8'd8; vstart=7'd0; vlmul=3'd0;
  vm=1'b1; vd=5'd8; vs2=5'd2; vs1=5'd4; scalar_en=1'b0; scalar=64'd0;
  vd_eew=3'd1; vd_emul=3'd1; vs2_eew=3'd0; vs2_emul=3'd0;
  vs1_eew=3'd0; vs1_emul=3'd0;
  @(posedge clk); #1; start=0;
  repeat (3) @(posedge clk);
  #1; flush=1; @(posedge clk); #1; flush=0;
  if (busy || done || vxsat_set) begin
    $display("FAIL a3 flush busy=%b done=%b vxsat=%b", busy, done, vxsat_set);
    errors=errors+1;
  end
  for (n = 0; n < 12; n = n + 1) begin
    @(posedge clk); #1;
    if (done) begin $display("FAIL a3 flush done at %0d", n); errors=errors+1; n=12; end
  end
  // a fresh mixed-width instruction after the flush still produces the result
  load_all();
  ext_write(5'd2, 2'd0, 64'h4433807fff020180);
  ext_write(5'd4, 2'd0, 64'h050403020180ff01);
  a3_launch(`RVV_ALU_WADD, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd2, 5'd4, 2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_result2("vwadd post-flush", 1'b0, 64'h0000ff820000ff81, 64'h00490037ff830081);

  //------------------------------------------------------------------
  // A5: vector FP FMUL/FMA through kernel c2 and the fp_fma_top column.
  // Expectations are exact IEEE results (host-computed); fflags must be
  // the OR of per-element flags across the whole instruction.
  //------------------------------------------------------------------
  $display("A5: vfmul e64 1.5*2.25");
  check_vfp("vfmul e64", `RVV_FPU_MUL, 3'd3,
            64'h4002000000000000, 64'h3ff8000000000000, 64'h0,
            64'h400b000000000000, 5'h00);
  $display("A5: vfmacc e64 0.5+1.5*2.25");
  check_vfp("vfmacc e64", `RVV_FPU_MACC, 3'd3,
            64'h4002000000000000, 64'h3ff8000000000000, 64'h3fe0000000000000,
            64'h400f000000000000, 5'h00);
  $display("A5: vfmul e32 1.5*2.25 both lanes");
  check_vfp("vfmul e32", `RVV_FPU_MUL, 3'd2,
            64'h4010000040100000, 64'h3fc000003fc00000, 64'h0,
            64'h4058000040580000, 5'h00);
  $display("A5: vfmadd e32 add-form vd*vs1+vs2");
  check_vfp("vfmadd e32", `RVV_FPU_MADD, 3'd2,
            64'h3fa000003fa00000, 64'h4040000040400000, 64'h4000000040000000,
            64'h40e8000040e80000, 5'h00);
  $display("A5: vfmul e16 1.5*2.0 four lanes");
  check_vfp("vfmul e16", `RVV_FPU_MUL, 3'd1,
            64'h4000400040004000, 64'h3e003e003e003e00, 64'h0,
            64'h4200420042004200, 5'h00);
  $display("A5: e32 inf*0 canonical qnan NV");
  check_vfp("vfmul e32 inf*0", `RVV_FPU_MUL, 3'd2,
            64'h0000000000000000, 64'h7f8000007f800000, 64'h0,
            64'h7fc000007fc00000, 5'h10);
  $display("A5: e32 inexact NX");
  check_vfp("vfmul e32 0.1*0.3", `RVV_FPU_MUL, 3'd2,
            64'h3e99999a3e99999a, 64'h3dcccccd3dcccccd, 64'h0,
            64'h3cf5c2903cf5c290, 5'h01);

  // 2e26 vfadd/vfsub/vfrsub reuse the unified FMA core for a product with
  // constant 1.0 and the other operand as addend (no kernel request).
  $display("A5: vfadd e32 2+3");
  check_vfp("vfadd e32 2+3", `RVV_FPU_ADD, 3'd2,
            64'h4000000040000000, 64'h4040000040400000, 64'h0,
            64'h40a0000040a00000, 5'h00);
  $display("A5: vfsub e32 2-5");
  check_vfp("vfsub e32 2-5", `RVV_FPU_SUB, 3'd2,
            64'h4000000040000000, 64'h40a0000040a00000, 64'h0,
            64'hc0400000c0400000, 5'h00);
  $display("A5: vfadd e64 1.5+2.25");
  check_vfp("vfadd e64 1.5+2.25", `RVV_FPU_ADD, 3'd3,
            64'h3ff8000000000000, 64'h4002000000000000, 64'h0,
            64'h400e000000000000, 5'h00);
  $display("A5: vfsub e64 1.5-2.25");
  check_vfp("vfsub e64 1.5-2.25", `RVV_FPU_SUB, 3'd3,
            64'h3ff8000000000000, 64'h4002000000000000, 64'h0,
            64'hbfe8000000000000, 5'h00);
  $display("A5: vfadd e16 1+1");
  check_vfp("vfadd e16 1+1", `RVV_FPU_ADD, 3'd1,
            64'h3c003c003c003c00, 64'h3c003c003c003c00, 64'h0,
            64'h4000400040004000, 5'h00);
  $display("A5: vfadd e32 inf + -inf invalid");
  check_vfp("vfadd e32 inf+-inf", `RVV_FPU_ADD, 3'd2,
            64'h7f8000007f800000, 64'hff800000ff800000, 64'h0,
            64'h7fc000007fc00000, 5'b10000);
  $display("A5: vfadd.vf e32 boxed scalar");
  check_vfpvf("vfadd.vf e32 boxed", `RVV_FPU_ADD, 3'd2,
             64'h4000000040000000, 64'hffffffff40400000, 64'h0,
             64'h40a0000040a00000, 5'h00);
  $display("A5: vfadd.vf e32 misboxed scalar");
  check_vfpvf("vfadd.vf e32 misbox", `RVV_FPU_ADD, 3'd2,
             64'h4000000040000000, 64'h0000000040400000, 64'h0,
             64'h7fc000007fc00000, 5'h00);
  $display("A5: vfrsub.vf e32 5-2");
  check_vfpvf("vfrsub.vf e32", `RVV_FPU_RSUB, 3'd2,
             64'h4000000040000000, 64'hffffffff40a00000, 64'h0,
             64'h4040000040400000, 5'h00);
  $display("A5: vfsub.vf e64 boxed scalar");
  check_vfpvf("vfsub.vf e64", `RVV_FPU_SUB, 3'd3,
             64'h3ff8000000000000, 64'h4002000000000000, 64'h0,
             64'hbfe8000000000000, 5'h00);

  //------------------------------------------------------------------
  // A5 widening: vfwmul/vfwmacc through the exact widen-prepare stage.
  // 1.5h x 2.0h = 3.0f exactly; 1.5f x 2.25f = 3.375d exactly.
  //------------------------------------------------------------------
  $display("A5: vfwmul e16 -> e32");
  check_vfpw("vfwmul e16", `RVV_FPU_WMUL, 3'd1,
             64'h4000400040004000, 64'h3e003e003e003e00, 64'h0,
             64'h4040000040400000, 5'h00);
  $display("A5: vfwmul e32 -> e64");
  check_vfpw("vfwmul e32", `RVV_FPU_WMUL, 3'd2,
             64'h4010000040100000, 64'h3fc000003fc00000, 64'h0,
             64'h400b000000000000, 5'h00);
  $display("A5: vfwmacc e32 widening");
  check_vfpw("vfwmacc e32", `RVV_FPU_WMACC, 3'd2,
             64'h4000000040000000, 64'h4040000040400000, 64'h3ff0000000000000,
             64'h401c000000000000, 5'h00);
  $display("A5: vfwmacc e16 addend 0.5f");
  check_vfpw("vfwmacc e16", `RVV_FPU_WMACC, 3'd1,
             64'h4000400040004000, 64'h3e003e003e003e00, 64'h3f0000003f000000,
             64'h4060000040600000, 5'h00);

  //------------------------------------------------------------------
  // A5 .vf: scalar broadcast, NaN-box check at SEW before replication.
  //------------------------------------------------------------------
  $display("A5: vfmul.vf e32 boxed scalar 2.25");
  check_vfpvf("vfmul.vf e32 boxed", `RVV_FPU_MUL, 3'd2,
              64'h3fc000003fc00000, 64'hffffffff40100000, 64'h0,
              64'h4058000040580000, 5'h00);
  $display("A5: vfmul.vf e32 misboxed scalar -> canonical qNaN");
  check_vfpvf("vfmul.vf e32 misbox", `RVV_FPU_MUL, 3'd2,
              64'h3fc000003fc00000, 64'h0000000040100000, 64'h0,
              64'h7fc000007fc00000, 5'h00);
  $display("A5: vfmul.vf e16 boxed scalar 2.0");
  check_vfpvf("vfmul.vf e16 boxed", `RVV_FPU_MUL, 3'd1,
              64'h3e003e003e003e00, 64'hffffffffffff4000, 64'h0,
              64'h4200420042004200, 5'h00);
  $display("A5: vfmacc.vf e64 scalar 1.5 no box");
  check_vfpvf("vfmacc.vf e64", `RVV_FPU_MACC, 3'd3,
              64'h4002000000000000, 64'h3ff8000000000000, 64'h3fe0000000000000,
              64'h400f000000000000, 5'h00);
  $display("A5: vfwmul.vf e16 narrow-boxed scalar");
  check_vfpvf("vfwmul.vf e16", `RVV_FPU_WMUL, 3'd1,
              64'h3e003e003e003e00, 64'hffffffffffff4000, 64'h0,
              64'h4040000040400000, 5'h00);

  //------------------------------------------------------------------
  // A5 hardening: flush mid vector-FP clears the FP FSM and sticky
  // flags and the next vector-FP instruction still runs.
  //------------------------------------------------------------------
  $display("A5: flush mid vfmul e32");
  load_all();
  ext_write(5'd12, 2'd0, 64'h4000000040000000);
  ext_write(5'd12, 2'd1, 64'h4000000040000000);
  ext_write(5'd4,  2'd0, 64'h4040000040400000);
  ext_write(5'd4,  2'd1, 64'h4040000040400000);
  while (!start_ready) @(negedge clk);
  @(negedge clk); start=1; op=`RVV_FPU_MUL; sew=3'd2; vl=8'd8; vstart=7'd0;
  vlmul=3'd0; vm=1'b1; vd=5'd8; vs2=5'd12; vs1=5'd4; vxrm=2'd0;
  set_md(3'd2, 3'd0);
  @(posedge clk); #1; start=0;
  repeat (3) @(posedge clk);
  #1; flush=1; @(posedge clk); #1; flush=0;
  if (busy || done || fflags_set) begin
    $display("FAIL a5 flush busy=%b done=%b fflags=%b",
             busy, done, fflags_set);
    errors=errors+1;
  end
  for (n = 0; n < 12; n = n + 1) begin
    @(posedge clk); #1;
    if (done || fflags_set) begin
      $display("FAIL a5 flush done/fflags at %0d", n); errors=errors+1; n=12;
    end
  end
  $display("A5: vfwmul e32 -> e64 after flush");
  check_vfpw("vfwmul e32 post-flush", `RVV_FPU_WMUL, 3'd2,
             64'h4010000040100000, 64'h3fc000003fc00000, 64'h0,
             64'h400b000000000000, 5'h00);

  //------------------------------------------------------------------
  // 2e23 beat-engine extensions: whole-register copy, scalar-destination
  // moves, carry mask destination and mask-bit reductions.
  //------------------------------------------------------------------
  $display("EXT: vmv2r byte-granular vstart");
  ext_write(5'd16,2'd0,64'h0706050403020100);
  ext_write(5'd16,2'd1,64'h0F0E0D0C0B0A0908);
  ext_write(5'd17,2'd0,64'h1716151413121110);
  ext_write(5'd17,2'd1,64'h1F1E1D1C1B1A1918);
  ext_write(5'd8,2'd0,64'hAAAAAAAAAAAAAAAA);
  ext_write(5'd8,2'd1,64'hAAAAAAAAAAAAAAAA);
  ext_write(5'd9,2'd0,64'hBBBBBBBBBBBBBBBB);
  ext_write(5'd9,2'd1,64'hBBBBBBBBBBBBBBBB);
  a3_launch(`RVV_ALU_VMV2R, 3'd0, 3'd0,
            3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0,
            8'd0, 7'd3, 1'b1, 5'd8, 5'd16, 5'd1,
            2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_beat_at("vmv2r byte3 beat0", 5'd8, 2'd0, 64'h07060504_03AAAAAA);
  chk_beat_at("vmv2r byte3 beat1", 5'd8, 2'd1, 64'h0F0E0D0C_0B0A0908);
  chk_beat_at("vmv2r reg9 beat0", 5'd9, 2'd0, 64'h17161514_13121110);
  chk_beat_at("vmv2r reg9 beat1", 5'd9, 2'd1, 64'h1F1E1D1C_1B1A1918);
  wait_idle();

  $display("EXT: vmv.x.s scalar destination");
  ext_write(5'd12,2'd0,64'h00000000_00000080);
  a3_launch(`RVV_ALU_VMVXS, 3'd0, 3'd0,
            3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0,
            8'd0, 7'd5, 1'b1, 5'd10, 5'd12, 5'd0,
            2'd0, 1'b0, 64'd0);
  a3_wait();
  if (!scalar_wb_vld || scalar_wb_fp || scalar_wb_reg !== 5'd10 ||
      scalar_wb_data !== 64'hffff_ffff_ffff_ff80) begin
    $display("FAIL vmvxs scalar vld=%b fp=%b reg=%0d data=%h",
             scalar_wb_vld, scalar_wb_fp, scalar_wb_reg, scalar_wb_data);
    errors=errors+1;
  end
  wait_idle();

  $display("EXT: vmadc mask destination with v0 carry");
  ext_write(5'd4,2'd0,64'h0);
  ext_write(5'd8,2'd0,64'hffff_ffff_ffff_ffff);
  ext_write(5'd12,2'd0,64'h0101_0101_0101_0101);
  int_load_v0(64'h5, 64'h0);
  a3_launch(`RVV_ALU_VMADC, 3'd0, 3'd0,
            3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0,
            8'd4, 7'd1, 1'b0, 5'd4, 5'd8, 5'd12,
            2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_beat_at("vmadc mask beat0", 5'd4, 2'd0, 64'h0000_0000_0000_000E);
  wait_idle();

  $display("EXT: vcpop.m/vfirst.m across two mask beats");
  ext_write(5'd12,2'd0,64'h0);
  ext_write(5'd12,2'd1,64'h0000_0000_0000_0040);
  int_load_v0(64'hffff_ffff_ffff_ffff, 64'hffff_ffff_ffff_ffff);
  a3_launch(`RVV_ALU_VCPOPM, 3'd0, 3'd0,
            3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0,
            8'd80, 7'd0, 1'b1, 5'd10, 5'd12, 5'd16,
            2'd0, 1'b0, 64'd0);
  a3_wait();
  if (!scalar_wb_vld || scalar_wb_fp || scalar_wb_reg !== 5'd10 ||
      scalar_wb_data !== 64'd1) begin
    $display("FAIL vcpopm scalar vld=%b fp=%b reg=%0d data=%h",
             scalar_wb_vld, scalar_wb_fp, scalar_wb_reg, scalar_wb_data);
    errors=errors+1;
  end
  wait_idle();
  a3_launch(`RVV_ALU_VFIRSTM, 3'd0, 3'd0,
            3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0,
            8'd80, 7'd0, 1'b1, 5'd11, 5'd12, 5'd17,
            2'd0, 1'b0, 64'd0);
  a3_wait();
  if (!scalar_wb_vld || scalar_wb_fp || scalar_wb_reg !== 5'd11 ||
      scalar_wb_data !== 64'd70) begin
    $display("FAIL vfirstm scalar vld=%b fp=%b reg=%0d data=%h",
             scalar_wb_vld, scalar_wb_fp, scalar_wb_reg, scalar_wb_data);
    errors=errors+1;
  end
  wait_idle();


  //------------------------------------------------------------------
  // 2e24 Element Walker checks: gather / slide / compress through the
  // shared direct RF read/write path.
  //------------------------------------------------------------------
  $display("EW: vrgather.vv e32/m1");
  int_set_regs(64'h000000a1_000000a0, 64'h000000a3_000000a2,
               64'h00000022_00000011, 64'h00000044_00000033,
               64'h00000001_00000003, 64'h00000002_00000004);
  a3_launch(`RVV_ALU_VRGATHER, 3'd2, 3'd0,
            3'd2, 3'd2, 3'd2, 3'd0, 3'd0, 3'd0,
            8'd4, 7'd0, 1'b1, 5'd8, 5'd12, 5'd4,
            2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_beat_at("vrgather beat0", 5'd8, 2'd0, 64'h00000022_00000044);
  chk_beat_at("vrgather beat1", 5'd8, 2'd1, 64'h00000033_00000000);
  wait_idle();

  $display("EW: vslideup.vx e32/m1");
  int_set_regs(64'h000000a1_000000a0, 64'h000000a3_000000a2,
               64'h00000022_00000011, 64'h00000044_00000033,
               64'h0, 64'h0);
  a3_launch(`RVV_ALU_VSLIDEUP, 3'd2, 3'd0,
            3'd2, 3'd2, 3'd2, 3'd0, 3'd0, 3'd0,
            8'd4, 7'd0, 1'b1, 5'd8, 5'd12, 5'd4,
            2'd0, 1'b1, 64'd1);
  a3_wait();
  chk_beat_at("vslideup beat0", 5'd8, 2'd0, 64'h00000011_000000a0);
  chk_beat_at("vslideup beat1", 5'd8, 2'd1, 64'h00000033_00000022);
  wait_idle();

  $display("EW: vslidedown.vx e32/m1");
  int_set_regs(64'h000000a1_000000a0, 64'h000000a3_000000a2,
               64'h00000022_00000011, 64'h00000044_00000033,
               64'h0, 64'h0);
  a3_launch(`RVV_ALU_VSLIDEDOWN, 3'd2, 3'd0,
            3'd2, 3'd2, 3'd2, 3'd0, 3'd0, 3'd0,
            8'd4, 7'd0, 1'b1, 5'd8, 5'd12, 5'd4,
            2'd0, 1'b1, 64'd1);
  a3_wait();
  chk_beat_at("vslidedown beat0", 5'd8, 2'd0, 64'h00000033_00000022);
  chk_beat_at("vslidedown beat1", 5'd8, 2'd1, 64'h00000000_00000044);
  wait_idle();

  $display("EW: vslide1up.vx e32/m1");
  int_set_regs(64'h000000a1_000000a0, 64'h000000a3_000000a2,
               64'h00000022_00000011, 64'h00000044_00000033,
               64'h0, 64'h0);
  a3_launch(`RVV_ALU_VSLIDE1UP, 3'd2, 3'd0,
            3'd2, 3'd2, 3'd2, 3'd0, 3'd0, 3'd0,
            8'd4, 7'd0, 1'b1, 5'd8, 5'd12, 5'd4,
            2'd0, 1'b1, 64'h99);
  a3_wait();
  chk_beat_at("vslide1up beat0", 5'd8, 2'd0, 64'h00000011_00000099);
  chk_beat_at("vslide1up beat1", 5'd8, 2'd1, 64'h00000033_00000022);
  wait_idle();

  $display("EW: vslide1down.vx e32/m1");
  int_set_regs(64'h000000a1_000000a0, 64'h000000a3_000000a2,
               64'h00000022_00000011, 64'h00000044_00000033,
               64'h0, 64'h0);
  a3_launch(`RVV_ALU_VSLIDE1DOWN, 3'd2, 3'd0,
            3'd2, 3'd2, 3'd2, 3'd0, 3'd0, 3'd0,
            8'd4, 7'd0, 1'b1, 5'd8, 5'd12, 5'd4,
            2'd0, 1'b1, 64'h99);
  a3_wait();
  chk_beat_at("vslide1down beat0", 5'd8, 2'd0, 64'h00000033_00000022);
  chk_beat_at("vslide1down beat1", 5'd8, 2'd1, 64'h00000099_00000044);
  wait_idle();

  $display("EW: vcompress.vm e32/m1 vl3");
  int_set_regs(64'h000000a1_000000a0, 64'h000000a3_000000a2,
               64'h00000022_00000011, 64'h00000044_00000033,
               64'h00000000_00000005, 64'h0);
  a3_launch(`RVV_ALU_VCOMPRESS, 3'd2, 3'd0,
            3'd2, 3'd2, 3'd2, 3'd0, 3'd0, 3'd0,
            8'd3, 7'd0, 1'b1, 5'd8, 5'd12, 5'd4,
            2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_beat_at("vcompress beat0", 5'd8, 2'd0, 64'h00000033_00000011);
  chk_beat_at("vcompress beat1", 5'd8, 2'd1, 64'h000000a3_000000a2);
  wait_idle();

  // Nonzero vstart on legal walker/stateful restart instructions.  The first
  // destination beat is wholly pre-vstart and must keep the old register
  // contents; active elements still read the unchanged source operands.
  $display("EW: vrgather.vv e32/m1 vstart2");
  int_set_regs(64'h000000a1_000000a0, 64'h000000a3_000000a2,
               64'h00000022_00000011, 64'h00000044_00000033,
               64'h00000001_00000003, 64'h00000002_00000004);
  a3_launch(`RVV_ALU_VRGATHER, 3'd2, 3'd0,
            3'd2, 3'd2, 3'd2, 3'd0, 3'd0, 3'd0,
            8'd4, 7'd2, 1'b1, 5'd8, 5'd12, 5'd4,
            2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_beat_at("vrgather vstart2 beat0", 5'd8, 2'd0, 64'h000000a1_000000a0);
  chk_beat_at("vrgather vstart2 beat1", 5'd8, 2'd1, 64'h00000033_00000000);
  wait_idle();

  $display("EW: vslideup.vx e32/m1 vstart2");
  int_set_regs(64'h000000a1_000000a0, 64'h000000a3_000000a2,
               64'h00000022_00000011, 64'h00000044_00000033,
               64'h0, 64'h0);
  a3_launch(`RVV_ALU_VSLIDEUP, 3'd2, 3'd0,
            3'd2, 3'd2, 3'd2, 3'd0, 3'd0, 3'd0,
            8'd4, 7'd2, 1'b1, 5'd8, 5'd12, 5'd4,
            2'd0, 1'b1, 64'd1);
  a3_wait();
  chk_beat_at("vslideup vstart2 beat0", 5'd8, 2'd0, 64'h000000a1_000000a0);
  chk_beat_at("vslideup vstart2 beat1", 5'd8, 2'd1, 64'h00000033_00000022);
  wait_idle();

  $display("EW: vslidedown.vx e32/m1 vstart2 vd==vs2");
  int_set_regs(64'h000000a1_000000a0, 64'h000000a3_000000a2,
               64'h0, 64'h0, 64'h0, 64'h0);
  a3_launch(`RVV_ALU_VSLIDEDOWN, 3'd2, 3'd0,
            3'd2, 3'd2, 3'd2, 3'd0, 3'd0, 3'd0,
            8'd4, 7'd2, 1'b1, 5'd8, 5'd8, 5'd4,
            2'd0, 1'b1, 64'd1);
  a3_wait();
  chk_beat_at("vslidedown overlap vstart2 b0", 5'd8, 2'd0, 64'h000000a1_000000a0);
  chk_beat_at("vslidedown overlap vstart2 b1", 5'd8, 2'd1, 64'h00000000_000000a3);
  wait_idle();

  // Flush mid gather: clears the walker and beat sequencer, suppresses done
  // and writeback, and a fresh gather after flush produces the full result.
  $display("EW: flush mid vrgather and recover");
  int_set_regs(64'h000000a1_000000a0, 64'h000000a3_000000a2,
               64'h00000022_00000011, 64'h00000044_00000033,
               64'h00000001_00000003, 64'h00000002_00000004);
  while (!start_ready) @(negedge clk);
  @(negedge clk);
  start=1; op=`RVV_ALU_VRGATHER; sew=3'd2; vl=8'd4; vstart=7'd0;
  vlmul=3'd0; vm=1'b1; vd=5'd8; vs2=5'd12; vs1=5'd4;
  scalar_en=1'b0; scalar=64'd0;
  vd_eew=3'd2; vd_emul=3'd0; vs2_eew=3'd2; vs2_emul=3'd0;
  vs1_eew=3'd2; vs1_emul=3'd0;
  @(posedge clk); #1; start=0;
  repeat (2) @(posedge clk); #1;
  flush=1; @(posedge clk); #1; flush=0;
  if (busy || done || wb_valid) begin
    $display("FAIL ew flush busy=%b done=%b wb=%b", busy, done, wb_valid);
    errors=errors+1;
  end
  for (n = 0; n < 12; n = n + 1) begin
    @(posedge clk); #1;
    if (done || wb_valid) begin
      $display("FAIL ew flush done/wb at %0d", n); errors=errors+1; n=12;
    end
  end
  a3_launch(`RVV_ALU_VRGATHER, 3'd2, 3'd0,
            3'd2, 3'd2, 3'd2, 3'd0, 3'd0, 3'd0,
            8'd4, 7'd0, 1'b1, 5'd8, 5'd12, 5'd4,
            2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_beat_at("vrgather post-flush beat0", 5'd8, 2'd0, 64'h00000022_00000044);
  chk_beat_at("vrgather post-flush beat1", 5'd8, 2'd1, 64'h00000033_00000000);
  wait_idle();


  //------------------------------------------------------------------
  // 2e25 Stateful Engine checks: reductions, mask prefix, iota, vid.
  //------------------------------------------------------------------
  $display("SE: vredsum.vs e32/m1");
  int_set_regs(64'h000000a1_000000a0, 64'h000000a3_000000a2,
               64'hfffffffe_00000005, 64'h00000007_80000000,
               64'h00000000_0000000a, 64'h0);
  a3_launch(`RVV_ALU_VREDSUM, 3'd2, 3'd0,
            3'd2, 3'd2, 3'd2, 3'd0, 3'd0, 3'd0,
            8'd4, 7'd0, 1'b1, 5'd8, 5'd12, 5'd4,
            2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_beat_at("vredsum beat0", 5'd8, 2'd0, 64'h000000a1_80000014);
  chk_beat_at("vredsum beat1", 5'd8, 2'd1, 64'h000000a3_000000a2);
  wait_idle();

  $display("SE: vwredsumu.vs e16->e32");
  int_set_regs(64'h000000a1_000000a0, 64'h000000a3_000000a2,
               64'h00017fff_8000ffff, 64'h0,
               64'h00000000_00010000, 64'h0);
  a3_launch(`RVV_ALU_VWREDSUMU, 3'd1, 3'd0,
            3'd2, 3'd1, 3'd2, 3'd0, 3'd0, 3'd0,
            8'd4, 7'd0, 1'b1, 5'd8, 5'd12, 5'd4,
            2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_beat_at("vwredsumu beat0", 5'd8, 2'd0, 64'h000000a1_0002ffff);
  chk_beat_at("vwredsumu beat1", 5'd8, 2'd1, 64'h000000a3_000000a2);
  wait_idle();

  $display("SE: vmsbf.m e8/m8 vl8");
  int_set_regs(64'ha5a5_a5a5_a5a5_a5a5, 64'h5a5a_5a5a_5a5a_5a5a,
               64'h0000_0000_0000_0024, 64'h0,
               64'h0, 64'h0);
  a3_launch(`RVV_ALU_VMSBF, 3'd0, 3'd3,
            3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0,
            8'd8, 7'd0, 1'b1, 5'd8, 5'd12, 5'd4,
            2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_beat_at("vmsbf beat0", 5'd8, 2'd0, 64'ha5a5_a5a5_a5a5_a503);
  chk_beat_at("vmsbf beat1", 5'd8, 2'd1, 64'h5a5a_5a5a_5a5a_5a5a);
  wait_idle();

  $display("SE: viota.m e8/m2 vl12");
  int_set_regs(64'ha0a0_a0a0_a0a0_a0a0, 64'ha0a0_a0a0_a0a0_a0a0,
               64'h0000_0000_0000_0435, 64'h0,
               64'h0, 64'h0);
  ext_write(5'd9, 2'd0, 64'hb0b0_b0b0_b0b0_b0b0);
  ext_write(5'd9, 2'd1, 64'hb0b0_b0b0_b0b0_b0b0);
  a3_launch(`RVV_ALU_VIOTA, 3'd0, 3'd1,
            3'd0, 3'd0, 3'd0, 3'd1, 3'd0, 3'd0,
            8'd12, 7'd0, 1'b1, 5'd8, 5'd12, 5'd4,
            2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_beat_at("viota v8 beat0", 5'd8, 2'd0, 64'h0404_0302_0201_0100);
  chk_beat_at("viota v8 beat1", 5'd8, 2'd1, 64'ha0a0_a0a0_0504_0404);
  chk_beat_at("viota v9 beat0", 5'd9, 2'd0, 64'hb0b0_b0b0_b0b0_b0b0);
  wait_idle();

  $display("SE: vid.v e16/m1 vl6");
  int_set_regs(64'haaaa_bbbb_cccc_dddd, 64'h7777_6666_5555_4444,
               64'h0, 64'h0, 64'h0, 64'h0);
  a3_launch(`RVV_ALU_VID, 3'd1, 3'd0,
            3'd1, 3'd1, 3'd1, 3'd0, 3'd0, 3'd0,
            8'd6, 7'd0, 1'b1, 5'd8, 5'd0, 5'd4,
            2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_beat_at("vid beat0", 5'd8, 2'd0, 64'h0003_0002_0001_0000);
  chk_beat_at("vid beat1", 5'd8, 2'd1, 64'h7777_6666_0005_0004);
  wait_idle();

  $display("SE: vid.v e16/m1 vl6 vstart2");
  int_set_regs(64'haaaa_bbbb_cccc_dddd, 64'h7777_6666_5555_4444,
               64'h0, 64'h0, 64'h0, 64'h0);
  a3_launch(`RVV_ALU_VID, 3'd1, 3'd0,
            3'd1, 3'd1, 3'd1, 3'd0, 3'd0, 3'd0,
            8'd6, 7'd2, 1'b1, 5'd8, 5'd0, 5'd4,
            2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_beat_at("vid vstart2 beat0", 5'd8, 2'd0, 64'h0003_0002_cccc_dddd);
  chk_beat_at("vid vstart2 beat1", 5'd8, 2'd1, 64'h7777_6666_0005_0004);
  wait_idle();

  // Flush mid stateful mask prefix: state/prefix history is discarded, no
  // completion or writeback is emitted, and the next stateful op is clean.
  $display("SE: flush mid vmsbf and recover");
  int_set_regs(64'ha5a5_a5a5_a5a5_a5a5, 64'h5a5a_5a5a_5a5a_5a5a,
               64'h0000_0000_0000_0024, 64'h0, 64'h0, 64'h0);
  while (!start_ready) @(negedge clk);
  @(negedge clk);
  start=1; op=`RVV_ALU_VMSBF; sew=3'd0; vl=8'd8; vstart=7'd0;
  vlmul=3'd3; vm=1'b1; vd=5'd8; vs2=5'd12; vs1=5'd4;
  scalar_en=1'b0; scalar=64'd0;
  vd_eew=3'd0; vd_emul=3'd0; vs2_eew=3'd0; vs2_emul=3'd0;
  vs1_eew=3'd0; vs1_emul=3'd0;
  @(posedge clk); #1; start=0;
  repeat (2) @(posedge clk); #1;
  flush=1; @(posedge clk); #1; flush=0;
  if (busy || done || wb_valid) begin
    $display("FAIL se flush busy=%b done=%b wb=%b", busy, done, wb_valid);
    errors=errors+1;
  end
  for (n = 0; n < 12; n = n + 1) begin
    @(posedge clk); #1;
    if (done || wb_valid) begin
      $display("FAIL se flush done/wb at %0d", n); errors=errors+1; n=12;
    end
  end
  int_set_regs(64'h000000a1_000000a0, 64'h000000a3_000000a2,
               64'hfffffffe_00000005, 64'h00000007_80000000,
               64'h00000000_0000000a, 64'h0);
  a3_launch(`RVV_ALU_VREDSUM, 3'd2, 3'd0,
            3'd2, 3'd2, 3'd2, 3'd0, 3'd0, 3'd0,
            8'd4, 7'd0, 1'b1, 5'd8, 5'd12, 5'd4,
            2'd0, 1'b0, 64'd0);
  a3_wait();
  chk_beat_at("vredsum post-flush beat0", 5'd8, 2'd0, 64'h000000a1_80000014);
  chk_beat_at("vredsum post-flush beat1", 5'd8, 2'd1, 64'h000000a3_000000a2);
  wait_idle();


  //------------------------------------------------------------------
  // 2e28 FP sign injection and conversions (QEMU-oracle values)
  //------------------------------------------------------------------
  $display("2e28: vfsgnj vv/vf and scalar NaN-box");
  check_cvt("vfsgnj.vv e32", `RVV_FPU_SGNJ, 3'd2, 8'd4,
            3'd2,3'd0,3'd2,3'd0,3'd0,
            64'h7fc00001_3f800000, 64'hff800000_00000001,
            64'h00000000_80000000, 64'h80000000_bf800000,
            64'h0,64'h0,64'h0,64'h0,
            64'h7fc00001_bf800000, 64'hff800000_80000001, 64'h0,64'h0,
            5'd0, 1'b0, 64'd0);
  check_cvt("vfsgnjn.vv e32", `RVV_FPU_SGNJN, 3'd2, 8'd4,
            3'd2,3'd0,3'd2,3'd0,3'd0,
            64'h7fc00001_3f800000, 64'hff800000_00000001,
            64'h00000000_80000000, 64'h80000000_bf800000,
            64'h0,64'h0,64'h0,64'h0,
            64'hffc00001_3f800000, 64'h7f800000_00000001, 64'h0,64'h0,
            5'd0, 1'b0, 64'd0);
  check_cvt("vfsgnjx.vv e32", `RVV_FPU_SGNJX, 3'd2, 8'd4,
            3'd2,3'd0,3'd2,3'd0,3'd0,
            64'h7fc00001_3f800000, 64'hff800000_00000001,
            64'h00000000_80000000, 64'h80000000_bf800000,
            64'h0,64'h0,64'h0,64'h0,
            64'h7fc00001_bf800000, 64'h7f800000_80000001, 64'h0,64'h0,
            5'd0, 1'b0, 64'd0);
  check_cvt("vfsgnj.vf e32 boxed", `RVV_FPU_SGNJ, 3'd2, 8'd4,
            3'd2,3'd0,3'd2,3'd0,3'd0,
            64'hbf800000_3f800000, 64'h40400000_c0000000,
            64'h0, 64'h0,
            64'h0,64'h0,64'h0,64'h0,
            64'hbf800000_bf800000, 64'hc0400000_c0000000, 64'h0,64'h0,
            5'd0, 1'b1, 64'hffffffff_bf800000);
  check_cvt("vfsgnj.vf e32 misbox", `RVV_FPU_SGNJ, 3'd2, 8'd4,
            3'd2,3'd0,3'd2,3'd0,3'd0,
            64'hbf800000_3f800000, 64'h40400000_c0000000,
            64'h0, 64'h0,
            64'h0,64'h0,64'h0,64'h0,
            64'h3f800000_3f800000, 64'h40400000_40000000, 64'h0,64'h0,
            5'd0, 1'b1, 64'h00000000_bf800000);

  $display("2e28: vfcvt same-width e32/e16/e64");
  check_cvt("vfcvt.f.x.v e32", `RVV_FPU_VFCVTFXV, 3'd2, 8'd4,
            3'd2,3'd0,3'd2,3'd0,3'd0,
            64'h7fffffff_ffffffff, 64'h00000001_80000000,
            64'h0,64'h0, 64'h0,64'h0,64'h0,64'h0,
            64'h4f000000_bf800000, 64'h3f800000_cf000000, 64'h0,64'h0,
            5'h1, 1'b0, 64'd0);
  check_cvt("vfcvt.f.x.v e32 rm1", `RVV_FPU_VFCVTFXV, 3'd2, 8'd2,
            3'd2,3'd0,3'd2,3'd0,3'd1,
            64'h7fffffff_00000001, 64'h0,
            64'h0,64'h0,
            64'h0, 64'hdeadbeef_cafebabe, 64'h0,64'h0,
            64'h4effffff_3f800000, 64'hdeadbeef_cafebabe, 64'h0,64'h0,
            5'h1, 1'b0, 64'd0);
  check_cvt("vfcvt.x.f.v e32", `RVV_FPU_VFCVTXFV, 3'd2, 8'd4,
            3'd2,3'd0,3'd2,3'd0,3'd0,
            64'hbfc00000_3f000000, 64'hbf800000_7fc00000,
            64'h0,64'h0, 64'h0,64'h0,64'h0,64'h0,
            64'hfffffffe_00000000, 64'hffffffff_7fffffff, 64'h0,64'h0,
            5'h11, 1'b0, 64'd0);
  check_cvt("vfcvt.rtz.x.f.v e32", `RVV_FPU_VFCVTRTZXFV, 3'd2, 8'd4,
            3'd2,3'd0,3'd2,3'd0,3'd3,
            64'hbfc00000_3f000000, 64'hbf800000_7fc00000,
            64'h0,64'h0, 64'h0,64'h0,64'h0,64'h0,
            64'hffffffff_00000000, 64'hffffffff_7fffffff, 64'h0,64'h0,
            5'h11, 1'b0, 64'd0);
  check_cvt("vfcvt.x.f.v e16 tail", `RVV_FPU_VFCVTXFV, 3'd1, 8'd5,
            3'd1,3'd0,3'd1,3'd0,3'd0,
            64'hc0004000_bc003c00, 64'h00000000_00003800,
            64'h0,64'h0,
            64'h0, 64'h11223344_55667788, 64'h0, 64'h0,
            64'hfffe0002_ffff0001, 64'h11223344_55660000, 64'h0, 64'h0,
            5'h1, 1'b0, 64'd0);
  check_cvt("vfcvt.f.x.v e64", `RVV_FPU_VFCVTFXV, 3'd3, 8'd2,
            3'd3,3'd0,3'd3,3'd0,3'd0,
            64'hffffffffffffffff, 64'h7fffffffffffffff,
            64'h0,64'h0, 64'h0,64'h0,64'h0,64'h0,
            64'hbff0000000000000, 64'h43e0000000000000, 64'h0,64'h0,
            5'h1, 1'b0, 64'd0);
  check_cvt("vfcvt.x.f.v e64", `RVV_FPU_VFCVTXFV, 3'd3, 8'd2,
            3'd3,3'd0,3'd3,3'd0,3'd0,
            64'h7ff8000000000000, 64'hfff0000000000000,
            64'h0,64'h0, 64'h0,64'h0,64'h0,64'h0,
            64'h7fffffffffffffff, 64'h8000000000000000, 64'h0,64'h0,
            5'h10, 1'b0, 64'd0);

  $display("2e28: vfwcvt widening conversions");
  check_cvt("vfwcvt.f.f.v e16 vl4", `RVV_FPU_VFWCVTFFV, 3'd1, 8'd4,
            3'd2,3'd1,3'd1,3'd0,3'd0,
            64'hfc000001_7c013c00, 64'h0,
            64'h0,64'h0,
            64'h0,64'h0, 64'haaaabbbb_ccccdddd, 64'h11112222_33334444,
            64'h7fc00000_3f800000, 64'hff800000_33800000,
            64'haaaabbbb_ccccdddd, 64'h11112222_33334444,
            5'h10, 1'b0, 64'd0);
  check_cvt("vfwcvt.f.f.v e16 vl8", `RVV_FPU_VFWCVTFFV, 3'd1, 8'd8,
            3'd2,3'd1,3'd1,3'd0,3'd0,
            64'hfc000001_7c013c00, 64'hc0003800_bc003c00,
            64'h0,64'h0,
            64'h0,64'h0, 64'h0, 64'h0,
            64'h7fc00000_3f800000, 64'hff800000_33800000,
            64'hbf800000_3f800000, 64'hc0000000_3f000000,
            5'h10, 1'b0, 64'd0);
  check_cvt("vfwcvt.x.f.v e16", `RVV_FPU_VFWCVTXFV, 3'd1, 8'd4,
            3'd2,3'd1,3'd1,3'd0,3'd0,
            64'h7bff7c00_bc003c00, 64'h0,
            64'h0,64'h0,
            64'h0,64'h0, 64'h22223333_44445555, 64'h66667777_88889999,
            64'hffffffff_00000001, 64'h0000ffe0_7fffffff,
            64'h22223333_44445555, 64'h66667777_88889999,
            5'h10, 1'b0, 64'd0);
  check_cvt("vfwcvt.f.x.v e16", `RVV_FPU_VFWCVTFXV, 3'd1, 8'd4,
            3'd2,3'd1,3'd1,3'd0,3'd0,
            64'h0001_8000_7fff_ffff, 64'h0,
            64'h0,64'h0,
            64'h0,64'h0, 64'h12345678_9abcdef0, 64'h0fedcba9_87654321,
            64'h46fffe00_bf800000, 64'h3f800000_c7000000,
            64'h12345678_9abcdef0, 64'h0fedcba9_87654321,
            5'h0, 1'b0, 64'd0);

  $display("2e28: vfncvt narrowing conversions");
  check_cvt("vfncvt.f.f.w e16 vl4", `RVV_FPU_VFNCVTFFW, 3'd1, 8'd4,
            3'd1,3'd0,3'd2,3'd1,3'd0,
            64'hbf800000_3f800000, 64'h00000001_477fe000,
            64'h0,64'h0,
            64'h0, 64'h01234567_89abcdef, 64'h0,64'h0,
            64'h00007bff_bc003c00, 64'h01234567_89abcdef, 64'h0,64'h0,
            5'h3, 1'b0, 64'd0);
  check_cvt("vfncvt.f.f.w e16 vl8", `RVV_FPU_VFNCVTFFW, 3'd1, 8'd8,
            3'd1,3'd0,3'd2,3'd1,3'd0,
            64'hbf800000_3f800000, 64'h00000001_477fe000,
            64'h80000000_00000000, 64'hbf800000_3f800000,
            64'h0,64'h0, 64'h0,64'h0,
            64'h00007bff_bc003c00, 64'hbc003c00_80000000, 64'h0,64'h0,
            5'h3, 1'b0, 64'd0);
  check_cvt("vfncvt.rod.f.f.w e16", `RVV_FPU_VFNCVTRODFFW, 3'd1, 8'd4,
            3'd1,3'd0,3'd2,3'd1,3'd3,
            64'h33000000_47800000, 64'h3f800001_00000001,
            64'h0,64'h0, 64'h0,64'h0, 64'h0,64'h0,
            64'h3c010001_00017bff, 64'h0, 64'h0,64'h0,
            5'h7, 1'b0, 64'd0);
  check_cvt("vfncvt.x.f.w e16", `RVV_FPU_VFNCVTXFW, 3'd1, 8'd4,
            3'd1,3'd0,3'd2,3'd1,3'd0,
            64'h47000000_3f800000, 64'h7f800000_c7000000,
            64'h0,64'h0, 64'h0,64'h0, 64'h0,64'h0,
            64'h7fff8000_7fff0001, 64'h0, 64'h0,64'h0,
            5'h10, 1'b0, 64'd0);
  check_cvt("vfncvt.f.x.w e16", `RVV_FPU_VFNCVTFXW, 3'd1, 8'd4,
            3'd1,3'd0,3'd2,3'd1,3'd0,
            64'h7fffffff_ffffffff, 64'h80000000_00010000,
            64'h0,64'h0, 64'h0,64'h0, 64'h0,64'h0,
            64'hfc007c00_7c00bc00, 64'h0, 64'h0,64'h0,
            5'h5, 1'b0, 64'd0);
  check_cvt("vfncvt.f.f.w e64->e32", `RVV_FPU_VFNCVTFFW, 3'd2, 8'd4,
            3'd2,3'd0,3'd3,3'd1,3'd0,
            64'h3ff0000000000000, 64'hbff0000000000000,
            64'h47efffffe0000000, 64'h47f0000000000000,
            64'h0,64'h0, 64'h0,64'h0,
            64'hbf800000_3f800000, 64'h7f800000_7f7fffff, 64'h0,64'h0,
            5'h5, 1'b0, 64'd0);

  test_vm=1'b0; test_v0=64'h00000000_00000001;
  check_cvt("vfwcvt.f.f.v e32->e64 masked", `RVV_FPU_VFWCVTFFV, 3'd2, 8'd2,
            3'd3,3'd1,3'd2,3'd0,3'd0,
            64'h80000000_3f800000, 64'h0,
            64'h0,64'h0,
            64'h11223344_55667788, 64'haabbccdd_eeff0011,
            64'hc3c3d4d4_e5e5f6f6, 64'h07070707_08080808,
            64'h3ff00000_00000000, 64'haabbccdd_eeff0011,
            64'hc3c3d4d4_e5e5f6f6, 64'h07070707_08080808,
            5'h0, 1'b0, 64'd0);
  test_vm=1'b1;
  $display("2e30: widening FP add/sub vectors (%0d)", WAN);
  check_wide_addsub_vectors();

  if (errors==0) $display("PASS: aq_rvv_math_engine (P2g-2c)");
  else $display("FAIL: aq_rvv_math_engine %0d errors", errors);
  $finish;
end

task check_sat; input [255:0] nm; input [5:0] o; input [2:0] sw;
  input [63:0] a, b, exp; input exp_sat;
  reg [63:0] got;
  begin
    load_all();
    ext_write(5'd12, 2'd0, a);
    ext_write(5'd4,  2'd0, b);
    while (!start_ready) @(negedge clk);
    @(negedge clk); start=1; op=o; sew=sw; vl=8'd8;
    vstart=7'd0; vlmul=3'd0; vm=1'b1; vd=5'd8; vs2=5'd12; vs1=5'd4;
    set_md(sw, 3'd0);
    @(posedge clk); #1; start=0;
    cyc=0;
    while (!done && cyc<400) begin @(posedge clk); #1; cyc=cyc+1; end
    if (!done) begin $display("FAIL %0s timeout", nm); errors=errors+1; end
    if (vxsat_set !== exp_sat) begin
      $display("FAIL %0s vxsat=%b expected %b", nm, vxsat_set, exp_sat);
      errors=errors+1;
    end
    ext_read(5'd8, 2'd0, got);
    if (got !== exp) begin
      $display("FAIL %0s vd=%h expected %h", nm, got, exp);
      errors=errors+1;
    end
    wait_idle();
  end
endtask
always #5 clk=~clk;
endmodule
