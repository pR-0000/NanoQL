create_clock -name clk_27m -period 37.037 [get_ports {clk_27m}]
# 27 MHz * 56 / 9 / 3.5 = 48 MHz. SDRAM shares the falling edge
# of this bus clock with MC_STAT, not a second in-phase oscillator.
create_generated_clock -name clk_bus -source [get_ports {clk_27m}] -master_clock clk_27m -multiply_by 16 -divide_by 9 [get_pins {clk_div_3p5/generate_div3p5.clkdiv_inst/CLKOUT}]
create_generated_clock -name clk_sdram -source [get_pins {clk_div_3p5/generate_div3p5.clkdiv_inst/CLKOUT}] -master_clock clk_bus -divide_by 1 -invert [get_ports {O_sdram_clk}]
# The HDMI pixel clock, named so that a report can select it: the clocks Gowin
# derives from the PLLs cannot be named in this file, not even as a source.
# 27 MHz x 55 / 4 (pll_720p) / 5 (clk_hdmi_div_5) = 27 MHz x 11 / 4 = 74.25 MHz.
create_generated_clock -name clk_hdmi -source [get_ports {clk_27m}] -master_clock clk_27m -multiply_by 11 -divide_by 4 [get_pins {clk_hdmi_div_5/generate_div5.clkdiv_inst/CLKOUT}]
# The default report details only the 25 worst paths, all cross-clock paths
# into the HDMI audio encoder; list the HDMI domain's own paths as well.
report_timing -setup -from_clock [get_clocks {clk_hdmi}] -to_clock [get_clocks {clk_hdmi}] -max_paths 30 -max_common_paths 1
