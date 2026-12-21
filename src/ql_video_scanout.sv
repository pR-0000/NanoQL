module ql_video_scanout(
    input  wire        reset,
    input  wire        clk_bus,
    input  wire        clk_pixel,
    input  wire        visible,
    input  wire        ql_area,
    input  wire        ql_fetch_start,
    input  wire [7:0]  ql_fetch_y,
    input  wire [8:0]  ql_x,
    input  wire [7:0]  ql_wx,
    input  wire [7:0]  ql_y,
    input  wire [8:0]  ql_ga,
    input  wire [8:0]  ql_gb,
    input  wire        mode8,
    input  wire        blank,
    input  wire [21:0] frame_base,
    input  wire        frame_buffer_select,
    input  wire        flash_phase,

    output wire [21:0] addr,
    output wire        rd,
    input  wire        rd_ready,
    input  wire        din_valid,
    input  wire [15:0] din,

    output reg         fetch_underflow,
    output reg         scanout_buffer_select,
    output reg  [23:0] rgb
);

    // Both QL modes use exactly 64 16-bit words per scanline. Fetch one
    // complete line sequentially and store it decoded: every word becomes
    // eight 3-bit {G, R, B} colours, kept as three 8-bit planes (bit 7 is the
    // leftmost pixel), with mode 8's double-width pixels and flashing already
    // resolved. Four lines are kept, so that an HDMI line can mix two QL
    // lines while the next one is fetched; two copies give the two lines a
    // read port each.
    reg [23:0] line_buffer_a [0:255];
    reg [23:0] line_buffer_b [0:255];
    reg        fetch_active;
    // frame_base points to an immutable SDRAM snapshot. Adopt a newly
    // published snapshot only with source line zero and acknowledge it to the
    // copy engine, which then knows the former buffer can safely be reused.
    reg [21:0] fetch_frame_base;
    reg [3:0]  line_ready;
    reg [1:0]  fetch_bank;
    reg [7:0]  fetch_y;
    reg [6:0]  issue_count;
    reg [6:0]  receive_count;
    // A fetch ends when all 64 words have arrived, not when the last read was
    // issued: a new line must not reset receive_count and fetch_bank while
    // words of the previous one are still on their way. A watchdog frees the
    // fetcher if a word never comes back.
    reg [7:0]  drain_count;
    wire       fetch_idle = !fetch_active &&
                            ((receive_count == 7'd64) || (drain_count == 8'hff));

    // The HDMI scanout and QL/SDRAM domains deliberately use independent
    // clocks. A toggle transfers each line request to the bus domain while
    // the requested Y coordinate remains stable until the next request.
    reg        fetch_request_toggle;
    reg [7:0]  fetch_request_y;
    reg [1:0]  fetch_request_sync;
    reg        fetch_request_seen;

    always @(posedge clk_pixel) begin
        if (reset) begin
            fetch_request_toggle <= 1'b0;
            fetch_request_y <= 8'd0;
        end else if (ql_fetch_start) begin
            fetch_request_y <= ql_fetch_y;
            fetch_request_toggle <= ~fetch_request_toggle;
        end
    end

    wire [13:0] fetch_offset = {fetch_y, issue_count[5:0]};
    assign addr = fetch_frame_base + {8'd0, fetch_offset};
    assign rd = fetch_active && (issue_count < 7'd64);

    //--- decoding ----------------------------------------------------------------------------------
    // MC_STAT is written on the falling bus-clock edge; sample it on the
    // rising edge before it reaches the decoder.
    reg mode8_bus;
    reg flash_phase_bus;
    always @(posedge clk_bus) begin
        mode8_bus <= mode8;
        flash_phase_bus <= flash_phase;
    end

    // Each SDRAM word is registered first, then decoded and written one
    // clock later.
    reg        write_en;
    reg [15:0] write_word;
    reg [7:0]  write_addr;
    reg        write_first;
    reg        write_last;
    always @(posedge clk_bus) begin
        write_en <= !reset && din_valid && (receive_count < 7'd64);
        write_word <= din;
        write_addr <= {fetch_bank, receive_count[5:0]};
        write_first <= receive_count == 7'd0;
        write_last <= receive_count == 7'd63;
    end

    // Mode 4: green plane in the high byte, red in the low byte; white has
    // both, and the mode 8 palette's white is {1, 1, 1}, so blue = G & R.
    // Mode 8: G F R B pairs, four pixels a word, each shown twice. The F bit
    // toggles a latch after its pixel; while the latch is set, flashing
    // pixels show, in the flash phase, the colour of the pixel that set it.
    // The latch is reset at the start of every line.
    reg       flash_latch;
    reg [2:0] flash_color;

    reg [23:0] decoded_word;
    reg        flash_latch_next;
    reg [2:0]  flash_color_next;
    reg [2:0]  pixel_code;
    reg [2:0]  shown_code;
    integer    pixel;
    wire [15:0] dw = write_word;
    always @* begin
        flash_latch_next = write_first ? 1'b0 : flash_latch;
        flash_color_next = write_first ? 3'd0 : flash_color;
        decoded_word = 24'd0;
        pixel_code = 3'd0;
        shown_code = 3'd0;
        if (mode8_bus) begin
            for (pixel = 0; pixel < 4; pixel = pixel + 1) begin
                pixel_code = {dw[15 - 2 * pixel], dw[7 - 2 * pixel],
                              dw[6 - 2 * pixel]};
                shown_code = (flash_latch_next && flash_phase_bus) ?
                             flash_color_next : pixel_code;
                decoded_word[23 - 2 * pixel] = shown_code[2];
                decoded_word[22 - 2 * pixel] = shown_code[2];
                decoded_word[15 - 2 * pixel] = shown_code[1];
                decoded_word[14 - 2 * pixel] = shown_code[1];
                decoded_word[7 - 2 * pixel]  = shown_code[0];
                decoded_word[6 - 2 * pixel]  = shown_code[0];
                if (dw[14 - 2 * pixel]) begin
                    flash_latch_next = ~flash_latch_next;
                    flash_color_next = pixel_code;
                end
            end
        end else begin
            decoded_word = {dw[15:8], dw[7:0], dw[15:8] & dw[7:0]};
        end
    end

    always @(posedge clk_bus) begin
        if (write_en) begin
            line_buffer_a[write_addr] <= decoded_word;
            line_buffer_b[write_addr] <= decoded_word;
        end
    end

    always @(posedge clk_bus) begin
        if (reset) begin
            fetch_active <= 1'b0;
            fetch_frame_base <= 22'h010000;
            scanout_buffer_select <= 1'b0;
            line_ready <= 4'b0000;
            fetch_bank <= 2'd0;
            fetch_y <= 8'd0;
            issue_count <= 7'd0;
            receive_count <= 7'd64;
            drain_count <= 8'd0;
            fetch_request_sync <= 2'b00;
            fetch_request_seen <= 1'b0;
            flash_latch <= 1'b0;
            flash_color <= 3'd0;
        end else begin
            fetch_request_sync <= {fetch_request_sync[0],
                                   fetch_request_toggle};

            if (fetch_active || (receive_count == 7'd64))
                drain_count <= 8'd0;
            else if (drain_count != 8'hff)
                drain_count <= drain_count + 8'd1;

            if (fetch_idle &&
                (fetch_request_sync[1] != fetch_request_seen)) begin
                fetch_request_seen <= fetch_request_sync[1];
                fetch_active <= 1'b1;
                if (fetch_request_y == 8'd0) begin
                    fetch_frame_base <= frame_base;
                    scanout_buffer_select <= frame_buffer_select;
                end
                line_ready[fetch_request_y[1:0]] <= 1'b0;
                fetch_bank <= fetch_request_y[1:0];
                fetch_y <= fetch_request_y;
                issue_count <= 7'd0;
                receive_count <= 7'd0;
            end

            if (rd && rd_ready) begin
                issue_count <= issue_count + 7'd1;
                if (issue_count == 7'd63)
                    fetch_active <= 1'b0;
            end

            if (din_valid && (receive_count < 7'd64))
                receive_count <= receive_count + 7'd1;

            if (write_en) begin
                flash_latch <= flash_latch_next;
                flash_color <= flash_color_next;
                if (write_last)
                    line_ready[write_addr[7:6]] <= 1'b1;
            end

        end
    end

    reg [3:0] line_ready_pixel_meta;
    reg [3:0] line_ready_pixel;

    wire [1:0] bank_a = ql_y[1:0];
    wire [1:0] bank_b = ql_y[1:0] + 2'd1;
    wire line_ok = line_ready_pixel[bank_a] &&
                   ((ql_gb == 9'd0) || line_ready_pixel[bank_b]);

    always @(posedge clk_pixel) begin
        if (reset) begin
            line_ready_pixel_meta <= 4'b0000;
            line_ready_pixel <= 4'b0000;
            fetch_underflow <= 1'b0;
        end else begin
            line_ready_pixel_meta <= line_ready;
            line_ready_pixel <= line_ready_pixel_meta;
            if (ql_fetch_start)
                fetch_underflow <= 1'b0;
            else if (ql_area && !line_ok)
                fetch_underflow <= 1'b1;
        end
    end

    //--- scaler ------------------------------------------------------------------------------------
    // The window gives, for every HDMI pixel, the QL column ql_x where it
    // starts, the share ql_wx of the next column, and for every HDMI line
    // the weights of QL lines ql_y and ql_y + 1. Without smoothing or
    // scanlines ql_wx is 0 and the weights 256 and 0: plain nearest
    // neighbour, the same picture as before.
    //
    // Stage 2 reads, in both lines, the word holding the next column
    // (ql_x + 1); the current column is in it too, or in the word read
    // before (word_prev) when ql_x ends a word. The source moves less than
    // one column per HDMI pixel, so word_prev is always the word before.

    function [23:0] ql_palette;
        input [2:0] code;
        begin
            case (code)
                3'b000: ql_palette = 24'h000000;
                3'b001: ql_palette = 24'h2040d0;
                3'b010: ql_palette = 24'hd02020;
                3'b011: ql_palette = 24'hd030d0;
                3'b100: ql_palette = 24'h20b040;
                3'b101: ql_palette = 24'h20c0c0;
                3'b110: ql_palette = 24'he0d040;
                default: ql_palette = 24'hffffff;
            endcase
        end
    endfunction

    wire [9:0] next_x = {1'b0, ql_x} + 10'd1;
    wire [5:0] next_word = next_x[8:3];        // 512 wraps to 0; never shown

    reg blank_meta;
    reg blank_d;

    // stage 2
    reg [23:0] word_a, word_b, prev_a, prev_b;
    reg [5:0]  word_addr;
    reg [2:0]  bit_c2, bit_n2;
    reg        use_prev2;
    reg [8:0]  ga2, gb2;
    reg        visible2, area2, ok2;

    // No reset on the reads: this is the Gowin synchronous BSRAM read template.
    always @(posedge clk_pixel) begin
        word_a <= line_buffer_a[{bank_a, next_word}];
        word_b <= line_buffer_b[{bank_b, next_word}];
    end

    always @(posedge clk_pixel) begin
        word_addr <= next_word;
        if (next_word != word_addr) begin
            prev_a <= word_a;
            prev_b <= word_b;
        end
        bit_c2 <= ~ql_x[2:0];
        bit_n2 <= ~next_x[2:0];
        use_prev2 <= &ql_x[2:0];
        ga2 <= ql_ga;
        gb2 <= ql_gb;
        visible2 <= visible;
        area2 <= ql_area;
        ok2 <= line_ok;
    end

    // colours of the four QL pixels, registered at stage 3
    wire [23:0] word_ca = use_prev2 ? prev_a : word_a;
    wire [23:0] word_cb = use_prev2 ? prev_b : word_b;
    wire [23:0] color_ca = ql_palette({word_ca[5'd16 + bit_c2], word_ca[5'd8 + bit_c2],
                                       word_ca[{2'b00, bit_c2}]});
    wire [23:0] color_na = ql_palette({word_a[5'd16 + bit_n2], word_a[5'd8 + bit_n2],
                                       word_a[{2'b00, bit_n2}]});
    wire [23:0] color_cb = ql_palette({word_cb[5'd16 + bit_c2], word_cb[5'd8 + bit_c2],
                                       word_cb[{2'b00, bit_c2}]});
    wire [23:0] color_nb = ql_palette({word_b[5'd16 + bit_n2], word_b[5'd8 + bit_n2],
                                       word_b[{2'b00, bit_n2}]});

    // stage 3: the four QL pixels' colours, and the next column's share
    // (ql_wx comes from the window one clock after ql_x, so it is taken here)
    reg [7:0]  color_ca3 [0:2];
    reg [7:0]  color_na3 [0:2];
    reg [7:0]  color_cb3 [0:2];
    reg [7:0]  color_nb3 [0:2];
    reg [8:0]  wn3, wc3;                       // next / current column weights, sum 256
    reg [8:0]  ga3, gb3;
    reg        visible3, area3, ok3;

    // stage 4: c x (256 - w) and n x w, in the DSPs
    reg [16:0] part_ca4 [0:2];
    reg [16:0] part_na4 [0:2];
    reg [16:0] part_cb4 [0:2];
    reg [16:0] part_nb4 [0:2];
    reg [8:0]  ga4, gb4;
    reg        visible4, area4, ok4;

    // stage 5: each line's colour, 8.8 fixed point
    reg [15:0] mix_a5 [0:2];
    reg [15:0] mix_b5 [0:2];
    reg [8:0]  ga5, gb5;
    reg        visible5, area5, ok5;

    // stage 6: weighted by line
    reg [24:0] level_a6 [0:2];
    reg [24:0] level_b6 [0:2];
    reg        visible6, area6, ok6;

    integer ch;
    always @(posedge clk_pixel) begin
        for (ch = 0; ch < 3; ch = ch + 1) begin
            color_ca3[ch] <= color_ca[8 * ch +: 8];
            color_na3[ch] <= color_na[8 * ch +: 8];
            color_cb3[ch] <= color_cb[8 * ch +: 8];
            color_nb3[ch] <= color_nb[8 * ch +: 8];

            part_ca4[ch] <= color_ca3[ch] * wc3;
            part_na4[ch] <= color_na3[ch] * wn3;
            part_cb4[ch] <= color_cb3[ch] * wc3;
            part_nb4[ch] <= color_nb3[ch] * wn3;

            // at most 255 x 256: the sum fits 16 bits
            mix_a5[ch] <= part_ca4[ch][15:0] + part_na4[ch][15:0];
            mix_b5[ch] <= part_cb4[ch][15:0] + part_nb4[ch][15:0];

            level_a6[ch] <= mix_a5[ch] * ga5;
            level_b6[ch] <= mix_b5[ch] * gb5;
        end

        wn3 <= {1'b0, ql_wx};
        wc3 <= 9'd256 - {1'b0, ql_wx};
        ga3 <= ga2;
        gb3 <= gb2;
        ga4 <= ga3;
        gb4 <= gb3;
        ga5 <= ga4;
        gb5 <= gb4;
        {visible3, area3, ok3} <= {visible2, area2, ok2};
        {visible4, area4, ok4} <= {visible3, area3, ok3};
        {visible5, area5, ok5} <= {visible4, area4, ok4};
        {visible6, area6, ok6} <= {visible5, area5, ok5};
    end

    // stage 7: the two lines together (at most 255 x 256 x 256: no overflow)
    reg [23:0] mixed;
    reg [25:0] level_sum;
    integer out_ch;
    always @* begin
        mixed = 24'd0;
        for (out_ch = 0; out_ch < 3; out_ch = out_ch + 1) begin
            level_sum = {1'b0, level_a6[out_ch]} + {1'b0, level_b6[out_ch]} + 26'd32768;
            mixed[8 * out_ch +: 8] = level_sum[23:16];
        end
    end

    always @(posedge clk_pixel) begin
        if (reset) begin
            blank_meta <= 1'b0;
            blank_d <= 1'b0;
            rgb <= 24'h000000;
        end else begin
            blank_meta <= blank;
            blank_d <= blank_meta;
            if (!visible6 || !area6 || blank_d)
                rgb <= 24'h000000;
            else if (!ok6)
                rgb <= 24'hff00ff;
            else
                rgb <= mixed;
        end
    end

endmodule
