// eth_udp_tx.v
// Bộ tạo khung Ethernet/IP/UDP từ gói SFP+ đã được phân tích.
// Chạy trong miền clk_eth (125 MHz, từ Gowin PLL).
//
// Định dạng khung gửi ra Wireshark:
//   Ethernet: DST_MAC(6) + SRC_MAC(6) + EtherType(2) = 14 byte
//   IPv4:     20 byte header cố định (checksum tự tính)
//   UDP:      8 byte header
//   Metadata: seq_num(4) + frame_id(4) + pkt_id(2) + payload_len(2) = 12 byte
//   Payload:  payload_len byte (dữ liệu bộ đếm từ Board A)
//   FCS:      4 byte CRC32 Ethernet
//   IFG:      12 byte 0x00 (inter-frame gap)
//
// Địa chỉ IP: FPGA = 192.168.0.2 (0xC0A80002), PC = 192.168.0.1 (0xC0A80001)
// Cổng UDP:   src = 0x1234, dst = 0x5678 (Wireshark: udp.port == 22136)

module eth_udp_tx #(
    parameter [47:0] SRC_MAC    = 48'hAABBCCDDEEFF,
    parameter [47:0] DST_MAC    = 48'hFFFFFFFFFFFF,  // broadcast
    parameter [31:0] SRC_IP     = 32'hC0A80002,      // 192.168.0.2
    parameter [31:0] DST_IP     = 32'hC0A80001,      // 192.168.0.1
    parameter [15:0] UDP_SRC_PORT = 16'h1234,
    parameter [15:0] UDP_DST_PORT = 16'h5678
)(
    input  wire        clk,          // 125 MHz
    input  wire        rst_n,

    // Kích hoạt từ miền lane0_rx_clk (đã qua CDC 2-FF)
    input  wire        pkt_trigger,  // xung 1 chu kỳ: có gói mới cần gửi

    // Metadata gói (ổn định khi pkt_trigger lên)
    input  wire [31:0] pkt_seq_num,
    input  wire [31:0] frame_id,
    input  wire [15:0] pkt_id,
    input  wire [15:0] payload_len,  // 0..512

    // Giao diện đọc framebuffer (cổng đọc dual-port BRAM)
    output reg  [14:0] fb_rd_addr,   // địa chỉ từ (word address)
    input  wire [15:0] fb_rd_data,   // {byte_odd, byte_even} = {high, low}

    // Byte stream ra RGMII TX
    output reg  [7:0]  tx_byte,
    output reg         tx_valid,
    output reg         tx_sof,       // start of frame (preamble đầu tiên)
    output reg         tx_eof        // end of frame (byte FCS cuối)
);

// ===================== Trạng thái FSM =====================
localparam ST_IDLE         = 5'd0;
localparam ST_PREAMBLE     = 5'd1;  // 7 byte 0x55
localparam ST_SFD          = 5'd2;  // 1 byte 0xD5
localparam ST_DST_MAC      = 5'd3;  // 6 byte
localparam ST_SRC_MAC      = 5'd4;  // 6 byte
localparam ST_ETHERTYPE    = 5'd5;  // 2 byte 0x0800
localparam ST_IP_HDR       = 5'd6;  // 20 byte
localparam ST_UDP_HDR      = 5'd7;  // 8 byte
localparam ST_META_HDR     = 5'd8;  // 12 byte (seq_num + frame_id + pkt_id + len)
localparam ST_PAYLOAD_PREP = 5'd9;  // 1 chu kỳ chờ BRAM
localparam ST_PAYLOAD_LO   = 5'd10; // gửi byte thấp của từ BRAM
localparam ST_PAYLOAD_HI   = 5'd11; // gửi byte cao của từ BRAM
localparam ST_FCS_0        = 5'd12; // FCS byte 0 (LSB)
localparam ST_FCS_1        = 5'd13;
localparam ST_FCS_2        = 5'd14;
localparam ST_FCS_3        = 5'd15; // FCS byte 3 (MSB)
localparam ST_IFG          = 5'd16; // inter-frame gap 12 byte

