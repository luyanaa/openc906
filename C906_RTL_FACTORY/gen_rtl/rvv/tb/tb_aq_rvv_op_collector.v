`timescale 1ns/1ps
`include "aq_rvv_op_desc.vh"
module tb_aq_rvv_op_collector;
localparam VLEN=128, NBEATS=2, ROW_W=6, TAG_W=4;
localparam DESC_W = `RVV_OP_W;
reg clk, rst_b, flush;
reg req_valid; reg [TAG_W-1:0] req_tag;
reg [DESC_W-1:0] req_desc_a, req_desc_b, req_desc_c;
reg req_scalar_en; reg [63:0] req_scalar;
wire req_ready;
reg op_ready;
wire op_valid; wire [TAG_W-1:0] op_tag;
wire [DESC_W-1:0] op_desc_a, op_desc_b, op_desc_c;
wire [63:0] op_a,op_b,op_c; wire op_scalar_en; wire [63:0] op_scalar; wire busy;
wire [3:0] rf_rd_en; wire [23:0] rf_rd_row; wire [255:0] rf_rd_data;
reg wb_valid; reg [TAG_W-1:0] wb_tag; reg [DESC_W-1:0] wb_desc; reg [63:0] wb_data;

function [DESC_W-1:0] mk_desc;
  input use_in; input fp; input [4:0] reg_id; input [1:0] beat;
  input [2:0] eew; input [2:0] emul;
  begin
    mk_desc = {use_in, eew, emul, beat, fp, reg_id};
  end
endfunction
function [DESC_W-1:0] mk_wb_desc;
  input fp; input [4:0] reg_id; input [1:0] beat;
  input [2:0] eew; input [2:0] emul;
  begin
    mk_wb_desc = `RVV_WB_DESC(fp, reg_id, beat, eew, emul);
  end
endfunction

// model RF: 4 banks x 24 rows
reg [63:0] mem [0:3][0:23];
assign rf_rd_data[0*64 +: 64] = rf_rd_en[0] ? mem[0][rf_rd_row[0*ROW_W +: ROW_W]] : 64'h0;
assign rf_rd_data[1*64 +: 64] = rf_rd_en[1] ? mem[1][rf_rd_row[1*ROW_W +: ROW_W]] : 64'h0;
assign rf_rd_data[2*64 +: 64] = rf_rd_en[2] ? mem[2][rf_rd_row[2*ROW_W +: ROW_W]] : 64'h0;
assign rf_rd_data[3*64 +: 64] = rf_rd_en[3] ? mem[3][rf_rd_row[3*ROW_W +: ROW_W]] : 64'h0;

aq_rvv_op_collector #(.VLEN(VLEN), .NBEATS(NBEATS), .ROW_W(ROW_W), .TAG_W(TAG_W)) dut(
    .rvv_clk(clk), .rst_b(rst_b), .flush(flush),
    .req_valid(req_valid), .req_tag(req_tag),
    .req_desc_a(req_desc_a), .req_desc_b(req_desc_b), .req_desc_c(req_desc_c),
    .req_scalar_en(req_scalar_en), .req_scalar(req_scalar),
    .req_ready(req_ready),
    .op_ready(op_ready), .op_valid(op_valid), .op_tag(op_tag),
    .op_desc_a(op_desc_a), .op_desc_b(op_desc_b), .op_desc_c(op_desc_c),
    .op_a(op_a), .op_b(op_b), .op_c(op_c),
    .op_scalar_en(op_scalar_en), .op_scalar(op_scalar), .busy(busy),
    .rf_rd_en(rf_rd_en), .rf_rd_row(rf_rd_row), .rf_rd_data(rf_rd_data),
    .wb_valid(wb_valid), .wb_tag(wb_tag), .wb_desc(wb_desc), .wb_data(wb_data));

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
reg [4:0] ar,br,cr; reg [1:0] ab,bb,cb; reg [2:0] afp, eew_a,eew_b,eew_c, emul_a,emul_b,emul_c;
reg [63:0] ea,eb,ec;
reg [63:0] scalar_saved;
reg [DESC_W-1:0] da,db,dc;

