`timescale 1ns/1ps
`include "aq_rvv_cfig.h"
`include "aq_rvv_op_desc.vh"
//------------------------------------------------------------------------------
// P2g-1 integrated math-engine slice test
//   beat seq -> operand collector -> Math RF -> lane/ALU -> masked writeback
//   e8/e32 ALU, vstart/tail, v0 mask, LMUL2 group addressing, vl=0
//------------------------------------------------------------------------------
module tb_aq_rvv_math_engine;
localparam VLEN=128, NBEATS=2, ROW_W=6, TAG_W=8;
reg clk, cpurst_b, flush, start;
reg [5:0] op; reg [2:0] sew; reg [7:0] vl; reg [6:0] vstart; reg [2:0] vlmul;
reg vm; reg [4:0] vd,vs2,vs1; reg [1:0] vxrm;
reg [2:0] vd_eew,vd_emul,vs2_eew,vs2_emul,vs1_eew,vs1_emul;
wire start_ready,busy,done,exc; wire [1:0] exc_code;
reg [3:0] ext_we; reg [23:0] ext_wr_row; reg [255:0] ext_wr_data;
reg [3:0] ext_rd_en; reg [23:0] ext_rd_row; wire [255:0] ext_rd_data;
reg ext_v0_we; reg [1:0] ext_v0_beat; reg [63:0] ext_v0_data;
wire vxsat_set;
wire wb_valid; wire [TAG_W-1:0] wb_tag;
wire [`RVV_OP_W-1:0] wb_desc; wire [63:0] wb_data;

aq_rvv_math_engine #(.VLEN(VLEN),.NBEATS(NBEATS),.ROW_W(ROW_W),.TAG_W(TAG_W)) dut(
    .rvv_clk(clk), .cpurst_b(cpurst_b), .flush(flush), .start(start),
    .op(op), .sew(sew), .vl(vl), .vstart(vstart), .vlmul(vlmul), .vm(vm),
    .vd_eew(vd_eew), .vd_emul(vd_emul),
    .vs2_eew(vs2_eew), .vs2_emul(vs2_emul),
    .vs1_eew(vs1_eew), .vs1_emul(vs1_emul),
    .vxrm(vxrm),
    .scalar_en(1'b0), .scalar(64'b0),
    .mdu_req_valid(), .mdu_req_ready(1'b0), .mdu_req_op(), .mdu_req_sew(),
    .mdu_req_a(), .mdu_req_b(), .mdu_req_c(),
    .mdu_resp_valid(1'b0), .mdu_resp_ready(), .mdu_resp_data(64'b0),
    .vd(vd), .vs2(vs2), .vs1(vs1), .start_ready(start_ready), .busy(busy), .done(done),
    .vxsat_set(vxsat_set), .exc(exc), .exc_code(exc_code),
    .wb_valid(wb_valid), .wb_tag(wb_tag), .wb_desc(wb_desc), .wb_data(wb_data),
    .ext_we(ext_we), .ext_wr_row(ext_wr_row), .ext_wr_data(ext_wr_data),
    .ext_rd_en(ext_rd_en), .ext_rd_row(ext_rd_row), .ext_rd_data(ext_rd_data),
    .ext_v0_we(ext_v0_we), .ext_v0_beat(ext_v0_beat), .ext_v0_data(ext_v0_data));

reg [63:0] rf_mem [0:31][0:1];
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

initial begin
  clk=0; cpurst_b=0; flush=0; start=0; op=0; sew=0; vl=0; vstart=0; vlmul=0; vm=1; vxrm=0;
  vd=0; vs2=0; vs1=0;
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
