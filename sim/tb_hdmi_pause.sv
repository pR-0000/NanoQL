`timescale 1ns/1ps
module tb_hdmi_pause;
    reg clk = 0, reset = 1, paused = 0;
    always #5 clk = ~clk;
    nanoql_hdmi #(.PIXEL_CLOCK(960000)) dut (
        .clk_pixel(clk), .clk_pixel_x5(1'b0), .reset(reset),
        .video_60hz(1'b0), .paused(paused), .rgb(24'd0),
        .ql_audio(1'b1), .qsound_audio(10'd512), .qsound_audio_toggle(1'b1)
    );

    integer samples = 0;
    always @(posedge dut.clk_audio) begin
        samples = samples + 1;
        if (dut.audio_sample_word[0] !== (paused ? 16'h0000 : 16'h4000) ||
            dut.audio_sample_word[1] !== dut.audio_sample_word[0])
            $fatal(1, "Incorrect HDMI audio during pause/resume");
    end

    initial begin
        repeat (4) @(negedge clk);
        reset = 0;
        repeat (5) begin
            repeat (40) @(negedge clk);
            paused = 1;
            repeat (200) @(negedge clk);
            paused = 0;
        end
        repeat (40) @(negedge clk);
        if (samples != 62)
            $fatal(1, "HDMI sample clock interrupted");
        $display("PASS: HDMI pause, silence and resume with continuous sample clock");
        $finish;
    end
endmodule
