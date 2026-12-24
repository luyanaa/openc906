`timescale 1ns/1ps
module tb_aq_rvv_fp_special;
reg [2:0] ca,cb,cc;
reg sa,sb,sc,uc;
reg [2:0] rm;
reg sna,snb,snc;
wire [2:0] rc;
wire rs,inv;
integer errors;
localparam Z=0, SUB=1, NORM=2, INF=3, NAN=4;
aq_rvv_fp_special dut(.a_cls(ca),.b_cls(cb),.c_cls(cc),.a_sign(sa),.b_sign(sb),.c_sign(sc),.a_snan(sna),.b_snan(snb),.c_snan(snc),.rm(rm),.use_addend(uc),.res_cls(rc),.res_sign(rs),.invalid(inv));
task ck; input [127:0] nm; input [2:0] ec; input es; input ei; begin #1; if(rc!==ec||rs!==es||inv!==ei) begin $display("FAIL %0s cls=%0d/%0d sign=%b/%b inv=%b/%b",nm,rc,ec,rs,es,inv,ei); errors=errors+1; end end endtask
initial begin
 errors=0; ca=0;cb=0;cc=0;sa=0;sb=0;sc=0;uc=0;rm=0;sna=0;snb=0;snc=0;
 ca=NAN;cb=NORM;cc=Z; uc=1; ck("nan product", NAN,0,0);
 ca=Z;cb=INF;cc=Z; uc=1; ck("0*inf", NAN,0,1);
 ca=INF;cb=NORM;cc=INF; sa=0;sb=0;sc=1; uc=1; ck("inf - inf", NAN,0,1);
 ca=INF;cb=NORM;cc=INF; sa=0;sb=0;sc=0; uc=1; ck("inf+inf", INF,0,0);
 ca=Z;cb=NORM;cc=NORM; sc=1; uc=1; ck("zero+c", NORM,1,0);
 ca=NORM;cb=NORM;cc=INF; sc=1; uc=1; ck("finite+inf", INF,1,0);
 ca=Z;cb=Z;cc=Z; sa=1;sb=0;sc=0; uc=1; rm=0; ck("zero+zero opp rne +0", Z,0,0);
 rm=2; ck("zero+zero opp rdn -0", Z,1,0);
 sc=1; rm=0; ck("zero+zero same -0", Z,1,0);
 sc=0; rm=0;
 // snan invalid semantics
 ca=NAN;cb=NORM;cc=Z; uc=1; sna=1; ck("snan a", NAN,0,1); sna=0;
 ca=NORM;cb=NORM;cc=NAN; snc=1; uc=1; ck("snan c fma", NAN,0,1);
 uc=0; sa=0; ck("snan c mul: c unused", NORM,0,0); snc=0; uc=1; ca=NORM;cb=NORM;cc=Z;
 // NOTE: for fma=0 the fp_fma_top muxes the finite product path; this row documents cls-layer behavior only.
 ca=INF;cb=Z;cc=NAN; uc=1; ck("0*inf + qnan c: nv stays", NAN,0,1);
 ca=Z;cb=INF;cc=Z; uc=1; sa=0;sb=0;sc=0; ck("inf*0 nv", NAN,0,1);
 ca=NORM;cb=NORM;cc=NORM; sa=0;sb=0;sc=0; uc=1; ck("normal", NORM,0,0);
 ca=NORM;cb=NORM;cc=NORM; sa=0;sb=0;sc=0; uc=0; ck("mul", NORM,0,0);
 if(errors==0)$display("PASS: aq_rvv_fp_special (P2v-3b-2b)");else $display("FAIL %0d",errors);$finish;
end
endmodule
