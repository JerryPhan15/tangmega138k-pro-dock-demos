module sfp_serdes_boardB_wrapper (
    input  wire        sw_rst_n,
    output wire        sfp_tx_disable_ln0,

    output wire        lane0_rx_clk,
    output wire [79:0] lane0_rx_data_raw,   // full 80-bit FIFO word for SW aligner
    output wire        lane0_rx_valid_raw,  // FIFO read valid
    output wire        lane0_rx_aempty,
    output wire        lane0_rx_empty,
    output wire        lane0_pll_lock,
    output wire        lane0_signal_detect,
    output wire        lane0_rx_cdr_lock,
    output wire        lane0_ready,
    output wire        lane0_k_lock,
    output wire        lane0_retrain_active_dbg
);

wire        lane0_tx_clk;
wire        lane0_tx_afull;
wire        lane0_tx_full;
wire [4:0]  lane0_rx_fifo_rdusewd;
wire [87:0] lane0_rx_data_full;
wire        lane0_rx_valid_full;
wire        lane0_rx_fifo_aempty_int;
wire        lane0_rx_fifo_empty_int;
wire        lane0_rx_fifo_rden;

assign sfp_tx_disable_ln0       = 1'b0;
assign lane0_rx_fifo_rden       = ~lane0_rx_fifo_aempty_int;
assign lane0_rx_aempty          = lane0_rx_fifo_aempty_int;
assign lane0_rx_empty           = lane0_rx_fifo_empty_int;
assign lane0_k_lock             = 1'b1;  // k_lock_o removed from IP after word_align disable
assign lane0_retrain_active_dbg = 1'b0;

// Expose full 80-bit raw FIFO word; SW aligner in top_boardB extracts the aligned byte
assign lane0_rx_data_raw  = lane0_rx_data_full[79:0];
assign lane0_rx_valid_raw = lane0_rx_valid_full;

SerDes_Top u_serdes_top (
    .Customized_PHY_Top_q1_ln0_rx_pcs_clkout_o  (lane0_rx_clk),
    .Customized_PHY_Top_q1_ln0_rx_data_o        (lane0_rx_data_full),
    .Customized_PHY_Top_q1_ln0_rx_fifo_rdusewd_o(lane0_rx_fifo_rdusewd),
    .Customized_PHY_Top_q1_ln0_rx_fifo_aempty_o (lane0_rx_fifo_aempty_int),
    .Customized_PHY_Top_q1_ln0_rx_fifo_empty_o  (lane0_rx_fifo_empty_int),
    .Customized_PHY_Top_q1_ln0_rx_valid_o       (lane0_rx_valid_full),
    .Customized_PHY_Top_q1_ln0_tx_pcs_clkout_o  (lane0_tx_clk),
    .Customized_PHY_Top_q1_ln0_tx_fifo_wrusewd_o(),
    .Customized_PHY_Top_q1_ln0_tx_fifo_afull_o  (lane0_tx_afull),
    .Customized_PHY_Top_q1_ln0_tx_fifo_full_o   (lane0_tx_full),
    .Customized_PHY_Top_q1_ln0_refclk_o         (),
    .Customized_PHY_Top_q1_ln0_signal_detect_o  (lane0_signal_detect),
    .Customized_PHY_Top_q1_ln0_rx_cdr_lock_o    (lane0_rx_cdr_lock),
    .Customized_PHY_Top_q1_ln0_pll_lock_o       (lane0_pll_lock),
//    .Customized_PHY_Top_q1_ln0_k_lock_o         (),  // not present when word_align disabled
    .Customized_PHY_Top_q1_ln0_ready_o          (lane0_ready),
//    .Customized_PHY_Top_q1_ln0_word_align_link_o (), // not present when word_align disabled
    .Customized_PHY_Top_q1_ln0_rx_clk_i         (lane0_rx_clk),
    .Customized_PHY_Top_q1_ln0_rx_fifo_rden_i   (lane0_rx_fifo_rden),
    .Customized_PHY_Top_q1_ln0_tx_clk_i         (lane0_tx_clk),
    .Customized_PHY_Top_q1_ln0_tx_data_i        (80'hFAFAFAFAFAFAFAFAFAFA),
    .Customized_PHY_Top_q1_ln0_tx_fifo_wren_i   (1'b0),
    .Customized_PHY_Top_q1_ln0_pma_rstn_i       (sw_rst_n),
    .Customized_PHY_Top_q1_ln0_pcs_rx_rst_i     (~sw_rst_n),
    .Customized_PHY_Top_q1_ln0_pcs_tx_rst_i     (~sw_rst_n)
);

endmodule
