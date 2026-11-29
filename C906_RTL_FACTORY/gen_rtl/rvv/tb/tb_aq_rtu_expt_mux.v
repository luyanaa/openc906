`timescale 1ns/1ps
module tb_aq_rtu_expt_mux;
reg cp0_cmplt,cp0_vld,lsu_cmplt,lsu_vld,vpu_cmplt,vpu_vld;
reg [4:0] cp0_vec,lsu_vec,vpu_vec;
reg [39:0] cp0_tval,lsu_tval,vpu_tval;
wire expt; wire [4:0] vec; wire [39:0] tval;
integer errors;

aq_rtu_expt_mux dut(
 .cp0_rtu_ex1_cmplt_dp(cp0_cmplt),.cp0_rtu_ex1_expt_tval(cp0_tval),
 .cp0_rtu_ex1_expt_vec(cp0_vec),.cp0_rtu_ex1_expt_vld(cp0_vld),
 .dp_ex1_expt_vec(vec),.dp_ex1_inst_expt(expt),.dp_ex1_tval(tval),
 .lsu_rtu_ex1_cmplt_dp(lsu_cmplt),.lsu_rtu_ex1_expt_tval(lsu_tval),
 .lsu_rtu_ex1_expt_vec(lsu_vec),.lsu_rtu_ex1_expt_vld(lsu_vld),
 .vpu_rtu_ex1_cmplt_dp(vpu_cmplt),.vpu_rtu_ex1_expt_tval(vpu_tval),
 .vpu_rtu_ex1_expt_vec(vpu_vec),.vpu_rtu_ex1_expt_vld(vpu_vld));

task defaults;
  begin
    cp0_cmplt=0; cp0_vld=0; cp0_vec=5'd0; cp0_tval=40'd0;
    lsu_cmplt=0; lsu_vld=0; lsu_vec=5'd5; lsu_tval=40'h11;
    vpu_cmplt=0; vpu_vld=0; vpu_vec=5'd2; vpu_tval=40'h22;
  end
endtask

initial begin
  errors=0; defaults(); #1;
  if(expt!==0) begin $display("FAIL idle"); errors=errors+1; end

  lsu_cmplt=1; lsu_vld=1; #1;
  if(expt!==1||vec!==5'd5||tval!==40'h11) begin
    $display("FAIL lsu: expt=%b vec=%0d tval=%h",expt,vec,tval); errors=errors+1;
  end

  // The vector trap is only valid on its own completion source.
  lsu_cmplt=0; lsu_vld=0; vpu_cmplt=1; vpu_vld=1; #1;
  if(expt!==1||vec!==5'd2||tval!==40'h22) begin
    $display("FAIL vpu: expt=%b vec=%0d tval=%h",expt,vec,tval); errors=errors+1;
  end
  vpu_cmplt=0; #1;
  if(expt!==0) begin $display("FAIL vpu no cmplt leaked"); errors=errors+1; end

  // CP0 still has priority over a simultaneous VPU trap.
  cp0_cmplt=1; cp0_vld=1; cp0_vec=5'd9; cp0_tval=40'h33;
  vpu_cmplt=1; vpu_vld=1; #1;
  if(expt!==1||vec!==5'd9||tval!==40'h33) begin
    $display("FAIL cp0 priority: expt=%b vec=%0d tval=%h",expt,vec,tval); errors=errors+1;
  end

  if(errors==0) $display("PASS: aq_rtu_expt_mux CP0/VPU/LSU precise selection");
  else $display("FAIL: aq_rtu_expt_mux %0d errors",errors);
  $finish;
end
endmodule
