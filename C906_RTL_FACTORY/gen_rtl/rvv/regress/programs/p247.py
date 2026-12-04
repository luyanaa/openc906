p = "C906_RTL_FACTORY/gen_rtl/lsu/rtl/aq_lsu_vsplit.v"
s = open(p).read()

a1 = """    reg [63:0] cons;                  // bytes consumed since the base was written
    integer   cap, room_ele, n;
"""
assert s.count(a1) == 1
b1 = """    reg [63:0] cons;                  // bytes consumed since the base was written
    reg        ack_q;                 // last cycle's acknowledgement, for the edge
    integer   cap, room_ele, n;

    // One acknowledgement advances the walk exactly once.  The AG's beat handshake
    // is a level while the beat is being taken (the DC's create and the store
    // data grant both last more than one cycle), so `beat_ack` cannot be used
    // directly: two high cycles used to install the offset twice, which put the
    // second beat of a load at base+16 instead of base+8 and made it read the
    // previous doubleword's line half.
    wire beat_ack_os = beat_ack && !ack_q;
"""
s = s.replace(a1, b1)

a2 = "    assign base_up   = busy && beat_ack && (cons == 64'd0);"
assert s.count(a2) == 1
s = s.replace(a2, "    assign base_up   = busy && beat_ack_os && (cons == 64'd0);")

a3 = """    assign offset_up = (start && !busy && (vl > {1'b0, vstart}))
                    || (busy && beat_ack && (ele_next != first_ele) && !last);"""
assert s.count(a3) == 1
s = s.replace(a3, """    assign offset_up = (start && !busy && (vl > {1'b0, vstart}))
                    || (busy && beat_ack_os && (ele_next != first_ele) && !last);""")

a4 = """            end else if (busy && beat_ack) begin"""
assert s.count(a4) == 1
s = s.replace(a4, """            end else if (busy && beat_ack_os) begin""")

a5 = """        end else begin
            if (start && !busy) begin"""
assert s.count(a5) == 1
s = s.replace(a5, """        end else begin
            ack_q <= beat_ack;
            if (start && !busy) begin""")

a6 = """        if (!rst_b) begin
            busy   <= 1'b0;
            done   <= 1'b0;
            ele_idx <= 8'd0;
            slot0  <= 4'd0;
            cons   <= 64'd0;
        end else if (flush) begin
            busy   <= 1'b0;
            done   <= 1'b0;
            ele_idx <= 8'd0;
            cons   <= 64'd0;"""
assert s.count(a6) == 1
s = s.replace(a6, """        if (!rst_b) begin
            busy   <= 1'b0;
            done   <= 1'b0;
            ele_idx <= 8'd0;
            slot0  <= 4'd0;
            cons   <= 64'd0;
            ack_q  <= 1'b0;
        end else if (flush) begin
            busy   <= 1'b0;
            done   <= 1'b0;
            ele_idx <= 8'd0;
            cons   <= 64'd0;
            ack_q  <= 1'b0;""")
open(p, "w").write(s)
print("p247 rtl ok")
