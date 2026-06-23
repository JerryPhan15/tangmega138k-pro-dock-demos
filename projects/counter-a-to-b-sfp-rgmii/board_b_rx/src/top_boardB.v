module board_b_top #(
    parameter integer RX_STREAM_MODE = 0
)(
    output wire        sfp_tx_disable_ln0,
    output wire        sfp_tx_disable_ln1,
    output wire        led_lck1,
    output wire        led_lck0,
    output wire        led_ln1,
    output wire        led_ln0,
    input  wire        sfp_los_ln0,
    input  wire        sfp_los_ln1,
    input  wire        sys_clk,
    input  wire        sw1,

    output wire [3:0]  RGMII_TXD,
    output wire        RGMII_TXEN,
    output wire        RGMII_GTXCLK,
    output wire        RGMII_RST_N
);

localparam LED_ACTIVE_LOW = 1'b1;

// ==================== SerDes signals ====================
wire        lane0_rx_clk;
wire [79:0] lane0_rx_data_raw;   // raw 80-bit FIFO word from SerDes
wire        lane0_rx_valid_raw;  // raw FIFO valid (one pulse per FIFO read)
wire [7:0]  lane0_rx_data;       // SW-aligned byte from rx_word_align
wire        lane0_rx_valid;      // SW-aligned byte valid
wire        lane0_rx_aempty;
wire        lane0_rx_empty;
wire        lane0_pll_lock;
wire        lane0_signal_detect;
wire        lane0_rx_cdr_lock;
wire        lane0_word_align;    // SW alignment locked (from rx_word_align.aligned)
wire        lane0_ready;
wire        lane0_k_lock;
wire        lane0_retrain_active;

// ==================== Link control ====================
wire        parser_word_valid;
wire        parser_rst_n;
wire        lane0_link_state_ok;
wire        lane0_optical_ok;

assign lane0_optical_ok    = (~sfp_los_ln0) | lane0_signal_detect;
assign lane0_link_state_ok = lane0_pll_lock & lane0_rx_cdr_lock & lane0_ready;
assign parser_word_valid   = lane0_rx_valid & lane0_word_align;
assign parser_rst_n        = sw1 & lane0_pll_lock & lane0_rx_cdr_lock & lane0_ready;

// ==================== Packet parser outputs ====================
wire        sof_detected;
wire        pkt_valid;
wire        crc_ok;
wire [31:0] frame_id_dbg;
wire [15:0] pkt_id_dbg;
wire [15:0] payload_len_dbg;
wire        last_pkt_dbg;
wire [15:0] crc16_value;
wire        frame_done;
wire        frame_ok;
wire        frame_toggle;
wire [3:0]  rx_state;
wire        fb_wr_en;
wire [15:0] fb_wr_addr;
wire [7:0]  fb_wr_data;

// ==================== Framebuffer ====================
wire [14:0] fb_rd_addr_word;
wire [15:0] fb_rd_data_word;

// ==================== Ethernet clock ====================
wire        clk_eth;
wire        clk_aux;
wire        pll_lock;

// ==================== Ethernet byte stream ====================
wire [7:0]  eth_tx_byte;
wire        eth_tx_valid;
wire        eth_tx_sof;
wire        eth_tx_eof;

// ==================== CDC ====================
reg         pkt_toggle_rx = 1'b0;
reg [1:0]   pkt_toggle_eth = 2'b00;
reg         pkt_trigger_eth = 1'b0;

reg [31:0]  seq_num_rx = 32'd0;
reg [31:0]  seq_latch_eth = 32'd0;
reg [31:0]  fid_latch_eth = 32'd0;
reg [15:0]  pid_latch_eth = 16'd0;
reg [15:0]  plen_latch_eth = 16'd0;

always @(posedge lane0_rx_clk or negedge sw1) begin
    if (!sw1) begin
        pkt_toggle_rx <= 1'b0;
        seq_num_rx    <= 32'd0;
    end else if (pkt_valid) begin
        pkt_toggle_rx <= ~pkt_toggle_rx;
        seq_num_rx    <= seq_num_rx + 32'd1;
    end
