module board_a_top #(
    parameter integer TEST_MODE    = 0,
    parameter integer TX_LINK_MODE = 3
)(
    output wire sfp_tx_disable_ln0,
    output wire sfp_tx_disable_ln1,
    output wire led_lck1,
    output wire led_lck0,
    output wire led_ln1,
    output wire led_ln0,
    input  wire sfp_los_ln0,
    input  wire sfp_los_ln1,
    input  wire sys_clk,
    input  wire sw1
);

// ==================== Localparam ====================
localparam [79:0] IDLE_WORD  = {10{8'hFA}};
localparam [79:0] TRAIN_WORD = IDLE_WORD;

localparam integer MODE_IDLE_COMMA = 1;
localparam integer MODE_FSM_PACKET = 3;

localparam LED_ACTIVE_LOW        = 1'b1;
localparam FORCE_COMMA_TRAINING  = 1'b0;
localparam [23:0] STARTUP_TRAIN_WORDS = 24'd1562500; // 100 ms at 15.625 MHz — CDR lock guaranteed

// ==================== SerDes signals ====================
wire        lane0_tx_clk;
wire        lane0_tx_afull;
wire        lane0_tx_full;
wire        lane0_pll_lock;
wire        lane0_signal_detect;
wire        lane0_rx_cdr_lock;
wire        lane0_word_align;
wire        lane0_ready;
wire [79:0] lane0_tx_data;
wire [7:0]  lane0_tx_data_fsm_byte;
wire [79:0] lane0_tx_data_fsm;
wire        lane0_tx_wren;

wire [15:0] rom_addr;
wire        pkt_active_fsm;
wire [3:0]  tx_state_dbg;

// ==================== Control signals ====================
reg  [25:0] sys_hb_cnt = 26'd0;
reg  [26:0] led_cnt_ln0 = 27'd0;
reg  [23:0] startup_train_cnt = 24'd0;

wire serdes_rst_n       = sw1;
wire fsm_rst_n          = sw1;
wire startup_training   = (startup_train_cnt < STARTUP_TRAIN_WORDS);
wire comma_training_active = FORCE_COMMA_TRAINING | startup_training;

wire lane0_link_state_ok = lane0_pll_lock & lane0_rx_cdr_lock & lane0_ready & lane0_word_align;
wire lane0_optical_ok    = (~sfp_los_ln0) | lane0_signal_detect;
wire tx_link_ready       = lane0_signal_detect & lane0_link_state_ok;
wire tx_data_ok          = tx_link_ready & lane0_tx_wren;

// ==================== ĐƠN GIẢN: gửi cùng 1 byte ở cả 2 vị trí ====================
// Cách này đảm bảo không có byte FA xen giữa
// Mỗi chu kỳ gửi {byte, byte} (16-bit)
assign lane0_tx_data_fsm = {10{lane0_tx_data_fsm_byte ^ 8'h55}};

// ==================== lane0_tx_data mux ====================
assign lane0_tx_wren     = ~lane0_tx_afull;
assign sfp_tx_disable_ln1 = 1'b1;
assign sfp_tx_disable_ln0 = 1'b0;

assign lane0_tx_data =
    (TX_LINK_MODE == MODE_IDLE_COMMA)          ? IDLE_WORD  :
    (comma_training_active | ~pkt_active_fsm)  ? TRAIN_WORD :
                                                 lane0_tx_data_fsm;

// ==================== Counters ====================
always @(posedge sys_clk) begin
    if (!sw1)
        sys_hb_cnt <= 26'd0;
    else
        sys_hb_cnt <= sys_hb_cnt + 26'd1;
end

always @(posedge lane0_tx_clk or negedge sw1) begin
    if (!sw1)
        led_cnt_ln0 <= 27'd0;
    else
        led_cnt_ln0 <= led_cnt_ln0 + 27'd1;
end

always @(posedge lane0_tx_clk or negedge sw1) begin
    if (!sw1)
        startup_train_cnt <= 24'd0;
    else if (startup_train_cnt < STARTUP_TRAIN_WORDS)
        startup_train_cnt <= startup_train_cnt + 24'd1;
end

// ==================== Instantiation ====================
sfp_serdes_boardA_wrapper u_sfp_serdes_boardA_wrapper (
    .sw_rst_n           (serdes_rst_n),
    .sfp_tx_disable_ln0 (sfp_tx_disable_ln0),
    .lane0_tx_clk       (lane0_tx_clk),
    .lane0_tx_afull     (lane0_tx_afull),
    .lane0_tx_full      (lane0_tx_full),
    .lane0_pll_lock     (lane0_pll_lock),
    .lane0_signal_detect(lane0_signal_detect),
    .lane0_rx_cdr_lock  (lane0_rx_cdr_lock),
    .lane0_word_align   (lane0_word_align),
    .lane0_ready        (lane0_ready),
    .lane0_tx_data      (lane0_tx_data),
    .lane0_tx_wren      (lane0_tx_wren)
);

sfp_tx_fsm #(
    .TEST_MODE         (TEST_MODE),
    .FRAME_SIZE_BYTES  (32'd512),
    .MAX_PAYLOAD_BYTES (16'd512),
    .IDLE_WORDS        (8'd8)
) u_sfp_tx_fsm (
    .clk               (lane0_tx_clk),
    .rst_n             (fsm_rst_n),
    .tx_word_accept    (~lane0_tx_afull),
    .rom_addr          (rom_addr),
    .rom_data          (8'h00),
    .tx_word           (lane0_tx_data_fsm_byte),
    .frame_active      (),
    .pkt_active        (pkt_active_fsm),
    .frame_id          (),
    .pkt_id            (),
    .last_pkt          (),
    .payload_len       (),
    .crc16_value       (),
    .tx_state          (tx_state_dbg),
    .frame_loop_toggle ()
);

// ==================== LED driver ====================
function led_drive;
    input logical_on;
    begin
        led_drive = LED_ACTIVE_LOW ? ~logical_on : logical_on;
    end
endfunction

assign led_ln0  = led_drive(lane0_pll_lock ? led_cnt_ln0[26] : sys_hb_cnt[25]);
assign led_ln1  = led_drive(lane0_word_align);
assign led_lck0 = led_drive(lane0_signal_detect);
assign led_lck1 = led_drive(tx_data_ok);

endmodule