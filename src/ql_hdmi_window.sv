module ql_hdmi_window(
    input  wire        clk,
    input  wire        reset,
    input  wire [10:0] x,
    input  wire [9:0]  y,
    input  wire [2:0]  video_mode,
    input  wire        video_smooth,   // area mixing of neighbouring QL pixels
    input  wire [1:0]  video_scan,     // scanlines Off / Light / Medium / Strong

    output reg         visible,
    output reg         ql_area,
    output reg         ql_fetch_start,
    output reg  [7:0]  ql_fetch_y,
    output reg  [8:0]  ql_x,
    output reg  [7:0]  ql_wx,          // share of column ql_x + 1, in 1/256, one clock after ql_x
    output reg  [7:0]  ql_y,
    output reg  [8:0]  ql_ga,          // weight of line ql_y, in 1/256
    output reg  [8:0]  ql_gb           // weight of line ql_y + 1, in 1/256
);

    localparam [9:0] VISIBLE_H = 10'd720;

    // The original QL's pixels are not square. On a correctly adjusted CRT,
    // the complete active picture is approximately 4.4:3 rather than 4:3.
    // The 50/60 Hz variants use identical geometry; video_mode 3..5 only
    // changes the HDMI frame timing.
    reg [10:0] ql_left;
    reg [10:0] ql_width;
    reg [9:0] ql_top;
    reg [9:0] ql_height;

    always @* begin
        case (video_mode)
            3'd0, 3'd3: begin
                // Sharp gives every QL source column exactly two HDMI
                // pixels.  The vertical size retains the corrected QL pixel
                // aspect ratio; its fractional scaling is much less visible
                // than irregular character and stipple widths.
                ql_left = 11'd128;
                ql_width = 11'd1024;
                ql_top = 10'd11;
                ql_height = 10'd698;
            end
            3'd1, 3'd4: begin
                ql_left = 11'd218;
                ql_width = 11'd844;
                ql_top = 10'd72;
                ql_height = 10'd576;
            end
            default: begin
                // Fit keeps the complete QL raster away from the outermost
                // HDMI lines, which some televisions still hide as overscan.
                // 990/675 is exactly 4.4:3 and leaves an overscan-safe frame
                // of 22/23 lines plus 145 pixels on both horizontal sides.
                ql_left = 11'd145;
                ql_width = 11'd990;
                ql_top = 10'd22;
                ql_height = 10'd675;
            end
        endcase
    end

    wire [10:0] ql_right = ql_left + ql_width;
    wire [9:0] ql_bottom = ql_top + ql_height;
    wire in_ql_area = (x >= ql_left) && (x < ql_right) &&
                      (y >= ql_top) && (y < ql_bottom);

    // Fixed-ratio phase accumulators. Accumulating the 512x256 source
    // dimensions avoids dividers and gives a deterministic repetition phase.
    // An HDMI pixel is 512 units wide and a QL column ql_width units, so the
    // part of an HDMI pixel that lies in the next column is a number of
    // 1/512ths: with smoothing, that is the next column's share, without a
    // divider. Vertically, an HDMI line is 256 units and a QL line
    // ql_height units.
    reg [10:0] horizontal_phase;
    wire [11:0] horizontal_sum = {1'b0, horizontal_phase} + 12'd512;
    wire advance_x = horizontal_sum >= {1'b0, ql_width};

    // The share of the next column is computed one clock later, from the
    // registered phase of the pixel in ql_x: ql_wx arrives one clock after
    // ql_x (the scanout takes it a stage later). The pixel spans
    // [phase, phase + 512): its part past the column is phase - (width - 512).
    reg [10:0] width_less_512;
    always @(posedge clk)
        width_less_512 <= ql_width - 11'd512;
    wire [10:0] over_x = horizontal_phase - width_less_512;
    wire        straddle_x = horizontal_phase > width_less_512;

    reg [9:0] vertical_phase;
    wire [10:0] vertical_sum = {1'b0, vertical_phase} + 11'd256;
    wire advance_y = vertical_sum >= {1'b0, ql_height};
    wire [9:0] phase_after_y = advance_y ?
                               vertical_sum - {1'b0, ql_height} :
                               vertical_sum[9:0];
    wire [7:0] source_after_y = ql_y + {7'd0, advance_y};

    always @(posedge clk) begin
        if (reset) begin
            visible <= 1'b0;
            ql_area <= 1'b0;
            ql_fetch_start <= 1'b0;
            ql_fetch_y <= 8'd0;
            ql_x <= 9'd0;
            ql_wx <= 8'd0;
            ql_y <= 8'd0;
            horizontal_phase <= 11'd0;
            vertical_phase <= 10'd0;
        end else begin
            visible <= (x < 11'd1280) && (y < VISIBLE_H);
            ql_area <= in_ql_area;
            ql_fetch_start <= 1'b0;

            if (x == 11'd0) begin
                if (y == ql_top) begin
                    ql_y <= 8'd0;
                    vertical_phase <= 10'd0;
                end else if ((y > ql_top) && (y < ql_bottom)) begin
                    ql_y <= source_after_y;
                    vertical_phase <= phase_after_y;
                end

                // Four line buffers: an HDMI line may mix QL lines A and
                // A + 1, so A + 2 is fetched as soon as a line first shows A.
                // Every QL line spans more than two HDMI lines, which leaves
                // more than a full HDMI line for that fetch. Lines 0 and 1 are
                // fetched during the last two blanking lines.
                if (y == 10'd748) begin
                    ql_fetch_start <= 1'b1;
                    ql_fetch_y <= 8'd0;
                end else if (y == 10'd749) begin
                    ql_fetch_start <= 1'b1;
                    ql_fetch_y <= 8'd1;
                end else if (y == ql_top) begin
                    ql_fetch_start <= 1'b1;
                    ql_fetch_y <= 8'd2;
                end else if ((y > ql_top) && (y < ql_bottom) && advance_y &&
                             (source_after_y < 8'd254)) begin
                    ql_fetch_start <= 1'b1;
                    ql_fetch_y <= source_after_y + 8'd2;
                end
            end

            ql_wx <= (video_smooth && straddle_x) ? over_x[8:1] : 8'd0;

            if (x == ql_left) begin
                ql_x <= 9'd0;
                horizontal_phase <= 11'd0;
            end else if (in_ql_area) begin
                horizontal_phase <= advance_x ?
                                    horizontal_sum - {1'b0, ql_width} :
                                    horizontal_sum[10:0];
                if (advance_x && (ql_x != 9'd511))
                    ql_x <= ql_x + 9'd1;
            end
        end
    end

    //--- line weights ----------------------------------------------------------------------------
    // An HDMI line covers [q, q + 256) of QL line A, in units where a QL line
    // is ql_height long; past ql_height it continues into line A + 1 (B).
    //
    // Without scanlines: line A alone, or with smoothing each line in
    // proportion to the part it covers.
    //
    // With scanlines, each QL line has the brightness profile
    // f(v) = 1 - s * v^2, v = 2u / ql_height - 1 running from -1 to 1 across
    // the line, and an HDMI line gets the integral of f over the part it
    // covers: the light of every QL line is kept whatever the scale, and the
    // dark gaps follow the QL lines even though they are 2.25 to 2.73 HDMI
    // lines tall. The integral is u - s * ql_height / 6 * v^3, so per line
    // only two cubes are needed; they are computed once per HDMI line with
    // one shared multiplier while the line's left border is drawn.
    // s = 3/8, 6/8, 1 for Light, Medium, Strong (dark edges at 5/8, 2/8, 0).

    reg [15:0] recip;          // 2^24 / ql_height
    reg [15:0] k_scan;         // s * ql_height / 6 * 256
    always @(posedge clk) begin
        case (video_mode)
            3'd0, 3'd3: recip <= 16'd24036;
            3'd1, 3'd4: recip <= 16'd29127;
            default:    recip <= 16'd24855;
        endcase
        case (video_scan)
            2'd1:    k_scan <= {ql_height[9:0], 4'd0};                 // H * 16
            2'd2:    k_scan <= {ql_height[9:0], 5'd0};                 // H * 32
            default: begin                                             // H * 128 / 3
                case (video_mode)
                    3'd0, 3'd3: k_scan <= 16'd29781;
                    3'd1, 3'd4: k_scan <= 16'd24576;
                    default:    k_scan <= 16'd28800;
                endcase
            end
        endcase
    end

    // The line's geometry is registered at step 1 and used from step 2 on.
    wire [10:0] line_end   = {1'b0, vertical_phase} + 11'd256;
    wire        straddle_now = line_end > {1'b0, ql_height};
    wire [9:0]  len_b_now  = line_end[9:0] - ql_height;          // part in line B
    reg         straddle;
    reg  [9:0]  len_a, len_b;
    reg  [10:0] u_end;

    reg signed [17:0] op_a, op_b;
    reg signed [35:0] prod;
    always @(posedge clk)
        prod <= op_a * op_b;

    reg [4:0]  step;
    reg signed [17:0] v_q, v_e;
    reg signed [17:0] c_q, c_e;
    reg [8:0]  t_a, t_b;
    wire signed [35:0] prod_s9  = prod >>> 9;
    wire signed [35:0] prod_s15 = prod >>> 15;
    wire signed [35:0] prod_s23 = prod >>> 23;

    function [8:0] weight;
        input [9:0] len;
        input [8:0] dark;
        begin
            // len is at most 256; rounding may leave dark a little above it
            weight = ({1'b0, dark} >= len) ? 9'd0 : len[8:0] - dark;
        end
    endfunction

    always @(posedge clk) begin
        if (reset) begin
            step <= 5'd0;
            ql_ga <= 9'd256;
            ql_gb <= 9'd0;
            op_a <= 18'sd0;
            op_b <= 18'sd0;
        end else begin
            if (x == 11'd1)
                step <= 5'd1;
            else if (step != 5'd0)
                step <= step + 5'd1;

            case (step)
                5'd1: begin
                    straddle <= straddle_now;
                    len_b <= len_b_now;
                    len_a <= straddle_now ? ql_height - vertical_phase : 10'd256;
                    u_end <= straddle_now ? {1'b0, len_b_now} : line_end;
                    op_a <= $signed({7'd0, vertical_phase, 1'b0}) - $signed({8'd0, ql_height});
                    op_b <= $signed({2'b00, recip});
                end
                5'd2: begin
                    if (video_scan == 2'd0) begin
                        step <= 5'd0;
                        ql_ga <= (video_smooth && straddle) ? len_a[8:0] : 9'd256;
                        ql_gb <= (video_smooth && straddle) ? len_b[8:0] : 9'd0;
                    end
                end
                5'd3: begin                       // v(q)
                    v_q <= prod_s9[17:0];
                    op_a <= prod_s9[17:0];
                    op_b <= prod_s9[17:0];
                end
                5'd5: begin                       // v(q)^2
                    op_a <= prod_s15[17:0];
                    op_b <= v_q;
                end
                5'd7: begin                       // c(q) = v(q)^3
                    c_q <= prod_s15[17:0];
                    op_a <= $signed({6'd0, u_end, 1'b0}) - $signed({8'd0, ql_height});
                    op_b <= $signed({2'b00, recip});
                end
                5'd9: begin                       // v(end)
                    v_e <= prod_s9[17:0];
                    op_a <= prod_s9[17:0];
                    op_b <= prod_s9[17:0];
                end
                5'd11: begin
                    op_a <= prod_s15[17:0];
                    op_b <= v_e;
                end
                5'd13: begin                      // c(end); line A's dark part
                    c_e <= prod_s15[17:0];
                    op_a <= $signed({2'b00, k_scan});
                    op_b <= straddle ? 18'sd32768 - c_q : prod_s15[17:0] - c_q;
                end
                5'd15: begin                      // line B's dark part
                    t_a <= prod_s23[8:0];
                    op_a <= $signed({2'b00, k_scan});
                    op_b <= c_e + 18'sd32768;
                end
                5'd17:
                    t_b <= prod_s23[8:0];
                5'd18: begin
                    step <= 5'd0;
                    ql_ga <= weight(len_a, t_a);
                    ql_gb <= straddle ? weight(len_b, t_b) : 9'd0;
                end
                default: ;
            endcase
        end
    end

endmodule
