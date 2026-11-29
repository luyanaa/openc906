`timescale 1ns/1ps
module tb_aq_rvv_trap_map;
reg exc_valid; reg [1:0] exc_code; reg [31:0] inst; reg [63:0] pc;
wire trap_valid; wire [3:0] trap_cause; wire [63:0] trap_tval, trap_epc;
integer errors;
aq_rvv_trap_map dut(.exc_valid(exc_valid),.exc_code(exc_code),.inst(inst),.pc(pc),
 .trap_valid(trap_valid),.trap_cause(trap_cause),.trap_tval(trap_tval),.trap_epc(trap_epc));
initial begin
  errors=0; exc_valid=0; exc_code=0; inst=0; pc=0;
  #1;
  if (trap_valid !== 1'b0) begin $display("FAIL no-exc valid"); errors=errors+1; end
  for (int i=0;i<3;i=i+1) begin
    exc_valid=1; exc_code=i[1:0]; inst=32'hDEAD_BEEF ^ i; pc=64'h8000_0000 + i;
    #1;
    if (trap_valid!==1'b1 || trap_cause!==4'd2 || trap_tval!=={32'b0,inst} || trap_epc!==pc) begin
      $display("FAIL exc code=%0d cause=%0d tval=%h epc=%h",i,trap_cause,trap_tval,trap_epc);
      errors=errors+1;
    end
  end
  if(errors==0) $display("PASS: aq_rvv_trap_map (P2g-3d)");
  else $display("FAIL: aq_rvv_trap_map %0d errors",errors);
  $finish;
end
endmodule
