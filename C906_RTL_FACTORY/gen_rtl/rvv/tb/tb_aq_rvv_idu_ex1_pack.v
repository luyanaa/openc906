`timescale 1ns/1ps
module tb_aq_rvv_idu_ex1_pack;
reg [179:0] payload; reg [31:0] raw_inst; reg [39:0] pc_pred; wire [31:0] inst; wire [63:0] pc; wire [63:0] rs1_data; wire rs1_is_x0;
integer errors;
aq_rvv_idu_ex1_pack dut(.payload(payload),.raw_inst(raw_inst),.pc_pred(pc_pred),.inst(inst),.pc(pc),
  .rs1_data(rs1_data),.rs1_is_x0(rs1_is_x0));
task chk; input [5:0] f6; input v; input [4:0] s2,s1,d; input [2:0] form; input [39:0] p;
  begin
    payload=0; payload[179:160] = {form,f6,v,5'b0,5'b0};
    payload[133:129]=d; payload[112:108]=s2; payload[99:95]=s1;
    payload[63:0]=64'hA5A5_0123_4567_89AB;
    raw_inst = 32'hDEAD_BEEF;
    pc_pred=p; #1;
    if (inst !== raw_inst || pc !== {24'b0,p} ||
        rs1_data !== 64'hA5A5_0123_4567_89AB || rs1_is_x0 !== (s1 == 5'd0)) begin
      $display("FAIL pack inst=%h exp=%h pc=%h rs1=%h/%h x0=%b/%b",
               inst,raw_inst,pc,
               rs1_data,64'hA5A5_0123_4567_89AB,rs1_is_x0,(s1 == 5'd0));
      errors=errors+1;
    end
  end
endtask
initial begin
  errors=0; payload=0;pc_pred=0;
  chk(6'h00,1'b1,5'd8,5'd12,5'd4,3'b000,40'h8000_0000);
  chk(6'h25,1'b0,5'd2,5'd3,5'd1,3'b000,40'h8000_1000);
  chk(6'h18,1'b1,5'd5,5'd6,5'd7,3'b000,40'h8000_2000);
  if(errors==0) $display("PASS: aq_rvv_idu_ex1_pack (P2g-3d-2b-3c)");
  else $display("FAIL: aq_rvv_idu_ex1_pack %0d errors",errors);
  $finish;
end
endmodule
