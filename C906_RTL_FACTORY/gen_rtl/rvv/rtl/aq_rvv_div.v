//======================================================================
// aq_rvv_div.v -- P2e iterative vector integer divider
//
// All elements of the 64-bit lane are divided in parallel.  A 72-bit
// segmented subtractor covers the remainder field per SEW:
//   e8  : 8 lanes x 9-bit remainder fields
//   e16 : 4 lanes x 17-bit
//   e32 : 2 lanes x 33-bit
//   e64 : 1 lane  x 65-bit
// Two restoring radix-2 steps are executed per cycle, so the fixed
// latency is 4/8/16/32 cycles for SEW 8/16/32/64.  done_mask marks the
// active element fields when the quotient/remainder become valid.
//
// Signed vdiv/vrem use magnitude division followed by sign restoration;
// divide-by-zero returns quotient all-ones and remainder = dividend;
// INT_MIN / -1 naturally returns INT_MIN with remainder zero.
//======================================================================
`ifndef RVV_VLEN
`include "aq_rvv_cfig.h"
`endif

module aq_rvv_div(
    input               rvv_clk,
    input               cpurst_b,
    input               flush,
    input               start,
    input  [2:0]        sew,
    input               signed_mode,
    input  [63:0]       dividend,
    input  [63:0]       divisor,
    output reg [63:0]   quotient,
    output reg [63:0]   remainder,
    output reg [7:0]    done_mask,
    output              valid,
    output              busy,
    output              start_ready
);

    //------------------------------------------------------------------
    // field masks and packing helpers
    //------------------------------------------------------------------
    function [63:0] qclr;
        input [2:0] s;
        integer i;
        begin
            qclr = ~64'b0;
            case (s)
            3'd0: for (i = 0; i < 8; i = i + 1) qclr[8*i]  = 1'b0;
            3'd1: for (i = 0; i < 4; i = i + 1) qclr[16*i] = 1'b0;
            3'd2: begin qclr[0] = 1'b0; qclr[32] = 1'b0; end
            default: qclr[0] = 1'b0;
            endcase
        end
    endfunction

    function [71:0] remclr;
        input [2:0] s;
        integer i;
        begin
            remclr = ~72'b0;
            case (s)
            3'd0: for (i = 0; i < 8; i = i + 1) remclr[9*i]  = 1'b0;
            3'd1: for (i = 0; i < 4; i = i + 1) remclr[17*i] = 1'b0;
            3'd2: begin remclr[0] = 1'b0; remclr[33] = 1'b0; end
            default: remclr[0] = 1'b0;
            endcase
        end
    endfunction

    function [71:0] qtop72;
        input [63:0] qv;
        input [2:0]  s;
        integer i;
        begin
            qtop72 = 72'b0;
            case (s)
            3'd0: for (i = 0; i < 8; i = i + 1) qtop72[9*i]  = qv[8*i + 7];
            3'd1: for (i = 0; i < 4; i = i + 1) qtop72[17*i] = qv[16*i + 15];
            3'd2: for (i = 0; i < 2; i = i + 1) qtop72[33*i] = qv[32*i + 31];
            default: qtop72[0] = qv[63];
            endcase
        end
    endfunction

    function [63:0] geins64;
        input [7:0] g;
        input [2:0] s;
        integer i;
        begin
            geins64 = 64'b0;
            case (s)
            3'd0: for (i = 0; i < 8; i = i + 1) geins64[8*i]  = g[i];
            3'd1: for (i = 0; i < 4; i = i + 1) geins64[16*i] = g[i];
            3'd2: for (i = 0; i < 2; i = i + 1) geins64[32*i] = g[i];
            default: geins64[0] = g[0];
            endcase
        end
    endfunction

    function [71:0] gemask72;
        input [7:0] g;
        input [2:0] s;
        integer i;
        begin
            gemask72 = 72'b0;
            case (s)
            3'd0: for (i = 0; i < 8; i = i + 1) gemask72[9*i  +: 9]  = {9{g[i]}};
            3'd1: for (i = 0; i < 4; i = i + 1) gemask72[17*i +: 17] = {17{g[i]}};
            3'd2: for (i = 0; i < 2; i = i + 1) gemask72[33*i +: 33] = {33{g[i]}};
            default: gemask72[64:0] = {65{g[0]}};
            endcase
        end
    endfunction

    //------------------------------------------------------------------
    // sign/magnitude preparation (combinational, latched at start)
    //------------------------------------------------------------------
    integer i;
    reg [63:0] q_init;
    reg [71:0] div_ext;
    reg [7:0]  dsign, vsign, div0, active;
    reg [7:0]  d8, v8, md8, mv8;
    reg [15:0] d16, v16, md16, mv16;
    reg [31:0] d32, v32, md32, mv32;
    reg [63:0] md64, mv64;

    always @(*) begin
        q_init  = 64'b0;
        div_ext = 72'b0;
        dsign   = 8'b0;
        vsign   = 8'b0;
        div0    = 8'b0;
        active  = 8'b0;
        case (sew)
        3'd0: begin
            for (i = 0; i < 8; i = i + 1) begin
                d8 = dividend[8*i +: 8];
                v8 = divisor[8*i +: 8];
                if (signed_mode) begin
                    dsign[i] = d8[7];
                    vsign[i] = v8[7];
                    md8 = d8[7] ? (~d8 + 8'd1) : d8;
                    mv8 = v8[7] ? (~v8 + 8'd1) : v8;
                end else begin
                    md8 = d8;
                    mv8 = v8;
                end
                q_init[8*i +: 8] = md8;
                div_ext[9*i +: 8] = mv8;
                div_ext[9*i + 8]  = 1'b0;
                div0[i] = (mv8 == 8'd0);
            end
            active = 8'hFF;
        end
        3'd1: begin
            for (i = 0; i < 4; i = i + 1) begin
                d16 = dividend[16*i +: 16];
                v16 = divisor[16*i +: 16];
                if (signed_mode) begin
                    dsign[i] = d16[15];
                    vsign[i] = v16[15];
                    md16 = d16[15] ? (~d16 + 16'd1) : d16;
                    mv16 = v16[15] ? (~v16 + 16'd1) : v16;
                end else begin
                    md16 = d16;
                    mv16 = v16;
                end
                q_init[16*i +: 16] = md16;
                div_ext[17*i +: 16] = mv16;
                div_ext[17*i + 16]  = 1'b0;
                div0[i] = (mv16 == 16'd0);
            end
            active = 8'h0F;
        end
        3'd2: begin
            for (i = 0; i < 2; i = i + 1) begin
                d32 = dividend[32*i +: 32];
                v32 = divisor[32*i +: 32];
                if (signed_mode) begin
                    dsign[i] = d32[31];
                    vsign[i] = v32[31];
                    md32 = d32[31] ? (~d32 + 32'd1) : d32;
                    mv32 = v32[31] ? (~v32 + 32'd1) : v32;
                end else begin
                    md32 = d32;
                    mv32 = v32;
                end
                q_init[32*i +: 32] = md32;
                div_ext[33*i +: 32] = mv32;
                div_ext[33*i + 32]  = 1'b0;
                div0[i] = (mv32 == 32'd0);
            end
            active = 8'h03;
        end
        default: begin
            if (signed_mode) begin
                dsign[0] = dividend[63];
                vsign[0] = divisor[63];
                md64 = dividend[63] ? (~dividend + 64'd1) : dividend;
                mv64 = divisor[63]  ? (~divisor  + 64'd1) : divisor;
            end else begin
                md64 = dividend;
                mv64 = divisor;
            end
            q_init        = md64;
            div_ext[63:0] = mv64;
            div_ext[64]   = 1'b0;
            div0[0]       = (mv64 == 64'd0);
            active        = 8'h01;
        end
        endcase
    end

    //------------------------------------------------------------------
    // iterative state
    //------------------------------------------------------------------
    reg [63:0] q, dividend_r;
    reg [71:0] rem, div_ext_r;
    reg [2:0]  sew_r;
    reg        signed_r;
    reg [7:0]  dsign_r, vsign_r, div0_r, active_r;
    reg [5:0]  cnt, cycles_r;
    reg        busy_r, valid_r;

    wire [63:0] qclr_w   = qclr(sew_r);
    wire [71:0] remclr_w = remclr(sew_r);

    // two restoring radix-2 steps per cycle
    wire [71:0] qtA  = qtop72(q, sew_r);
    wire [71:0] rshA = ((rem << 1) & remclr_w) | qtA;
    wire [71:0] dA;
    wire [7:0]  gA;
    aq_rvv_divsub uA(.a(rshA), .b(div_ext_r), .sew(sew_r), .diff(dA), .ge(gA));
    wire [71:0] gmA = gemask72(gA, sew_r);
    wire [71:0] rA  = (rshA & ~gmA) | (dA & gmA);
    wire [63:0] giA = geins64(gA, sew_r);
    wire [63:0] qA  = ((q << 1) & qclr_w) | giA;

    wire [71:0] qtB  = qtop72(qA, sew_r);
    wire [71:0] rshB = ((rA << 1) & remclr_w) | qtB;
    wire [71:0] dB;
    wire [7:0]  gB;
    aq_rvv_divsub uB(.a(rshB), .b(div_ext_r), .sew(sew_r), .diff(dB), .ge(gB));
    wire [71:0] gmB = gemask72(gB, sew_r);
    wire [71:0] rB  = (rshB & ~gmB) | (dB & gmB);
    wire [63:0] giB = geins64(gB, sew_r);
    wire [63:0] qB  = ((qA << 1) & qclr_w) | giB;

    //------------------------------------------------------------------
    // final sign restoration and divide-by-zero forcing
    //------------------------------------------------------------------
    reg [63:0] result_q, result_r;
    reg [7:0]  qm8, rm8, qo8, ro8;
    reg [15:0] qm16, rm16, qo16, ro16;
    reg [31:0] qm32, rm32, qo32, ro32;
    reg [63:0] qm64, rm64, qo64, ro64;
    reg        qs;

    always @(*) begin
        result_q = 64'b0;
        result_r = 64'b0;
        case (sew_r)
        3'd0: begin
            for (i = 0; i < 8; i = i + 1) begin
                qm8 = qB[8*i +: 8];
                rm8 = rB[9*i +: 8];
                qs  = dsign_r[i] ^ vsign_r[i];
                if (div0_r[i]) begin
                    qo8 = 8'hFF;
                    ro8 = dividend_r[8*i +: 8];
                end else begin
                    qo8 = qs ? (~qm8 + 8'd1) : qm8;
                    ro8 = dsign_r[i] ? (~rm8 + 8'd1) : rm8;
                end
                result_q[8*i +: 8] = qo8;
                result_r[8*i +: 8] = ro8;
            end
        end
        3'd1: begin
            for (i = 0; i < 4; i = i + 1) begin
                qm16 = qB[16*i +: 16];
                rm16 = rB[17*i +: 16];
                qs   = dsign_r[i] ^ vsign_r[i];
                if (div0_r[i]) begin
                    qo16 = 16'hFFFF;
                    ro16 = dividend_r[16*i +: 16];
                end else begin
                    qo16 = qs ? (~qm16 + 16'd1) : qm16;
                    ro16 = dsign_r[i] ? (~rm16 + 16'd1) : rm16;
                end
                result_q[16*i +: 16] = qo16;
                result_r[16*i +: 16] = ro16;
            end
        end
        3'd2: begin
            for (i = 0; i < 2; i = i + 1) begin
                qm32 = qB[32*i +: 32];
                rm32 = rB[33*i +: 32];
                qs   = dsign_r[i] ^ vsign_r[i];
                if (div0_r[i]) begin
                    qo32 = 32'hFFFFFFFF;
                    ro32 = dividend_r[32*i +: 32];
                end else begin
                    qo32 = qs ? (~qm32 + 32'd1) : qm32;
                    ro32 = dsign_r[i] ? (~rm32 + 32'd1) : rm32;
                end
                result_q[32*i +: 32] = qo32;
                result_r[32*i +: 32] = ro32;
            end
        end
        default: begin
            qm64 = qB[63:0];
            rm64 = rB[63:0];
            qs   = dsign_r[0] ^ vsign_r[0];
            if (div0_r[0]) begin
                qo64 = {64{1'b1}};
                ro64 = dividend_r;
            end else begin
                qo64 = qs ? (~qm64 + 64'd1) : qm64;
                ro64 = dsign_r[0] ? (~rm64 + 64'd1) : rm64;
            end
            result_q = qo64;
            result_r = ro64;
        end
        endcase
    end

    assign busy        = busy_r;
    assign valid       = valid_r;
    assign start_ready = ~busy_r;

    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            q        <= 64'b0;
            rem      <= 72'b0;
            dividend_r <= 64'b0;
            div_ext_r  <= 72'b0;
            sew_r    <= 3'd0;
            signed_r <= 1'b0;
            dsign_r  <= 8'b0;
            vsign_r  <= 8'b0;
            div0_r   <= 8'b0;
            active_r <= 8'b0;
            cnt      <= 6'd0;
            cycles_r <= 6'd0;
            busy_r   <= 1'b0;
            valid_r  <= 1'b0;
            quotient <= 64'b0;
            remainder<= 64'b0;
            done_mask<= 8'b0;
        end
        else if (flush) begin
            busy_r   <= 1'b0;
            valid_r  <= 1'b0;
            done_mask<= 8'b0;
        end
        else begin
            valid_r <= 1'b0;
            if (!busy_r) begin
                if (start) begin
                    q         <= q_init;
                    rem       <= 72'b0;
                    dividend_r<= dividend;
                    div_ext_r <= div_ext;
                    sew_r     <= sew;
                    signed_r  <= signed_mode;
                    dsign_r   <= dsign;
                    vsign_r   <= vsign;
                    div0_r    <= div0;
                    active_r  <= active;
                    cycles_r  <= 6'd4 << sew;
                    cnt       <= 6'd0;
                    busy_r    <= 1'b1;
                end
            end
            else begin
                q   <= qB;
                rem <= rB;
                cnt <= cnt + 6'd1;
                if (cnt == (cycles_r - 6'd1)) begin
                    quotient  <= result_q;
                    remainder <= result_r;
                    done_mask <= active_r;
                    valid_r   <= 1'b1;
                    busy_r    <= 1'b0;
                end
            end
        end
    end

endmodule
