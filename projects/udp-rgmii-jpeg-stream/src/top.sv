module top #(
    parameter BOARD_MAC  = 48'h11_45_14_19_19_81,
    parameter BOARD_IP   = {8'd192, 8'd168, 8'd3, 8'd2},
    parameter BOARD_PORT = 16'h8000,
    parameter DES_MAC    = 48'hE4_A8_DF_B0_EE_42,
    parameter DES_IP     = {8'd192, 8'd168, 8'd3, 8'd3},
    parameter DES_PORT   = 16'h8000,
    parameter DATA_SIZE  = 16'd1472
)(
    input        sys_clk,
    input        rst_n,

    input        RGMII_RXCLK,
    input  [3:0] RGMII_RXD,
    input        RGMII_RXDV,

    output       RGMII_GTXCLK,
    output [3:0] RGMII_TXD,
    output       RGMII_TXEN,
    output       RGMII_RST_N,
    output       PHY_CLK,
    output       led_test
);

wire clk_125m;
wire clk_unused;

GMII_pll u_pll (
    .clkin    (sys_clk),
    .init_clk (sys_clk),
    .clkout0  (clk_125m),
    .clkout1  (clk_unused)
);

assign PHY_CLK = 1'b0;

localparam PHY_RST_TICKS = 24'd1_000_000;

reg [23:0] phy_rst_cnt  = 24'd0;
reg        phy_rst_done = 1'b0;

always @(posedge sys_clk or negedge rst_n) begin
    if (!rst_n) begin
        phy_rst_cnt  <= 24'd0;
        phy_rst_done <= 1'b0;
    end else if (!phy_rst_done) begin
        if (phy_rst_cnt == PHY_RST_TICKS - 1'd1)
            phy_rst_done <= 1'b1;
        else
            phy_rst_cnt <= phy_rst_cnt + 24'd1;
    end
end

assign RGMII_RST_N = phy_rst_done;

(* syn_keep = 1 *) wire [7:0] gmii_rxd;
(* syn_keep = 1 *) wire       gmii_rx_dv;
(* syn_keep = 1 *) wire       gmii_rx_er;
(* syn_keep = 1 *) wire       rx_clk = ~RGMII_RXCLK;
wire                          rx_rst_n = rst_n & phy_rst_done;

rgmii_rx_to_gmii u_rgmii_rx (
    .RGMII_RXCLK (rx_clk),
    .RGMII_RXD   (RGMII_RXD),
    .RGMII_RXDV  (RGMII_RXDV),
    .gmii_rxd    (gmii_rxd),
    .gmii_rx_dv  (gmii_rx_dv),
    .gmii_rx_er  (gmii_rx_er)
);

(* syn_keep = 1 *) wire        fifo_wr_en;
(* syn_keep = 1 *) wire [31:0] fifo_wr_data;
(* syn_keep = 1 *) wire        rx_pkt_valid;
(* syn_keep = 1 *) wire [31:0] rx_frame_id;
(* syn_keep = 1 *) wire [15:0] rx_pkt_id;
(* syn_keep = 1 *) wire [31:0] rx_offset;
(* syn_keep = 1 *) wire [15:0] rx_payload_len;
(* syn_keep = 1 *) wire [31:0] rx_frame_len;
(* syn_keep = 1 *) wire        rx_last_pkt;
(* syn_keep = 1 *) wire        rx_bad_packet;
(* syn_keep = 1 *) wire [3:0]  rx_state;
(* syn_keep = 1 *) wire        fifo_full;
(* syn_keep = 1 *) wire        fifo_empty;

udp_jpeg_rx_loader #(
    .LOCAL_MAC  (BOARD_MAC),
    .LOCAL_IP   (BOARD_IP),
    .LOCAL_PORT (BOARD_PORT),
    .BYTE_REPEAT(5)
) u_rx_loader (
    .clk            (rx_clk),
    .rst_n          (rx_rst_n),
    .gmii_rxd       (gmii_rxd),
    .gmii_rx_dv     (gmii_rx_dv),
    .gmii_rx_er     (gmii_rx_er),
    .fifo_wr_en     (fifo_wr_en),
    .fifo_wr_data   (fifo_wr_data),
    .fifo_full      (fifo_full),
    .rx_pkt_valid   (rx_pkt_valid),
    .rx_frame_id    (rx_frame_id),
    .rx_pkt_id      (rx_pkt_id),
    .rx_offset      (rx_offset),
    .rx_payload_len (rx_payload_len),
    .rx_frame_len   (rx_frame_len),
    .rx_last_pkt    (rx_last_pkt),
    .rx_bad_packet  (rx_bad_packet),
    .rx_state       (rx_state)
);

