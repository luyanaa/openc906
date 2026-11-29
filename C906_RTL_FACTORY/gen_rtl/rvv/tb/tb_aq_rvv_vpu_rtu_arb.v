`timescale 1ns/1ps
module tb_aq_rvv_vpu_rtu_arb;
reg cpurst_b, clk, flush, issue_fp, issue_vec;
reg legacy_cmplt, legacy_cmplt_dp, legacy_dirty, legacy_vec_dirty;
reg rvv_cmplt, rvv_cmplt_dp, rvv_dirty, rvv_vec_dirty, rvv_expt_vld, rvv_no_op;
reg [4:0] rvv_expt_vec; reg [39:0] rvv_expt_tval;
wire cmplt, cmplt_dp, expt_vld, fp_dirty, vec_dirty, no_op;
wire [4:0] expt_vec; wire [39:0] expt_tval;
integer errors;

aq_rvv_vpu_rtu_arb dut(
 .cpurst_b(cpurst_b), .rvv_clk(clk), .flush(flush),
 .issue_fp(issue_fp), .issue_vec(issue_vec),
 .legacy_fp_cmplt(legacy_cmplt), .legacy_fp_cmplt_dp(legacy_cmplt_dp),
 .legacy_fp_dirty(legacy_dirty), .legacy_fp_vec_dirty(legacy_vec_dirty),
 .rvv_cmplt(rvv_cmplt), .rvv_cmplt_dp(rvv_cmplt_dp),
 .rvv_fp_dirty(rvv_dirty), .rvv_vec_dirty(rvv_vec_dirty),
 .rvv_expt_vld(rvv_expt_vld), .rvv_expt_vec(rvv_expt_vec), .rvv_expt_tval(rvv_expt_tval),
 .rvv_no_op(rvv_no_op),
 .vpu_rtu_ex1_cmplt(cmplt), .vpu_rtu_ex1_cmplt_dp(cmplt_dp),
 .vpu_rtu_ex1_expt_vld(expt_vld), .vpu_rtu_ex1_expt_vec(expt_vec),
 .vpu_rtu_ex1_expt_tval(expt_tval),
 .vpu_rtu_ex1_fp_dirty(fp_dirty), .vpu_rtu_ex1_vec_dirty(vec_dirty),
 .vpu_rtu_no_op(no_op));

always #5 clk = ~clk;

task defaults;
  begin
    flush=0; issue_fp=0; issue_vec=0;
    legacy_cmplt=0; legacy_cmplt_dp=0; legacy_dirty=0; legacy_vec_dirty=0;
    rvv_cmplt=0; rvv_cmplt_dp=0; rvv_dirty=0; rvv_vec_dirty=0;
    rvv_expt_vld=0; rvv_expt_vec=5'd2; rvv_expt_tval=40'h22; rvv_no_op=1;
  end
endtask

initial begin
  errors=0; clk=0; cpurst_b=0; defaults(); #1; cpurst_b=1; #1;
  if(cmplt!==0||expt_vld!==0||no_op!==1) begin $display("FAIL idle"); errors=errors+1; end

  // FP owns the slot; a stale vector completion must not leak.
  issue_fp=1; @(posedge clk); #1; issue_fp=0;
  if(no_op!==0) begin $display("FAIL fp pending no_op"); errors=errors+1; end
  legacy_cmplt=1; legacy_cmplt_dp=1; legacy_dirty=1; legacy_vec_dirty=0;
  rvv_cmplt=1; rvv_cmplt_dp=1; rvv_vec_dirty=1; #1;
  if(cmplt!==1||cmplt_dp!==1||fp_dirty!==1||vec_dirty!==0||expt_vld!==0) begin
    $display("FAIL fp arbitration cmplt=%b dp=%b fp=%b vec=%b expt=%b",
             cmplt,cmplt_dp,fp_dirty,vec_dirty,expt_vld); errors=errors+1;
  end
  @(posedge clk); #1;
  legacy_cmplt=0; legacy_cmplt_dp=0; rvv_cmplt=0; rvv_cmplt_dp=0;
  if(cmplt!==0||no_op!==1) begin $display("FAIL fp clear"); errors=errors+1; end

  // Vector owns the slot; FP completion is stale.
  issue_vec=1; @(posedge clk); #1; issue_vec=0;
  legacy_cmplt=1; legacy_dirty=1; rvv_cmplt=1; rvv_cmplt_dp=1;
  rvv_vec_dirty=1; rvv_expt_vld=1; #1;
  if(cmplt!==1||fp_dirty!==0||vec_dirty!==1||expt_vld!==1||
     expt_vec!==5'd2||expt_tval!==40'h22) begin
    $display("FAIL vec arbitration cmplt=%b fp=%b vec=%b expt=%b/%0d/%h",
             cmplt,fp_dirty,vec_dirty,expt_vld,expt_vec,expt_tval); errors=errors+1;
  end
  @(posedge clk); #1;
  legacy_cmplt=0; rvv_cmplt=0; rvv_cmplt_dp=0; rvv_expt_vld=0;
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
