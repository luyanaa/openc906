`timescale 1ns/1ps
//------------------------------------------------------------------------------
// aq_rvv_mul_tile unit test (P2e-1, 1x32 mode)
//
//  - signed and unsigned 32x32 products
//  - carry-save consistency: product_sum + (product_carry<<1) == product
//  - 10000 random + directed edge cases
//------------------------------------------------------------------------------
module tb_aq_rvv_mul_tile;

reg  [31:0] a, b;
reg         signed_mode;
wire [63:0] product, product_sum, product_carry;
integer errors;
integer i;
reg [63:0] a64s, b64s, exp_s, exp_u;

aq_rvv_mul_tile dut(
    .a(a), .b(b), .signed_mode(signed_mode),
    .product(product), .product_sum(product_sum), .product_carry(product_carry)
);

task check;
    input [255:0] nm;
    input [63:0]  exp;
    begin
        #1;
        if (product !== exp) begin
            $display("FAIL %0s: a=%h b=%h s=%b product=%h exp=%h",
                     nm, a, b, signed_mode, product, exp);
            errors = errors + 1;
        end
        if ((product_sum + (product_carry << 1)) !== product) begin
            $display("FAIL %0s carry-save: sum=%h carry=%h product=%h",
                     nm, product_sum, product_carry, product);
            errors = errors + 1;
        end
    end
endtask

initial begin
    errors = 0;
    a = 0; b = 0; signed_mode = 0;

    // directed unsigned
    a = 32'hFFFFFFFF; b = 32'hFFFFFFFF; signed_mode = 0;
    check("u -1*-1", 64'hFFFFFFFE00000001);
    a = 32'h80000000; b = 32'h80000000; signed_mode = 0;
    check("u 2^31*2^31", 64'h4000000000000000);
    a = 32'h0; b = 32'hFFFFFFFF; signed_mode = 0;
    check("u 0", 64'h0);

    // directed signed
    a = 32'hFFFFFFFF; b = 32'hFFFFFFFF; signed_mode = 1;
    check("s -1*-1", 64'h1);
    a = 32'h80000000; b = 32'h80000000; signed_mode = 1;
    check("s min*min", 64'h4000000000000000);
    a = 32'h7FFFFFFF; b = 32'h7FFFFFFF; signed_mode = 1;
    check("s max*max", 64'h3FFFFFFF00000001);

    // random
    for (i = 0; i < 10000; i = i + 1) begin
        a = {$random};
        b = {$random};
        a64s = {{32{a[31]}}, a};
        b64s = {{32{b[31]}}, b};
        exp_s = a64s * b64s;
        exp_u = {32'b0,a} * {32'b0,b};
        signed_mode = i[0];
        check(i[0] ? "rand signed" : "rand unsigned", i[0] ? exp_s : exp_u);
    end

    if (errors == 0) $display("PASS: aq_rvv_mul_tile (1x32 Booth/CSA)");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end

endmodule
