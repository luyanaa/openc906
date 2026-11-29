`timescale 1ns/1ps
//------------------------------------------------------------------------------
// aq_rvv_mul_tile unit test (P2e-2)
//
//  - 1x32 signed/unsigned and mixed-sign 32x32
//  - 2x16 two packed 16x16 products
//  - 4x8 four packed 8x8 products
//  - carry-save consistency for every mode
//------------------------------------------------------------------------------
module tb_aq_rvv_mul_tile;

reg  [31:0] a, b;
reg  [1:0]  mode;
reg         signed_a, signed_b;
wire [63:0] product, product_sum, product_carry;

integer errors;
integer n, s;
reg [63:0] exp;
reg [31:0] a0, b0, a1, b1;
reg [15:0] ae0, be0, ae1, be1, ae2, be2, ae3, be3;
reg [31:0] q0, q1;
reg [32:0] cs_lo, cs_hi, cs0, cs1, cs2, cs3;
reg [15:0] p0, p1, p2, p3;

aq_rvv_mul_tile dut(
    .a(a), .b(b), .mode(mode),
    .signed_a(signed_a), .signed_b(signed_b),
    .product(product), .product_sum(product_sum), .product_carry(product_carry)
);

task check;
    input [255:0] nm;
    begin
        #1;
        if (product !== exp) begin
            $display("FAIL %0s: a=%h b=%h mode=%0d sa=%b sb=%b got=%h exp=%h",
                     nm, a, b, mode, signed_a, signed_b, product, exp);
            errors = errors + 1;
        end
        if (mode == 2'd0) begin
            if ((product_sum + (product_carry << 1)) !== product) begin
                $display("FAIL %0s cs: sum=%h carry=%h product=%h",
                         nm, product_sum, product_carry, product);
                errors = errors + 1;
            end
        end
        else if (mode == 2'd1) begin
            cs_lo = {1'b0, product_sum[31:0]}  + {1'b0, product_carry[31:0], 1'b0};
            cs_hi = {1'b0, product_sum[63:32]} + {1'b0, product_carry[63:32], 1'b0};
            if (cs_lo[31:0] !== product[31:0] || cs_hi[31:0] !== product[63:32]) begin
                $display("FAIL %0s cs16", nm);
                errors = errors + 1;
            end
        end
        else begin
            cs0 = {1'b0, product_sum[15:0]}  + {1'b0, product_carry[15:0], 1'b0};
            cs1 = {1'b0, product_sum[31:16]} + {1'b0, product_carry[31:16], 1'b0};
            cs2 = {1'b0, product_sum[47:32]} + {1'b0, product_carry[47:32], 1'b0};
            cs3 = {1'b0, product_sum[63:48]} + {1'b0, product_carry[63:48], 1'b0};
            if (cs0[15:0] !== product[15:0] || cs1[15:0] !== product[31:16] ||
                cs2[15:0] !== product[47:32] || cs3[15:0] !== product[63:48]) begin
                $display("FAIL %0s cs8", nm);
                errors = errors + 1;
            end
        end
    end
endtask

initial begin
    errors = 0;
    a = 0; b = 0; mode = 0; signed_a = 0; signed_b = 0;

    //--------------------------------------------------------------
    // 1x32: signed/unsigned and mixed signs
    //--------------------------------------------------------------
    for (s = 0; s < 4; s = s + 1) begin
        for (n = 0; n < 200; n = n + 1) begin
            a = {$random};
            b = {$random};
            signed_a = s[0];
            signed_b = s[1];
            mode = 2'd0;
            if (signed_a && signed_b)
                exp = $signed({{32{a[31]}}, a}) * $signed({{32{b[31]}}, b});
            else if (signed_a && !signed_b)
                exp = $signed({{32{a[31]}}, a}) * {32'b0, b};
            else if (!signed_a && signed_b)
                exp = {32'b0, a} * $signed({{32{b[31]}}, b});
            else
                exp = {32'b0, a} * {32'b0, b};
            check("1x32");
        end
    end

    //--------------------------------------------------------------
    // 2x16: four sign combinations
    //--------------------------------------------------------------
    for (s = 0; s < 4; s = s + 1) begin
        for (n = 0; n < 200; n = n + 1) begin
            a = {$random};
            b = {$random};
            signed_a = s[0];
            signed_b = s[1];
            mode = 2'd1;
            a0 = signed_a ? {{16{a[15]}}, a[15:0]} : {16'b0, a[15:0]};
            b0 = signed_b ? {{16{b[15]}}, b[15:0]} : {16'b0, b[15:0]};
            a1 = signed_a ? {{16{a[31]}}, a[31:16]} : {16'b0, a[31:16]};
            b1 = signed_b ? {{16{b[31]}}, b[31:16]} : {16'b0, b[31:16]};
            q0 = a0 * b0;
            q1 = a1 * b1;
            exp = {q1, q0};
            check("2x16");
        end
    end

    //--------------------------------------------------------------
    // 4x8: four sign combinations
    //--------------------------------------------------------------
    for (s = 0; s < 4; s = s + 1) begin
        for (n = 0; n < 200; n = n + 1) begin
            a = {$random};
            b = {$random};
            signed_a = s[0];
            signed_b = s[1];
            mode = 2'd2;
            ae0 = signed_a ? {{8{a[7]}},  a[7:0]}   : {8'b0, a[7:0]};
            be0 = signed_b ? {{8{b[7]}},  b[7:0]}   : {8'b0, b[7:0]};
            ae1 = signed_a ? {{8{a[15]}}, a[15:8]}  : {8'b0, a[15:8]};
            be1 = signed_b ? {{8{b[15]}}, b[15:8]}  : {8'b0, b[15:8]};
            ae2 = signed_a ? {{8{a[23]}}, a[23:16]} : {8'b0, a[23:16]};
            be2 = signed_b ? {{8{b[23]}}, b[23:16]} : {8'b0, b[23:16]};
            ae3 = signed_a ? {{8{a[31]}}, a[31:24]} : {8'b0, a[31:24]};
            be3 = signed_b ? {{8{b[31]}}, b[31:24]} : {8'b0, b[31:24]};
            p0 = ae0 * be0;
            p1 = ae1 * be1;
            p2 = ae2 * be2;
            p3 = ae3 * be3;
            exp = {p3, p2, p1, p0};
            check("4x8");
        end
    end

    if (errors == 0) $display("PASS: aq_rvv_mul_tile (P2e-2)");
    else             $display("FAIL: %0d checks failed", errors);
    $finish;
end

endmodule