task issue_desc; input [3:0] tag;
  input [DESC_W-1:0] d_a,d_b,d_c;
  input sen; input [63:0] sc;
  begin
    @(negedge clk);
    req_valid=1; req_tag=tag;
    req_desc_a=d_a; req_desc_b=d_b; req_desc_c=d_c;
    req_scalar_en=sen; req_scalar=sc;
    while (!req_ready) @(negedge clk);
    @(posedge clk); #1;
    req_valid=0;
  end
endtask

task check_and_pop; input [3:0] etag;
  input [DESC_W-1:0] eda,edb,edc;
  input [63:0] exa,exb,exc;
  input esen; input [63:0] esc;
  integer cyc;
  begin
    cyc=0;
    while (!op_valid && cyc < 40) begin @(posedge clk); #1; cyc=cyc+1; end
    if (!op_valid) begin
      $display("FAIL timeout tag=%0d", etag); errors=errors+1;
    end else begin
      if (op_tag !== etag || op_desc_a !== eda || op_desc_b !== edb ||
          op_desc_c !== edc || op_a !== exa || op_b !== exb || op_c !== exc ||
          op_scalar_en !== esen || (esen && op_scalar !== esc)) begin
        $display("FAIL tag=%0d/%0d d=%h/%h,%h/%h,%h/%h a=%h/%h b=%h/%h c=%h/%h sen=%b/%b s=%h/%h",
                 op_tag,etag, op_desc_a,eda,op_desc_b,edb,op_desc_c,edc,
                 op_a,exa,op_b,exb,op_c,exc,op_scalar_en,esen,op_scalar,esc);
        errors=errors+1;
      end else n=n+1;
    end
    @(negedge clk); op_ready=1; @(posedge clk); #1; op_ready=0;
  end
endtask

