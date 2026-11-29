`timescale 1ns/1ps
module tb_aq_rvv_vpu_rtu_arb;
reg cpurst_b, clk, flush, issue_fp, issue_vec;
reg legacy_cmplt, legacy_cmplt_dp, legacy_dirty, legacy_vec_dirty;
reg [5:0] legacy_fflag; reg legacy_fflag_vld; reg [63:0] legacy_gpr; reg [5:0] legacy_gpr_idx; reg legacy_gpr_req, legacy_no_op;
reg [5:0] rvv_fflag; reg rvv_fflag_vld; reg [63:0] rvv_gpr; reg [5:0] rvv_gpr_idx; reg rvv_gpr_req;
reg rvv_cmplt, rvv_cmplt_dp, rvv_dirty, rvv_vec_dirty, rvv_expt_vld, rvv_no_op;
reg [4:0] rvv_expt_vec; reg [39:0] rvv_expt_tval;
wire cmplt, cmplt_dp, expt_vld, fp_dirty, vec_dirty, no_op;
wire [4:0] expt_vec; wire [39:0] expt_tval;
wire [5:0] fflag_o,gpr_idx_o; wire fflag_vld_o,gpr_req_o; wire [63:0] gpr_o;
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
 .rvv_fflag(rvv_fflag), .rvv_fflag_vld(rvv_fflag_vld), .rvv_gpr_wb_data(rvv_gpr),
 .rvv_gpr_wb_index(rvv_gpr_idx), .rvv_gpr_wb_req(rvv_gpr_req), .rvv_no_op(rvv_no_op),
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
    rvv_cmplt=0; rvv_cmplt_dp=0; rvv_dirty=0; rvv_vec_dirty=0;
    rvv_expt_vld=0; rvv_expt_vec=5'd2; rvv_expt_tval=40'h22; rvv_no_op=1;
    legacy_fflag=0; legacy_fflag_vld=0; legacy_gpr=0; legacy_gpr_idx=0; legacy_gpr_req=0; legacy_no_op=1;
    rvv_fflag=0; rvv_fflag_vld=0; rvv_gpr=0; rvv_gpr_idx=0; rvv_gpr_req=0;
  end
endtask

initial begin
  errors=0; clk=0; cpurst_b=0; defaults(); #1; cpurst_b=1; #1;
  if(cmplt!==0||expt_vld!==0||no_op!==1) begin $display("FAIL idle"); errors=errors+1; end

  // FP owns the slot; a stale vector completion must not leak.
  issue_fp=1; @(posedge clk); #1; issue_fp=0;
  if(no_op!==0) begin $display("FAIL fp pending no_op"); errors=errors+1; end
  legacy_cmplt=1; legacy_cmplt_dp=1; legacy_dirty=1; legacy_vec_dirty=0;
  legacy_fflag=6'h2a; legacy_fflag_vld=1; legacy_gpr=64'h1234; legacy_gpr_idx=6'd1; legacy_gpr_req=1;
  legacy_no_op=0;
  rvv_cmplt=1; rvv_cmplt_dp=1; rvv_vec_dirty=1; #1;
  if(cmplt!==1||cmplt_dp!==1||fp_dirty!==1||vec_dirty!==0||expt_vld!==0||
     fflag_o!==6'h2a||fflag_vld_o!==1||gpr_o!==64'h1234||gpr_idx_o!==6'd1||gpr_req_o!==1) begin
    $display("FAIL fp arbitration cmplt=%b dp=%b fp=%b vec=%b expt=%b",
             cmplt,cmplt_dp,fp_dirty,vec_dirty,expt_vld); errors=errors+1;
  end
  @(posedge clk); #1;
  legacy_cmplt=0; legacy_cmplt_dp=0; rvv_cmplt=0; rvv_cmplt_dp=0; legacy_no_op=1;
  if(cmplt!==0) begin $display("FAIL fp clear cmplt=%b",cmplt); errors=errors+1; end

  // Vector owns the slot; FP completion is stale.
  issue_vec=1; @(posedge clk); #1; issue_vec=0;
  legacy_cmplt=1; legacy_dirty=1; rvv_cmplt=1; rvv_cmplt_dp=1;
  rvv_vec_dirty=1; rvv_expt_vld=1;
  rvv_fflag=6'h11; rvv_fflag_vld=1; rvv_gpr=64'h5678; rvv_gpr_idx=6'd2; rvv_gpr_req=1; #1;
  if(cmplt!==1||fp_dirty!==0||vec_dirty!==1||expt_vld!==1||
     expt_vec!==5'd2||expt_tval!==40'h22||
     fflag_o!==6'h11||fflag_vld_o!==1||gpr_o!==64'h5678||gpr_idx_o!==6'd2||gpr_req_o!==1) begin
    $display("FAIL vec arbitration cmplt=%b fp=%b vec=%b expt=%b/%0d/%h",
             cmplt,fp_dirty,vec_dirty,expt_vld,expt_vec,expt_tval); errors=errors+1;
  end
  @(posedge clk); #1;
  legacy_cmplt=0; rvv_cmplt=0; rvv_cmplt_dp=0; rvv_expt_vld=0; legacy_no_op=1;
  if(cmplt!==0||expt_vld!==0) begin $display("FAIL vec clear"); errors=errors+1; end

  // Flush drops an uncompleted owner.
  issue_vec=1; @(posedge clk); #1; issue_vec=0; flush=1; @(posedge clk); #1;
  flush=0;
  if(no_op!==1) begin $display("FAIL flush owner"); errors=errors+1; end

  if(errors==0) $display("PASS: aq_rvv_vpu_rtu_arb legacy FP / RVV ownership");
  else $display("FAIL: aq_rvv_vpu_rtu_arb %0d errors",errors);
  $finish;
end
endmodule
