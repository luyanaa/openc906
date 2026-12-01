`timescale 1ns/1ps
module tb_aq_rvv_lsu_beat;
    reg clk, rst_b, flush, start, store;
    reg [1:0] sew; reg [7:0] vl; reg [6:0] vstart; reg [4:0] vd;
    wire rd_en; wire [4:0] rd_reg; wire rd_bank; reg [63:0] rd_dw;
    wire we; wire [4:0] wr_reg; wire wr_bank; wire [63:0] wr_dw; wire [7:0] wr_bytes;
    wire st_vld; wire [63:0] st_wdata; wire [3:0] st_shift; wire [4:0] st_reg; wire [7:0] st_bytes;
    reg [63:0] ld_data; reg [7:0] ld_bytes; reg ld_vld;
    wire busy; wire done; wire lsu_stall; wire ele_ack;
    reg  st_d; reg st_vld_d;
    wire st_ack = st_d;     // the AG takes the data a cycle later
    integer errors, checks, n_st, n_we, stall_cyc, st_vld_cyc;
    reg [3:0] got_shift [0:7];
    reg [4:0] got_wr_reg [0:7];
    reg [0:0] got_wr_bank [0:7];

    aq_rvv_lsu_beat dut(.rvv_clk(clk),.cpurst_b(rst_b),.flush(flush),
        .start(start),.store(store),.sew(sew),.vl(vl),.vstart(vstart),.vd(vd),
        .rd_en(rd_en),.rd_reg(rd_reg),.rd_bank(rd_bank),.rd_dw(rd_dw),
        .we(we),.wr_reg(wr_reg),.wr_bank(wr_bank),.wr_dw(wr_dw),.wr_bytes(wr_bytes),
        .st_vld(st_vld),.st_wdata(st_wdata),.st_shift(st_shift),.st_reg(st_reg),.st_bytes(st_bytes),
        .ld_data(ld_data),.ld_bytes(ld_bytes),.ld_vld(ld_vld),
        .busy(busy),.done(done),
        .ele_ack(ele_ack),.lsu_stall(lsu_stall),.st_ack(st_ack));

    // behavioural RF: byte pattern per (reg, bank, byte)
    function [7:0] bo; input [4:0] r; input b; input integer i; begin bo = 8'h21 + r + {7'b0,b}*8 + i[7:0]; end endfunction
    task rf_dw; input [4:0] r; input b; output [63:0] d; integer i;
        begin for (i=0;i<8;i=i+1) d[i*8 +: 8] = bo(r,b,i); end endtask
    always @(posedge clk) if (rd_en) rf_dw(rd_reg, rd_bank, rd_dw);

    // the element is held until the AG takes it, so count it once, on the rise
    always @(posedge clk) begin
        st_d <= st_vld;
        st_vld_d <= st_vld;
        if (st_vld && !st_vld_d) begin got_shift[n_st] = st_shift; n_st = n_st + 1; end
        if (we) begin got_wr_reg[n_we] = wr_reg; got_wr_bank[n_we] = wr_bank; n_we = n_we + 1; end
    end
    task fail; input [255:0] w; begin
        errors = errors + 1;
        if (errors < 10) $display("FAIL %0s: sew=%0d vl=%0d vs=%0d vd=%0d n_st=%0d n_we=%0d", w, sew, vl, vstart, vd, n_st+0, n_we+0);
    end endtask

    task run; input st; input [1:0] s; input [7:0] l; input [6:0] vs; input [4:0] r;
        begin
            sew=s; vl=l; vstart=vs; vd=r; store=st; n_st=0; n_we=0;
            @(negedge clk); start=1'b1;
            @(negedge clk); start=1'b0;
            // an empty vector (vl <= vstart) completes in the start cycle
            checks = checks + 1;
            if (vl > {1'b0, vstart} && !busy) fail("busy after start");
            stall_cyc = 0; st_vld_cyc = 0;
            while (!done) begin
                // idle must never throttle the AG
                if (!busy && lsu_stall) fail("lsu_stall while idle");
                if (lsu_stall) stall_cyc = stall_cyc + 1;
                if (st_vld) st_vld_cyc = st_vld_cyc + 1;
                // the element is acknowledged when it has been taken, never
                // before it was even presented
                if (store && ele_ack && !st_vld && !st_vld_d)
                    fail("acked a store element that was not presented");
                @(posedge clk); #1;
            end
            // A store has to be throttled until its data exists -- the AG must
            // not issue the beat that data is for.  A load must not be throttled
            // at all: its read and its beat are independent, and holding the AG
            // off until the read finished would wait for data the read is not
            // allowed to block.
            checks = checks + 1;
            if (store) begin
                if (stall_cyc < 2*(vl - {1'b0, vstart})) begin
                    $display("FAIL store lsu_stall held %0d cycles for %0d elements (want >= %0d)",
                             stall_cyc, vl - vstart, 2*(vl - vstart));
                    errors = errors + 1;
                end
            end else if (stall_cyc != 0) begin
                $display("FAIL load throttled the AG for %0d cycles", stall_cyc);
                errors = errors + 1;
            end
            // The store data is held until it is taken: presented, then taken a
            // cycle later, so two cycles per element and not one.  A load never
            // presents anything.
            checks = checks + 1;
            if (store) begin
                if (st_vld_cyc != 2*(vl - {1'b0, vstart})) begin
                    $display("FAIL store data presented for %0d cycles over %0d elements (want %0d)",
                             st_vld_cyc, vl - vstart, 2*(vl - vstart));
                    errors = errors + 1;
                end
            end else if (st_vld_cyc != 0) begin
                $display("FAIL load presented store data for %0d cycles", st_vld_cyc);
                errors = errors + 1;
            end
            if (!busy && lsu_stall) fail("lsu_stall after done");
            checks = checks + 1;
            if (busy) fail("busy after done");
            @(posedge clk); #1;
        end endtask

    integer i, e_i; reg [4:0] exp_reg; reg exp_bank; integer nb;
    initial begin
        errors=0; checks=0; n_st=0; n_we=0; clk=0; rst_b=0; flush=0; start=0; store=0;
        sew=2'd2; vl=0; vstart=0; vd=0; ld_data=64'h0; ld_bytes=8'hff; rd_dw=64'h0;
        st_d=1'b0; st_vld_d=1'b0;
        ld_vld=1'b1;
        #3 rst_b=1;
        forever #5 clk=~clk;
    end
    initial begin
        #10;
        for (e_i = 0; e_i < 4; e_i = e_i + 1) begin
            nb = 1 << e_i;
            // store: one pulse per element, at the element's own byte offset
            run(1'b1, e_i[1:0], 8'd4, 7'd0, 5'd3);
            checks = checks + 2;
            if (n_st != 4) fail("store pulse count");
            if (n_we != 0) fail("store wrote the RF");
            for (i = 0; i < 4; i = i + 1) begin
                checks = checks + 1;
                if (got_shift[i] !== (i*nb) % 8) fail("store shift");
            end
            // load: one write per element, to that element's register and half
            run(1'b0, e_i[1:0], 8'd4, 7'd0, 5'd3);
            checks = checks + 2;
            if (n_st != 0) fail("load pushed store data");
            if (n_we != 4) fail("load write count");
            for (i = 0; i < 4; i = i + 1) begin
                exp_reg = (5'd3 + (i*nb)/16) % 32;
                exp_bank = ((i*nb)%16)/8;
                checks = checks + 2;
                if (got_wr_reg[i] !== exp_reg)  fail("load write reg");
                if (got_wr_bank[i] !== exp_bank) fail("load write bank");
            end
            // vstart skips the elements before it, and nothing before it is touched
            run(1'b1, e_i[1:0], 8'd4, 7'd2, 5'd3);
            checks = checks + 2;
            if (n_st != 2) fail("vstart pulse count");
            if (got_shift[0] !== (2*nb)%8) fail("vstart first shift");
            // an empty vector completes without touching anything
            run(1'b1, e_i[1:0], 8'd2, 7'd2, 5'd3);
            checks = checks + 2;
            if (n_st != 0) fail("empty vector pushed data");
            if (n_we != 0) fail("empty vector wrote");
        end
        // flush abandons an access
        sew=2'd2; vl=8'd4; vstart=7'd0; vd=5'd3; store=1'b1; n_st=0; n_we=0;
        @(negedge clk); start=1'b1; @(negedge clk); start=1'b0; flush=1'b1;
        @(posedge clk); #1; flush=1'b0;
        checks = checks + 1;
        if (busy) fail("flush did not release");
        $display("tb_aq_rvv_lsu_beat: %0d checks, %0d errors", checks, errors);
        if (errors==0) $display("PASS tb_aq_rvv_lsu_beat"); else $display("FAIL tb_aq_rvv_lsu_beat: %0d errors", errors);
        $finish;
    end
endmodule