end

always @(posedge clk_eth or negedge sw1) begin
    if (!sw1) begin
        pkt_toggle_eth  <= 2'b00;
        pkt_trigger_eth <= 1'b0;
        seq_latch_eth   <= 32'd0;
        fid_latch_eth   <= 32'd0;
        pid_latch_eth   <= 16'd0;
        plen_latch_eth  <= 16'd0;
    end else begin
        pkt_toggle_eth  <= {pkt_toggle_eth[0], pkt_toggle_rx};
        pkt_trigger_eth <= pkt_toggle_eth[1] ^ pkt_toggle_eth[0];
        if (pkt_toggle_eth[1] ^ pkt_toggle_eth[0]) begin
            seq_latch_eth  <= seq_num_rx;
            fid_latch_eth  <= frame_id_dbg;
            pid_latch_eth  <= pkt_id_dbg;
            plen_latch_eth <= payload_len_dbg;
        end
    end
end

// ==================== Heartbeat counters ====================
reg [25:0] sys_heartbeat_cnt = 26'd0;
reg [26:0] rx_heartbeat_cnt  = 27'd0;
reg        rx_data_ok_latched = 1'b0;

wire serdes_rst_n = sw1;

always @(posedge sys_clk or negedge sw1) begin
    if (!sw1) sys_heartbeat_cnt <= 26'd0;
    else      sys_heartbeat_cnt <= sys_heartbeat_cnt + 26'd1;
end

always @(posedge lane0_rx_clk or negedge sw1) begin
    if (!sw1 || !lane0_rx_cdr_lock)
        rx_heartbeat_cnt <= 27'd0;
    else
        rx_heartbeat_cnt <= rx_heartbeat_cnt + 27'd1;
end

always @(posedge lane0_rx_clk or negedge sw1) begin
    if (!sw1)
        rx_data_ok_latched <= 1'b0;
    else if (frame_ok)
        rx_data_ok_latched <= 1'b1;
end

// ==================== Instantiation ====================

assign sfp_tx_disable_ln1 = 1'b1;

// 1. SerDes Board B
sfp_serdes_boardB_wrapper u_sfp_serdes_boardB_wrapper (
    .sw_rst_n            (serdes_rst_n),
    .sfp_tx_disable_ln0  (sfp_tx_disable_ln0),
    .lane0_rx_clk        (lane0_rx_clk),
    .lane0_rx_data_raw   (lane0_rx_data_raw),
    .lane0_rx_valid_raw  (lane0_rx_valid_raw),
    .lane0_rx_aempty     (lane0_rx_aempty),
    .lane0_rx_empty      (lane0_rx_empty),
    .lane0_pll_lock      (lane0_pll_lock),
    .lane0_signal_detect (lane0_signal_detect),
    .lane0_rx_cdr_lock   (lane0_rx_cdr_lock),
    .lane0_ready         (lane0_ready),
    .lane0_k_lock        (lane0_k_lock),
    .lane0_retrain_active_dbg(lane0_retrain_active)
);

