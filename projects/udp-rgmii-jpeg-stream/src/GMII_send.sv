module GMII_send #(
    parameter BOARD_MAC  = 48'h11_45_14_19_19_81,
    parameter BOARD_IP   = {8'd192, 8'd168, 8'd3, 8'd2},
    parameter BOARD_PORT = 16'h8000,
    parameter DES_MAC    = 48'hE4_A8_DF_B0_EE_42,
    parameter DES_IP     = {8'd192, 8'd168, 8'd3, 8'd3},
    parameter DES_PORT   = 16'h8000,
    parameter DATA_SIZE  = 16'd1472
)(
    input             rst_n,
    input             GMII_GTXCLK,
    input             frame_ready,
    input      [15:0] frame_len,
    output reg [15:0] frame_rd_addr,
    input      [7:0]  frame_rd_data,
    output reg [7:0]  GMII_TXD,
    output reg        GMII_TXEN,
    output reg        GMII_TXER,
    output reg        tx_start,
    output reg        tx_frame_done,
    output reg [15:0] tx_addr,
    output reg [7:0]  tx_data
);

localparam [63:0]  PREAMBLE_SFD   = 64'h55_55_55_55_55_55_55_D5;
localparam [111:0] MAC_DATA       = {DES_MAC, BOARD_MAC, 16'h0800};
localparam [11:0]  IPG_CYCLES     = 12'd32;
localparam [15:0]  APP_HEADER_LEN = 16'd11;
localparam [15:0]  CHUNK_SIZE     = DATA_SIZE - APP_HEADER_LEN;
localparam [15:0]  IP_TOTAL_LEN   = DATA_SIZE + 16'd28;
localparam [15:0]  UDP_TOTAL_LEN  = DATA_SIZE + 16'd8;
localparam [15:0]  IP_CHECKSUM    = 16'h6DBB;
localparam [1:0]   RAM_WAIT_CYCLES = 2'd2;
localparam [11:0]  BUF_PREFETCH_START = 12'd9;

localparam [3:0] IDLE        = 4'd0;
localparam [3:0] LOAD_RAM    = 4'd1;
localparam [3:0] LOAD_WAIT   = 4'd2;
localparam [3:0] LOAD_LATCH  = 4'd3;
localparam [3:0] LOAD_CHECK  = 4'd4;
localparam [3:0] LOAD_WRITE  = 4'd5;
localparam [3:0] PACKET_HEAD = 4'd6;
localparam [3:0] SEND_MAC    = 4'd7;
localparam [3:0] SEND_HEADER = 4'd8;
localparam [3:0] SEND_DATA   = 4'd9;
localparam [3:0] SEND_CRC    = 4'd10;
localparam [3:0] DELAY       = 4'd11;

reg [3:0]  state;
reg [11:0] send_cnt;

reg [31:0] packet_header [0:6];

wire [31:0] crc_data;
reg         crc_rst;
reg         crc_en;

reg  [31:0] frame_id;
reg  [15:0] pkt_id;
reg  [15:0] file_offset;
reg  [15:0] base_addr;
reg  [15:0] active_frame_len;
reg  [10:0] payload_len;
reg         last_pkt_flag;
reg  [10:0] load_idx;
reg  [1:0]  load_wait_cnt;
reg  [7:0]  ram_data_latched;
reg  [7:0]  ram_data_check;

reg         buf_we;
reg  [10:0] buf_waddr;
reg  [7:0]  buf_wdata;
reg  [10:0] buf_raddr;
wire [7:0]  buf_rdata;

wire tx_active = (state == PACKET_HEAD) ||
                 (state == SEND_MAC)    ||
                 (state == SEND_HEADER) ||
                 (state == SEND_DATA)   ||
                 (state == SEND_CRC);
wire [15:0] remaining_len = frame_len - file_offset;

packet_buffer_sdp_gowin u_packet_buffer (
    .clk     (GMII_GTXCLK),
    .wr_en   (buf_we),
    .wr_addr (buf_waddr),
    .wr_data (buf_wdata),
    .rd_addr (buf_raddr),
    .rd_data (buf_rdata)
);

always @(posedge GMII_GTXCLK or negedge rst_n) begin
    if (!rst_n) begin
        GMII_TXEN <= 1'b0;
        GMII_TXER <= 1'b0;
    end else begin
        GMII_TXEN <= tx_active;
        GMII_TXER <= 1'b0;
    end
end

always @(posedge GMII_GTXCLK or negedge rst_n) begin
    if (!rst_n) begin
        state            <= IDLE;
        send_cnt         <= 12'd0;
        frame_id         <= 32'd0;
        pkt_id           <= 16'd0;
        file_offset      <= 16'd0;
        base_addr        <= 16'd0;
        active_frame_len <= 16'd0;
        payload_len      <= 11'd0;
        last_pkt_flag    <= 1'b0;
        load_idx         <= 11'd0;
        load_wait_cnt    <= 2'd0;
        ram_data_latched <= 8'd0;
        ram_data_check   <= 8'd0;
        frame_rd_addr    <= 16'd0;
        crc_rst          <= 1'b1;
        crc_en           <= 1'b0;
        GMII_TXD         <= 8'd0;
        tx_start         <= 1'b0;
        tx_frame_done    <= 1'b0;
        tx_addr          <= 16'd0;
        tx_data          <= 8'd0;
        buf_we           <= 1'b0;
        buf_waddr        <= 11'd0;
        buf_wdata        <= 8'd0;
        buf_raddr        <= 11'd0;
        packet_header[0] <= 32'd0;
        packet_header[1] <= 32'd0;
        packet_header[2] <= 32'd0;
        packet_header[3] <= 32'd0;
        packet_header[4] <= 32'd0;
        packet_header[5] <= 32'd0;
        packet_header[6] <= 32'd0;
    end else begin
        buf_we   <= 1'b0;
        tx_start <= 1'b0;
        tx_frame_done <= 1'b0;
        tx_addr  <= frame_rd_addr;
        tx_data  <= frame_rd_data;

        case (state)
            IDLE: begin
                send_cnt      <= 12'd0;
                load_idx      <= 11'd0;
                load_wait_cnt <= 2'd0;
                GMII_TXD      <= 8'd0;
                crc_rst       <= 1'b1;
                crc_en        <= 1'b0;
                buf_raddr     <= 11'd0;

                packet_header[0] <= {16'h4500, IP_TOTAL_LEN};
                packet_header[1] <= {16'h0000, 16'h4000};
                packet_header[2] <= {8'h80, 8'h11, IP_CHECKSUM};
                packet_header[3] <= BOARD_IP;
                packet_header[4] <= DES_IP;
                packet_header[5] <= {BOARD_PORT, DES_PORT};
                packet_header[6] <= {UDP_TOTAL_LEN, 16'h0000};

                if (frame_ready && (frame_len != 16'd0)) begin
                    active_frame_len <= frame_len;
                    base_addr        <= file_offset;

                    if (file_offset + CHUNK_SIZE >= frame_len) begin
                        payload_len   <= remaining_len[10:0];
                        last_pkt_flag <= 1'b1;
                    end else begin
                        payload_len   <= CHUNK_SIZE[10:0];
                        last_pkt_flag <= 1'b0;
                    end

                    tx_start <= 1'b1;
                    state    <= LOAD_RAM;
                end
            end

            LOAD_RAM: begin
                load_wait_cnt <= 2'd0;
                frame_rd_addr <= base_addr + load_idx;
                state         <= LOAD_WAIT;
            end

            LOAD_WAIT: begin
                if (load_wait_cnt == (RAM_WAIT_CYCLES - 2'd1)) begin
                    state <= LOAD_LATCH;
                end else begin
                    load_wait_cnt <= load_wait_cnt + 2'd1;
                end
            end

            LOAD_LATCH: begin
                ram_data_latched <= frame_rd_data;
                state            <= LOAD_CHECK;
            end

            LOAD_CHECK: begin
                ram_data_check <= frame_rd_data;

                if (frame_rd_data == ram_data_latched) begin
                    state <= LOAD_WRITE;
                end else begin
                    ram_data_latched <= frame_rd_data;
                end
            end

            LOAD_WRITE: begin
                buf_we    <= 1'b1;
                buf_waddr <= load_idx;
                buf_wdata <= ram_data_check;

                if (load_idx + 11'd1 < payload_len) begin
                    load_idx <= load_idx + 11'd1;
                    state    <= LOAD_RAM;
                end else begin
                    send_cnt <= 12'd0;
                    state    <= PACKET_HEAD;
                end
            end

            PACKET_HEAD: begin
                send_cnt <= (send_cnt == 12'd7) ? 12'd0 : (send_cnt + 12'd1);
                GMII_TXD <= PREAMBLE_SFD[(7 - send_cnt[2:0]) * 8 +: 8];

                if (send_cnt == 12'd6)
                    crc_rst <= 1'b0;

                if (send_cnt == 12'd7) begin
                    crc_en <= 1'b1;
                    state  <= SEND_MAC;
                end
            end

            SEND_MAC: begin
                send_cnt <= (send_cnt == 12'd13) ? 12'd0 : (send_cnt + 12'd1);
                GMII_TXD <= MAC_DATA[(13 - send_cnt[3:0]) * 8 +: 8];

                if (send_cnt == 12'd13)
                    state <= SEND_HEADER;
            end

            SEND_HEADER: begin
                send_cnt <= (send_cnt == 12'd27) ? 12'd0 : (send_cnt + 12'd1);
                GMII_TXD <= packet_header[send_cnt[11:2]][(3 - send_cnt[1:0]) * 8 +: 8];

                if (send_cnt == 12'd27)
                    state <= SEND_DATA;
            end

            SEND_DATA: begin
                if (send_cnt == (DATA_SIZE - 1)) begin
                    send_cnt <= 12'd0;

                    if (last_pkt_flag) begin
                        tx_frame_done <= 1'b1;
                        frame_id    <= frame_id + 32'd1;
                        pkt_id      <= 16'd0;
                        file_offset <= 16'd0;
                    end else begin
                        pkt_id      <= pkt_id + 16'd1;
                        file_offset <= file_offset + payload_len;
                    end

                    state <= SEND_CRC;
                end else begin
                    send_cnt <= send_cnt + 12'd1;
                end

                if ((send_cnt >= BUF_PREFETCH_START) &&
                    ((send_cnt - BUF_PREFETCH_START) < payload_len)) begin
                    buf_raddr <= send_cnt[10:0] - BUF_PREFETCH_START[10:0];
                end

                case (send_cnt)
                    12'd0:  GMII_TXD <= frame_id[31:24];
                    12'd1:  GMII_TXD <= frame_id[23:16];
                    12'd2:  GMII_TXD <= frame_id[15:8];
                    12'd3:  GMII_TXD <= frame_id[7:0];
                    12'd4:  GMII_TXD <= pkt_id[15:8];
                    12'd5:  GMII_TXD <= pkt_id[7:0];
                    12'd6:  GMII_TXD <= 8'd0;
                    12'd7:  GMII_TXD <= 8'd0;
                    12'd8:  GMII_TXD <= active_frame_len[15:8];
                    12'd9:  GMII_TXD <= active_frame_len[7:0];
                    12'd10: GMII_TXD <= last_pkt_flag ? 8'h01 : 8'h00;

                    default: begin
                        if ((send_cnt - 12'd11) < payload_len)
                            GMII_TXD <= buf_rdata;
                        else
                            GMII_TXD <= 8'h00;
                    end
                endcase
            end

            SEND_CRC: begin
                send_cnt <= (send_cnt == 12'd3) ? 12'd0 : (send_cnt + 12'd1);

                if (send_cnt == 12'd0)
                    crc_en <= 1'b0;

                case (send_cnt)
                    12'd0: GMII_TXD <= {~crc_data[24], ~crc_data[25], ~crc_data[26], ~crc_data[27],
                                        ~crc_data[28], ~crc_data[29], ~crc_data[30], ~crc_data[31]};
                    12'd1: GMII_TXD <= {~crc_data[16], ~crc_data[17], ~crc_data[18], ~crc_data[19],
                                        ~crc_data[20], ~crc_data[21], ~crc_data[22], ~crc_data[23]};
                    12'd2: GMII_TXD <= {~crc_data[8],  ~crc_data[9],  ~crc_data[10], ~crc_data[11],
                                        ~crc_data[12], ~crc_data[13], ~crc_data[14], ~crc_data[15]};
                    12'd3: GMII_TXD <= {~crc_data[0],  ~crc_data[1],  ~crc_data[2],  ~crc_data[3],
                                        ~crc_data[4],  ~crc_data[5],  ~crc_data[6],  ~crc_data[7]};
                endcase

                if (send_cnt == 12'd3) begin
                    state   <= DELAY;
                    crc_rst <= 1'b1;
                end
            end

            DELAY: begin
                GMII_TXD <= 8'd0;
                send_cnt <= (send_cnt == (IPG_CYCLES - 12'd1)) ? 12'd0 : (send_cnt + 12'd1);

                if (send_cnt == (IPG_CYCLES - 12'd1))
                    state <= IDLE;
            end

            default: begin
                state <= IDLE;
            end
        endcase
    end
end

crc crc32_inst (
    .Clk     (GMII_GTXCLK),
    .Reset   (crc_rst),
    .Data_in (GMII_TXD),
    .Enable  (crc_en),
    .Crc     (crc_data),
    .CrcNext ()
);

endmodule

module packet_buffer_sdp_gowin(
    input             clk,
    input             wr_en,
    input      [10:0] wr_addr,
    input      [7:0]  wr_data,
    input      [10:0] rd_addr,
    output     [7:0]  rd_data
);

    wire [31:0] rd_data_full;
    wire [13:0] wr_addr_full = {wr_addr, 3'b000};
    wire [13:0] rd_addr_full = {rd_addr, 3'b000};

    assign rd_data = rd_data_full[7:0];

    SDPB #(
        .READ_MODE  (1'b0),
        .BIT_WIDTH_0(8),
        .BIT_WIDTH_1(8),
        .BLK_SEL_0  (3'b000),
        .BLK_SEL_1  (3'b000),
        .RESET_MODE ("SYNC")
    ) u_sdpb (
        .DO      (rd_data_full),
        .DI      ({24'd0, wr_data}),
        .BLKSELA (3'b000),
        .BLKSELB (3'b000),
        .ADA     (wr_addr_full),
        .ADB     (rd_addr_full),
        .CLKA    (clk),
        .CLKB    (clk),
        .CEA     (wr_en),
        .CEB     (1'b1),
        .OCE     (1'b1),
        .RESET   (1'b0)
    );

endmodule
