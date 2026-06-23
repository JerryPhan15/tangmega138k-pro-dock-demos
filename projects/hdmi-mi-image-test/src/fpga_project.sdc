create_clock -name sys_clk -period 20.000 -waveform {0.000 10.000} [get_ports {sys_clk}]
create_clock -name clk_pixel -period 39.720 -waveform {0.000 19.860} [get_nets {clk_pixel}]
set_clock_groups -asynchronous -group [get_clocks {sys_clk}] -group [get_clocks {clk_pixel}]
