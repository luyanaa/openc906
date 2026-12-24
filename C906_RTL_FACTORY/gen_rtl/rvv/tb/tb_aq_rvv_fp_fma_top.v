`timescale 1ns/1ps
module tb_aq_rvv_fp_fma_top;
localparam EW32=8, FW32=23, W32=75;
localparam EW64=11, FW64=52, W64=162;
reg [31:0] a32,b32,c32;
reg [63:0] a64,b64,c64;
reg fma;
reg [2:0] rm;
wire [31:0] r32;
wire [4:0] f32;
wire [63:0] r64;
wire [4:0] f64;
integer errors;
integer vi;
`include "fma_vectors.vh"
`include "fma_rm_vectors.vh"
integer xi;
reg [63:0] dummy;
// unpack only to feed the raw product input
wire s32a,s32b,s64a,s64b;
wire [7:0] e32a,e32b; wire [22:0] f32a,f32b; wire [23:0] m32a,m32b; wire [2:0] c32a,c32b;
wire [10:0] e64a,e64b; wire [51:0] f64a,f64b; wire [52:0] m64a,m64b; wire [2:0] c64a,c64b;
wire z32a,z32b,n32a,n32b,i32a,i32b,q32a,q32b;
wire z64a,z64b,n64a,n64b,i64a,i64b,q64a,q64b;
wire [47:0] prod32;
wire [105:0] prod64;

aq_rvv_fp_unpack #(.EXP_W(8),.FRAC_W(23)) ua32(.fp(a32),.sign(s32a),.exp(e32a),.frac(f32a),.sig(m32a),.cls(c32a),.is_zero(z32a),.is_sub(),.is_norm(n32a),.is_inf(i32a),.is_nan(q32a));
aq_rvv_fp_unpack #(.EXP_W(8),.FRAC_W(23)) ub32(.fp(b32),.sign(s32b),.exp(e32b),.frac(f32b),.sig(m32b),.cls(c32b),.is_zero(z32b),.is_sub(),.is_norm(n32b),.is_inf(i32b),.is_nan(q32b));
aq_rvv_fp_unpack #(.EXP_W(11),.FRAC_W(52)) ua64(.fp(a64),.sign(s64a),.exp(e64a),.frac(f64a),.sig(m64a),.cls(c64a),.is_zero(z64a),.is_sub(),.is_norm(n64a),.is_inf(i64a),.is_nan(q64a));
aq_rvv_fp_unpack #(.EXP_W(11),.FRAC_W(52)) ub64(.fp(b64),.sign(s64b),.exp(e64b),.frac(f64b),.sig(m64b),.cls(c64b),.is_zero(z64b),.is_sub(),.is_norm(n64b),.is_inf(i64b),.is_nan(q64b));

assign prod32 = {{(48-24){1'b0}}, m32a} * {{(48-24){1'b0}}, m32b};
assign prod64 = {{(106-53){1'b0}}, m64a} * {{(106-53){1'b0}}, m64b};

aq_rvv_fp_fma_top #(.EXP_W(8), .FRAC_W(23), .W(75)) top32(
    .a_fp(a32), .b_fp(b32), .c_fp(c32), .prod(prod32), .fma(fma), .rm(rm),
    .result(r32), .fflags(f32));
aq_rvv_fp_fma_top #(.EXP_W(11), .FRAC_W(52), .W(162)) top64(
    .a_fp(a64), .b_fp(b64), .c_fp(c64), .prod(prod64), .fma(fma), .rm(rm),
    .result(r64), .fflags(f64));

task ck32; input [127:0] nm; input [31:0] er; input [4:0] ef;
begin #1; if(r32!==er||f32!==ef) begin $display("FAIL32 %0s a=%h b=%h c=%h fma=%b got=%h/%b exp=%h/%b",nm,a32,b32,c32,fma,r32,f32,er,ef); errors=errors+1; end end endtask
task ck64; input [127:0] nm; input [63:0] er; input [4:0] ef;
begin #1; if(r64!==er||f64!==ef) begin $display("FAIL64 %0s a=%h b=%h c=%h fma=%b got=%h/%b exp=%h/%b",nm,a64,b64,c64,fma,r64,f64,er,ef); errors=errors+1; end end endtask

initial begin
 errors=0; a32=0;b32=0;c32=0;a64=0;b64=0;c64=0;fma=0;rm=0;
 // FP32 exact
 a32=32'h3F800000;b32=32'h3F800000;c32=0;fma=1;rm=0; ck32("1*1+0",32'h3F800000,0);
 c32=32'h3F800000; ck32("1*1+1",32'h40000000,0);
 a32=32'h3FC00000;b32=32'h40000000;c32=32'h3F000000; ck32("1.5*2+0.5",32'h40600000,0);
 a32=32'hBF800000;b32=32'h3F800000;c32=0; ck32("-1*1+0",32'hBF800000,0);
 a32=32'h3F800000;b32=32'h3F800000;c32=32'hC0000000; ck32("1*1-2",32'hBF800000,0);
 a32=32'h40000000;b32=32'h40000000;c32=0;fma=0; ck32("2*2 mul",32'h40800000,0);
 a32=32'h0;b32=32'h3F800000;c32=32'h40400000;fma=1; ck32("0*1+3",32'h40400000,0);
 a32=32'h3F800000;b32=32'h3F800000;c32=32'h33800000; ck32("1+2^-24",32'h3F800000,5'b00001);
 c32=32'h34000000; ck32("1+2^-23",32'h3F800001,0);
 a32=32'h7F7FFFFF;b32=32'h40000000;c32=0;fma=0; ck32("max*2",32'h7F800000,5'b00101);
 a32=32'h00800000;b32=32'h3F000000;c32=0;fma=0; ck32("min*0.5",32'h00400000,5'b00000);
 a32=32'h7F800000;b32=32'h3F800000;c32=32'h3F800000;fma=1; ck32("inf*1+1",32'h7F800000,0);
 a32=32'h7F800000;b32=32'h0;c32=0;fma=1; ck32("inf*0",32'h7FC00000,5'b10000);
 a32=32'h7F800000;b32=32'h3F800000;c32=32'hFF800000;fma=1; ck32("inf-inf",32'h7FC00000,5'b10000);
 a32=32'h3F800000;b32=32'h3F800000;c32=32'h7FC00000;fma=1; ck32("nan+c",32'h7FC00000,0);
 // FP64 exact
 a64=64'h3FF0000000000000;b64=64'h3FF0000000000000;c64=0;fma=1;rm=0; ck64("64 1*1",64'h3FF0000000000000,0);
 c64=64'h3FF0000000000000; ck64("64 1*1+1",64'h4000000000000000,0);
 a64=64'h3FF8000000000000;b64=64'h4000000000000000;c64=64'h3FE0000000000000; ck64("64 1.5*2+0.5",64'h400C000000000000,0);
 a64=64'h7FEFFFFFFFFFFFFF;b64=64'h4000000000000000;c64=0;fma=0; ck64("64 max*2",64'h7FF0000000000000,5'b00101);
 a64=64'h0010000000000000;b64=64'h3FE0000000000000;c64=0;fma=0; ck64("64 min*0.5",64'h0008000000000000,0);
 a64=64'h7FF0000000000000;b64=64'h0;c64=0;fma=1; ck64("64 inf*0",64'h7FF8000000000000,5'b10000);
 a64=64'h3FF0000000000000;b64=64'h3FF0000000000000;c64=64'h7FF8000000000000;fma=1; ck64("64 nan+c",64'h7FF8000000000000,0);
 // subnormal output / input edges
 a32=32'h20000000;b32=32'h1F800000;c32=0;fma=0;fma=0; ck32("2^-63*2^-64",32'h00400000,0);
 a32=32'h1F800000;b32=32'h1F800000;c32=0;fma=0; ck32("2^-64*2^-64",32'h00200000,0);
 a32=32'h1F800000;b32=32'h1F000000;c32=0;fma=0; ck32("2^-64*2^-65",32'h00100000,0);
 a32=32'h00000001;b32=32'h3F800000;c32=0;fma=0; ck32("subnormal input",32'h00000001,0);
 a32=32'h1A000000;b32=32'h1A000000;c32=0;fma=0; ck32("inexact underflow",32'h0,5'b00011);
 // FP64 subnormal output
 a64=64'h0010000000000000;b64=64'h3FE0000000000000;c64=0;fma=0; ck64("64 2^-1022*0.5",64'h0008000000000000,0);
 a64=64'h0000000000000001;b64=64'h3FF0000000000000;c64=0;fma=0; ck64("64 sub input",64'h0000000000000001,0);
 for (vi = 0; vi < 120; vi = vi + 1) begin
   a32 = va32[vi]; b32 = vb32[vi]; c32 = vc32[vi]; fma = 1; rm = 0;
   #1;
   if (r32 !== vr32[vi] || f32 !== vf32[vi]) begin
     $display("FAIL32 rand vi=%0d a=%h b=%h c=%h got=%h/%b exp=%h/%b",vi,a32,b32,c32,r32,f32,vr32[vi],vf32[vi]);
     errors = errors + 1;
   end
   a64 = va64[vi]; b64 = vb64[vi]; c64 = vc64[vi];
   #1;
   if (r64 !== vr64[vi] || f64 !== vf64[vi]) begin
     $display("FAIL64 rand vi=%0d a=%h b=%h c=%h got=%h/%b exp=%h/%b",vi,a64,b64,c64,r64,f64,vr64[vi],vf64[vi]);
     errors = errors + 1;
   end
 end
 // ---- A4 Lane U directed vectors: zero-sign and far-path rounding ----
 // exact cancellation: +0 in RNE/RTZ/RUP/RMM, -0 in RDN
 a32=32'h3F800000;b32=32'h3F800000;c32=32'hBF800000;fma=1;
 rm=0; ck32("cancel rne +0",32'h00000000,0);
 rm=1; ck32("cancel rtz +0",32'h00000000,0);
 rm=2; ck32("cancel rdn -0",32'h80000000,0);
 rm=3; ck32("cancel rup +0",32'h00000000,0);
 rm=4; ck32("cancel rmm +0",32'h00000000,0);
 a64=64'h3FF0000000000000;b64=64'h3FF0000000000000;c64=64'hBFF0000000000000;
 rm=0; ck64("64 cancel rne +0",64'h0,0);
 rm=2; ck64("64 cancel rdn -0",64'h8000000000000000,0);
 // zero product + opposite-sign zero addend: same cancellation rule
 a32=32'h00000000;b32=32'h3F800000;c32=32'h80000000;fma=1;
 rm=0; ck32("0prod+(-0) rne +0",32'h00000000,0);
 rm=2; ck32("0prod+(-0) rdn -0",32'h80000000,0);
 // same-sign zeros keep the sign
 c32=32'h00000000; a32=32'h00000000;
 rm=0; ck32("0prod+(+0) +0",32'h00000000,0);
 a32=32'h80000000;b32=32'h3F800000;c32=32'h80000000;
 rm=0; ck32("-0prod+(-0) -0",32'h80000000,0);
 // fmul of zeros: sign = product sign regardless of rm
 a32=32'h80000000;b32=32'h3F800000;c32=32'h0;fma=0;
 rm=0; ck32("-0*1 mul",32'h80000000,0);
 rm=2; ck32("-0*1 mul rdn",32'h80000000,0);
 fma=1;
 // far-path: huge c, tiny product.  2^60 + tiny:
 // product = 1*2^-80 (tiny positive/negative)
 a32=32'h19800000;b32=32'h3F800000;c32=32'h5D000000; // 2^-35ish * 1 + 2^60
 rm=0; ck32("farpos rne",32'h5D000000,5'b00001);
 rm=1; ck32("farpos rtz",32'h5D000000,5'b00001);
 rm=2; ck32("farpos rdn",32'h5D000000,5'b00001);
 rm=3; ck32("farpos rup",32'h5D000001,5'b00001);
 rm=4; ck32("farpos rmm",32'h5D000000,5'b00001);
 a32=32'h99800000; // negative tiny product
 rm=0; ck32("farneg rne",32'h5D000000,5'b00001);
 rm=1; ck32("farneg rtz",32'h5CFFFFFF,5'b00001);
 rm=2; ck32("farneg rdn",32'h5CFFFFFF,5'b00001);
 rm=3; ck32("farneg rup",32'h5D000000,5'b00001);
 // negative dominant c, tiny positive product
 a32=32'h19800000;c32=32'hDD000000;
 rm=1; ck32("farnegD rtz",32'hDCFFFFFF,5'b00001);
 rm=2; ck32("farposD? rdn",32'hDD000000,5'b00001);
 rm=3; ck32("farposD rup",32'hDCFFFFFF,5'b00001);
 // negative dominant c, tiny negative product
 a32=32'h99800000;
 rm=2; ck32("farnegt rdn",32'hDD000001,5'b00001);
 rm=3; ck32("farnegt rup",32'hDD000000,5'b00001);
 rm=1; ck32("farnegt rtz",32'hDD000000,5'b00001);
 // far-path with dominant product, tiny c: 1*1 + 2^-80
 a32=32'h3F800000;b32=32'h3F800000;c32=32'h19800000;
 rm=0; ck32("pfarpos rne",32'h3F800000,5'b00001);
 rm=3; ck32("pfarpos rup",32'h3F800001,5'b00001);
 rm=1; ck32("pfarpos rtz",32'h3F800000,5'b00001);
 rm=2; ck32("pfarpos rdn",32'h3F800000,5'b00001);
 c32=32'h99800000;
 rm=1; ck32("pfarneg rtz",32'h3F7FFFFF,5'b00001);
 rm=2; ck32("pfarneg rdn",32'h3F7FFFFF,5'b00001);
 rm=3; ck32("pfarneg rup",32'h3F800000,5'b00001);
 rm=0; ck32("pfarneg rne",32'h3F800000,5'b00001);
 // exact tie + tiny c breaks the tie in c's direction (nearest modes):
 // product = 1 + 2^-24 exactly at tie (1.0000001 in binary halfway):
 // construct: a*b = 1+2^-24 tie -> a=1+2^-12, b=1+2^-12 gives
 // 1+2^-11+2^-24; use a=1.0+2^-23, b=1.0 -> exact, not tie.  Instead
 // direct product tie: a = 2^0(1+2^-24 impossible in fp32 inputs)...
 // use c far below: a*b exact-tie is engineered via mul of subnormal-free
 // values: skip multiplicative construction, use fp64 variant below.
 // FP64 versions of the far sweep
 a64=64'h3C00000000000000;b64=64'h3FF0000000000000;c64=64'h42F0000000000000; // 2^-63*1 + 2^60.. (2^-63 tiny vs 2^60)
 rm=0; ck64("64 farpos rne",64'h42F0000000000000,5'b00001);
 rm=3; ck64("64 farpos rup",64'h42F0000000000001,5'b00001);
 rm=1; ck64("64 farpos rtz",64'h42F0000000000000,5'b00001);
 a64=64'hBC00000000000000;
 rm=1; ck64("64 farneg rtz",64'h42EFFFFFFFFFFFFF,5'b00001);
 rm=2; ck64("64 farneg rdn",64'h42EFFFFFFFFFFFFF,5'b00001);
 rm=3; ck64("64 farneg rup",64'h42F0000000000000,5'b00001);

 // rounding-mode sweep random vectors (RNE/RTZ/RDN/RUP x fp32/fp64)
 for (xi = 0; xi < 600; xi = xi + 1) begin
   a32 = xa32[xi]; b32 = xb32[xi]; c32 = xc32[xi]; rm = xm32[xi]; fma = xf32op[xi];
   #1;
   if (r32 !== xr32[xi] || f32 !== xfl32[xi]) begin
     $display("FAIL32rm xi=%0d rm=%0d fma=%b a=%h b=%h c=%h got=%h/%b exp=%h/%b",xi,rm,fma,a32,b32,c32,r32,f32,xr32[xi],xfl32[xi]);
     errors = errors + 1;
   end
   a64 = xa64[xi]; b64 = xb64[xi]; c64 = xc64[xi]; fma = xf64op[xi];
   #1;
   if (r64 !== xr64[xi] || f64 !== xfl64[xi]) begin
     $display("FAIL64rm xi=%0d rm=%0d fma=%b a=%h b=%h c=%h got=%h/%b exp=%h/%b",xi,rm,fma,a64,b64,c64,r64,f64,xr64[xi],xfl64[xi]);
     errors = errors + 1;
   end
 end
 if(errors==0)$display("PASS: aq_rvv_fp_fma_top / gradual (P2v-3b-2b-3)");
 else $display("FAIL: %0d checks failed",errors);
 $finish;
end
endmodule