(* syn_keep = 1 *) wire        fifo_rd_en;
(* syn_keep = 1 *) wire [31:0] fifo_rd_word;
(* syn_keep = 1 *) wire [7:0]  fifo_rd_data;
wire [11:0] fifo_level;

rx_stream_fifo #(
    .WIDTH      (32),
    .ADDR_WIDTH (11)
) u_rx_fifo (
    .clk     (rx_clk),
    .rst_n   (rx_rst_n),
    .wr_en   (fifo_wr_en),
    .wr_data (fifo_wr_data),
    .rd_en   (fifo_rd_en),
    .rd_data (fifo_rd_word),
    .empty   (fifo_empty),
    .full    (fifo_full),
    .level   (fifo_level)
);

(* syn_keep = 1 *) wire        ram_wr_en;
(* syn_keep = 1 *) wire [15:0] ram_wr_addr;
(* syn_keep = 1 *) wire [7:0]  ram_wr_data;
(* syn_keep = 1 *) wire [15:0] frame_len_reg;
(* syn_keep = 1 *) wire        jpeg_header_ok;
(* syn_keep = 1 *) wire        jpeg_tail_ok;
(* syn_keep = 1 *) wire        rx_frame_done;
(* syn_keep = 1 *) wire        frame_ready_toggle;
(* syn_keep = 1 *) reg  [15:0] dbg_rx_dv_count = 16'd0;
(* syn_keep = 1 *) reg  [15:0] dbg_rx_pkt_count = 16'd0;
(* syn_keep = 1 *) reg  [15:0] dbg_fifo_wr_count = 16'd0;
(* syn_keep = 1 *) reg  [15:0] dbg_fifo_rd_count = 16'd0;
(* syn_keep = 1 *) reg  [15:0] dbg_ram_wr_count = 16'd0;
(* syn_keep = 1 *) reg  [15:0] dbg_frame_done_count = 16'd0;
(* syn_keep = 1 *) reg  [15:0] dbg_bad_packet_count = 16'd0;
(* syn_keep = 1 *) reg  [7:0]  dbg_last_rx_byte = 8'd0;
(* syn_keep = 1 *) reg         dbg_rx_dv_d = 1'b0;

reg        gao_gmii_rx_dv       /* synthesis syn_preserve = 1 */;
reg        gao_gmii_rx_er       /* synthesis syn_preserve = 1 */;
reg [7:0]  gao_gmii_rxd         /* synthesis syn_preserve = 1 */;
reg [3:0]  gao_rx_state         /* synthesis syn_preserve = 1 */;
reg        gao_rx_bad_packet    /* synthesis syn_preserve = 1 */;
reg        gao_rx_pkt_valid     /* synthesis syn_preserve = 1 */;
reg        gao_rx_last_pkt      /* synthesis syn_preserve = 1 */;
reg [15:0] gao_rx_pkt_id        /* synthesis syn_preserve = 1 */;
reg [15:0] gao_rx_payload_len   /* synthesis syn_preserve = 1 */;
reg [15:0] gao_rx_offset        /* synthesis syn_preserve = 1 */;
reg        gao_fifo_wr_en       /* synthesis syn_preserve = 1 */;
reg        gao_fifo_rd_en       /* synthesis syn_preserve = 1 */;
reg        gao_fifo_empty       /* synthesis syn_preserve = 1 */;
reg        gao_fifo_full        /* synthesis syn_preserve = 1 */;
reg        gao_ram_wr_en        /* synthesis syn_preserve = 1 */;
reg [15:0] gao_ram_wr_addr      /* synthesis syn_preserve = 1 */;
reg [7:0]  gao_ram_wr_data      /* synthesis syn_preserve = 1 */;
reg        gao_jpeg_header_ok   /* synthesis syn_preserve = 1 */;
reg        gao_jpeg_tail_ok     /* synthesis syn_preserve = 1 */;
reg        gao_rx_frame_done    /* synthesis syn_preserve = 1 */;
reg        gao_frame_ready      /* synthesis syn_preserve = 1 */;
reg        gao_frame_ready_toggle /* synthesis syn_preserve = 1 */;
reg [15:0] gao_frame_len_reg    /* synthesis syn_preserve = 1 */;
reg        gao_tx_frame_ready   /* synthesis syn_preserve = 1 */;
reg        gao_tx_start         /* synthesis syn_preserve = 1 */;
reg [15:0] gao_tx_addr          /* synthesis syn_preserve = 1 */;
reg [7:0]  gao_tx_data          /* synthesis syn_preserve = 1 */;
reg [15:0] gao_dbg_rx_dv_count  /* synthesis syn_preserve = 1 */;
reg [15:0] gao_dbg_rx_pkt_count /* synthesis syn_preserve = 1 */;
reg [15:0] gao_dbg_fifo_wr_count /* synthesis syn_preserve = 1 */;
reg [15:0] gao_dbg_fifo_rd_count /* synthesis syn_preserve = 1 */;
reg [15:0] gao_dbg_ram_wr_count /* synthesis syn_preserve = 1 */;
reg [15:0] gao_dbg_frame_done_count /* synthesis syn_preserve = 1 */;
reg [15:0] gao_dbg_bad_packet_count /* synthesis syn_preserve = 1 */;
reg [7:0]  gao_dbg_last_rx_byte /* synthesis syn_preserve = 1 */;
reg        frame_ready_toggle_d /* synthesis syn_preserve = 1 */;
reg [2:0]  tx_start_toggle_sync /* synthesis syn_preserve = 1 */;

