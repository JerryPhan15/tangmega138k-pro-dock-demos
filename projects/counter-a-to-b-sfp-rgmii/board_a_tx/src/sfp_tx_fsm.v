module sfp_tx_fsm #(
    parameter integer TEST_MODE         = 1,
    parameter [31:0]  FRAME_SIZE_BYTES  = 32'd512,
    parameter [15:0]  MAX_PAYLOAD_BYTES = 16'd512,
    parameter [7:0]   IDLE_WORDS        = 8'd8
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire        tx_word_accept,
    output reg  [15:0] rom_addr,
    input  wire [7:0]  rom_data,
    output reg  [7:0]  tx_word,

    output wire        frame_active,
    output wire        pkt_active,
    output reg  [31:0] frame_id,
    output reg  [15:0] pkt_id,
    output reg         last_pkt,
    output reg  [15:0] payload_len,
    output reg  [15:0] crc16_value,
    output reg  [3:0]  tx_state,
    output reg         frame_loop_toggle
);

localparam [15:0] SOF_WORD       = 16'hA55A;
localparam [15:0] FRAME_SIZE_16  = FRAME_SIZE_BYTES[15:0];
localparam [9:0]  HEADER_BYTES   = 10'd11;

localparam [3:0] ST_IDLE_GAP         = 4'd0;
localparam [3:0] ST_PREP_PACKET      = 4'd1;
localparam [3:0] ST_CRC_INIT         = 4'd2;
localparam [3:0] ST_CRC_HEADER       = 4'd3;
localparam [3:0] ST_CRC_PAYLOAD_REQ  = 4'd4;
localparam [3:0] ST_CRC_PAYLOAD_WAIT = 4'd5;
localparam [3:0] ST_CRC_PAYLOAD_GET  = 4'd6;
localparam [3:0] ST_SEND_INIT        = 4'd7;
localparam [3:0] ST_SEND_HEADER      = 4'd8;
localparam [3:0] ST_SEND_PAYLOAD_REQ = 4'd9;
localparam [3:0] ST_SEND_PAYLOAD_WAIT= 4'd10;
localparam [3:0] ST_SEND_PAYLOAD_GET = 4'd11;
localparam [3:0] ST_SEND_CRC_HI      = 4'd12;
localparam [3:0] ST_SEND_CRC_LO      = 4'd13;
localparam [3:0] ST_FINISH_PACKET    = 4'd14;

reg  [15:0] file_offset;
reg  [15:0] payload_idx;
reg  [3:0]  header_idx;
reg  [7:0]  gap_words_left;

wire [7:0]  crc_data_byte;
wire [15:0] crc16_next;

assign frame_active = (tx_state != ST_IDLE_GAP);
assign pkt_active   = (tx_state == ST_SEND_HEADER)       ||
                      (tx_state == ST_SEND_PAYLOAD_REQ)  ||
                      (tx_state == ST_SEND_PAYLOAD_WAIT) ||
                      (tx_state == ST_SEND_PAYLOAD_GET)  ||
                      (tx_state == ST_SEND_CRC_HI)       ||
                      (tx_state == ST_SEND_CRC_LO);

crc16_ccitt_byte u_crc16_ccitt_byte (
    .crc_in (crc16_value),
    .data_in(crc_data_byte),
    .crc_out(crc16_next)
);

// Payload: sequential 8-bit counter wrapping at 256
function automatic [7:0] payload_test_byte;
    input [15:0] payload_index;
begin
    payload_test_byte = payload_index[7:0];
end
endfunction

function automatic [7:0] header_byte;
    input [3:0] byte_index;
begin
    case (byte_index)
        4'd0:  header_byte = SOF_WORD[15:8];      // 0xA5
        4'd1:  header_byte = SOF_WORD[7:0];       // 0x5A
        4'd2:  header_byte = frame_id[31:24];
        4'd3:  header_byte = frame_id[23:16];
        4'd4:  header_byte = frame_id[15:8];
        4'd5:  header_byte = frame_id[7:0];
        4'd6:  header_byte = pkt_id[15:8];
        4'd7:  header_byte = pkt_id[7:0];
        4'd8:  header_byte = payload_len[15:8];
        4'd9:  header_byte = payload_len[7:0];
        4'd10: header_byte = last_pkt ? 8'h01 : 8'h00;
        default: header_byte = 8'h00;
    endcase
end
endfunction

assign crc_data_byte =
    (tx_state == ST_CRC_HEADER) ? header_byte(header_idx) :
    (TEST_MODE == 0)            ? payload_test_byte(payload_idx) :
                                  rom_data;

task automatic finish_packet;
begin
    if (last_pkt) begin
        frame_id          <= frame_id + 32'd1;
        pkt_id            <= 16'd0;
        file_offset       <= 16'd0;
        frame_loop_toggle <= ~frame_loop_toggle;
    end else begin
        pkt_id      <= pkt_id + 16'd1;
        file_offset <= file_offset + payload_len;
    end
    gap_words_left <= IDLE_WORDS;
    tx_state       <= ST_IDLE_GAP;
