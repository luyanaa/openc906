//======================================================================
// aq_rvv_divsqrt_core.v -- P2v-4 shared unsigned divide/sqrt recurrence
//
// One recurrence datapath serves:
//   mode 0 : W-bit unsigned division, two restoring bits/cycle
//   mode 1 : integer square root of a W-bit radicand, one root bit/cycle
//
// The iteration count is W/2 either way.  Division shifts the quotient
// and subtracts the divisor; square root shifts the remainder by two and
// subtracts (root<<2)|1.  The same wide remainder/root registers are
// reused.  Signed integer signs and FP exponent/round/special cases are
// outside this core (see the next P2v-4 stage).
//======================================================================
module aq_rvv_divsqrt_core #(
    parameter W  = 64,
    parameter CW = 6
)(
    input               rvv_clk,
    input               cpurst_b,
    input               flush,
    input               start,
    input               mode,       // 0=divide, 1=sqrt
    input  [W-1:0]      dividend,   // divide: dividend, sqrt: radicand
    input  [W-1:0]      divisor,
    output reg [W-1:0]  quotient,   // sqrt: root in low W/2
    output reg [W-1:0]  remainder,
    output reg          valid,
    output              busy,
    output              start_ready
);
    localparam IW = W/2;
    localparam integer LAST_I = IW - 1;
    localparam [CW-1:0] LAST_CNT = LAST_I[CW-1:0];

    reg        busy_r;
    reg        mode_r;
    reg [W+1:0] rem;
    reg [W-1:0] q, d, rad;
    reg [CW-1:0] cnt;

    assign busy = busy_r;
    assign start_ready = ~busy_r;

    // division: two restoring steps per cycle
    wire [W:0] ra = {rem[W-1:0], q[W-1]};
    wire [W-1:0] qa = {q[W-2:0], 1'b0};
    wire gea = ({1'b0, ra} >= {2'b0, d});
    wire [W:0] rema = gea ? (ra - d) : ra;
    wire [W-1:0] qa_eff = gea ? {qa[W-1:1], 1'b1} : qa;

    wire [W:0] rb = {rema[W-1:0], qa_eff[W-1]};
    wire [W-1:0] qb = {qa_eff[W-2:0], 1'b0};
    wire geb = ({1'b0, rb} >= {2'b0, d});
    wire [W:0] remb = geb ? (rb - d) : rb;
    wire [W-1:0] qb_eff = geb ? {qb[W-1:1], 1'b1} : qb;

    // sqrt: rem=(rem<<2)|top2(rad); trial=(root<<2)|1
    wire [1:0] radbits = rad[W-1:W-2];
    wire [W+1:0] rems = {rem[W-1:0], radbits};
    wire [W+1:0] trial = ({{2{1'b0}}, q} << 2) | 1;
    wire ges = (rems >= trial);
    wire [W+1:0] rems_eff = ges ? (rems - trial) : rems;
    wire [W-1:0] qs_eff = {q[W-2:0], ges};

    always @(posedge rvv_clk or negedge cpurst_b) begin
        if (!cpurst_b) begin
            busy_r <= 1'b0;
            mode_r <= 1'b0;
            rem <= {(W+2){1'b0}};
            q <= {W{1'b0}};
            d <= {W{1'b0}};
            rad <= {W{1'b0}};
            cnt <= {CW{1'b0}};
            quotient <= {W{1'b0}};
            remainder <= {W{1'b0}};
            valid <= 1'b0;
        end
        else if (flush) begin
            busy_r <= 1'b0;
            valid <= 1'b0;
        end
        else begin
            valid <= 1'b0;
            if (!busy_r) begin
                if (start) begin
                    mode_r <= mode;
                    d <= divisor;
                    if (mode) begin
                        q <= {W{1'b0}};
                        rad <= dividend;
                    end else begin
                        q <= dividend;
                        rad <= {W{1'b0}};
                    end
                    rem <= {(W+2){1'b0}};
                    cnt <= {CW{1'b0}};
                    busy_r <= 1'b1;
                end
            end
            else begin
                if (!mode_r) begin
                    rem <= {1'b0, remb};
                    q <= qb_eff;
                end
                else begin
                    rem <= rems_eff;
                    q <= qs_eff;
                    rad <= rad << 2;
                end
                cnt <= cnt + {{(CW-1){1'b0}},1'b1};
                if (cnt == LAST_CNT) begin
                    if (!mode_r) begin
                        quotient <= qb_eff;
                        remainder <= remb[W-1:0];
                    end else begin
                        quotient <= qs_eff;
                        remainder <= rems_eff[W-1:0];
                    end
                    valid <= 1'b1;
                    busy_r <= 1'b0;
                end
            end
        end
    end
endmodule
