module ql_video_test(
    input  wire        clk_bus,
    input  wire        clk_pixel,
    input  wire        reset,
    input  wire        core_reset,
    input  wire [2:0]  video_mode,
    input  wire        video_smooth,    // bus domain: synchronized here
    input  wire [1:0]  video_scan,      // bus domain: synchronized here
    input  wire        snapshot_valid,
    input  wire [21:0] snapshot_base,
    input  wire        snapshot_buffer_select,
    output wire        scanout_buffer_select,
    output wire        membase_active,
    output wire [21:0] mem_addr,
    output wire        mem_rd,
    input  wire        mem_ready,
    input  wire        mem_data_valid,
    input  wire [15:0] mem_data,
    input  wire        mc_stat_wr,
    input  wire [7:0]  mc_stat_data,
    output wire [23:0] rgb,
    output wire        mode8_active,
    output wire        blank_active,
    output wire        flash_phase_active,
    output wire        ql_ce,
    output wire [9:0]  ql_h,
    output wire [9:0]  ql_v,
    output wire        ql_hs,
    output wire        ql_vs,
    output wire        ql_hblank,
    output wire        ql_vblank,
    output wire        ql_frame,
    output wire        fetch_underflow,
    output reg  [10:0] x,
    output reg  [9:0]  y
);

    // Both rates share the 74.25 MHz pixel clock. The PAL-compatible raster
    // uses 1977 clocks per line so its frame cadence closely tracks the
    // native 50.080 Hz QL raster; the 60 Hz compatibility mode remains VIC 4.
    wire video_60hz = video_mode >= 3'd3;
    wire [10:0] frame_w = video_60hz ? 11'd1650 : 11'd1977;
    localparam [9:0]  FRAME_H = 10'd750;

    wire visible_now;
    wire ql_area_now;
    wire ql_fetch_start_now;
    wire [7:0] ql_fetch_y_now;
    wire [8:0] ql_x_now;
    wire [7:0] ql_wx_now;
    wire [7:0] ql_y_now;
    wire [8:0] ql_ga_now;
    wire [8:0] ql_gb_now;

    // Smoothing and scanlines come from the companion's bus clock. A 2-bit
    // choice is taken once two samples agree.
    reg [2:0] smooth_sync = 3'd0;
    reg [1:0] scan_s1 = 2'd0, scan_s2 = 2'd0, scan_s3 = 2'd0, scan_hdmi = 2'd0;
    always @(posedge clk_pixel) begin
        smooth_sync <= {smooth_sync[1:0], video_smooth};
        scan_s1 <= video_scan;
        scan_s2 <= scan_s1;
        scan_s3 <= scan_s2;
        // Never feed the first synchronizer stage into a comparator.
        if (scan_s2 == scan_s3)
            scan_hdmi <= scan_s3;
    end

    // The scaler turns window coordinates into a pixel seven clocks later,
    // where the former nearest-neighbour path took two. The window therefore
    // runs on coordinates SCALER_LEAD pixels ahead of x / y, which keep their
    // former timing for the HDMI encoder and the overlay.
    localparam integer SCALER_LEAD = 5;
    reg [10:0] lead_x;
    reg [9:0]  lead_y;
    // lead_x / lead_y -> SCALER_LEAD - 1 delay stages -> x / y
    reg [10:0] delay_x [0:SCALER_LEAD - 2];
    reg [9:0]  delay_y [0:SCALER_LEAD - 2];

    ql_hdmi_window hdmi_window (
        .clk(clk_pixel),
        .reset(reset),
        .x(lead_x),
        .y(lead_y),
        .video_mode(video_mode),
        .video_smooth(smooth_sync[2]),
        .video_scan(scan_hdmi),
        .visible(visible_now),
        .ql_area(ql_area_now),
        .ql_fetch_start(ql_fetch_start_now),
        .ql_fetch_y(ql_fetch_y_now),
        .ql_x(ql_x_now),
        .ql_wx(ql_wx_now),
        .ql_y(ql_y_now),
        .ql_ga(ql_ga_now),
        .ql_gb(ql_gb_now)
    );

    integer stage;
    always @(posedge clk_pixel) begin
        if (reset) begin
            lead_x <= SCALER_LEAD;
            lead_y <= 10'd0;
            for (stage = 0; stage < SCALER_LEAD - 1; stage = stage + 1) begin
                delay_x[stage] <= SCALER_LEAD - 1 - stage;
                delay_y[stage] <= 10'd0;
            end
            x <= 11'd0;
            y <= 10'd0;
        end else begin
            if (lead_x >= frame_w - 1'b1) begin
                lead_x <= 11'd0;
                if (lead_y == FRAME_H - 1'b1) begin
                    lead_y <= 10'd0;
                end else begin
                    lead_y <= lead_y + 10'd1;
                end
            end else begin
                lead_x <= lead_x + 11'd1;
            end
            delay_x[0] <= lead_x;
            delay_y[0] <= lead_y;
            for (stage = 1; stage < SCALER_LEAD - 1; stage = stage + 1) begin
                delay_x[stage] <= delay_x[stage - 1];
                delay_y[stage] <= delay_y[stage - 1];
            end
            x <= delay_x[SCALER_LEAD - 2];
            y <= delay_y[SCALER_LEAD - 2];
        end
    end

    wire video_membase;
    wire video_ntsc;
    wire [21:0] live_frame_base = video_membase ?
                                        22'h014000 : 22'h010000;
    wire [21:0] selected_frame_base = snapshot_valid ?
                                            snapshot_base : live_frame_base;
    assign membase_active = video_membase;

    ql_zx8301 zx8301 (
        .reset(reset),
        .core_reset(core_reset),
        .clk_pixel(clk_pixel),
        .clk_bus(clk_bus),
        .cpu_cs(mc_stat_wr),
        .cpu_data(mc_stat_data),
        .visible(visible_now),
        .ql_area(ql_area_now),
        .ql_fetch_start(ql_fetch_start_now),
        .ql_fetch_y(ql_fetch_y_now),
        .ql_x(ql_x_now),
        .ql_wx(ql_wx_now),
        .ql_y(ql_y_now),
        .ql_ga(ql_ga_now),
        .ql_gb(ql_gb_now),
        .frame_base(selected_frame_base),
        .frame_buffer_select(snapshot_valid ? snapshot_buffer_select : 1'b0),
        .addr(mem_addr),
        .rd(mem_rd),
        .rd_ready(mem_ready),
        .din_valid(mem_data_valid),
        .din(mem_data),
        .fetch_underflow(fetch_underflow),
        .scanout_buffer_select(scanout_buffer_select),
        .mode8(mode8_active),
        .blank(blank_active),
        .flash_phase_active(flash_phase_active),
        .membase(video_membase),
        .ntsc(video_ntsc),
        .native_ce(ql_ce),
        .native_h(ql_h),
        .native_v(ql_v),
        .native_hs(ql_hs),
        .native_vs(ql_vs),
        .native_hblank(ql_hblank),
        .native_vblank(ql_vblank),
        .native_frame(ql_frame),
        .rgb(rgb)
    );

endmodule