end
endtask

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        tx_word           <= 8'hFA;
        rom_addr          <= 16'd0;
        frame_id          <= 32'd0;
        pkt_id            <= 16'd0;
        last_pkt          <= 1'b0;
        payload_len       <= 16'd0;
        crc16_value       <= 16'hFFFF;
        tx_state          <= ST_IDLE_GAP;
        frame_loop_toggle <= 1'b0;
        file_offset       <= 16'd0;
        payload_idx       <= 16'd0;
        header_idx        <= 4'd0;
        gap_words_left    <= IDLE_WORDS;
    end else begin
        if (~pkt_active)
            tx_word <= 8'hFA;

        case (tx_state)

            // ─── Inter-packet IDLE gap ───────────────────────────────
            ST_IDLE_GAP: begin
                if (gap_words_left == 8'd0)
                    tx_state <= ST_PREP_PACKET;
                else
                    gap_words_left <= gap_words_left - 8'd1;
            end

            // ─── Prepare packet metadata ─────────────────────────────
            ST_PREP_PACKET: begin
                payload_idx <= 16'd0;
                header_idx  <= 4'd0;
                if (file_offset + MAX_PAYLOAD_BYTES >= FRAME_SIZE_16) begin
                    payload_len <= FRAME_SIZE_16 - file_offset;
                    last_pkt    <= 1'b1;
                end else begin
                    payload_len <= MAX_PAYLOAD_BYTES;
                    last_pkt    <= 1'b0;
                end
                tx_state <= ST_CRC_INIT;
            end

            // ─── Pre-compute CRC over full header + payload ──────────
            ST_CRC_INIT: begin
                crc16_value <= 16'hFFFF;
                header_idx  <= 4'd0;
                payload_idx <= 16'd0;
                tx_state    <= ST_CRC_HEADER;
            end

            ST_CRC_HEADER: begin
                crc16_value <= crc16_next;
                if (header_idx == HEADER_BYTES[3:0] - 4'd1) begin
                    payload_idx <= 16'd0;
                    tx_state    <= (payload_len == 16'd0) ? ST_SEND_INIT : ST_CRC_PAYLOAD_REQ;
                end else begin
                    header_idx <= header_idx + 4'd1;
                end
            end

            ST_CRC_PAYLOAD_REQ: begin
                if (TEST_MODE == 0) begin
                    crc16_value <= crc16_next;
                    if (payload_idx + 16'd1 >= payload_len)
                        tx_state <= ST_SEND_INIT;
                    else
                        payload_idx <= payload_idx + 16'd1;
                end else begin
                    rom_addr <= file_offset + payload_idx;
                    tx_state <= ST_CRC_PAYLOAD_WAIT;
                end
            end

            ST_CRC_PAYLOAD_WAIT: begin
                tx_state <= ST_CRC_PAYLOAD_GET;
            end

            ST_CRC_PAYLOAD_GET: begin
                crc16_value <= crc16_next;
                if (payload_idx + 16'd1 >= payload_len) begin
                    tx_state <= ST_SEND_INIT;
                end else begin
                    payload_idx <= payload_idx + 16'd1;
                    tx_state    <= ST_CRC_PAYLOAD_REQ;
                end
            end

            // ─── Init send phase ─────────────────────────────────────
            ST_SEND_INIT: begin
                header_idx  <= 4'd0;
                payload_idx <= 16'd0;
                tx_state    <= ST_SEND_HEADER;
            end

            // ─── Send header: 11 bytes, 1 byte per clock ─────────────
            // Note: first clock of ST_SEND_HEADER the FIFO still sees 0xFA
            // (tx_word=FA from before pkt_active). That extra IDLE byte is
            // harmless — RX ST_SEARCH ignores it as another IDLE byte.
            ST_SEND_HEADER: begin
                if (tx_word_accept) begin
                    tx_word <= header_byte(header_idx);
                    if (header_idx == HEADER_BYTES[3:0] - 4'd1) begin
                        header_idx  <= 4'd0;
                        payload_idx <= 16'd0;
                        tx_state    <= (payload_len == 16'd0) ? ST_SEND_CRC_HI : ST_SEND_PAYLOAD_REQ;
                    end else begin
                        header_idx <= header_idx + 4'd1;
                    end
                end
            end

            // ─── Send payload: 1 byte per clock (TEST_MODE=0) ────────
            ST_SEND_PAYLOAD_REQ: begin
                if (TEST_MODE == 0) begin
                    if (tx_word_accept) begin
                        tx_word <= payload_test_byte(payload_idx);
                        if (payload_idx + 16'd1 >= payload_len)
                            tx_state <= ST_SEND_CRC_HI;
                        else
                            payload_idx <= payload_idx + 16'd1;
                    end
                end else begin
                    rom_addr <= file_offset + payload_idx;
                    tx_state <= ST_SEND_PAYLOAD_WAIT;
                end
            end

            // ─── ROM-mode payload (TEST_MODE=1) ─────────────────────
            ST_SEND_PAYLOAD_WAIT: begin
                tx_state <= ST_SEND_PAYLOAD_GET;
            end

            ST_SEND_PAYLOAD_GET: begin
                if (tx_word_accept) begin
                    tx_word <= rom_data;
                    if (payload_idx + 16'd1 >= payload_len) begin
                        tx_state <= ST_SEND_CRC_HI;
                    end else begin
                        payload_idx <= payload_idx + 16'd1;
                        tx_state    <= ST_SEND_PAYLOAD_REQ;
                    end
                end
            end

            // ─── Send CRC: 2 bytes, 1 byte per clock ─────────────────
            ST_SEND_CRC_HI: begin
                if (tx_word_accept) begin
                    tx_word  <= crc16_value[15:8];
                    tx_state <= ST_SEND_CRC_LO;
                end
            end

            ST_SEND_CRC_LO: begin
                if (tx_word_accept) begin
                    tx_word  <= crc16_value[7:0];
                    tx_state <= ST_FINISH_PACKET;
                end
            end

            ST_FINISH_PACKET: begin
                finish_packet();
            end

            default: begin
                tx_state <= ST_IDLE_GAP;
            end
        endcase
    end
end

endmodule
