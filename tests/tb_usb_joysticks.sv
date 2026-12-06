`timescale 1ns/1ps
module tb_usb_joysticks;
    reg clk = 0, reset = 1, strobe = 0, start = 0;
    reg [7:0] data = 0;
    wire [63:0] matrix;
    always #5 clk = ~clk;
    ql_companion_hid dut (.clk(clk), .reset(reset), .data_strobe(strobe),
        .data_start(start), .data_in(data), .matrix(matrix),
        .host_keyboard_azerty(1'b1), .rom_keyboard_french(1'b1));

    task send(input bit first, input [7:0] value);
        @(negedge clk);
        start = first; data = value; strobe = 1;
        @(negedge clk);
        strobe = 0;
    endtask

    task pad(input [7:0] id, input [7:0] buttons);
        send(1, 3); send(0, id); send(0, buttons);
        send(0, 8'hff); send(0, 8'h01); send(0, 8'hff);
    endtask

    task check(input [7:0] row1, input [7:0] row0);
        if (matrix !== {48'b0, row1, row0})
            $fatal(1, "Expected rows %h/%h, matrix=%h", row1, row0, matrix);
    endtask

    integer a, b;
    function [7:0] keys(input integer bits, input bit port2);
        keys = ((bits & 1) ? 16 : 0) | ((bits & 2) ? 2 : 0)
             | ((bits & 4) ? (port2 ? 8 : 128) : 0)
             | ((bits & 8) ? (port2 ? 1 : 4) : 0)
             | ((bits & 16) ? (port2 ? 32 : 64) : 0);
    endfunction

    initial begin
        repeat (2) @(negedge clk);
        reset = 0;
        check(0, 0);
        for (a = 0; a < 32; a = a + 1) begin
            pad(0, a);
            for (b = 0; b < 32; b = b + 1) begin
                pad(1, b);
                check(keys(a, 0), keys(b, 1));
            end
        end
        pad(2, 0); pad(8'hff, 0);
        check(keys(31, 0), keys(31, 1));
        send(1, 6); send(0, 14); // remote Space remains held
        pad(0, 0); pad(1, 0);
        check(64, 0);
        pad(0, 16);
        send(1, 6); send(0, 8'h8e); // release Space, keep CTL1 fire
        send(1, 7); send(0, 0); // physical keyboard idle
        check(64, 0);
        reset = 1;
        @(negedge clk);
        check(0, 0);
        $display("PASS: both QL joystick ports and keyboard coexistence");
        $finish;
    end
endmodule
