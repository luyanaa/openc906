//======================================================================
// aq_rvv_lsu_seq.v -- one vector access, walked element by element
//
// This block is the only place the elements of a vector access are counted.  It
// used to share that job with aq_rvv_lsu_beat, and the two could never agree:
// whichever one an ack advanced, the other still counted, so a beat the AG
// re-issues was worked twice and the element index went nowhere (vl_upval sat at
// vstart for a whole access while acks were pulsing).
//
//   S_IDLE  a vector access starts; the AG is asked to create its buffer entry
//   S_ELEM  read the RF doubleword the element lives in (aq_rvv_lsu_rw)
//   S_HOLD  store: present the element until the AG takes it (st_ack)
//   S_NEXT  the element is done; ack the AG if it ended a beat; next element
//
// The AG hands back one doubleword per beat and re-issues that beat until it is
// acknowledged, so `seq_ack` is asserted once per *beat*, on the element that
// ends it -- not once per element.  That is the difference the two walkers could
// not have agreed on.
//
//   per_beat = 8/4/2/1 for e8/e16/e32/e64   (elements in a doubleword)
//   a beat ends at ((ele - vstart + 1) mod per_beat) == 0, or at ele == vl-1
//
// Everything is in architectural element numbers (vstart..vl-1), so a store
// re-executed after a fault fetches the element it fetched the first time, and
// vl_upval is the first element that was NOT completed.
//======================================================================
`timescale 1ns/1ps
module aq_rvv_lsu_seq(
    input             rvv_clk,
    input             cpurst_b,
    input             flush,
    // issue
    input             start,
    input             store,
    input      [1:0]  sew,
    input      [7:0]  vl,
    input      [6:0]  vstart,
    input      [4:0]  vd,
    // AG side
    output            seq_start,
    output     [7:0]  seq_vl,
    output     [6:0]  seq_vstart,
    output reg        seq_ack,
    input      [63:0] lsu_data,
    input      [7:0]  lsu_bytes_vld,
    input             lsu_data_vld,
    input             lsu_expt_vld,
    output            lsu_stall,
    // RF external port
    output            rd_en,
    output     [4:0]  rd_reg,
    output            rd_bank,
    input      [63:0] rd_dw,
    output            we,
    output     [4:0]  wr_reg,
    output            wr_bank,
    output     [63:0] wr_dw,
    output     [7:0]  wr_bytes,
    // LSU store-data side
    output            st_vld,
    output     [63:0] st_wdata,
    output     [3:0]  st_shift,
    output     [4:0]  st_reg,
    output     [7:0]  st_bytes,
    input             st_ack,
    // status
    output reg        busy,
    output reg        done,
    output reg        trap,
    output     [7:0]  vl_upval
);
    localparam [2:0] S_IDLE = 3'd0, S_REQ = 3'd1, S_ELEM = 3'd2,
                     S_HOLD = 3'd3, S_NEXT = 3'd4;

    reg [2:0]  state;
    reg [7:0]  ele;          // architectural element index, vstart..vl-1
    reg [7:0]  vl_r;
    reg [6:0]  vs_r;
    reg [1:0]  sew_r;
    reg        store_r;
    reg [4:0]  vd_r;

    // One element per AG request.  The AG issues an element-sized access
    // (ag_pipe_access_size = vsew_elem_bytes, aq_lsu_ag.v:1514) carrying that
    // element's byte lanes, and addresses the next one by n * sew with n = 1
    // (aq_lsu_vsplit.v).  So one acknowledgement is one element, and the walk
    // advances one element at a time; a doubleword at a time would acknowledge
    // beats the AG never issues.

    // The AG captures the instruction's own fields into its request buffer on the
    // cycle this pulse is high, and plays the buffer back for every later beat.
    // So the pulse has to be in the cycle the access is dispatched -- the cycle
    // `start` is high -- and not one cycle later: a cycle later the IDU has moved
    // on, the AG reads src0/offset as zero, and every beat is addressed at 0.
    assign seq_start  = start && (state == S_IDLE) && (vl > {1'b0, vstart});

    assign seq_vl     = vl;
    assign seq_vstart = vstart;
    assign vl_upval   = ele;

    // ---- one element through the RF port ----------------------------------
    wire        rw_busy, rw_done, rw_ele_vld;
    wire [63:0] rw_ele_data;
    reg         pres_vld;
    reg  [63:0] pres_data;

    aq_rvv_lsu_rw u_rw (
        .rvv_clk  (rvv_clk), .cpurst_b (cpurst_b), .flush (flush),
        .ld_vld   (lsu_data_vld),
        .req_vld  (state == S_REQ), .req_store (store_r),
        .sew      (sew_r), .ele (ele), .vd (vd_r),
        .ld_data  (lsu_data), .ld_bytes (lsu_bytes_vld),
        .rd_en    (rd_en), .rd_reg (rd_reg), .rd_bank (rd_bank), .rd_dw (rd_dw),
        .we       (we), .wr_reg (wr_reg), .wr_bank (wr_bank),
        .wr_dw    (wr_dw), .wr_bytes (wr_bytes),
        .ele_data (rw_ele_data), .ele_vld (rw_ele_vld),
        .busy     (rw_busy), .done (rw_done)
    );

    // A store's element is held until the AG takes it; a load never presents.
    aq_rvv_lsu_wdata u_wdata (
        .sew (sew_r), .ele (ele),
        .ele_data (pres_vld ? pres_data : rw_ele_data),
        .ele_vld (pres_vld), .src2_reg (vd_r), .src2_depd (1'b0),
        .lsu_data_vld (st_vld), .lsu_wdata (st_wdata),
        .lsu_data_shift (st_shift), .lsu_src2_reg (st_reg),
        .lsu_src2_depd (), .elem_mask (st_bytes)
    );

    // Two things keep the AG from presenting a beat early.
    //
    // A store's beat may not be issued before its data exists (pres_vld).  And
    // no beat of either kind may be issued in the cycle the acknowledgement
    // pulse is high: the sequencer's ack is what installs the next beat's
    // offset (aq_lsu_vsplit's offset_up), and an AG create in that same cycle
    // samples the offset before it lands -- the next element is then addressed
    // at the previous element's address, and the walk skips every other one.
    assign lsu_stall = busy && ((store_r && !pres_vld) || seq_ack);

    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            state <= S_IDLE; seq_ack <= 1'b0;
            busy <= 1'b0; done <= 1'b0; trap <= 1'b0;
            ele <= 8'd0; vl_r <= 8'd0; vs_r <= 7'd0;
            sew_r <= 2'd0; store_r <= 1'b0; vd_r <= 5'd0;
            pres_vld <= 1'b0; pres_data <= 64'b0;
        end
        else if (flush) begin
            state <= S_IDLE; seq_ack <= 1'b0;
            busy <= 1'b0; done <= 1'b0; trap <= 1'b0; pres_vld <= 1'b0;
        end
        else begin
            seq_ack <= 1'b0;
            if (lsu_expt_vld && (state != S_IDLE)) begin
                // fault: stop where we are.  `ele` is the first element that was
                // not completed, which is exactly the resume point, so no extra
                // bookkeeping is needed for a restart.
                trap     <= 1'b1;
                busy     <= 1'b0;
                pres_vld <= 1'b0;
                state    <= S_IDLE;
            end
            else begin
                case (state)
                S_IDLE: begin
                    done <= 1'b0; trap <= 1'b0;
                    if (start) begin
                        sew_r    <= sew;
                        store_r  <= store;
                        vd_r     <= vd;
                        vl_r     <= vl;
                        vs_r     <= vstart;
                        ele      <= {1'b0, vstart};
                        pres_vld <= 1'b0;
                        // vl <= vstart is a vector access with nothing to do: it
                        // retires without a beat and never touches memory
                        if (vl > {1'b0, vstart}) begin
                            busy      <= 1'b1;
                            state     <= S_REQ;
                        end
                        else begin
                            busy  <= 1'b0;
                            done  <= 1'b1;
                            state <= S_IDLE;
                        end
                    end
                end
                S_REQ: begin
                    // one cycle wide: req_vld is a request, not a level.  Held
                    // high, rw starts the same element again the cycle it
                    // finishes, which reads the RF repeatedly and never advances.
                    state <= S_ELEM;
                end
                S_ELEM: begin
                    if (rw_done) begin
                        if (store_r) begin
                            pres_data <= rw_ele_data;
                            pres_vld  <= 1'b1;
                            state     <= S_HOLD;
                        end
                        else begin
                            state <= S_NEXT;
                        end
                    end
                end
                S_HOLD: begin
                    if (st_ack) begin
                        pres_vld <= 1'b0;
                        state    <= S_NEXT;
                    end
                end
                S_NEXT: begin
                    seq_ack <= 1'b1;
                    if (ele + 8'd1 >= vl_r) begin
                        busy  <= 1'b0;
                        done  <= 1'b1;
                        // vl_upval is the first element NOT completed.  While the
                        // walk runs that is the element in flight; once every
                        // element is done it is vl itself, which makes a resume a
                        // no-op.
                        ele   <= vl_r;
                        state <= S_IDLE;
                    end
                    else begin
                        ele   <= ele + 8'd1;
                        state <= S_REQ;
                    end
                end
                default: state <= S_IDLE;
                endcase
            end
        end
    end
endmodule
