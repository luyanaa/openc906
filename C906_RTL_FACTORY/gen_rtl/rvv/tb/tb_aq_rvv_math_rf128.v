`timescale 1ns/1ps
module tb_aq_rvv_math_rf128;
localparam VLEN=256;
reg clk;
reg [3:0] rd_en, we;
reg [23:0] rd_row, wr_row;
reg [511:0] wr_data;
wire [511:0] rd_data;
wire [511:0] rd_data128;
reg [1:0] beat, bank128, bank256;
reg [4:0] reg_id;
wire [5:0] row128, row256;
integer errors, i, b, r;

aq_rvv_math_rf128 #(.VLEN(128)) rf128(
    .rvv_clk(clk), .rd_en(rd_en), .rd_row(rd_row), .rd_data(rd_data128),
    .we(we), .wr_row(wr_row), .wr_data(wr_data));
aq_rvv_math_rf128 #(.VLEN(256)) rf256(
    .rvv_clk(clk), .rd_en(rd_en), .rd_row(rd_row), .rd_data(rd_data),
    .we(we), .wr_row(wr_row), .wr_data(wr_data));
aq_rvv_math_rf_map #(.VLEN(128), .NBEATS(1)) map128(
    .is_fp(1'b0), .reg_id(reg_id), .beat(beat), .bank(bank128), .row(row128));
aq_rvv_math_rf_map #(.VLEN(256), .NBEATS(2)) map256(
    .is_fp(1'b0), .reg_id(reg_id), .beat(beat), .bank(bank256), .row(row256));

// 64-bit RF3 map for the RF0-RF4 comparison
wire [1:0] b64_128, b64_256;
wire [5:0] r64_128, r64_256;
aq_rvv_math_rf_map #(.VLEN(128), .NBEATS(2)) map64_128(
    .is_fp(1'b0), .reg_id(reg_id), .beat(beat), .bank(b64_128), .row(r64_128));
aq_rvv_math_rf_map #(.VLEN(256), .NBEATS(4)) map64_256(
    .is_fp(1'b0), .reg_id(reg_id), .beat(beat), .bank(b64_256), .row(r64_256));

function [1:0] fb64; input [4:0] r; input [1:0] bt; input is256;
  reg [1:0] b; begin b=is256?bt:{1'b0,bt[0]}; fb64=r[1:0]^r[3:2]^{1'b0,r[4]}^b; end
endfunction
function [1:0] fb128; input [4:0] r; input [1:0] bt; input is256;
  reg [1:0] b; begin b=is256?{1'b0,bt[0]}:2'b00; fb128=r[1:0]^r[3:2]^{1'b0,r[4]}^b; end
endfunction

task wr128; input [23:0] rows; input [511:0] data;
  begin
    @(negedge clk); we=4'hF; wr_row=rows; wr_data=data;
    @(posedge clk); #1; we=4'h0;
  end
endtask
task rd128; input [23:0] rows; input [511:0] exp;
  begin
    rd_en=4'hF; rd_row=rows; #1;
    if (rd_data !== exp || rd_data128 !== exp) begin
      $display("FAIL RF128 rows=%h got=%h/%h exp=%h", rows, rd_data, rd_data128, exp);
      errors=errors+1;
    end
    rd_en=4'h0;
  end
endtask

integer l, base, bb, total2, total3, c2, c3, c2_64, c3_64, vlen;

initial begin
  clk=0; rd_en=0; we=0; rd_row=0; wr_row=0; wr_data=0; errors=0; beat=0; reg_id=0;
  repeat (2) @(posedge clk);

  // map checks: VLEN128 one 128-bit beat, VLEN256 two beats
  beat=0; reg_id=0; #1;
  if (bank128!==2'd0 || row128!==6'd8 || bank256!==2'd0 || row256!==6'd8) begin
    $display("FAIL RF128 map v0 b0"); errors=errors+1;
  end
  beat=1; #1;
  if (bank128!==2'd1 || row128!==6'd9 || bank256!==2'd1 || row256!==6'd9) begin
    $display("FAIL RF128 map v0 b1"); errors=errors+1;
  end
  beat=0; reg_id=5'd4; #1;
  if (bank128!==2'd1 || row128!==6'd9 || bank256!==2'd1 || row256!==6'd10) begin
    $display("FAIL RF128 map v4 b0 b=%0d/%0d r=%0d/%0d",bank128,bank256,row128,row256); errors=errors+1;
  end
  beat=1; #1;
  if (bank128!==2'd0 || row128!==6'd10 || bank256!==2'd0 || row256!==6'd11) begin
    $display("FAIL RF128 map v4 b1 b=%0d/%0d r=%0d/%0d",bank128,bank256,row128,row256); errors=errors+1;
  end

  // banked 128-bit write/read: rows 8..11, one word per bank
  wr128({6'd11,6'd10,6'd9,6'd8},
        {128'h4444_4444_4444_4444_4444_4444_4444_4444,
         128'h3333_3333_3333_3333_3333_3333_3333_3333,
         128'h2222_2222_2222_2222_2222_2222_2222_2222,
         128'h1111_1111_1111_1111_1111_1111_1111_1111});
  rd128({6'd11,6'd10,6'd9,6'd8},
        {128'h4444_4444_4444_4444_4444_4444_4444_4444,
         128'h3333_3333_3333_3333_3333_3333_3333_3333,
         128'h2222_2222_2222_2222_2222_2222_2222_2222,
         128'h1111_1111_1111_1111_1111_1111_1111_1111});

  // FPR region: low 64 bits are the architectural FPR value
  wr128({6'd7,6'd6,6'd5,6'd4},
        {256'hDEAD_BEEF_0123_4567_89AB_CDEF_FEDC_BA98,
         256'h0000_0000_0000_0000_1122_3344_5566_7788});
  rd128({6'd7,6'd6,6'd5,6'd4},
        {256'hDEAD_BEEF_0123_4567_89AB_CDEF_FEDC_BA98,
         256'h0000_0000_0000_0000_1122_3344_5566_7788});

  // bank-conflict counts for RF3 (64-bit) and RF4 (128-bit)
  for (vlen=0; vlen<2; vlen=vlen+1) begin
    for (l=1; l<=8; l=l*2) begin
      total2=0; total3=0; c2=0; c3=0; c2_64=0; c3_64=0;
      for (base=0; base<=32-3*l; base=base+l) begin
        for (bb=0; bb<l*(vlen?4:2); bb=bb+1) begin
          reg_id=base+bb/(vlen?4:2);
          beat=bb%(vlen?4:2); #1;
          total2=total2+1; total3=total3+1;
          if (vlen) begin
            if (fb128(reg_id,beat,1)==fb128(base+l+bb/4,bb%4,1)) c2=c2+1;
            if ((fb128(reg_id,beat,1)==fb128(base+l+bb/4,bb%4,1)) ||
                (fb128(reg_id,beat,1)==fb128(base+2*l+bb/4,bb%4,1)) ||
                (fb128(base+l+bb/4,bb%4,1)==fb128(base+2*l+bb/4,bb%4,1))) c3=c3+1;
            if (fb64(reg_id,beat,1)==fb64(base+l+bb/4,bb%4,1)) c2_64=c2_64+1;
            if ((fb64(reg_id,beat,1)==fb64(base+l+bb/4,bb%4,1)) ||
                (fb64(reg_id,beat,1)==fb64(base+2*l+bb/4,bb%4,1)) ||
                (fb64(base+l+bb/4,bb%4,1)==fb64(base+2*l+bb/4,bb%4,1))) c3_64=c3_64+1;
          end else begin
            if (fb128(reg_id,beat,0)==fb128(base+l+bb/2,bb%2,0)) c2=c2+1;
            if ((fb128(reg_id,beat,0)==fb128(base+l+bb/2,bb%2,0)) ||
                (fb128(reg_id,beat,0)==fb128(base+2*l+bb/2,bb%2,0)) ||
                (fb128(base+l+bb/2,bb%2,0)==fb128(base+2*l+bb/2,bb%2,0))) c3=c3+1;
            if (fb64(reg_id,beat,0)==fb64(base+l+bb/2,bb%2,0)) c2_64=c2_64+1;
            if ((fb64(reg_id,beat,0)==fb64(base+l+bb/2,bb%2,0)) ||
                (fb64(reg_id,beat,0)==fb64(base+2*l+bb/2,bb%2,0)) ||
                (fb64(base+l+bb/2,bb%2,0)==fb64(base+2*l+bb/2,bb%2,0))) c3_64=c3_64+1;
          end
        end
      end
      $display("RF3-CONFLICT vlen=%0d LMUL=%0d vadd=%0d%% vfmacc=%0d%%",
               vlen?256:128, l, (c2_64*100)/total2, (c3_64*100)/total3);
      $display("RF4-CONFLICT vlen=%0d LMUL=%0d vadd=%0d%% vfmacc=%0d%%",
               vlen?256:128, l, (c2*100)/total2, (c3*100)/total3);
    end
  end

  // Structural RF0-RF4 proxy: architectural bits and bank/port shape.
  $display("RF PROXY (DFF/logic model, no SRAM-macro or PPA claim):");
  $display("  RF0 FPR 3R1W(2048b) + VRF 2R1W(%0db), no bank serialization", 32*VLEN);
  $display("  RF1 FPR 3R1W + VRF 1R1W banked, low-cost fallback");
  $display("  RF2 unified 3R1W, one shared read mux");
  $display("  RF3 unified 4x64b 1R1W, 64-bit words (P2u-1)");
  $display("  RF4 unified 4x128b 1R1W, 128-bit words (this model)");
  $display("  architectural storage = FPR 2048b + VRF %0db = %0db (VLEN=%0d)",
           32*VLEN, 2048+32*VLEN, VLEN);

  if (errors==0) $display("PASS: aq_rvv_math_rf128 (P2u-3)");
  else $display("FAIL: aq_rvv_math_rf128 %0d errors", errors);
  $finish;
end
always #5 clk=~clk;
endmodule
