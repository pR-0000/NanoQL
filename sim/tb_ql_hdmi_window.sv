`timescale 1ns/1ps

module tb_ql_hdmi_window;
    reg clk = 1'b0;
    reg reset = 1'b1;
    reg [10:0] x = 11'd0;
    reg [9:0] y = 10'd0;
    reg [2:0] video_mode = 3'd0;
    reg video_smooth = 1'b0;
    reg [1:0] video_scan = 2'd0;
    wire visible;
    wire ql_area;
    wire ql_fetch_start;
    wire [7:0] ql_fetch_y;
    wire [8:0] ql_x;
    wire [7:0] ql_y;
    wire [7:0] ql_wx;
    wire [8:0] ql_ga, ql_gb;
    integer straddles;

    always #5 clk = ~clk;

    ql_hdmi_window dut (
        .clk(clk), .reset(reset), .x(x), .y(y),
        .video_mode(video_mode), .video_smooth(video_smooth),
        .video_scan(video_scan), .visible(visible), .ql_area(ql_area),
        .ql_fetch_start(ql_fetch_start), .ql_fetch_y(ql_fetch_y),
        .ql_x(ql_x), .ql_wx(ql_wx), .ql_y(ql_y), .ql_ga(ql_ga), .ql_gb(ql_gb)
    );

    task automatic tick;
        begin
            @(posedge clk);
            #1;
        end
    endtask

    task automatic check_profile;
        input [2:0] mode;
        input [10:0] left;
        input [10:0] width;
        input [9:0] top;
        input [9:0] height;
        integer index;
        begin
            video_mode = 3'd7;
            reset = 1'b1;
            tick();
            reset = 1'b0;
            video_mode = mode;

            y = top;
            x = left;
            tick();
            straddles = 0;
            if (ql_x != 9'd0 || ql_y != 8'd0)
                $fatal(1, "mode %0d did not start at source 0,0", mode);

            for (index = 1; index < width; index = index + 1) begin
                x = left + index;
                tick();
                if (((mode == 3'd0) || (mode == 3'd3)) &&
                    (ql_x != (index >> 1)))
                    $fatal(1, "Sharp mode %0d is not exactly 2x at output x=%0d, source x=%0d",
                           mode, index, ql_x);
                if (ql_wx != 8'd0)
                    straddles = straddles + 1;
                if (!video_smooth && (ql_wx != 8'd0))
                    $fatal(1, "mode %0d mixes columns without smoothing", mode);
                if ((index == 1) && (ql_x == 9'd0) && (width == 11'd512))
                    $fatal(1, "mode %0d scaler did not advance at x=%0d, left=%0d width=%0d area=%0d phase=%0d sum=%0d",
                           mode, x, dut.ql_left, dut.ql_width, dut.in_ql_area,
                           dut.horizontal_phase, dut.horizontal_sum);
            end
            if (ql_x != 9'd511)
                $fatal(1, "mode %0d ended at source x=%0d", mode, ql_x);
            // Sharp's x 2 never straddles; the fractional widths do, with
            // smoothing on, at most once per source column.
            if (video_smooth && ((mode == 3'd0) || (mode == 3'd3)) && (straddles != 0))
                $fatal(1, "Sharp mode %0d straddles %0d columns", mode, straddles);
            if (video_smooth && (mode != 3'd0) && (mode != 3'd3) &&
                ((straddles == 0) || (straddles > 511)))
                $fatal(1, "mode %0d straddles %0d columns", mode, straddles);

            x = 11'd0;
            for (index = 1; index < height; index = index + 1) begin
                y = top + index;
                tick();
            end
            if (ql_y != 8'd255)
                $fatal(1, "mode %0d ended at source y=%0d", mode, ql_y);
        end
    endtask

    initial begin
        check_profile(3'd0, 11'd128, 11'd1024, 10'd11, 10'd698);
        check_profile(3'd1, 11'd218, 11'd844, 10'd72, 10'd576);
        check_profile(3'd2, 11'd145, 11'd990, 10'd22, 10'd675);
        check_profile(3'd3, 11'd128, 11'd1024, 10'd11, 10'd698);
        check_profile(3'd4, 11'd218, 11'd844, 10'd72, 10'd576);
        check_profile(3'd5, 11'd145, 11'd990, 10'd22, 10'd675);
        video_smooth = 1'b1;
        check_profile(3'd0, 11'd128, 11'd1024, 10'd11, 10'd698);
        check_profile(3'd1, 11'd218, 11'd844, 10'd72, 10'd576);
        check_profile(3'd2, 11'd145, 11'd990, 10'd22, 10'd675);
        $display("PASS: 720p50/60 QL windows cover 512x256 and Sharp is exact 2x horizontally");
        $finish;
    end
endmodule
