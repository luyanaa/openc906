`timescale 1ns/1ps
module tb_aq_rvv_vpu_rtu_bridge;
reg inst_done,trap_valid,busy,vec_dirty,fp_dirty,fflag_vld,gpr_wb_req,no_op;
reg [4:0] fflag,gpr_wb_index; reg [63:0] gpr_wb_data;
wire ex1_cmplt,ex1_cmplt_dp,ex1_fp_dirty,ex1_vec_dirty,fflag_vld_o,gpr_wb_req_o,no_op_o;
wire [4:0] fflag_o,gpr_wb_index_o; wire [63:0] gpr_wb_data_o;
integer errors;
aq_rvv_vpu_rtu_bridge dut(
 .inst_done(inst_done),.trap_valid(trap_valid),.busy(busy),.vec_dirty(vec_dirty),.fp_dirty(fp_dirty),
 .fflag_vld(fflag_vld),.fflag(fflag),.gpr_wb_req(gpr_wb_req),.gpr_wb_index(gpr_wb_index),.gpr_wb_data(gpr_wb_data),.no_op(no_op),
 .vpu_rtu_ex1_cmplt(ex1_cmplt),.vpu_rtu_ex1_cmplt_dp(ex1_cmplt_dp),
 .vpu_rtu_ex1_fp_dirty(ex1_fp_dirty),.vpu_rtu_ex1_vec_dirty(ex1_vec_dirty),
 .vpu_rtu_fflag_vld(fflag_vld_o),.vpu_rtu_fflag(fflag_o),
 .vpu_rtu_gpr_wb_req(gpr_wb_req_o),.vpu_rtu_gpr_wb_index(gpr_wb_index_o),.vpu_rtu_gpr_wb_data(gpr_wb_data_o),
 .vpu_rtu_no_op(no_op_o));
initial begin
  errors=0; inst_done=0; trap_valid=0; busy=0; vec_dirty=0; fp_dirty=0; fflag_vld=0;
  gpr_wb_req=0; no_op=0; fflag=0; gpr_wb_index=0; gpr_wb_data=0; #1;
  if(ex1_cmplt!==0||no_op_o!==0) begin $display("FAIL idle"); errors=errors+1; end
  inst_done=1; vec_dirty=1; fp_dirty=1; fflag_vld=1; fflag=5'h12; gpr_wb_req=1; gpr_wb_index=5'd7; gpr_wb_data=64'hDEAD_BEEF; no_op=1; #1;
  if(ex1_cmplt!==1||ex1_vec_dirty!==1||ex1_fp_dirty!==1||fflag_vld_o!==1||fflag_o!==5'h12||
     gpr_wb_req_o!==1||gpr_wb_index_o!==5'd7||gpr_wb_data_o!==64'hDEAD_BEEF||no_op_o!==1) begin
    $display("FAIL active bridge"); errors=errors+1;
  end
  if(errors==0) $display("PASS: aq_rvv_vpu_rtu_bridge (P2g-3d-2b-3c-b-2a)");
  else $display("FAIL: aq_rvv_vpu_rtu_bridge %0d errors",errors);
  $finish;
end
endmodule
