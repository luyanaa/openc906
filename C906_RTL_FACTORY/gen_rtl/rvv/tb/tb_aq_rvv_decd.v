`timescale 1ns/1ps
module tb_aq_rvv_decd;
    reg  [31:0] inst;
    reg         vill;
    wire        vld, ill, vm;
    wire [3:0]  grp;
    wire [5:0]  f6;
    wire [4:0]  vd, vs1, vs2;
    wire [2:0]  width, nf;
    wire [1:0]  mop;
    wire        mew, ff;
    integer     err = 0;

    aq_rvv_decd dut(.inst(inst), .rvv_vill(vill), .vec_vld(vld), .vec_illegal(ill),
        .vec_grp(grp), .vec_funct6(f6), .vec_vm(vm), .vec_vd(vd), .vec_vs1(vs1),
        .vec_vs2(vs2), .vec_width(width), .vec_nf(nf), .vec_mop(mop),
        .vec_mew(mew), .vec_ff(ff));

    task chk(input [255:0] nm, input e_vld, input e_ill, input [3:0] e_grp);
        begin
            #1;
            if (vld !== e_vld || ill !== e_ill || grp !== e_grp) begin
                $display("FAIL %0s: vld=%b ill=%b grp=%0d (exp %b/%b/%0d)",
                         nm, vld, ill, grp, e_vld, e_ill, e_grp);
                err = err + 1;
            end
        end
    endtask

    initial begin
        vill = 0;
        inst = 32'h022180d7; chk("vadd.vv",   1,0,3);
        if (f6!==6'h00 || vm!==1'b1 || vd!==1 || vs1!==3 || vs2!==2) begin
            $display("FAIL vadd.vv fields"); err=err+1; end
        inst = 32'h022fb0d7; chk("vadd.vi",   1,0,5);
        inst = 32'h0a21c0d7; chk("vsub.vx",   1,0,4);
        inst = 32'h262180d7; chk("vand.vv",   1,0,3);
        inst = 32'h0e2180d7; chk("vrsub.vv",  1,1,3);
        inst = 32'h3a2180d7; chk("vrgatherei16",1,0,3);
        inst = 32'h022190d7; chk("vfadd.vv",  1,0,8);
        inst = 32'h822190d7; chk("vfdiv.vv",  1,0,8);
        inst = 32'h42202557; chk("vmv.x.s",   1,0,6);
        inst = 32'h4222a557; chk("vmv.x.s bad vs1",1,1,6);
        inst = 32'h5220a0d7; chk("vmsbf.m",   1,0,6);
        inst = 32'h522020d7; chk("vmsbf vs1=0",1,1,6);
        inst = 32'h02056087; chk("vle32.v",   1,0,10);
        if (width!==3'b110 || vm!==1'b1 || mop!==2'b00) begin
            $display("FAIL vle32 fields"); err=err+1; end
        inst = 32'h020500a7; chk("vse8.v",    1,0,11);
        inst = 32'h0a056087; chk("vlse32.v",  1,0,10);
        if (mop!==2'b10) begin $display("FAIL vlse32 mop"); err=err+1; end
        inst = 32'h02057057; chk("vsetvli",   1,0,0);
        inst = 32'h80057057; chk("vsetvl",    1,0,1);
        inst = 32'hc0f07057; chk("vsetivli",  1,0,2);
        inst = 32'h82057057; chk("vsetvl bad",1,1,1);
        inst = 32'h00a50513; chk("scalar",    0,0,0);
        inst = 32'h022180d7; vill = 1; chk("vill+vadd",1,1,3);
        if (err == 0) $display("PASS: aq_rvv_decd directed tests");
        else         $display("FAIL: %0d checks failed", err);
        $finish;
    end
endmodule