fifo_to_frame_writer u_frame_writer (
    .clk                (rx_clk),
    .rst_n              (rx_rst_n),
    .fifo_rd_en         (fifo_rd_en),
    .fifo_rd_data       (fifo_rd_word),
    .fifo_empty         (fifo_empty),
    .ram_wr_en          (ram_wr_en),
    .ram_wr_addr        (ram_wr_addr),
    .ram_wr_data        (ram_wr_data),
    .frame_len_reg      (frame_len_reg),
    .jpeg_header_ok     (jpeg_header_ok),
    .jpeg_tail_ok       (jpeg_tail_ok),
    .rx_frame_done      (rx_frame_done),
    .frame_ready_toggle (frame_ready_toggle),
    .fifo_rd_data_dbg   (fifo_rd_data)
);

always @(posedge rx_clk or negedge rx_rst_n) begin
    if (!rx_rst_n) begin
        dbg_rx_dv_count       <= 16'd0;
        dbg_rx_pkt_count      <= 16'd0;
        dbg_fifo_wr_count     <= 16'd0;
        dbg_fifo_rd_count     <= 16'd0;
        dbg_ram_wr_count      <= 16'd0;
        dbg_frame_done_count  <= 16'd0;
        dbg_bad_packet_count  <= 16'd0;
        dbg_last_rx_byte      <= 8'd0;
        dbg_rx_dv_d           <= 1'b0;
        gao_gmii_rx_dv        <= 1'b0;
        gao_gmii_rx_er        <= 1'b0;
        gao_gmii_rxd          <= 8'd0;
        gao_rx_state          <= 4'd0;
        gao_rx_bad_packet     <= 1'b0;
        gao_rx_pkt_valid      <= 1'b0;
        gao_rx_last_pkt       <= 1'b0;
        gao_rx_pkt_id         <= 16'd0;
        gao_rx_payload_len    <= 16'd0;
        gao_rx_offset         <= 16'd0;
        gao_fifo_wr_en        <= 1'b0;
        gao_fifo_rd_en        <= 1'b0;
        gao_fifo_empty        <= 1'b0;
        gao_fifo_full         <= 1'b0;
        gao_ram_wr_en         <= 1'b0;
        gao_ram_wr_addr       <= 16'd0;
        gao_ram_wr_data       <= 8'd0;
        gao_jpeg_header_ok    <= 1'b0;
        gao_jpeg_tail_ok      <= 1'b0;
        gao_rx_frame_done     <= 1'b0;
        gao_frame_ready       <= 1'b0;
        gao_frame_ready_toggle <= 1'b0;
        gao_frame_len_reg     <= 16'd0;
        gao_tx_frame_ready    <= 1'b0;
        gao_tx_start          <= 1'b0;
        gao_tx_addr           <= 16'd0;
        gao_tx_data           <= 8'd0;
        gao_dbg_rx_dv_count   <= 16'd0;
        gao_dbg_rx_pkt_count  <= 16'd0;
        gao_dbg_fifo_wr_count <= 16'd0;
        gao_dbg_fifo_rd_count <= 16'd0;
        gao_dbg_ram_wr_count  <= 16'd0;
        gao_dbg_frame_done_count <= 16'd0;
        gao_dbg_bad_packet_count <= 16'd0;
        gao_dbg_last_rx_byte  <= 8'd0;
        frame_ready_toggle_d  <= 1'b0;
        tx_start_toggle_sync  <= 3'd0;
    end else begin
        dbg_rx_dv_d <= gmii_rx_dv;
        frame_ready_toggle_d <= frame_ready_toggle;
        tx_start_toggle_sync <= {tx_start_toggle_sync[1:0], tx_start_toggle};

        if (gmii_rx_dv) begin
            dbg_rx_dv_count  <= dbg_rx_dv_count + 16'd1;
            dbg_last_rx_byte <= gmii_rxd;
        end

        if (rx_pkt_valid)
            dbg_rx_pkt_count <= dbg_rx_pkt_count + 16'd1;

        if (fifo_wr_en)
            dbg_fifo_wr_count <= dbg_fifo_wr_count + 16'd1;

        if (fifo_rd_en)
            dbg_fifo_rd_count <= dbg_fifo_rd_count + 16'd1;

        if (ram_wr_en)
            dbg_ram_wr_count <= dbg_ram_wr_count + 16'd1;

        if (rx_frame_done)
            dbg_frame_done_count <= dbg_frame_done_count + 16'd1;

        if (rx_bad_packet)
            dbg_bad_packet_count <= dbg_bad_packet_count + 16'd1;

        gao_gmii_rx_dv        <= gmii_rx_dv;
        gao_gmii_rx_er        <= gmii_rx_er;
        gao_gmii_rxd          <= gmii_rxd;
        gao_rx_state          <= rx_state;
        gao_rx_bad_packet     <= rx_bad_packet;
        gao_rx_pkt_valid      <= rx_pkt_valid;
        gao_rx_last_pkt       <= rx_last_pkt;
        gao_rx_pkt_id         <= rx_pkt_id;
        gao_rx_payload_len    <= rx_payload_len;
        gao_rx_offset         <= rx_offset[15:0];
        gao_fifo_wr_en        <= fifo_wr_en;
        gao_fifo_rd_en        <= fifo_rd_en;
        gao_fifo_empty        <= fifo_empty;
        gao_fifo_full         <= fifo_full;
        gao_ram_wr_en         <= ram_wr_en;
        gao_ram_wr_addr       <= ram_wr_addr;
        gao_ram_wr_data       <= ram_wr_data;
        gao_jpeg_header_ok    <= jpeg_header_ok;
        gao_jpeg_tail_ok      <= jpeg_tail_ok;
        gao_rx_frame_done     <= rx_frame_done;
        gao_frame_ready       <= frame_ready_toggle ^ frame_ready_toggle_d;
        gao_frame_ready_toggle <= frame_ready_toggle;
        gao_frame_len_reg     <= frame_len_reg;
        gao_tx_frame_ready    <= tx_frame_ready;
        gao_tx_start          <= tx_start_toggle_sync[2] ^ tx_start_toggle_sync[1];
        gao_tx_addr           <= tx_addr;
        gao_tx_data           <= tx_data;
        gao_dbg_rx_dv_count   <= dbg_rx_dv_count;
        gao_dbg_rx_pkt_count  <= dbg_rx_pkt_count;
        gao_dbg_fifo_wr_count <= dbg_fifo_wr_count;
        gao_dbg_fifo_rd_count <= dbg_fifo_rd_count;
        gao_dbg_ram_wr_count  <= dbg_ram_wr_count;
        gao_dbg_frame_done_count <= dbg_frame_done_count;
        gao_dbg_bad_packet_count <= dbg_bad_packet_count;
        gao_dbg_last_rx_byte  <= dbg_last_rx_byte;
    end
