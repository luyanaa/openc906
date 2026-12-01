//======================================================================
// aq_rvv_lsu_beat.v -- one vector access walked element by element
//
// This is the glue the flip needs: it owns the element walk for one
// instruction, and it is the only block that touches both the RF port and the
// LSU's vector side.  The pieces it drives are already separately tested:
//
//   aq_rvv_lsu_rw     one element through the RF port (read, cut out or merge)
//   aq_rvv_lsu_wdata  the element as the LSU's store-data port wants it
//
// Walk, one element at a time, no coalescing and no overlap:
//
//   S_REQ   ask the RF for element `ele`'s doubleword
//   S_WAIT  the RF block is busy (read, then cut out or write back)
//   S_PUSH  store: present the element on lsu_wdata for one cycle
//           load : nothing to do, the RF block already wrote it
//   ...     ele + 1, until ele == vl
//
// `ele` is architectural (it starts at vstart and ends at vl), so a re-executed
// access after a fault walks exactly the elements it did not finish, and the
// offset each one lands at is a function of the index, not of the walk.
//
// Cost is three cycles per element, which is the point: this is the smallest
// thing that can be correct, and the place to add beats, masks and coalescing
// is above it, not inside it.
//======================================================================
module aq_rvv_lsu_beat(
    input             rvv_clk,
    input             cpurst_b,
    input             flush,
    // one instruction
    input             start,
    input             store,
    input      [1:0]  sew,
    input      [7:0]  vl,
    input      [6:0]  vstart,
    input      [4:0]  vd,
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
    // to the AG, store data
    output            st_vld,
    output     [63:0] st_wdata,
    output     [3:0]  st_shift,
    output     [4:0]  st_reg,
    output     [7:0]  st_bytes,
    // from the AG, load data for the element in hand
    input      [63:0] ld_data,
    input      [7:0]  ld_bytes,
    input             ld_vld,
    // the AG took the store data off the port (aq_lsu_dc.v:1521 vlsu_create_wdata_en
    // is the same condition).  A store is not finished until this comes back: the
    // data is presented and then taken, not presented and hoped for.
    input             st_ack,
    // one element is through the RF port: the AG handshake acknowledges with it
    output            ele_ack,
    // hold the AG's next beat off: the walker is between beats and cannot take
    // one.  Idle is 0, so a walker nobody started never throttles the AG.
    output            lsu_stall,
    // status
    output            busy,
    output reg        done
);
    localparam S_IDLE = 2'd0, S_REQ = 2'd1, S_WAIT = 2'd2, S_PUSH = 2'd3;

    reg [1:0] state;
    reg [7:0] ele;
    reg       store_r;
    reg [7:0] vl_r;
    reg [6:0] vs_r;
    reg [1:0] sew_r;
    reg [4:0] vd_r;

    // ---- RF element port --------------------------------------------------
    wire        rw_busy;
    wire [63:0] rw_ele_data;
    wire        rw_ele_vld;
    wire        rw_done;

    // ---- store data presentation ------------------------------------------
    // rw's ele_vld is one cycle wide, which is the wrong shape for a port the AG
    // reads when it feels like it: the element is latched here and held until the
    // AG takes it, so the handshake is "presented, then taken" rather than
    // "presented for one cycle and lost if the AG was not looking".
    reg  [63:0] pres_data;
    reg         pres_vld;
    wire [63:0] wd_data = pres_vld ? pres_data : rw_ele_data;

    aq_rvv_lsu_rw u_rw (
        .rvv_clk (rvv_clk), .cpurst_b (cpurst_b), .flush (flush),
        .req_vld (state == S_REQ), .req_store (store_r),
        .sew (sew_r), .ele (ele), .vd (vd_r),
        .ld_vld (ld_vld), .ld_data (ld_data), .ld_bytes (ld_bytes),
        .rd_en (rd_en), .rd_reg (rd_reg), .rd_bank (rd_bank), .rd_dw (rd_dw),
        .we (we), .wr_reg (wr_reg), .wr_bank (wr_bank),
        .wr_dw (wr_dw), .wr_bytes (wr_bytes),
        .ele_data (rw_ele_data), .ele_vld (rw_ele_vld),
        .busy (rw_busy), .done (rw_done)
    );

    // ---- store-data port --------------------------------------------------
    aq_rvv_lsu_wdata u_wdata (
        .sew (sew_r), .ele (ele), .ele_data (wd_data),
        .ele_vld (pres_vld), .src2_reg (vd_r), .src2_depd (1'b0),
        .lsu_data_vld (st_vld), .lsu_wdata (st_wdata),
        .lsu_data_shift (st_shift), .lsu_src2_reg (st_reg),
        .lsu_src2_depd (), .elem_mask (st_bytes)
    );

    assign busy = (state != S_IDLE);

    // The element is finished when its data has been taken (store) or merged
    // (load).  Acking a store on rw_done would advance the AG's element offset
    // before the store had happened at all.
    assign ele_ack = store_r ? st_ack : rw_done;

    always @(posedge rvv_clk or negedge cpurst_b)
    begin
        if (!cpurst_b) begin
            pres_vld  <= 1'b0;
            pres_data <= 64'b0;
        end
        else if (flush) begin
            pres_vld  <= 1'b0;
        end
        else if (rw_ele_vld) begin
            pres_vld  <= 1'b1;
            pres_data <= rw_ele_data;
        end
        else if (st_ack) begin
            pres_vld  <= 1'b0;
        end
    end

    // The AG runs one beat per cycle out of its request-buffer entry
    // (aq_lsu_ag.v:997 for the valid, :1074 for the offset), and this is the
    // throttle that keeps it from running ahead of the vector RF.  The walker
    // can take a beat only while it is presenting one (S_PUSH); during the RF
    // read it has to be held off, or the AG advances the element offset under a
    // read that has not finished yet.
    // Only a store has to be throttled, and only until its data exists: the AG
    // must not issue the beat the data is for.  A load needs no throttle at all
    // -- the read and the beat are independent, and holding the AG off until the
    // read finished would wait for data that the read is not allowed to block.
    // An earlier version throttled both and deadlocked every load here.
    assign lsu_stall = busy && store_r && !pres_vld;

    always @(posedge rvv_clk or negedge cpurst_b)
    begin
        if (!cpurst_b) begin
            state <= S_IDLE; done <= 1'b0;
            ele <= 8'd0; store_r <= 1'b0; vl_r <= 8'd0;
            vs_r <= 7'd0; sew_r <= 2'd0; vd_r <= 5'd0;
        end
        else if (flush) begin
            state <= S_IDLE; done <= 1'b0;
        end
        else begin
            done <= 1'b0;
            case (state)
            S_IDLE: begin
                if (start) begin
                    store_r <= store; sew_r <= sew; vl_r <= vl;
                    vs_r    <= vstart; vd_r <= vd;
                    ele     <= {1'b0, vstart};
                    // an empty vector completes without touching anything
                    if (vl <= {1'b0, vstart}) begin
                        done  <= 1'b1;
                        state <= S_IDLE;
                    end
                    else
                        state <= S_REQ;
                end
            end
            S_REQ:  state <= S_WAIT;
            S_WAIT: if (!rw_busy) state <= S_PUSH;
            S_PUSH: begin
                // A store is not done until the AG took the data; a load is done
                // when its merge landed, which is what ended rw.
                if (store_r && !st_ack) begin
                    state <= S_PUSH;
                end
                else if (ele + 8'd1 >= vl_r) begin
                    done  <= 1'b1;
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
endmodule
