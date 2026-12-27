`timescale 1ns/1ps
// Unit test for the VPU/RTU completion arbiter.
//
// The previous version modelled `legacy_fp_cmplt` as a pulse in a later cycle
// than `issue_fp`.  In the real core both are the same IDU EX1 select, and the
// fflags / GPR writeback appear three stages later with no EX1 activity.  The
// checks below exercise those timings, including the one that was lost:
// a late writeback while EX1 is idle.
module tb_aq_rvv_vpu_rtu_arb;
reg cpurst_b, clk, flush, issue_fp, issue_vec;
reg legacy_cmplt, legacy_cmplt_dp, legacy_dirty, legacy_vec_dirty;
reg [5:0] legacy_fflag; reg legacy_fflag_vld;
reg [63:0] legacy_gpr; reg [5:0] legacy_gpr_idx; reg legacy_gpr_req, legacy_no_op;
reg [5:0] rvv_fflag; reg rvv_fflag_vld;
reg [63:0] rvv_gpr; reg [5:0] rvv_gpr_idx; reg rvv_gpr_req;
reg rvv_cmplt, rvv_cmplt_dp, rvv_dirty, rvv_vec_dirty, rvv_expt_vld, rvv_no_op;
reg [4:0] rvv_expt_vec; reg [39:0] rvv_expt_tval;
wire cmplt, cmplt_dp, expt_vld, fp_dirty, vec_dirty, no_op;
wire [4:0] expt_vec; wire [39:0] expt_tval;
wire [5:0] fflag_o, gpr_idx_o; wire fflag_vld_o, gpr_req_o; wire [63:0] gpr_o;
integer errors;

aq_rvv_vpu_rtu_arb dut(
 .cpurst_b(cpurst_b), .rvv_clk(clk), .flush(flush),
 .issue_fp(issue_fp), .issue_vec(issue_vec),
 .legacy_fp_cmplt(legacy_cmplt), .legacy_fp_cmplt_dp(legacy_cmplt_dp),
 .legacy_fp_dirty(legacy_dirty), .legacy_fp_vec_dirty(legacy_vec_dirty),
 .legacy_fp_fflag(legacy_fflag), .legacy_fp_fflag_vld(legacy_fflag_vld),
 .legacy_fp_gpr_wb_data(legacy_gpr), .legacy_fp_gpr_wb_index(legacy_gpr_idx),
 .legacy_fp_gpr_wb_req(legacy_gpr_req), .legacy_fp_no_op(legacy_no_op),
 .rvv_cmplt(rvv_cmplt), .rvv_cmplt_dp(rvv_cmplt_dp),
 .rvv_fp_dirty(rvv_dirty), .rvv_vec_dirty(rvv_vec_dirty),
 .rvv_expt_vld(rvv_expt_vld), .rvv_expt_vec(rvv_expt_vec), .rvv_expt_tval(rvv_expt_tval),
 .rvv_fflag(rvv_fflag), .rvv_fflag_vld(rvv_fflag_vld),
 .rvv_gpr_wb_data(rvv_gpr), .rvv_gpr_wb_index(rvv_gpr_idx),
 .rvv_gpr_wb_req(rvv_gpr_req), .rvv_no_op(rvv_no_op),
 .vpu_rtu_ex1_cmplt(cmplt), .vpu_rtu_ex1_cmplt_dp(cmplt_dp),
 .vpu_rtu_ex1_expt_vld(expt_vld), .vpu_rtu_ex1_expt_vec(expt_vec),
 .vpu_rtu_ex1_expt_tval(expt_tval),
 .vpu_rtu_ex1_fp_dirty(fp_dirty), .vpu_rtu_ex1_vec_dirty(vec_dirty),
 .vpu_rtu_fflag(fflag_o), .vpu_rtu_fflag_vld(fflag_vld_o),
 .vpu_rtu_gpr_wb_data(gpr_o), .vpu_rtu_gpr_wb_index(gpr_idx_o),
 .vpu_rtu_gpr_wb_req(gpr_req_o), .vpu_rtu_no_op(no_op));

always #5 clk = ~clk;

task defaults;
  begin
    flush=0; issue_fp=0; issue_vec=0;
    legacy_cmplt=0; legacy_cmplt_dp=0; legacy_dirty=0; legacy_vec_dirty=0;
    legacy_fflag=0; legacy_fflag_vld=0;
    legacy_gpr=0; legacy_gpr_idx=0; legacy_gpr_req=0; legacy_no_op=1;
    rvv_cmplt=0; rvv_cmplt_dp=0; rvv_dirty=0; rvv_vec_dirty=0;
    rvv_expt_vld=0; rvv_expt_vec=5'd2; rvv_expt_tval=40'h22; rvv_no_op=1;
    rvv_fflag=0; rvv_fflag_vld=0; rvv_gpr=0; rvv_gpr_idx=0; rvv_gpr_req=0;
  end
endtask

initial begin
  errors=0; clk=0; cpurst_b=0; defaults(); #1; cpurst_b=1; #1;

  // ---- 1. idle -------------------------------------------------------
  if (cmplt!==0 || cmplt_dp!==0 || expt_vld!==0 || fflag_vld_o!==0 ||
      gpr_req_o!==0 || no_op!==1) begin
    $display("FAIL idle cmplt=%b expt=%b fflag=%b gpr=%b no_op=%b",
             cmplt,expt_vld,fflag_vld_o,gpr_req_o,no_op); errors=errors+1;
  end

  // ---- 2. EX1 completion is same-cycle with the dispatch -------------
  // This is the real timing: legacy_fp_cmplt is combinational on the IDU
  // EX1 select, so it rises with issue_fp, not in a later cycle.
  issue_fp=1; legacy_cmplt=1; legacy_cmplt_dp=1;
  legacy_dirty=1; legacy_vec_dirty=0; legacy_no_op=0; #1;
  if (cmplt!==1 || cmplt_dp!==1 || fp_dirty!==1 || vec_dirty!==0 ||
      expt_vld!==0 || no_op!==0) begin
    $display("FAIL fp same-cycle cmplt=%b dp=%b fp=%b vec=%b no_op=%b",
             cmplt,cmplt_dp,fp_dirty,vec_dirty,no_op); errors=errors+1;
  end

  // ---- 3. late writeback with EX1 idle (the regression) --------------
  // fflags and the GPR writeback arrive three stages after EX1, when
  // issue_fp is already low.  They must still be forwarded.
  issue_fp=0; legacy_cmplt=0; legacy_cmplt_dp=0; legacy_dirty=0;
  legacy_fflag=6'h2a; legacy_fflag_vld=1;
  legacy_gpr=64'h1234; legacy_gpr_idx=6'd1; legacy_gpr_req=1; #1;
  if (cmplt!==0) begin
    $display("FAIL late wb must not re-complete cmplt=%b",cmplt); errors=errors+1;
  end
  if (fflag_vld_o!==1 || fflag_o!==6'h2a) begin
    $display("FAIL late fflags vld=%b data=%h (expected 1/2a)",
             fflag_vld_o,fflag_o); errors=errors+1;
  end
  if (gpr_req_o!==1 || gpr_o!==64'h1234 || gpr_idx_o!==6'd1) begin
    $display("FAIL late gpr req=%b data=%h idx=%0d (expected 1/1234/1)",
             gpr_req_o,gpr_o,gpr_idx_o); errors=errors+1;
  end

  // ---- 4. vector completion and exception ---------------------------
  defaults(); #1;
  issue_vec=1; rvv_cmplt=1; rvv_cmplt_dp=1; rvv_vec_dirty=1;
  rvv_expt_vld=1; rvv_no_op=0; #1;
  if (cmplt!==1 || cmplt_dp!==1 || expt_vld!==1 || expt_vec!==5'd2 ||
      expt_tval!==40'h22 || vec_dirty!==1 || no_op!==0) begin
    $display("FAIL vec cmplt=%b expt=%b/%0d/%h vec=%b no_op=%b",
             cmplt,expt_vld,expt_vec,expt_tval,vec_dirty,no_op); errors=errors+1;
  end

  // ---- 5. no stale cross-class completion ---------------------------
  // A legacy FP completion while a vector instruction owns EX1 must not be
  // attributable to the vector instruction's exception path.
  defaults(); #1;
  issue_vec=1; rvv_cmplt=1; rvv_expt_vld=1; legacy_cmplt=0; #1;
  if (expt_vld!==1 || expt_vec!==5'd2) begin
    $display("FAIL expt source"); errors=errors+1;
  end

  // ---- 6. late-writeback OR merge when both sources assert (R2.5) ---
  defaults(); #1;
  legacy_fflag=6'h2a; legacy_fflag_vld=1;
  rvv_fflag=6'h15;    rvv_fflag_vld=1;
  legacy_gpr=64'hAAAA; legacy_gpr_idx=6'd3; legacy_gpr_req=1;
  rvv_gpr=64'hBBBB;    rvv_gpr_idx=6'd4;    rvv_gpr_req=1; #1;
  if (fflag_vld_o!==1 || fflag_o!==6'h3f) begin
    $display("FAIL fflag OR merge vld=%b data=%h (expected 1/3f)",
             fflag_vld_o,fflag_o); errors=errors+1;
  end
  if (gpr_req_o!==1 || gpr_o!==64'hAAAA || gpr_idx_o!==6'd3) begin
    $display("FAIL gpr priority req=%b data=%h idx=%0d (expected 1/aaaa/3)",
             gpr_req_o,gpr_o,gpr_idx_o); errors=errors+1;
  end

  // ---- 6b. single-source fflags ignore the inactive payload --------
  defaults(); #1;
  legacy_fflag=6'h3f; legacy_fflag_vld=0;
  rvv_fflag=6'h0c;    rvv_fflag_vld=1; #1;
  if (fflag_vld_o!==1 || fflag_o!==6'h0c) begin
    $display("FAIL rvv-only fflags vld=%b data=%h (expected 1/0c)",
             fflag_vld_o,fflag_o); errors=errors+1;
  end
  defaults(); #1;
  legacy_fflag=6'h2a; legacy_fflag_vld=1;
  rvv_fflag=6'h3f;    rvv_fflag_vld=0; #1;
  if (fflag_vld_o!==1 || fflag_o!==6'h2a) begin
    $display("FAIL legacy-only fflags vld=%b data=%h (expected 1/2a)",
             fflag_vld_o,fflag_o); errors=errors+1;
  end

  // ---- 7. no_op is the AND of both units ----------------------------
  defaults(); legacy_no_op=1; rvv_no_op=0; #1;
  if (no_op!==0) begin $display("FAIL no_op rvv busy"); errors=errors+1; end
  defaults(); legacy_no_op=0; rvv_no_op=1; #1;
  if (no_op!==0) begin $display("FAIL no_op fp busy"); errors=errors+1; end
  defaults(); legacy_no_op=1; rvv_no_op=1; #1;
  if (no_op!==1) begin $display("FAIL no_op both idle"); errors=errors+1; end

  if (errors==0) $display("PASS: aq_rvv_vpu_rtu_arb per-source completion and late writeback");
  else $display("FAIL: aq_rvv_vpu_rtu_arb %0d errors",errors);
  $finish;
end
endmodule