end

(* syn_keep = 1 *) wire [15:0] tx_addr;
(* syn_keep = 1 *) wire [7:0]  tx_data;
wire [15:0] frame_rd_addr;
wire [7:0]  frame_rd_data;

jpeg_frame_ram u_frame_ram (
    .wr_clk  (rx_clk),
    .wr_en   (ram_wr_en),
    .wr_addr (ram_wr_addr),
    .wr_data (ram_wr_data),
    .rd_clk  (clk_125m),
    .rd_addr (frame_rd_addr),
    .rd_data (frame_rd_data)
);

reg [2:0]  frame_ready_sync = 3'd0;
reg [15:0] frame_len_meta = 16'd0;
reg [15:0] frame_len_sync = 16'd0;
(* syn_keep = 1 *) reg        tx_frame_ready = 1'b0;
reg [15:0] tx_frame_len = 16'd0;

always @(posedge clk_125m or negedge rst_n) begin
    if (!rst_n) begin
        frame_ready_sync <= 3'd0;
        frame_len_meta   <= 16'd0;
        frame_len_sync   <= 16'd0;
        tx_frame_ready   <= 1'b0;
        tx_frame_len     <= 16'd0;
    end else begin
        frame_ready_sync <= {frame_ready_sync[1:0], frame_ready_toggle};
        frame_len_meta   <= frame_len_reg;
        frame_len_sync   <= frame_len_meta;

        if (frame_ready_sync[2] ^ frame_ready_sync[1]) begin
            // Frame mới sẵn sàng → báo cho GMII_send
            tx_frame_ready <= 1'b1;
            tx_frame_len   <= frame_len_sync;
        end else if (tx_frame_done) begin
            // Keep frame_ready asserted until GMII_send reaches the last packet.
            tx_frame_ready <= 1'b0;
        end
    end
