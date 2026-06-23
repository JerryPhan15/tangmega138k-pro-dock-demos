// SerDes: 1.25 Gbps, pma_width=8, FIFO=80-bit → lane0_tx_clk = 1.25G/80 = 15.625 MHz = 64ns
create_clock -name sys_clk      -period 20  -waveform {0 10} [get_ports {sys_clk}]
create_clock -name lane0_tx_clk -period 64  -waveform {0 32} [get_nets  {lane0_tx_clk}]
set_clock_groups -asynchronous -group [get_clocks {sys_clk}] -group [get_clocks {lane0_tx_clk}]
