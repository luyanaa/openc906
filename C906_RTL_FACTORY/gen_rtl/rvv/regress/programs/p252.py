p = "C906_RTL_FACTORY/gen_rtl/rvv/rtl/aq_rvv_lsu_seq.v"
s = open(p).read()

a = """    // No beat of either kind may be issued in the cycle the acknowledgement
    // pulse is high: the sequencer's ack is what installs the next beat's
    // offset (aq_lsu_vsplit's offset_up), and an AG create in that same cycle
    // samples the offset before it lands.
    assign lsu_stall = busy && seq_ack;"""
assert s.count(a) == 1
b = """    // No beat of either kind may be issued in the cycle the acknowledgement
    // pulse is high, nor in the cycle after it: the ack is what installs the
    // next beat's offset (aq_lsu_vsplit's offset_up -> the AG's request buffer),
    // and that install lands on the clock edge, so a create one cycle later
    // still computes its address from the value before the install.  Measured:
    // with only the ack cycle stalled, the load's second beat went out at
    // 0x1000 while the buffer already held base 0x1000 / offset 8 for it.
    assign lsu_stall = busy && (seq_ack || ack_q);"""
s = s.replace(a, b)

a2 = """    reg [7:0]  beat_no;      // beats acknowledged so far"""
assert s.count(a2) == 1
b2 = """    reg [7:0]  beat_no;      // beats acknowledged so far
    reg        ack_q;        // last cycle was the acknowledgement"""
s = s.replace(a2, b2)

a3 = """            beat_ok_r <= 1'b0; deliv_cnt <= 8'b0; lsu_data_vld_q <= 1'b0;
            beat_no <= 8'b0;"""
assert s.count(a3) == 1
b3 = """            beat_ok_r <= 1'b0; deliv_cnt <= 8'b0; lsu_data_vld_q <= 1'b0;
            beat_no <= 8'b0; ack_q <= 1'b0;"""
s = s.replace(a3, b3)

a4 = """            state <= S_IDLE; seq_ack <= 1'b0;
            busy <= 1'b0; done <= 1'b0; trap <= 1'b0;
            data_seen <= 1'b0; beat_created <= 1'b0;"""
assert s.count(a4) == 1
b4 = """            state <= S_IDLE; seq_ack <= 1'b0;
            busy <= 1'b0; done <= 1'b0; trap <= 1'b0;
            data_seen <= 1'b0; beat_created <= 1'b0; ack_q <= 1'b0;"""
s = s.replace(a4, b4)

a5 = """        else begin
            seq_ack <= 1'b0;"""
assert s.count(a5) == 1
b5 = """        else begin
            seq_ack <= 1'b0;
            ack_q   <= seq_ack;"""
s = s.replace(a5, b5)
open(p, "w").write(s)
print("p252 ok")
