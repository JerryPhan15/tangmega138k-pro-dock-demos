// SerDes: 1.25 Gbps, pma_width=8, FIFO=80-bit → lane0_rx_clk = 1.25G/80 = 15.625 MHz = 64ns
// Gowin PLL: sys_clk 50 MHz → clk_eth 125 MHz → period = 8ns
create_clock -name sys_clk      -period 20 -waveform {0 10} [get_ports {sys_clk}]
create_clock -name lane0_rx_clk -period 64 -waveform {0 32} [get_nets  {lane0_rx_clk}]
create_clock -name clk_eth      -period 8  -waveform {0 4}  [get_nets  {clk_eth}]

set_clock_groups -asynchronous -group [get_clocks {sys_clk}] -group [get_clocks {lane0_rx_clk}] -group [get_clocks {clk_eth}]