initial begin
  clk=0; rst_b=0; flush=0; req_valid=0; req_tag=0;
  req_desc_a=0; req_desc_b=0; req_desc_c=0;
  req_scalar_en=0; req_scalar=0; op_ready=0;
  wb_valid=0; wb_tag=0; wb_desc=0; wb_data=0;
  errors=0; n=0; rf_read_cycles=0;
  for (b=0;b<4;b=b+1) for (r=0;r<24;r=r+1)
    mem[b][r] = 64'hA5A5_0000_0000_0000 | (b << 40) | (r << 8) | 64'h5A;
  repeat (3) @(posedge clk); rst_b=1; repeat (2) @(posedge clk);

  // same-bank, different-row request must serialize all three reads
  op_ready=0;
  da = mk_desc(1'b1, 1'b0, 5'd1, 2'd0, 3'd0, 3'd0);
  db = mk_desc(1'b1, 1'b0, 5'd4, 2'd0, 3'd0, 3'd0);
  dc = mk_desc(1'b1, 1'b0, 5'd11, 2'd0, 3'd0, 3'd0);
  rf_read_cycles=0;
  issue_desc(4'h1, da, db, dc, 0, 0);
  while (!op_valid) begin @(posedge clk); #1; end
  if (rf_read_cycles < 3) begin $display("FAIL same-bank serialization reads=%0d",rf_read_cycles); errors=errors+1; end
  ea=expect_data(0,1,0); eb=expect_data(0,4,0); ec=expect_data(0,11,0);
  if (op_desc_a!==da || op_desc_b!==db || op_desc_c!==dc ||
      op_a!==ea||op_b!==eb||op_c!==ec) begin
    $display("FAIL same-bank data/desc a=%h/%h b=%h/%h c=%h/%h",op_a,ea,op_b,eb,op_c,ec);
    errors=errors+1;
  end
  @(negedge clk); op_ready=1; @(posedge clk); #1; op_ready=0;

  // random descriptor traffic; reserved eew/emul fields carry non-zero values
  for (i=0;i<80;i=i+1) begin
    afp={$random,$random,$random};
    ar={$random}%32; br={$random}%32; cr={$random}%32;
    ab={$random}%2; bb={$random}%2; cb={$random}%2;
    eew_a={$random}; eew_b={$random}; eew_c={$random};
    emul_a={$random}; emul_b={$random}; emul_c={$random};
    da = mk_desc(1'b1, afp[0], ar, ab, eew_a, emul_a);
    db = mk_desc(1'b1, afp[1], br, bb, eew_b, emul_b);
    dc = mk_desc(1'b1, afp[2], cr, cb, eew_c, emul_c);
    ea=expect_data(afp[0],ar,ab); eb=expect_data(afp[1],br,bb); ec=expect_data(afp[2],cr,cb);
    issue_desc(i[3:0], da, db, dc, 0, 0);
    check_and_pop(i[3:0], da, db, dc, ea, eb, ec, 0, 0);
  end

  // scalar broadcast latch: value captured at acceptance, then input changes
  op_ready=0;
  da = mk_desc(1'b1, 1'b0, 5'd1, 2'd0, 3'd1, 3'd7);
  db = mk_desc(1'b1, 1'b0, 5'd2, 2'd0, 3'd2, 3'd3);
  dc = mk_desc(1'b1, 1'b0, 5'd3, 2'd0, 3'd3, 3'd5);
  @(negedge clk);
  req_valid=1; req_tag=4'hA;
  req_desc_a=da; req_desc_b=db; req_desc_c=dc;
  req_scalar_en=1; req_scalar=64'h0123_4567_89AB_CDEF;
  while (!req_ready) @(negedge clk);
  @(posedge clk); #1;
  req_valid=0; req_scalar=64'hFEDC_BA98_7654_3210;
  scalar_saved=64'h0123_4567_89AB_CDEF;
  ea=expect_data(0,1,0); eb=expect_data(0,2,0); ec=expect_data(0,3,0);
  check_and_pop(4'hA, da, db, dc, ea, eb, ec, 1, scalar_saved);

  // writeback forwarding for an operand already captured or pending: the
  // writeback descriptor's eew/emul metadata is ignored for the physical
  // match, and a different beat tag forwards normally
  op_ready=0;
  da = mk_desc(1'b1, 1'b0, 5'd7, 2'd0, 3'd0, 3'd0);
  db = mk_desc(1'b1, 1'b0, 5'd8, 2'd0, 3'd0, 3'd0);
  dc = mk_desc(1'b1, 1'b0, 5'd9, 2'd0, 3'd0, 3'd0);
  ea=expect_data(0,7,0); eb=expect_data(0,8,0); ec=expect_data(0,9,0);
  issue_desc(4'hB, da, db, dc, 0, 0);
  @(negedge clk); wb_valid=1; wb_tag=4'h5;
  wb_desc=mk_wb_desc(1'b0, 5'd7, 2'd0, 3'd4, 3'd6);
  wb_data=64'hDEAD_BEEF_0123_4567;
  while (!op_valid) @(posedge clk); #1;
  ea=64'hDEAD_BEEF_0123_4567;
  if (op_a!==ea || op_b!==expect_data(0,8,0) || op_c!==expect_data(0,9,0)) begin
    $display("FAIL forwarding a=%h/%h b=%h/%h c=%h/%h",op_a,ea,op_b,expect_data(0,8,0),op_c,expect_data(0,9,0));
    errors=errors+1;
  end else n=n+1;
  @(negedge clk); op_ready=1; wb_valid=0; @(posedge clk); #1; op_ready=0;

  // FPR/VRF independence: same number/beat but different is_fp must not match
  op_ready=0;
  da = mk_desc(1'b1, 1'b1, 5'd6, 2'd0, 3'd0, 3'd0); // f6
  db = mk_desc(1'b1, 1'b0, 5'd8, 2'd0, 3'd0, 3'd0); // v8
  dc = mk_desc(1'b0, 1'b0, 5'd9, 2'd0, 3'd0, 3'd0);
  ea=expect_data(1,6,0); eb=expect_data(0,8,0);
  issue_desc(4'h8, da, db, dc, 0, 0);
  @(negedge clk); wb_valid=1; wb_tag=4'h2;
  wb_desc=mk_wb_desc(1'b0, 5'd6, 2'd0, 3'd0, 3'd0); // VRF v6, not f6
  wb_data=64'h1111_2222_3333_4444;
  while (!op_valid) @(posedge clk); #1;
  if (op_a!==ea || op_b!==eb || op_c!==64'h0) begin
    $display("FAIL fp independence a=%h/%h b=%h/%h c=%h",op_a,ea,op_b,eb,op_c);
    errors=errors+1;
  end else n=n+1;
  @(negedge clk); op_ready=1; wb_valid=0; @(posedge clk); #1; op_ready=0;

  // own-tag writeback is the consumer's result (e.g. vd==vs2 overlap) and
  // must not forward onto its source operands; a different tag may forward
  op_ready=0;
  da = mk_desc(1'b1, 1'b0, 5'd20, 2'd1, 3'd0, 3'd0);
  db = mk_desc(1'b1, 1'b0, 5'd21, 2'd1, 3'd0, 3'd0);
  dc = mk_desc(1'b1, 1'b0, 5'd22, 2'd1, 3'd0, 3'd0);
  ea=expect_data(0,20,1); eb=expect_data(0,21,1); ec=expect_data(0,22,1);
  issue_desc(4'h3, da, db, dc, 0, 0);
  @(negedge clk); wb_valid=1; wb_tag=4'h3;
  wb_desc=mk_wb_desc(1'b0, 5'd20, 2'd1, 3'd0, 3'd0);
  wb_data=64'hBADD_BADD_BADD_BADD;
  @(posedge clk); #1; wb_valid=0;
  while (!op_valid) @(posedge clk); #1;
  if (op_a!==ea || op_b!==eb || op_c!==ec) begin
    $display("FAIL self-tag suppression a=%h/%h b=%h/%h c=%h/%h",op_a,ea,op_b,eb,op_c,ec);
    errors=errors+1;
  end else n=n+1;
  // no combinational output forwarding (2e34 contract): the operands are
  // already latched and complete, so op_valid is high.  A matching
  // writeback from a different tag must NOT change op_a in the same cycle;
  // it is captured into the operand register at the posedge and then stays
  // (writeback withdrawal does not restore the RF value).
  @(negedge clk);
  wb_valid=1; wb_tag=4'h4;
  wb_desc=mk_wb_desc(1'b0, 5'd20, 2'd1, 3'd0, 3'd0);
  wb_data=64'h0123_0123_4567_4567;
  #1;
  if (op_a!==ea) begin
    $display("FAIL combinational forwarding must not exist got=%h exp=%h",op_a,ea); errors=errors+1;
  end else n=n+1;
  @(posedge clk); #1;
  if (op_a!==64'h0123_0123_4567_4567) begin
    $display("FAIL clocked capture forwarding got=%h",op_a); errors=errors+1;
  end else n=n+1;
  @(negedge clk); wb_valid=0; #1;
  if (op_a!==64'h0123_0123_4567_4567) begin
    $display("FAIL captured forwarding must persist got=%h",op_a); errors=errors+1;
  end else n=n+1;
  @(negedge clk); op_ready=1; @(posedge clk); #1; op_ready=0;

  // double buffer: same-bank req0 held while req1 is collected
  op_ready=0;
  da = mk_desc(1'b1, 1'b0, 5'd4, 2'd0, 3'd0, 3'd0);
  db = mk_desc(1'b1, 1'b0, 5'd5, 2'd0, 3'd0, 3'd0);
  dc = mk_desc(1'b1, 1'b0, 5'd6, 2'd0, 3'd0, 3'd0);
  issue_desc(4'hC, da, db, dc, 0, 0);
  while (!op_valid) @(posedge clk); #1;
  if (op_tag !== 4'hC) begin $display("FAIL double-buffer first tag=%0d",op_tag); errors=errors+1; end
  // issue second while first remains unconsumed
  @(negedge clk);
  req_valid=1; req_tag=4'hD;
  req_desc_a=mk_desc(1'b1, 1'b0, 5'd10, 2'd0, 3'd0, 3'd0);
  req_desc_b=mk_desc(1'b1, 1'b0, 5'd11, 2'd0, 3'd0, 3'd0);
  req_desc_c=mk_desc(1'b1, 1'b0, 5'd12, 2'd0, 3'd0, 3'd0);
  while (!req_ready) @(negedge clk);
  @(posedge clk); #1; req_valid=0;
  repeat (5) @(posedge clk); #1;
  if (!op_valid || op_tag !== 4'hC) begin
    $display("FAIL double-buffer order before pop valid=%b tag=%0d",op_valid,op_tag); errors=errors+1;
  end
  @(negedge clk); op_ready=1; @(posedge clk); #1; op_ready=0;
  ea=expect_data(0,10,0); eb=expect_data(0,11,0); ec=expect_data(0,12,0);
  check_and_pop(4'hD,
                mk_desc(1'b1,1'b0,5'd10,2'd0,3'd0,3'd0),
                mk_desc(1'b1,1'b0,5'd11,2'd0,3'd0,3'd0),
                mk_desc(1'b1,1'b0,5'd12,2'd0,3'd0,3'd0),
                ea, eb, ec, 0, 0);

  //------------------------------------------------------------------
  // A source the operation does not consume must not be read; its full
  // descriptor (including reserved eew/emul) still round-trips unchanged.
  //------------------------------------------------------------------
  op_ready=0;
  da = mk_desc(1'b1, 1'b0, 5'd4, 2'd0, 3'd0, 3'd0);
  db = mk_desc(1'b0, 1'b1, 5'd5, 2'd1, 3'd5, 3'd2);
  dc = mk_desc(1'b0, 1'b0, 5'd6, 2'd1, 3'd7, 3'd6);
  ea = expect_data(0,4,0);
  rf_read_cycles=0;
  @(negedge clk);
  req_valid=1; req_tag=4'hE; req_desc_a=da; req_desc_b=db; req_desc_c=dc;
  req_scalar_en=1; req_scalar=64'hfeed_0000_0000_0001;
  while (!req_ready) @(negedge clk);
  @(posedge clk); #1; req_valid=0;
  check_and_pop(4'hE, da, db, dc, ea, 64'b0, 64'b0, 1, 64'hfeed_0000_0000_0001);
  if (rf_read_cycles != 1) begin
    $display("FAIL unused operands issued reads=%0d", rf_read_cycles); errors=errors+1;
  end else n=n+1;

  // and the same request with every bit set must still read b and c
  db = mk_desc(1'b1, 1'b0, 5'd5, 2'd0, 3'd0, 3'd0);
  dc = mk_desc(1'b1, 1'b0, 5'd6, 2'd0, 3'd0, 3'd0);
  eb = expect_data(0,5,0); ec = expect_data(0,6,0);
  @(negedge clk);
  req_valid=1; req_tag=4'hF; req_desc_a=da; req_desc_b=db; req_desc_c=dc;
  req_scalar_en=0; req_scalar=0;
  while (!req_ready) @(negedge clk);
  @(posedge clk); #1; req_valid=0;
  check_and_pop(4'hF, da, db, dc, ea, eb, ec, 0, 0);

  if (errors==0) $display("PASS: aq_rvv_op_collector (P2u-2, %0d requests)", n);
  else           $display("FAIL: aq_rvv_op_collector %0d errors", errors);
  $finish;
end
always @(posedge clk) if (|rf_rd_en) rf_read_cycles = rf_read_cycles + 1;
always #5 clk = ~clk;
endmodule