end

wire [7:0] gmii_txd;
wire       gmii_txen;
(* syn_keep = 1 *) wire tx_start;
(* syn_keep = 1 *) wire tx_frame_done;
(* syn_keep = 1 *) reg  tx_start_toggle = 1'b0;

always @(posedge clk_125m or negedge rst_n) begin
    if (!rst_n)
        tx_start_toggle <= 1'b0;
    else if (tx_start)
        tx_start_toggle <= ~tx_start_toggle;
end

GMII_send #(
    .BOARD_MAC  (BOARD_MAC),
    .BOARD_IP   (BOARD_IP),
    .BOARD_PORT (BOARD_PORT),
    .DES_MAC    (DES_MAC),
    .DES_IP     (DES_IP),
    .DES_PORT   (DES_PORT),
    .DATA_SIZE  (DATA_SIZE)
) u_gmii_send (
    .rst_n         (rst_n & phy_rst_done),
    .GMII_GTXCLK   (clk_125m),
    .frame_ready   (tx_frame_ready),
    .frame_len     (tx_frame_len),
    .frame_rd_addr (frame_rd_addr),
    .frame_rd_data (frame_rd_data),
    .GMII_TXD      (gmii_txd),
    .GMII_TXEN     (gmii_txen),
    .GMII_TXER     (),
    .tx_start      (tx_start),
    .tx_frame_done (tx_frame_done),
    .tx_addr       (tx_addr),
    .tx_data       (tx_data)
);

reg [7:0] gmii_txd_r;
reg       gmii_txen_r;

always @(posedge clk_125m) begin
    gmii_txd_r  <= gmii_txd;
    gmii_txen_r <= gmii_txen;
end

wire [3:0] rgmii_txd_pre;

GMII2RGMII u_gmii2rgmii (
    .clk (clk_125m),
    .din (gmii_txd_r),
    .q   (rgmii_txd_pre)
);

assign RGMII_TXD = rgmii_txd_pre;

ODDR u_oddr_en (
    .D0  (gmii_txen_r),
    .D1  (gmii_txen_r),
    .TX  (1'b0),
    .CLK (clk_125m),
    .Q0  (RGMII_TXEN),
    .Q1  ()
);

ODDR u_oddr_clk (
    .D0  (1'b1),
    .D1  (1'b0),
    .TX  (1'b0),
    .CLK (clk_125m),
    .Q0  (RGMII_GTXCLK),
    .Q1  ()
);

reg [26:0] hb_cnt = 27'd0;
always @(posedge clk_125m) hb_cnt <= hb_cnt + 27'd1;

assign led_test = tx_frame_ready ? hb_cnt[24] : hb_cnt[26];

endmodule