// 2. SFP+ packet parser
sfp_rx_fsm #(
    .FRAME_BUFFER_BYTES   (17'd65536),
    .MAX_PAYLOAD_BYTES    (16'd512),
    .EXPECTED_FRAME_BYTES (17'd512)
) u_sfp_rx_fsm (
    .clk             (lane0_rx_clk),
    .rst_n           (parser_rst_n),
    .rx_word         (lane0_rx_data),
    .rx_word_valid   (parser_word_valid),
    .fb_wr_en        (fb_wr_en),
    .fb_wr_addr      (fb_wr_addr),
    .fb_wr_data      (fb_wr_data),
    .sof_detected    (sof_detected),
    .pkt_valid       (pkt_valid),
    .crc_ok          (crc_ok),
    .frame_id_dbg    (frame_id_dbg),
    .pkt_id_dbg      (pkt_id_dbg),
    .payload_len_dbg (payload_len_dbg),
    .last_pkt_dbg    (last_pkt_dbg),
    .crc16_value     (crc16_value),
    .frame_done      (frame_done),
    .frame_ok        (frame_ok),
    .frame_toggle    (frame_toggle),
    .rx_state        (rx_state)
);

// 3. De-whitening adapter: XOR 0x55 reverses Board A whitening; no bit alignment needed
rx_word_align u_sw_align (
    .clk          (lane0_rx_clk),
    .rst_n        (parser_rst_n),
    .rx_data_raw  (lane0_rx_data_raw),
    .rx_valid_raw (lane0_rx_valid_raw),
    .aligned_byte (lane0_rx_data),
    .aligned_valid(lane0_rx_valid),
    .aligned      (lane0_word_align)
);

// 4. Packet buffer BRAM
packet_bram_dp #(
    .ADDR_WORD_WIDTH(15)
) u_packet_bram (
    .wr_clk       (lane0_rx_clk),
    .wr_en        (fb_wr_en),
    .wr_addr_byte (fb_wr_addr),
    .wr_data_byte (fb_wr_data),
    .rd_clk       (clk_eth),
    .rd_addr_word (fb_rd_addr_word),
    .rd_data_word (fb_rd_data_word)
);

// 5. Gowin PLL → 125 MHz
Gowin_PLL u_gowin_pll (
    .clkin    (sys_clk),
    .init_clk (sys_clk),
    .clkout0  (clk_aux),
    .clkout1  (clk_eth),
    .lock     (pll_lock)
);

// 6. Ethernet UDP frame builder
eth_udp_tx #(
    .SRC_MAC      (48'hAABBCCDDEEFF),
    .DST_MAC      (48'hFFFFFFFFFFFF),
    .SRC_IP       (32'hC0A80002),
    .DST_IP       (32'hC0A80001),
    .UDP_SRC_PORT (16'h1234),
    .UDP_DST_PORT (16'h5678)
) u_eth_udp_tx (
    .clk          (clk_eth),
    .rst_n        (sw1 & pll_lock),
    .pkt_trigger  (pkt_trigger_eth),
    .pkt_seq_num  (seq_latch_eth),
    .frame_id     (fid_latch_eth),
    .pkt_id       (pid_latch_eth),
    .payload_len  (plen_latch_eth),
    .fb_rd_addr   (fb_rd_addr_word),
    .fb_rd_data   (fb_rd_data_word),
    .tx_byte      (eth_tx_byte),
    .tx_valid     (eth_tx_valid),
    .tx_sof       (eth_tx_sof),
    .tx_eof       (eth_tx_eof)
);

// 7. RGMII physical interface
rgmii_tx u_rgmii_tx (
    .clk_125     (clk_eth),
    .rst_n       (sw1 & pll_lock),
    .tx_byte     (eth_tx_byte),
    .tx_valid    (eth_tx_valid),
    .tx_sof      (eth_tx_sof),
    .tx_eof      (eth_tx_eof),
    .rgmii_txd   (RGMII_TXD),
    .rgmii_txen  (RGMII_TXEN),
    .rgmii_txc   (RGMII_GTXCLK)
);

assign RGMII_RST_N = sw1 & pll_lock;

// ==================== LED driver ====================
function led_drive;
    input logical_on;
    begin
        led_drive = LED_ACTIVE_LOW ? ~logical_on : logical_on;
    end
endfunction

assign led_ln0  = led_drive(lane0_rx_cdr_lock ? rx_heartbeat_cnt[26] : sys_heartbeat_cnt[25]);
assign led_lck0 = led_drive(lane0_signal_detect);
assign led_ln1  = led_drive(lane0_word_align);
assign led_lck1 = led_drive(rx_data_ok_latched);

endmodule