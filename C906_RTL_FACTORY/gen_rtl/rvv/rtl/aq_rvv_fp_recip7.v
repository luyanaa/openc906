//======================================================================
// aq_rvv_fp_recip7.v -- vfrec7.v / vfrsqrt7.v element approximation
//
// Port of the Spike SoftFloat recip7/rsqrte7 algorithm (7-bit lookup
// table, subnormal normalization, dynamic rounding-mode handling of the
// reciprocal abnormal-overflow boundary).  mode=0 is vfrec7, mode=1 is
// vfrsqrt7.  Canonical positive qNaN is produced for NaN outputs.
//======================================================================
module aq_rvv_fp_recip7 #(
    parameter EXP_W  = 8,
    parameter FRAC_W = 23
)(
    input  [EXP_W+FRAC_W:0] a_fp,
    input  [2:0]            rm,
    input                   mode,
    output reg [EXP_W+FRAC_W:0] result,
    output reg [4:0]           fflags
);
    localparam integer W = EXP_W + FRAC_W + 1;
    localparam [63:0] M64 = 64'hffff_ffff_ffff_ffff;
    localparam [63:0] HALF_MASK = (64'd1 << (EXP_W-1)) - 64'd1;
    localparam [63:0] FRAC_MASK = (64'd1 << FRAC_W) - 64'd1;

    wire s = a_fp[W-1];
    wire [EXP_W-1:0] ef = a_fp[FRAC_W +: EXP_W];
    wire [FRAC_W-1:0] ff = a_fp[FRAC_W-1:0];
    wire ez = ~|ef;
    wire emax = &ef;
    wire fz = ~|ff;
    wire is_nan = emax & ~fz;
    wire is_snan = is_nan & ~ff[FRAC_W-1];
    wire is_inf = emax & fz;
    wire is_zero = ez & fz;
    wire is_sub = ez & ~fz;

    function [6:0] tab_rec;
        input [6:0] idx;
        begin
            case (idx)
            7'd0: tab_rec = 7'd127;
            7'd1: tab_rec = 7'd125;
            7'd2: tab_rec = 7'd123;
            7'd3: tab_rec = 7'd121;
            7'd4: tab_rec = 7'd119;
            7'd5: tab_rec = 7'd117;
            7'd6: tab_rec = 7'd116;
            7'd7: tab_rec = 7'd114;
            7'd8: tab_rec = 7'd112;
            7'd9: tab_rec = 7'd110;
            7'd10: tab_rec = 7'd109;
            7'd11: tab_rec = 7'd107;
            7'd12: tab_rec = 7'd105;
            7'd13: tab_rec = 7'd104;
            7'd14: tab_rec = 7'd102;
            7'd15: tab_rec = 7'd100;
            7'd16: tab_rec = 7'd99;
            7'd17: tab_rec = 7'd97;
            7'd18: tab_rec = 7'd96;
            7'd19: tab_rec = 7'd94;
            7'd20: tab_rec = 7'd93;
            7'd21: tab_rec = 7'd91;
            7'd22: tab_rec = 7'd90;
            7'd23: tab_rec = 7'd88;
            7'd24: tab_rec = 7'd87;
            7'd25: tab_rec = 7'd85;
            7'd26: tab_rec = 7'd84;
            7'd27: tab_rec = 7'd83;
            7'd28: tab_rec = 7'd81;
            7'd29: tab_rec = 7'd80;
            7'd30: tab_rec = 7'd79;
            7'd31: tab_rec = 7'd77;
            7'd32: tab_rec = 7'd76;
            7'd33: tab_rec = 7'd75;
            7'd34: tab_rec = 7'd74;
            7'd35: tab_rec = 7'd72;
            7'd36: tab_rec = 7'd71;
            7'd37: tab_rec = 7'd70;
            7'd38: tab_rec = 7'd69;
            7'd39: tab_rec = 7'd68;
            7'd40: tab_rec = 7'd66;
            7'd41: tab_rec = 7'd65;
            7'd42: tab_rec = 7'd64;
            7'd43: tab_rec = 7'd63;
            7'd44: tab_rec = 7'd62;
            7'd45: tab_rec = 7'd61;
            7'd46: tab_rec = 7'd60;
            7'd47: tab_rec = 7'd59;
            7'd48: tab_rec = 7'd58;
            7'd49: tab_rec = 7'd57;
            7'd50: tab_rec = 7'd56;
            7'd51: tab_rec = 7'd55;
            7'd52: tab_rec = 7'd54;
            7'd53: tab_rec = 7'd53;
            7'd54: tab_rec = 7'd52;
            7'd55: tab_rec = 7'd51;
            7'd56: tab_rec = 7'd50;
            7'd57: tab_rec = 7'd49;
            7'd58: tab_rec = 7'd48;
            7'd59: tab_rec = 7'd47;
            7'd60: tab_rec = 7'd46;
            7'd61: tab_rec = 7'd45;
            7'd62: tab_rec = 7'd44;
            7'd63: tab_rec = 7'd43;
            7'd64: tab_rec = 7'd42;
            7'd65: tab_rec = 7'd41;
            7'd66: tab_rec = 7'd40;
            7'd67: tab_rec = 7'd40;
            7'd68: tab_rec = 7'd39;
            7'd69: tab_rec = 7'd38;
            7'd70: tab_rec = 7'd37;
            7'd71: tab_rec = 7'd36;
            7'd72: tab_rec = 7'd35;
            7'd73: tab_rec = 7'd35;
            7'd74: tab_rec = 7'd34;
            7'd75: tab_rec = 7'd33;
            7'd76: tab_rec = 7'd32;
            7'd77: tab_rec = 7'd31;
            7'd78: tab_rec = 7'd31;
            7'd79: tab_rec = 7'd30;
            7'd80: tab_rec = 7'd29;
            7'd81: tab_rec = 7'd28;
            7'd82: tab_rec = 7'd28;
            7'd83: tab_rec = 7'd27;
            7'd84: tab_rec = 7'd26;
            7'd85: tab_rec = 7'd25;
            7'd86: tab_rec = 7'd25;
            7'd87: tab_rec = 7'd24;
            7'd88: tab_rec = 7'd23;
            7'd89: tab_rec = 7'd23;
            7'd90: tab_rec = 7'd22;
            7'd91: tab_rec = 7'd21;
            7'd92: tab_rec = 7'd21;
            7'd93: tab_rec = 7'd20;
            7'd94: tab_rec = 7'd19;
            7'd95: tab_rec = 7'd19;
            7'd96: tab_rec = 7'd18;
            7'd97: tab_rec = 7'd17;
            7'd98: tab_rec = 7'd17;
            7'd99: tab_rec = 7'd16;
            7'd100: tab_rec = 7'd15;
            7'd101: tab_rec = 7'd15;
            7'd102: tab_rec = 7'd14;
            7'd103: tab_rec = 7'd14;
            7'd104: tab_rec = 7'd13;
            7'd105: tab_rec = 7'd12;
            7'd106: tab_rec = 7'd12;
            7'd107: tab_rec = 7'd11;
            7'd108: tab_rec = 7'd11;
            7'd109: tab_rec = 7'd10;
            7'd110: tab_rec = 7'd9;
            7'd111: tab_rec = 7'd9;
            7'd112: tab_rec = 7'd8;
            7'd113: tab_rec = 7'd8;
            7'd114: tab_rec = 7'd7;
            7'd115: tab_rec = 7'd7;
            7'd116: tab_rec = 7'd6;
            7'd117: tab_rec = 7'd5;
            7'd118: tab_rec = 7'd5;
            7'd119: tab_rec = 7'd4;
            7'd120: tab_rec = 7'd4;
            7'd121: tab_rec = 7'd3;
            7'd122: tab_rec = 7'd3;
            7'd123: tab_rec = 7'd2;
            7'd124: tab_rec = 7'd2;
            7'd125: tab_rec = 7'd1;
            7'd126: tab_rec = 7'd1;
            7'd127: tab_rec = 7'd0;
            default: tab_rec = 7'd0;
            endcase
        end
    endfunction

    function [6:0] tab_rsqrt;
        input [6:0] idx;
        begin
            case (idx)
            7'd0: tab_rsqrt = 7'd52;
            7'd1: tab_rsqrt = 7'd51;
            7'd2: tab_rsqrt = 7'd50;
            7'd3: tab_rsqrt = 7'd48;
            7'd4: tab_rsqrt = 7'd47;
            7'd5: tab_rsqrt = 7'd46;
            7'd6: tab_rsqrt = 7'd44;
            7'd7: tab_rsqrt = 7'd43;
            7'd8: tab_rsqrt = 7'd42;
            7'd9: tab_rsqrt = 7'd41;
            7'd10: tab_rsqrt = 7'd40;
            7'd11: tab_rsqrt = 7'd39;
            7'd12: tab_rsqrt = 7'd38;
            7'd13: tab_rsqrt = 7'd36;
            7'd14: tab_rsqrt = 7'd35;
            7'd15: tab_rsqrt = 7'd34;
            7'd16: tab_rsqrt = 7'd33;
            7'd17: tab_rsqrt = 7'd32;
            7'd18: tab_rsqrt = 7'd31;
            7'd19: tab_rsqrt = 7'd30;
            7'd20: tab_rsqrt = 7'd30;
            7'd21: tab_rsqrt = 7'd29;
            7'd22: tab_rsqrt = 7'd28;
            7'd23: tab_rsqrt = 7'd27;
            7'd24: tab_rsqrt = 7'd26;
            7'd25: tab_rsqrt = 7'd25;
            7'd26: tab_rsqrt = 7'd24;
            7'd27: tab_rsqrt = 7'd23;
            7'd28: tab_rsqrt = 7'd23;
            7'd29: tab_rsqrt = 7'd22;
            7'd30: tab_rsqrt = 7'd21;
            7'd31: tab_rsqrt = 7'd20;
            7'd32: tab_rsqrt = 7'd19;
            7'd33: tab_rsqrt = 7'd19;
            7'd34: tab_rsqrt = 7'd18;
            7'd35: tab_rsqrt = 7'd17;
            7'd36: tab_rsqrt = 7'd16;
            7'd37: tab_rsqrt = 7'd16;
            7'd38: tab_rsqrt = 7'd15;
            7'd39: tab_rsqrt = 7'd14;
            7'd40: tab_rsqrt = 7'd14;
            7'd41: tab_rsqrt = 7'd13;
            7'd42: tab_rsqrt = 7'd12;
            7'd43: tab_rsqrt = 7'd12;
            7'd44: tab_rsqrt = 7'd11;
            7'd45: tab_rsqrt = 7'd10;
            7'd46: tab_rsqrt = 7'd10;
            7'd47: tab_rsqrt = 7'd9;
            7'd48: tab_rsqrt = 7'd9;
            7'd49: tab_rsqrt = 7'd8;
            7'd50: tab_rsqrt = 7'd7;
            7'd51: tab_rsqrt = 7'd7;
            7'd52: tab_rsqrt = 7'd6;
            7'd53: tab_rsqrt = 7'd6;
            7'd54: tab_rsqrt = 7'd5;
            7'd55: tab_rsqrt = 7'd4;
            7'd56: tab_rsqrt = 7'd4;
            7'd57: tab_rsqrt = 7'd3;
            7'd58: tab_rsqrt = 7'd3;
            7'd59: tab_rsqrt = 7'd2;
            7'd60: tab_rsqrt = 7'd2;
            7'd61: tab_rsqrt = 7'd1;
            7'd62: tab_rsqrt = 7'd1;
            7'd63: tab_rsqrt = 7'd0;
            7'd64: tab_rsqrt = 7'd127;
            7'd65: tab_rsqrt = 7'd125;
            7'd66: tab_rsqrt = 7'd123;
            7'd67: tab_rsqrt = 7'd121;
            7'd68: tab_rsqrt = 7'd119;
            7'd69: tab_rsqrt = 7'd118;
            7'd70: tab_rsqrt = 7'd116;
            7'd71: tab_rsqrt = 7'd114;
            7'd72: tab_rsqrt = 7'd113;
            7'd73: tab_rsqrt = 7'd111;
            7'd74: tab_rsqrt = 7'd109;
            7'd75: tab_rsqrt = 7'd108;
            7'd76: tab_rsqrt = 7'd106;
            7'd77: tab_rsqrt = 7'd105;
            7'd78: tab_rsqrt = 7'd103;
            7'd79: tab_rsqrt = 7'd102;
            7'd80: tab_rsqrt = 7'd100;
            7'd81: tab_rsqrt = 7'd99;
            7'd82: tab_rsqrt = 7'd97;
            7'd83: tab_rsqrt = 7'd96;
            7'd84: tab_rsqrt = 7'd95;
            7'd85: tab_rsqrt = 7'd93;
            7'd86: tab_rsqrt = 7'd92;
            7'd87: tab_rsqrt = 7'd91;
            7'd88: tab_rsqrt = 7'd90;
            7'd89: tab_rsqrt = 7'd88;
            7'd90: tab_rsqrt = 7'd87;
            7'd91: tab_rsqrt = 7'd86;
            7'd92: tab_rsqrt = 7'd85;
            7'd93: tab_rsqrt = 7'd84;
            7'd94: tab_rsqrt = 7'd83;
            7'd95: tab_rsqrt = 7'd82;
            7'd96: tab_rsqrt = 7'd80;
            7'd97: tab_rsqrt = 7'd79;
            7'd98: tab_rsqrt = 7'd78;
            7'd99: tab_rsqrt = 7'd77;
            7'd100: tab_rsqrt = 7'd76;
            7'd101: tab_rsqrt = 7'd75;
            7'd102: tab_rsqrt = 7'd74;
            7'd103: tab_rsqrt = 7'd73;
            7'd104: tab_rsqrt = 7'd72;
            7'd105: tab_rsqrt = 7'd71;
            7'd106: tab_rsqrt = 7'd70;
            7'd107: tab_rsqrt = 7'd70;
            7'd108: tab_rsqrt = 7'd69;
            7'd109: tab_rsqrt = 7'd68;
            7'd110: tab_rsqrt = 7'd67;
            7'd111: tab_rsqrt = 7'd66;
            7'd112: tab_rsqrt = 7'd65;
            7'd113: tab_rsqrt = 7'd64;
            7'd114: tab_rsqrt = 7'd63;
            7'd115: tab_rsqrt = 7'd63;
            7'd116: tab_rsqrt = 7'd62;
            7'd117: tab_rsqrt = 7'd61;
            7'd118: tab_rsqrt = 7'd60;
            7'd119: tab_rsqrt = 7'd59;
            7'd120: tab_rsqrt = 7'd59;
            7'd121: tab_rsqrt = 7'd58;
            7'd122: tab_rsqrt = 7'd57;
            7'd123: tab_rsqrt = 7'd56;
            7'd124: tab_rsqrt = 7'd56;
            7'd125: tab_rsqrt = 7'd55;
            7'd126: tab_rsqrt = 7'd54;
            7'd127: tab_rsqrt = 7'd53;
            default: tab_rsqrt = 7'd0;
            endcase
        end
    endfunction

    function [5:0] lzc_frac;
        input [FRAC_W-1:0] x;
        integer i;
        reg found;
        begin
            lzc_frac = FRAC_W[5:0];
            found = 1'b0;
            for (i = FRAC_W-1; i >= 0; i = i - 1)
                if (!found && x[i]) begin
                    lzc_frac = FRAC_W[5:0] - 6'd1 - i[5:0];
                    found = 1'b1;
                end
        end
    endfunction

    reg [63:0] exp64, sig64, out_sig64, out_exp64, res64;
    reg [6:0] idx;
    reg [5:0] lz;
    reg sub, abnormal;
    reg [W-1:0] qnan, inf_sign, zero_sign, maxpre;
    reg [63:0] frac_ext;

    always @(*) begin
        result = {W{1'b0}};
        fflags = 5'b0;
        exp64 = 64'd0;
        sig64 = 64'd0;
        out_sig64 = 64'd0;
        out_exp64 = 64'd0;
        res64 = 64'd0;
        idx = 7'd0;
        lz = 6'd0;
        sub = 1'b0;
        abnormal = 1'b0;
        frac_ext = 64'd0;
        qnan = {1'b0, {EXP_W{1'b1}}, 1'b1, {(FRAC_W-1){1'b0}}};
        inf_sign = {s, {EXP_W{1'b1}}, {FRAC_W{1'b0}}};
        zero_sign = {s, {EXP_W{1'b0}}, {FRAC_W{1'b0}}};
        maxpre = {s, {EXP_W{1'b1}}, {FRAC_W{1'b0}}};

        if (mode) begin
            // vfrsqrt7
            if (is_nan) begin
                result = qnan;
                fflags = {is_snan, 4'b0};
            end else if (is_zero) begin
                result = inf_sign;
                fflags = 5'b01000;  // DZ
            end else if (s) begin
                // negative nonzero including -Inf
                result = qnan;
                fflags = 5'b10000;  // NV
            end else if (is_inf) begin
                result = {W{1'b0}};
            end else begin
                sub = is_sub;
                if (sub) begin
                    lz = lzc_frac(ff);
                    exp64 = 64'd0 - {58'd0, lz};
                    frac_ext = {{(64-FRAC_W){1'b0}}, ff};
                    sig64 = (frac_ext << (lz + 1)) & FRAC_MASK;
                end else begin
                    exp64 = {{(64-EXP_W){1'b0}}, ef};
                    sig64 = {{(64-FRAC_W){1'b0}}, ff};
                end
                idx = 7'd0;
                idx[6] = exp64[0];
                idx[5:0] = sig64[FRAC_W-1 -: 6];
                out_sig64 = ({57'd0, tab_rsqrt(idx)} << (FRAC_W - 7));
                out_exp64 = (64'd3 * HALF_MASK + (~exp64)) & M64;
                out_exp64 = out_exp64 >> 1;
                res64 = ((out_exp64 << FRAC_W) & M64) |
                        (out_sig64 & FRAC_MASK);
                result = res64[W-1:0];
            end
        end else begin
            // vfrec7
            if (is_nan) begin
                result = qnan;
                fflags = {is_snan, 4'b0};
            end else if (is_inf) begin
                result = zero_sign;
            end else if (is_zero) begin
                result = inf_sign;
                fflags = 5'b01000;  // DZ
            end else begin
                sub = is_sub;
                if (sub) begin
                    lz = lzc_frac(ff);
                    exp64 = 64'd0 - {58'd0, lz};
                    frac_ext = {{(64-FRAC_W){1'b0}}, ff};
                    sig64 = (frac_ext << (lz + 1)) & FRAC_MASK;
                end else begin
                    exp64 = {{(64-EXP_W){1'b0}}, ef};
                    sig64 = {{(64-FRAC_W){1'b0}}, ff};
                end
                abnormal = sub && (exp64 != 64'd0) && (exp64 != M64);
                if (abnormal) begin
                    fflags = 5'b00101;  // OF | NX
                    if (rm == 3'd1 || (rm == 3'd2 && !s) ||
                        (rm == 3'd3 && s))
                        result = maxpre - {{(W-1){1'b0}}, 1'b1};
                    else
                        result = inf_sign;
                end else begin
                    idx = sig64[FRAC_W-1 -: 7];
                    out_sig64 = ({57'd0, tab_rec(idx)} << (FRAC_W - 7));
                    out_exp64 = (64'd2 * HALF_MASK + (~exp64)) & M64;
                    if (out_exp64 == 64'd0 || out_exp64 == M64) begin
                        out_sig64 = (out_sig64 >> 1) |
                                    (64'd1 << (FRAC_W-1));
                        if (out_exp64 == M64) begin
                            out_sig64 = out_sig64 >> 1;
                            out_exp64 = 64'd0;
                        end
                    end
                    res64 = ({63'd0, s} << (EXP_W+FRAC_W)) |
                            ((out_exp64 << FRAC_W) & M64) |
                            (out_sig64 & FRAC_MASK);
                    result = res64[W-1:0];
                end
            end
        end
    end
endmodule
