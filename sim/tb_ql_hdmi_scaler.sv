`timescale 1ps/1ps

// Renders a QL test screen through ql_video_test (window, line fetch,
// decoder, scaler) and writes the second HDMI frame to a 24-bit PPM.
// Plusargs: +mode=0..5 +smooth=0|1 +scan=0..3 +mode8=0|1 +flash=0|1
// +out=file.ppm. Without +out it only checks that every line was fetched in
// time (no magenta underflow pixel).
module tb_ql_hdmi_scaler;
    reg clk_bus = 1'b0;
    reg clk_pixel = 1'b0;
    reg reset = 1'b1;

    always #10417 clk_bus = ~clk_bus;     // 48 MHz
    always #6734 clk_pixel = ~clk_pixel;  // 74.25 MHz

    integer mode_arg, smooth_arg, scan_arg, mode8_arg, flash_arg, ready_pct;
    reg [1023:0] out_name;
    reg write_ppm;
    reg args_ready = 1'b0;
    initial begin
        if (!$value$plusargs("mode=%d", mode_arg)) mode_arg = 0;
        if (!$value$plusargs("smooth=%d", smooth_arg)) smooth_arg = 0;
        if (!$value$plusargs("scan=%d", scan_arg)) scan_arg = 0;
        if (!$value$plusargs("mode8=%d", mode8_arg)) mode8_arg = 0;
        if (!$value$plusargs("flash=%d", flash_arg)) flash_arg = 0;
        // +ready=N: the SDRAM accepts a video read on N % of the clocks
        if (!$value$plusargs("ready=%d", ready_pct)) ready_pct = 100;
        write_ppm = $value$plusargs("out=%s", out_name);
        args_ready = 1'b1;
    end

    // QL screen, 64 words a line
    reg [15:0] screen [0:16383];
    integer sx, sy, w, i;
    reg [7:0] hi, lo;
    reg g, r;
    initial begin
        wait (args_ready);
        for (sy = 0; sy < 256; sy = sy + 1)
            for (w = 0; w < 64; w = w + 1) begin
                hi = 8'd0;
                lo = 8'd0;
                if (mode8_arg != 0) begin
                    // eight colour bars, 32 pixels (8 words) each; flash bit
                    // on the first pixel of bar 2 in the lower half
                    for (i = 0; i < 4; i = i + 1) begin
                        sx = w * 4 + i;
                        hi[7 - 2 * i] = (sx / 32) >> 2 & 1;          // G
                        lo[7 - 2 * i] = (sx / 32) >> 1 & 1;          // R
                        lo[6 - 2 * i] = (sx / 32) & 1;               // B
                        if (sy >= 128 && (sx == 64 || sx == 160))
                            hi[6 - 2 * i] = 1'b1;                    // F
                        if (sy % 20 == 0) begin                      // thin white lines
                            hi[7 - 2 * i] = 1'b1; lo[7 - 2 * i] = 1'b1; lo[6 - 2 * i] = 1'b1;
                        end
                    end
                end else begin
                    for (i = 0; i < 8; i = i + 1) begin
                        sx = w * 8 + i;
                        g = 1'b0;
                        r = 1'b0;
                        if (sy < 64) begin
                            if (sx < 128)       {g, r} = {2{sx[0]}};          // 1-pixel columns
                            else if (sx < 256)  {g, r} = {2{sy[0]}};          // 1-pixel lines
                            else if (sx < 384)  {g, r} = {2{sx[0] ^ sy[0]}};  // checkerboard
                            else                {g, r} = (sx - 384) / 43;     // black red green white
                        end else if (sy < 192) begin
                            // character cells (8 x 10) and a diagonal
                            if (sx % 8 == 0 || sy % 10 == 4) {g, r} = 2'b11;
                            if (sx / 2 == sy - 64 || sx / 2 == sy - 64 + 128) {g, r} = 2'b01;
                        end else begin
                            // stripes 1, 2, 3 and 4 pixels wide, then lines
                            if (sx < 128)       {g, r} = {2{(sx / 1) % 2 == 1}};
                            else if (sx < 256)  {g, r} = {2{(sx / 2) % 2 == 1}};
                            else if (sx < 384)  {g, r} = {2{(sx / 3) % 2 == 1}};
                            else                {g, r} = {2{(sy / 2) % 2 == 1}} & 2'b10;
                        end
                        hi[7 - i] = g;
                        lo[7 - i] = r;
                    end
                end
                screen[sy * 64 + w] = {hi, lo};
            end
    end

    wire [21:0] mem_addr;
    wire mem_rd;
    reg  [15:0] mem_data = 16'd0;
    reg  mem_valid = 1'b0;
    reg  [13:0] pipe_addr [0:2];
    reg  [2:0]  pipe_valid = 3'd0;
    reg  mem_ready = 1'b1;
    always @(posedge clk_bus)
        mem_ready <= ($urandom % 100) < ready_pct;
    always @(posedge clk_bus) begin
        pipe_addr[0] <= mem_addr[13:0];
        pipe_addr[1] <= pipe_addr[0];
        pipe_addr[2] <= pipe_addr[1];
        pipe_valid <= {pipe_valid[1:0], mem_rd && mem_ready};
        mem_valid <= pipe_valid[2];
        mem_data <= screen[pipe_addr[2]];
    end

    reg mc_wr = 1'b0;
    reg [7:0] mc_data = 8'd0;
    wire [23:0] rgb;
    wire [10:0] x;
    wire [9:0] y;

    ql_video_test dut (
        .clk_bus(clk_bus),
        .clk_pixel(clk_pixel),
        .reset(reset),
        .core_reset(reset),
        .video_mode(mode_arg[2:0]),
        .video_smooth(smooth_arg[0]),
        .video_scan(scan_arg[1:0]),
        .snapshot_valid(1'b0),
        .snapshot_base(22'd0),
        .snapshot_buffer_select(1'b0),
        .scanout_buffer_select(),
        .membase_active(),
        .mem_addr(mem_addr),
        .mem_rd(mem_rd),
        .mem_ready(mem_ready),
        .mem_data_valid(mem_valid),
        .mem_data(mem_data),
        .mc_stat_wr(mc_wr),
        .mc_stat_data(mc_data),
        .rgb(rgb),
        .mode8_active(),
        .blank_active(),
        .flash_phase_active(),
        .ql_ce(), .ql_h(), .ql_v(), .ql_hs(), .ql_vs(), .ql_hblank(), .ql_vblank(),
        .ql_frame(),
        .fetch_underflow(),
        .x(x),
        .y(y)
    );

    // rgb shows the pixel of x two clocks earlier, as with the former scanout
    reg [23:0] frame [0:1279][0:719];
    integer frames = 0;
    integer fd, px, py, errors = 0, magenta = 0;
    always @(posedge clk_pixel) begin
        if (!reset && x >= 2 && x < 1282 && y < 720) begin
            frame[x - 2][y] <= rgb;
            if (rgb == 24'hff00ff && frames >= 1)
                magenta = magenta + 1;
        end
        if (!reset && x == 0 && y == 720) begin
            frames = frames + 1;
            if (frames == 2) begin
                // Sharp: 128 HDMI pixels per bar. Below line 128 the
                // flash latch holds bar 2 (red) until bar 5 starts.
                if (mode8_arg && (mode_arg == 0 || mode_arg == 3) && !scan_arg) begin
                    if (frame[560][100] !== 24'hd030d0 ||
                        frame[560][401] !== (flash_arg ? 24'hd02020 : 24'hd030d0) ||
                        frame[945][401] !== 24'he0d040)
                        $fatal(1, "Incorrect mode 8 palette or flash boundaries");
                end
                if (write_ppm) begin
                    fd = $fopen(out_name, "w");
                    $fwrite(fd, "P3\n1280 720\n255\n");
                    for (py = 0; py < 720; py = py + 1)
                        for (px = 0; px < 1280; px = px + 1)
                            $fwrite(fd, "%0d %0d %0d\n", frame[px][py][23:16],
                                    frame[px][py][15:8], frame[px][py][7:0]);
                    $fclose(fd);
                end
                if (magenta != 0) begin
                    $display("FAIL: %0d pixels of fetch underflow", magenta);
                    errors = errors + 1;
                end
                if (errors != 0)
                    $fatal(1, "HDMI scaler: %0d errors", errors);
                $display("PASS: mode %0d smooth %0d scan %0d mode8 %0d",
                         mode_arg, smooth_arg, scan_arg, mode8_arg);
                $finish;
            end
        end
    end

    initial begin
        repeat (20) @(posedge clk_bus);
        reset = 1'b0;
        if (mode8_arg != 0) begin
            @(posedge clk_bus);
            mc_data = 8'h08;
            mc_wr = 1'b1;
            @(posedge clk_bus);
            mc_wr = 1'b0;
        end
        if (flash_arg != 0)
            force dut.zx8301.flash_phase = 1'b1;
    end
endmodule