reg [4:0]  state;
reg [4:0]  byte_cnt;    // chỉ số byte trong trường header hiện tại (5-bit cho IP header 20B)
reg [9:0]  payload_cnt; // số byte payload đã gửi (0..511)
reg [7:0]  ifg_cnt;

// ===================== Latch metadata =====================
reg [31:0] seq_latch;
reg [31:0] fid_latch;
reg [15:0] pid_latch;
reg [15:0] plen_latch;

// ===================== Tính các trường độ dài =====================
// ip_total_length = 20 (IP) + 8 (UDP) + 12 (meta) + payload_len
wire [15:0] ip_total_len = 16'd40 + plen_latch;
// udp_length = 8 (UDP) + 12 (meta) + payload_len
wire [15:0] udp_len      = 16'd20 + plen_latch;

// IP header checksum (ones-complement)
// Tổng cố định của 8 từ 16-bit (không tính W1=ip_total_len và W5=checksum):
// 0x4500+0x0000+0x4000+0x4011+0xC0A8+0x0002+0xC0A8+0x0001 = 0x24664
// Sau carry: 0x4664+2 = 0x4666
// checksum = ~(0x4666 + ip_total_len)  [không overflow: max=0x488E<0xFFFF]
wire [15:0] ip_csum = ~(16'h4666 + ip_total_len);

// ===================== CRC32 Ethernet =====================
reg         crc_init;
reg         crc_valid;
reg  [7:0]  crc_data;
wire [31:0] crc_result;

crc32_eth u_crc32 (
    .clk      (clk),
    .rst_n    (rst_n),
    .init     (crc_init),
    .valid    (crc_valid),
    .data_in  (crc_data),
    .crc_result(crc_result)
);

// ===================== Bảng byte cho các header cố định =====================
// Dùng function để lấy byte theo vị trí, tránh luts lớn

function automatic [7:0] dst_mac_byte;
    input [2:0] idx;
begin
    case (idx)
        3'd0: dst_mac_byte = DST_MAC[47:40];
        3'd1: dst_mac_byte = DST_MAC[39:32];
        3'd2: dst_mac_byte = DST_MAC[31:24];
        3'd3: dst_mac_byte = DST_MAC[23:16];
        3'd4: dst_mac_byte = DST_MAC[15:8];
        3'd5: dst_mac_byte = DST_MAC[7:0];
        default: dst_mac_byte = 8'h00;
    endcase
end
endfunction

function automatic [7:0] src_mac_byte;
    input [2:0] idx;
begin
    case (idx)
        3'd0: src_mac_byte = SRC_MAC[47:40];
        3'd1: src_mac_byte = SRC_MAC[39:32];
        3'd2: src_mac_byte = SRC_MAC[31:24];
        3'd3: src_mac_byte = SRC_MAC[23:16];
        3'd4: src_mac_byte = SRC_MAC[15:8];
        3'd5: src_mac_byte = SRC_MAC[7:0];
        default: src_mac_byte = 8'h00;
    endcase
end
endfunction

function automatic [7:0] ip_hdr_byte;
    input [4:0] idx;
    // ip_total_len, ip_csum sẽ dùng biến latch
    reg [7:0] b;
begin
    case (idx)
        5'd0:  b = 8'h45;                // Version=4, IHL=5
        5'd1:  b = 8'h00;                // DSCP=0
        5'd2:  b = ip_total_len[15:8];   // Total length high
        5'd3:  b = ip_total_len[7:0];    // Total length low
        5'd4:  b = 8'h00;                // ID high
        5'd5:  b = 8'h00;                // ID low
        5'd6:  b = 8'h40;                // Flags: DF
        5'd7:  b = 8'h00;                // Fragment offset
        5'd8:  b = 8'h40;                // TTL = 64
        5'd9:  b = 8'h11;                // Protocol = UDP (17)
        5'd10: b = ip_csum[15:8];        // Checksum high
        5'd11: b = ip_csum[7:0];         // Checksum low
        5'd12: b = SRC_IP[31:24];        // Src IP b0
        5'd13: b = SRC_IP[23:16];        // Src IP b1
        5'd14: b = SRC_IP[15:8];         // Src IP b2
        5'd15: b = SRC_IP[7:0];          // Src IP b3
        5'd16: b = DST_IP[31:24];        // Dst IP b0
        5'd17: b = DST_IP[23:16];        // Dst IP b1
        5'd18: b = DST_IP[15:8];         // Dst IP b2
        5'd19: b = DST_IP[7:0];          // Dst IP b3
        default: b = 8'h00;
    endcase
    ip_hdr_byte = b;
end
endfunction

function automatic [7:0] udp_hdr_byte;
    input [2:0] idx;
    reg [7:0] b;
begin
    case (idx)
        3'd0: b = UDP_SRC_PORT[15:8];
        3'd1: b = UDP_SRC_PORT[7:0];
        3'd2: b = UDP_DST_PORT[15:8];
        3'd3: b = UDP_DST_PORT[7:0];
        3'd4: b = udp_len[15:8];
        3'd5: b = udp_len[7:0];
        3'd6: b = 8'h00;    // UDP checksum = 0 (tùy chọn trong IPv4)
        3'd7: b = 8'h00;
        default: b = 8'h00;
    endcase
    udp_hdr_byte = b;
end
endfunction

function automatic [7:0] meta_hdr_byte;
    input [3:0] idx;
    reg [7:0] b;
begin
    case (idx)
        4'd0:  b = seq_latch[31:24];
        4'd1:  b = seq_latch[23:16];
        4'd2:  b = seq_latch[15:8];
        4'd3:  b = seq_latch[7:0];
        4'd4:  b = fid_latch[31:24];
        4'd5:  b = fid_latch[23:16];
        4'd6:  b = fid_latch[15:8];
        4'd7:  b = fid_latch[7:0];
        4'd8:  b = pid_latch[15:8];
        4'd9:  b = pid_latch[7:0];
        4'd10: b = plen_latch[15:8];
        4'd11: b = plen_latch[7:0];
        default: b = 8'h00;
    endcase
    meta_hdr_byte = b;
end
endfunction

// ===================== Biến phụ =====================
reg [7:0] bram_lo_latch;  // lưu byte thấp khi đọc BRAM
reg [9:0] word_cnt;       // số từ BRAM đã gửi
wire [9:0] payload_words = (plen_latch[9:0] + 10'd1) >> 1; // ceil(plen/2), 10-bit clean

// ===================== FSM chính =====================
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        state       <= ST_IDLE;
        byte_cnt    <= 5'd0;
        payload_cnt <= 10'd0;
        word_cnt    <= 10'd0;
        ifg_cnt     <= 8'd0;
        tx_byte     <= 8'd0;
        tx_valid    <= 1'b0;
        tx_sof      <= 1'b0;
        tx_eof      <= 1'b0;
        crc_init    <= 1'b0;
        crc_valid   <= 1'b0;
        crc_data    <= 8'd0;
        fb_rd_addr  <= 15'd0;
        seq_latch   <= 32'd0;
        fid_latch   <= 32'd0;
        pid_latch   <= 16'd0;
        plen_latch  <= 16'd0;
        bram_lo_latch <= 8'd0;
    end else begin
        // Mặc định: tắt tín hiệu
        tx_valid  <= 1'b0;
        tx_sof    <= 1'b0;
        tx_eof    <= 1'b0;
        crc_init  <= 1'b0;
        crc_valid <= 1'b0;

        case (state)
            // ─── Chờ gói ────────────────────────────────────────────
            ST_IDLE: begin
                if (pkt_trigger) begin
                    // Latch metadata
                    seq_latch  <= pkt_seq_num;
                    fid_latch  <= frame_id;
                    pid_latch  <= pkt_id;
                    plen_latch <= payload_len;
                    // Reset CRC32
                    crc_init   <= 1'b1;
                    byte_cnt   <= 5'd0;
                    state      <= ST_PREAMBLE;
                end
            end

            // ─── Preamble: 7 byte 0x55 ──────────────────────────────
            ST_PREAMBLE: begin
                tx_byte  <= 8'h55;
                tx_valid <= 1'b1;
                tx_sof   <= (byte_cnt == 4'd0);
                if (byte_cnt == 5'd6) begin
                    byte_cnt <= 5'd0;
                    state    <= ST_SFD;
                end else begin
                    byte_cnt <= byte_cnt + 5'd1;
                end
            end

            // ─── SFD: 0xD5 ──────────────────────────────────────────
            ST_SFD: begin
                tx_byte  <= 8'hD5;
                tx_valid <= 1'b1;
                // Từ đây CRC32 bắt đầu (tính trên DST_MAC trở đi)
                state    <= ST_DST_MAC;
                byte_cnt <= 4'd0;
            end

            // ─── Destination MAC (6 byte) ───────────────────────────
            ST_DST_MAC: begin
                tx_byte   <= dst_mac_byte(byte_cnt[2:0]);
                tx_valid  <= 1'b1;
                crc_valid <= 1'b1;
                crc_data  <= dst_mac_byte(byte_cnt[2:0]);
                if (byte_cnt == 5'd5) begin
                    byte_cnt <= 5'd0;
                    state    <= ST_SRC_MAC;
                end else begin
                    byte_cnt <= byte_cnt + 5'd1;
                end
            end

            // ─── Source MAC (6 byte) ────────────────────────────────
            ST_SRC_MAC: begin
                tx_byte   <= src_mac_byte(byte_cnt[2:0]);
                tx_valid  <= 1'b1;
                crc_valid <= 1'b1;
                crc_data  <= src_mac_byte(byte_cnt[2:0]);
                if (byte_cnt == 5'd5) begin
                    byte_cnt <= 5'd0;
                    state    <= ST_ETHERTYPE;
                end else begin
                    byte_cnt <= byte_cnt + 5'd1;
                end
            end

            // ─── EtherType 0x0800 (2 byte) ──────────────────────────
            ST_ETHERTYPE: begin
                tx_byte   <= (byte_cnt == 4'd0) ? 8'h08 : 8'h00;
                tx_valid  <= 1'b1;
                crc_valid <= 1'b1;
                crc_data  <= (byte_cnt == 4'd0) ? 8'h08 : 8'h00;
                if (byte_cnt == 5'd1) begin
                    byte_cnt <= 5'd0;
                    state    <= ST_IP_HDR;
                end else begin
                    byte_cnt <= byte_cnt + 5'd1;
                end
            end

            // ─── IP Header (20 byte) ────────────────────────────────
            ST_IP_HDR: begin
                tx_byte   <= ip_hdr_byte(byte_cnt);
                tx_valid  <= 1'b1;
                crc_valid <= 1'b1;
                crc_data  <= ip_hdr_byte(byte_cnt);
                if (byte_cnt == 5'd19) begin
                    byte_cnt <= 5'd0;
                    state    <= ST_UDP_HDR;
                end else begin
                    byte_cnt <= byte_cnt + 5'd1;
                end
            end

            // ─── UDP Header (8 byte) ────────────────────────────────
            ST_UDP_HDR: begin
                tx_byte   <= udp_hdr_byte(byte_cnt[2:0]);
                tx_valid  <= 1'b1;
                crc_valid <= 1'b1;
                crc_data  <= udp_hdr_byte(byte_cnt[2:0]);
                if (byte_cnt == 5'd7) begin
                    byte_cnt <= 5'd0;
                    state    <= ST_META_HDR;
                end else begin
                    byte_cnt <= byte_cnt + 5'd1;
                end
            end

            // ─── Metadata header (12 byte) ──────────────────────────
            ST_META_HDR: begin
                tx_byte   <= meta_hdr_byte(byte_cnt[3:0]);
                tx_valid  <= 1'b1;
                crc_valid <= 1'b1;
                crc_data  <= meta_hdr_byte(byte_cnt[3:0]);
                if (byte_cnt == 5'd11) begin
                    byte_cnt   <= 5'd0;
                    word_cnt   <= 10'd0;
                    payload_cnt <= 10'd0;
                    // Chuẩn bị đọc BRAM: địa chỉ = pkt_id * 256 + 0
                    fb_rd_addr <= {pid_latch[6:0], 8'h00};
                    if (plen_latch == 16'd0) begin
                        state <= ST_FCS_0;
                    end else begin
                        state <= ST_PAYLOAD_PREP;
                    end
                end else begin
                    byte_cnt <= byte_cnt + 5'd1;
                end
            end

            // ─── Chờ 1 chu kỳ BRAM đọc ─────────────────────────────
            ST_PAYLOAD_PREP: begin
                // BRAM latency = 1 chu kỳ → chu kỳ này chờ
                state <= ST_PAYLOAD_LO;
            end

            // ─── Gửi byte thấp của từ BRAM ──────────────────────────
            ST_PAYLOAD_LO: begin
                bram_lo_latch <= fb_rd_data[7:0];
                tx_byte       <= fb_rd_data[7:0];
                tx_valid      <= 1'b1;
                crc_valid     <= 1'b1;
                crc_data      <= fb_rd_data[7:0];
                payload_cnt   <= payload_cnt + 10'd1;

                if (payload_cnt + 10'd1 >= {2'b0, plen_latch[9:0]}) begin
                    // Đã gửi đủ byte
                    state <= ST_FCS_0;
                end else begin
                    state <= ST_PAYLOAD_HI;
                end
            end

            // ─── Gửi byte cao của từ BRAM ───────────────────────────
            ST_PAYLOAD_HI: begin
                tx_byte     <= fb_rd_data[15:8];
                tx_valid    <= 1'b1;
                crc_valid   <= 1'b1;
                crc_data    <= fb_rd_data[15:8];
                payload_cnt <= payload_cnt + 10'd1;

                // Tăng địa chỉ BRAM cho từ tiếp theo
                word_cnt   <= word_cnt + 10'd1;
                fb_rd_addr <= {pid_latch[6:0], 8'h00} + word_cnt + 10'd1;

                if (payload_cnt + 10'd1 >= {2'b0, plen_latch[9:0]}) begin
                    state <= ST_FCS_0;
                end else begin
                    state <= ST_PAYLOAD_PREP;
                end
            end

            // ─── FCS 4 byte (little-endian) ─────────────────────────
            ST_FCS_0: begin
                tx_byte  <= crc_result[7:0];
                tx_valid <= 1'b1;
                state    <= ST_FCS_1;
            end
            ST_FCS_1: begin
                tx_byte  <= crc_result[15:8];
                tx_valid <= 1'b1;
                state    <= ST_FCS_2;
            end
            ST_FCS_2: begin
                tx_byte  <= crc_result[23:16];
                tx_valid <= 1'b1;
                state    <= ST_FCS_3;
            end
            ST_FCS_3: begin
                tx_byte  <= crc_result[31:24];
                tx_valid <= 1'b1;
                tx_eof   <= 1'b1;
                ifg_cnt  <= 8'd0;
                state    <= ST_IFG;
            end

            // ─── Inter-frame gap: 12 byte 0x00 ──────────────────────
            ST_IFG: begin
                tx_byte  <= 8'h00;
                tx_valid <= 1'b0;  // IFG không phải dữ liệu hợp lệ
                if (ifg_cnt == 8'd11) begin
                    state <= ST_IDLE;
                end else begin
                    ifg_cnt <= ifg_cnt + 8'd1;
                end
            end

            default: state <= ST_IDLE;
        endcase
    end
end

endmodule
