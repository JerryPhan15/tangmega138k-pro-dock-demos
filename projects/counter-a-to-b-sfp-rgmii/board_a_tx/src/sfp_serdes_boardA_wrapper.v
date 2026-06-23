module sfp_serdes_boardA_wrapper (
    input  wire        sw_rst_n,
    output wire        sfp_tx_disable_ln0,

    output wire        lane0_tx_clk,
    output wire        lane0_tx_afull,
    output wire        lane0_tx_full,
    output wire        lane0_pll_lock,
    output wire        lane0_signal_detect,
    output wire        lane0_rx_cdr_lock,
    output wire        lane0_word_align,
    output wire        lane0_ready,
    input  wire [79:0] lane0_tx_data,
    input  wire        lane0_tx_wren
);

wire lane0_rx_pcs_clk;
wire lane0_rx_fifo_aempty;

assign sfp_tx_disable_ln0 = 1'b0;
assign lane0_word_align = lane0_rx_cdr_lock;

SerDes_Top u_serdes_top (
    .Customized_PHY_Top_q1_ln0_rx_pcs_clkout_o  (lane0_rx_pcs_clk),
    .Customized_PHY_Top_q1_ln0_rx_data_o        (),
    .Customized_PHY_Top_q1_ln0_rx_fifo_rdusewd_o(),
    .Customized_PHY_Top_q1_ln0_rx_fifo_aempty_o (lane0_rx_fifo_aempty),
    .Customized_PHY_Top_q1_ln0_rx_fifo_empty_o  (),
    .Customized_PHY_Top_q1_ln0_rx_valid_o       (),
    .Customized_PHY_Top_q1_ln0_tx_pcs_clkout_o  (lane0_tx_clk),
    .Customized_PHY_Top_q1_ln0_tx_fifo_wrusewd_o(),
    .Customized_PHY_Top_q1_ln0_tx_fifo_afull_o  (lane0_tx_afull),
    .Customized_PHY_Top_q1_ln0_tx_fifo_full_o   (lane0_tx_full),
    .Customized_PHY_Top_q1_ln0_refclk_o         (),
    .Customized_PHY_Top_q1_ln0_signal_detect_o  (lane0_signal_detect),
    .Customized_PHY_Top_q1_ln0_rx_cdr_lock_o    (lane0_rx_cdr_lock),
    .Customized_PHY_Top_q1_ln0_pll_lock_o       (lane0_pll_lock),
    .Customized_PHY_Top_q1_ln0_ready_o          (lane0_ready),
    .Customized_PHY_Top_q1_ln0_rx_clk_i         (lane0_rx_pcs_clk),
    .Customized_PHY_Top_q1_ln0_rx_fifo_rden_i   (~lane0_rx_fifo_aempty),
    .Customized_PHY_Top_q1_ln0_tx_clk_i         (lane0_tx_clk),
    .Customized_PHY_Top_q1_ln0_tx_data_i        (lane0_tx_data),
    .Customized_PHY_Top_q1_ln0_tx_fifo_wren_i   (lane0_tx_wren),
    .Customized_PHY_Top_q1_ln0_pma_rstn_i       (sw_rst_n),
    .Customized_PHY_Top_q1_ln0_pcs_rx_rst_i     (~sw_rst_n),
    .Customized_PHY_Top_q1_ln0_pcs_tx_rst_i     (~sw_rst_n)
);

endmodule