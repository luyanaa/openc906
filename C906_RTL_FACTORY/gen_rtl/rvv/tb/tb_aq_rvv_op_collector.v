`timescale 1ns/1ps
module tb_aq_rvv_op_collector;
localparam VLEN=128, NBEATS=2, ROW_W=6, TAG_W=4;
reg clk, rst_b, flush;
reg req_valid; reg [TAG_W-1:0] req_tag; reg [2:0] req_fp; reg [14:0] req_reg; reg [5:0] req_beat;
reg req_scalar_en; reg [63:0] req_scalar; reg [2:0] req_use;
wire req_ready;
reg op_ready;
wire op_valid; wire [TAG_W-1:0] op_tag; wire [2:0] op_fp;
wire [63:0] op_a,op_b,op_c; wire op_scalar_en; wire [63:0] op_scalar; wire busy;
wire [3:0] rf_rd_en; wire [23:0] rf_rd_row; wire [255:0] rf_rd_data;
reg wb_valid, wb_is_fp; reg [4:0] wb_reg; reg [1:0] wb_beat; reg [63:0] wb_data;

// model RF: 4 banks x 24 rows
reg [63:0] mem [0:3][0:23];
assign rf_rd_data[0*64 +: 64] = rf_rd_en[0] ? mem[0][rf_rd_row[0*ROW_W +: ROW_W]] : 64'h0;
assign rf_rd_data[1*64 +: 64] = rf_rd_en[1] ? mem[1][rf_rd_row[1*ROW_W +: ROW_W]] : 64'h0;
assign rf_rd_data[2*64 +: 64] = rf_rd_en[2] ? mem[2][rf_rd_row[2*ROW_W +: ROW_W]] : 64'h0;
assign rf_rd_data[3*64 +: 64] = rf_rd_en[3] ? mem[3][rf_rd_row[3*ROW_W +: ROW_W]] : 64'h0;

aq_rvv_op_collector #(.VLEN(VLEN), .NBEATS(NBEATS), .ROW_W(ROW_W), .TAG_W(TAG_W)) dut(
    .rvv_clk(clk), .rst_b(rst_b), .flush(flush),
    .req_valid(req_valid), .req_tag(req_tag), .req_fp(req_fp), .req_reg(req_reg), .req_beat(req_beat),
    .req_scalar_en(req_scalar_en), .req_scalar(req_scalar), .req_use(req_use),
    .req_ready(req_ready),
    .op_ready(op_ready), .op_valid(op_valid), .op_tag(op_tag), .op_fp(op_fp),
    .op_a(op_a), .op_b(op_b), .op_c(op_c), .op_scalar_en(op_scalar_en), .op_scalar(op_scalar), .busy(busy),
    .rf_rd_en(rf_rd_en), .rf_rd_row(rf_rd_row), .rf_rd_data(rf_rd_data),
    .wb_valid(wb_valid), .wb_is_fp(wb_is_fp), .wb_reg(wb_reg), .wb_beat(wb_beat), .wb_data(wb_data));

function [1:0] fbank; input is_fp; input [4:0] r; input [1:0] bt;
  begin fbank = is_fp ? r[1:0] : (r[1:0] ^ r[3:2] ^ {1'b0,r[4]} ^ {1'b0,bt[0]}); end
endfunction
function [5:0] frow; input is_fp; input [4:0] r; input [1:0] bt;
  begin frow = is_fp ? {1'b0,r[4:2]} : (8 + r[4:2]*NBEATS + bt); end
endfunction
function [63:0] expect_data; input is_fp; input [4:0] r; input [1:0] bt;
  begin expect_data = mem[fbank(is_fp,r,bt)][frow(is_fp,r,bt)]; end
endfunction

integer errors, n, i, b, r, reads;
integer rf_read_cycles;
reg [4:0] ar,br,cr; reg [1:0] ab,bb,cb; reg [2:0] afp;
reg [63:0] ea,eb,ec;
reg [63:0] scalar_saved;

task issue; input [3:0] tag; input [2:0] fp; input [14:0] rg; input [5:0] bt;
            input sen; input [63:0] sc;
  begin
    @(negedge clk);
    req_valid=1; req_tag=tag; req_fp=fp; req_reg=rg; req_beat=bt; req_scalar_en=sen; req_scalar=sc;
    req_use=3'b111;
    while (!req_ready) @(negedge clk);
    @(posedge clk); #1;
    req_valid=0;
  end
endtask

task check_and_pop; input [3:0] etag; input [2:0] efp; input [63:0] exa,exb,exc;
                    input esen; input [63:0] esc;
  integer cyc;
  begin
    cyc=0;
    while (!op_valid && cyc < 40) begin @(posedge clk); #1; cyc=cyc+1; end
    if (!op_valid) begin
      $display("FAIL timeout tag=%0d", etag); errors=errors+1;
    end else begin
      if (op_tag !== etag || op_fp !== efp || op_a !== exa || op_b !== exb || op_c !== exc ||
          op_scalar_en !== esen || (esen && op_scalar !== esc)) begin
        $display("FAIL tag=%0d fp=%b a=%h/%h b=%h/%h c=%h/%h sen=%b s=%h/%h", etag,op_fp,
                 op_a,exa,op_b,exb,op_c,exc,op_scalar_en,op_scalar,esc);
        errors=errors+1;
      end else n=n+1;
    end
    @(negedge clk); op_ready=1; @(posedge clk); #1; op_ready=0;
  end
endtask

initial begin
  clk=0; rst_b=0; flush=0; req_valid=0; req_tag=0; req_fp=0; req_reg=0; req_beat=0;
  req_scalar_en=0; req_scalar=0; req_use=3'b111; op_ready=0;
  wb_valid=0; wb_is_fp=0; wb_reg=0; wb_beat=0; wb_data=0;
  errors=0; n=0;
  for (b=0;b<4;b=b+1) for (r=0;r<24;r=r+1)
    mem[b][r] = 64'hA5A5_0000_0000_0000 | (b << 40) | (r << 8) | 64'h5A;
  repeat (3) @(posedge clk); rst_b=1; repeat (2) @(posedge clk);

  // same-bank, different-row request must serialize all three reads
  op_ready=0;
  req_fp=3'b000; req_reg={5'd11,5'd4,5'd1}; req_beat={2'd0,2'd0,2'd0};
  req_tag=4'h1; req_scalar_en=0; req_scalar=0;
  @(negedge clk); req_valid=1;
  while (!req_ready) @(negedge clk);
  @(posedge clk); #1; req_valid=0;
  rf_read_cycles=0;
  while (!op_valid) begin @(posedge clk); #1; end
  if (rf_read_cycles < 3) begin $display("FAIL same-bank serialization reads=%0d",rf_read_cycles); errors=errors+1; end
  ea=expect_data(0,1,0); eb=expect_data(0,4,0); ec=expect_data(0,11,0);
  if (op_a!==ea||op_b!==eb||op_c!==ec) begin
    $display("FAIL same-bank data a=%h/%h b=%h/%h c=%h/%h",op_a,ea,op_b,eb,op_c,ec); errors=errors+1;
  end
  @(negedge clk); op_ready=1; @(posedge clk); #1; op_ready=0;

  // random descriptor traffic
  for (i=0;i<80;i=i+1) begin
    afp={$random,$random,$random};
    ar={$random}%32; br={$random}%32; cr={$random}%32;
    ab={$random}%2; bb={$random}%2; cb={$random}%2;
    ea=expect_data(afp[0],ar,ab); eb=expect_data(afp[1],br,bb); ec=expect_data(afp[2],cr,cb);
    issue(i[3:0], afp, {cr,br,ar}, {cb,bb,ab}, 0, 0);
    check_and_pop(i[3:0], afp, ea, eb, ec, 0, 0);
  end

  // scalar broadcast latch: value captured at acceptance, then input changes
  op_ready=0;
  afp=3'b000; ar=5'd1; br=5'd2; cr=5'd3; ab=0; bb=0; cb=0;
  @(negedge clk);
  req_valid=1; req_tag=4'hA; req_fp=afp; req_reg={cr,br,ar}; req_beat={cb,bb,ab};
  req_scalar_en=1; req_scalar=64'h0123_4567_89AB_CDEF;
  while (!req_ready) @(negedge clk);
  @(posedge clk); #1;
  req_valid=0; req_scalar=64'hFEDC_BA98_7654_3210;
  scalar_saved=64'h0123_4567_89AB_CDEF;
  ea=expect_data(0,1,0); eb=expect_data(0,2,0); ec=expect_data(0,3,0);
  check_and_pop(4'hA, afp, ea, eb, ec, 1, scalar_saved);

  // writeback forwarding for an operand already captured or pending
  op_ready=0;
  afp=3'b000; ar=5'd7; br=5'd8; cr=5'd9; ab=0; bb=0; cb=0;
  ea=expect_data(0,7,0); eb=expect_data(0,8,0); ec=expect_data(0,9,0);
  @(negedge clk);
  req_valid=1; req_tag=4'hB; req_fp=afp; req_reg={cr,br,ar}; req_beat={cb,bb,ab};
  req_scalar_en=0; req_scalar=0;
  while (!req_ready) @(negedge clk);
  @(posedge clk); #1; req_valid=0;
  @(negedge clk); wb_valid=1; wb_is_fp=0; wb_reg=5'd7; wb_beat=0; wb_data=64'hDEAD_BEEF_0123_4567;
  while (!op_valid) @(posedge clk); #1;
  ea=64'hDEAD_BEEF_0123_4567;
  if (op_a!==ea || op_b!==eb || op_c!==ec) begin
    $display("FAIL forwarding a=%h/%h b=%h/%h c=%h/%h",op_a,ea,op_b,eb,op_c,ec); errors=errors+1;
  end else n=n+1;
  @(negedge clk); op_ready=1; wb_valid=0; @(posedge clk); #1; op_ready=0;

  // double buffer: same-bank req0 held while req1 is collected
  op_ready=0;
  @(negedge clk);
  req_valid=1; req_tag=4'hC; req_fp=3'b000; req_reg={5'd6,5'd5,5'd4}; req_beat=0;
  req_scalar_en=0; req_scalar=0;
  while (!req_ready) @(negedge clk);
  @(posedge clk); #1; req_valid=0;
  while (!op_valid) @(posedge clk); #1;
  if (op_tag !== 4'hC) begin $display("FAIL double-buffer first tag=%0d",op_tag); errors=errors+1; end
  // issue second while first remains unconsumed
  @(negedge clk);
  req_valid=1; req_tag=4'hD; req_fp=3'b000; req_reg={5'd12,5'd11,5'd10}; req_beat=0;
  while (!req_ready) @(negedge clk);
  @(posedge clk); #1; req_valid=0;
  repeat (5) @(posedge clk); #1;
  if (!op_valid || op_tag !== 4'hC) begin
    $display("FAIL double-buffer order before pop valid=%b tag=%0d",op_valid,op_tag); errors=errors+1;
  end
  @(negedge clk); op_ready=1; @(posedge clk); #1; op_ready=0;
  if (op_tag === 4'hD) begin
    // second may already be visible; validate on the next wait below
  end
  ea=expect_data(0,10,0); eb=expect_data(0,11,0); ec=expect_data(0,12,0);
  check_and_pop(4'hD, 3'b000, ea, eb, ec, 0, 0);

  //------------------------------------------------------------------
  // A source the operation does not consume must not be read
  //
  // The old vd is the merge value for every element the beat does not write,
  // so the engine only clears its use bit when the beat writes all eight; the
  // vs1 bit is clear for the .vx/.vi forms, whose second operand arrives as a
  // scalar broadcast.  What a clear bit has to mean at this boundary is that
  // the operand is already complete on entry, reads as zero, and costs no RF
  // read -- if it ever waited for a read, a .vx instruction would stall on a
  // register that the assembler is allowed to set to anything.
  //------------------------------------------------------------------
  ea = expect_data(0,4,0);
  @(negedge clk);
  req_valid=1; req_tag=4'hE; req_fp=3'b000; req_reg={5'd6,5'd5,5'd4}; req_beat=0;
  req_scalar_en=1; req_scalar=64'hfeed_0000_0000_0001; req_use=3'b001;
  while (!req_ready) @(negedge clk);
  @(posedge clk); #1; req_valid=0;
  check_and_pop(4'hE, 3'b000, ea, 64'b0, 64'b0, 1, 64'hfeed_0000_0000_0001);

  // and the same request with every bit set must still read b and c
  eb = expect_data(0,5,0); ec = expect_data(0,6,0);
  @(negedge clk);
  req_valid=1; req_tag=4'hF; req_fp=3'b000; req_reg={5'd6,5'd5,5'd4}; req_beat=0;
  req_scalar_en=0; req_scalar=0; req_use=3'b111;
  while (!req_ready) @(negedge clk);
  @(posedge clk); #1; req_valid=0;
  check_and_pop(4'hF, 3'b000, ea, eb, ec, 0, 0);

  if (errors==0) $display("PASS: aq_rvv_op_collector (P2u-2, %0d requests)", n);
  else           $display("FAIL: aq_rvv_op_collector %0d errors", errors);
  $finish;
end
always @(posedge clk) if (|rf_rd_en) rf_read_cycles = rf_read_cycles + 1;
always #5 clk = ~clk;
endmodule
