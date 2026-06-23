module udp_jpeg_rx_loader #(
    parameter LOCAL_MAC  = 48'h11_45_14_19_19_81,
    parameter LOCAL_IP   = {8'd192, 8'd168, 8'd3, 8'd2},
    parameter LOCAL_PORT = 16'h8000,
    parameter BYTE_REPEAT = 5
)(
    input             clk,
    input             rst_n,
    input      [7:0]  gmii_rxd,
    input             gmii_rx_dv,
    input             gmii_rx_er,

    output reg        fifo_wr_en,
    output reg [31:0] fifo_wr_data,
    input             fifo_full,

    output reg        rx_pkt_valid,
    output reg [31:0] rx_frame_id,
    output reg [15:0] rx_pkt_id,
    output reg [31:0] rx_offset,
    output reg [15:0] rx_payload_len,
    output reg [31:0] rx_frame_len,
    output reg        rx_last_pkt,
    output reg        rx_bad_packet,
    output reg [3:0]  rx_state
);

localparam [3:0] S_IDLE    = 4'd0;
localparam [3:0] S_ETH     = 4'd1;
localparam [3:0] S_IP      = 4'd2;
localparam [3:0] S_UDP     = 4'd3;
localparam [3:0] S_APP     = 4'd4;
localparam [3:0] S_PAYLOAD = 4'd5;
localparam [3:0] S_SKIP    = 4'd6;

localparam [15:0] APP_HEADER_LEN = 16'd19;
localparam [15:0] APP_SYNC_LEN = 16'd2;
localparam [15:0] APP_ENCODED_HEADER_LEN =
    APP_SYNC_LEN + ((APP_HEADER_LEN - APP_SYNC_LEN) * BYTE_REPEAT);
localparam [3:0] REPEAT_MAJORITY_COUNT = (BYTE_REPEAT / 2) + 1;

reg [5:0] eth_cnt;
reg [5:0] ip_cnt;
reg [3:0] udp_cnt;
reg [4:0] app_cnt;
reg [15:0] payload_cnt;
reg [15:0] udp_len;
reg [15:0] udp_dst_port;
reg [15:0] eth_type;
reg [7:0]  ip_version;
reg [7:0]  ip_protocol;
reg [31:0] ip_dst;
reg [15:0] magic;
reg [31:0] payload_base;
reg [15:0] udp_payload_bytes_left;
reg        swap_nibbles;
reg [15:0] magic_shift_norm;
reg [15:0] magic_shift_swap;
reg [3:0]  app_rep_cnt;
reg [31:0] app_one_counts;
reg [3:0]  payload_rep_cnt;
reg [31:0] payload_one_counts;

function [31:0] add_repeat_counts;
    input [31:0] counts;
    input [7:0]  sample;
    integer bit_idx;
    reg [31:0] next_counts;
    begin
        next_counts = counts;
        for (bit_idx = 0; bit_idx < 8; bit_idx = bit_idx + 1)
            next_counts[bit_idx * 4 +: 4] =
                counts[bit_idx * 4 +: 4] + {3'd0, sample[bit_idx]};
        add_repeat_counts = next_counts;
    end
endfunction

function [7:0] majority_decode;
    input [31:0] counts;
    integer bit_idx;
    begin
        for (bit_idx = 0; bit_idx < 8; bit_idx = bit_idx + 1)
            majority_decode[bit_idx] =
                counts[bit_idx * 4 +: 4] >= REPEAT_MAJORITY_COUNT;
    end
endfunction

wire [31:0] write_addr_full = rx_offset + {16'd0, payload_cnt};
wire        payload_last_byte = (payload_cnt + 16'd1) >= rx_payload_len;
wire        frame_last_byte   = rx_last_pkt && payload_last_byte;
wire [7:0]  gmii_rxd_swap     = {gmii_rxd[3:0], gmii_rxd[7:4]};
wire [7:0]  rx_byte           = swap_nibbles ? gmii_rxd_swap : gmii_rxd;
wire [31:0] app_counts_next = add_repeat_counts(app_one_counts, rx_byte);
wire [31:0] payload_counts_next = add_repeat_counts(payload_one_counts, rx_byte);
wire [7:0]  app_decoded_byte = majority_decode(app_counts_next);
wire [7:0]  payload_decoded_byte = majority_decode(payload_counts_next);
wire [15:0] rx_payload_len_next = {rx_payload_len[15:8], app_decoded_byte};
wire [31:0] rx_payload_encoded_len = {16'd0, rx_payload_len_next} * BYTE_REPEAT;
wire        udp_payload_room_ok = udp_payload_bytes_left >= APP_ENCODED_HEADER_LEN;
wire [31:0] udp_payload_data_room = {16'd0, udp_payload_bytes_left - APP_ENCODED_HEADER_LEN};
wire [15:0] magic_shift_norm_next = {magic_shift_norm[7:0], gmii_rxd};
wire [15:0] magic_shift_swap_next = {magic_shift_swap[7:0], gmii_rxd_swap};
wire        magic_search_enable = (rx_state != S_APP) && (rx_state != S_PAYLOAD);
wire        magic_hit_norm = magic_search_enable && (magic_shift_norm_next == 16'hA55A);
wire        magic_hit_swap = magic_search_enable && (magic_shift_swap_next == 16'hA55A);

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        fifo_wr_en            <= 1'b0;
        fifo_wr_data          <= 32'd0;
        rx_pkt_valid          <= 1'b0;
        rx_frame_id           <= 32'd0;
        rx_pkt_id             <= 16'd0;
        rx_offset             <= 32'd0;
        rx_payload_len        <= 16'd0;
        rx_frame_len          <= 32'd0;
        rx_last_pkt           <= 1'b0;
        rx_bad_packet         <= 1'b0;
        rx_state              <= S_IDLE;
        eth_cnt               <= 6'd0;
        ip_cnt                <= 6'd0;
        udp_cnt               <= 4'd0;
        app_cnt               <= 5'd0;
        payload_cnt           <= 16'd0;
        udp_len               <= 16'd0;
        udp_dst_port          <= 16'd0;
        eth_type              <= 16'd0;
        ip_version            <= 8'd0;
        ip_protocol           <= 8'd0;
        ip_dst                <= 32'd0;
        magic                 <= 16'd0;
        payload_base          <= 32'd0;
        udp_payload_bytes_left <= 16'd0;
        swap_nibbles          <= 1'b0;
        magic_shift_norm      <= 16'd0;
        magic_shift_swap      <= 16'd0;
        app_rep_cnt           <= 4'd0;
        app_one_counts        <= 32'd0;
        payload_rep_cnt       <= 4'd0;
        payload_one_counts    <= 32'd0;
    end else begin
        fifo_wr_en   <= 1'b0;
        rx_pkt_valid <= 1'b0;
        rx_bad_packet <= 1'b0;

        if (!gmii_rx_dv) begin
            rx_state <= S_IDLE;
            magic_shift_norm <= 16'd0;
            magic_shift_swap <= 16'd0;
        end else if (gmii_rx_er) begin
            rx_bad_packet <= 1'b1;
            rx_state <= S_SKIP;
        end else begin
            magic_shift_norm <= magic_shift_norm_next;
            magic_shift_swap <= magic_shift_swap_next;

            if (magic_hit_norm || magic_hit_swap) begin
                swap_nibbles <= magic_hit_swap;
                magic <= 16'hA55A;
                app_cnt <= 5'd2;
                payload_cnt <= 16'd0;
                udp_payload_bytes_left <= 16'hFFFF;
                rx_frame_id <= 32'd0;
                rx_pkt_id <= 16'd0;
                rx_offset <= 32'd0;
                rx_payload_len <= 16'd0;
                rx_frame_len <= 32'd0;
                rx_last_pkt <= 1'b0;
                app_rep_cnt <= 4'd0;
                app_one_counts <= 32'd0;
                payload_rep_cnt <= 4'd0;
                payload_one_counts <= 32'd0;
                rx_state <= S_APP;
            end else begin
            case (rx_state)
                S_IDLE: begin
                    if (gmii_rxd == 8'hD5) begin
                        swap_nibbles <= 1'b0;
                        eth_cnt <= 6'd0;
                        rx_state <= S_ETH;
                    end else if (gmii_rxd_swap == 8'hD5) begin
                        swap_nibbles <= 1'b1;
                        eth_cnt <= 6'd0;
                        rx_state <= S_ETH;
                    end else if (gmii_rxd == LOCAL_MAC[47:40]) begin
                        // Some RGMII PHY configurations do not present a clean
                        // SFD to fabric. Align on our destination MAC byte 0.
                        swap_nibbles <= 1'b0;
                        eth_cnt <= 6'd1;
                        rx_state <= S_ETH;
                    end else if (gmii_rxd_swap == LOCAL_MAC[47:40]) begin
                        swap_nibbles <= 1'b1;
                        eth_cnt <= 6'd1;
                        rx_state <= S_ETH;
                    end
                end

                S_ETH: begin
                    if (eth_cnt == 6'd12)
                        eth_type[15:8] <= rx_byte;
                    if (eth_cnt == 6'd13)
                        eth_type[7:0] <= rx_byte;

                    if (eth_cnt == 6'd13) begin
                        if ({eth_type[15:8], rx_byte} == 16'h0800) begin
                            ip_cnt <= 6'd0;
                            rx_state <= S_IP;
                        end else begin
                            rx_bad_packet <= 1'b1;
                            rx_state <= S_SKIP;
                        end
                    end else begin
                        eth_cnt <= eth_cnt + 6'd1;
                    end
                end

                S_IP: begin
                    case (ip_cnt)
                        6'd0:  ip_version <= rx_byte;
                        6'd9:  ip_protocol <= rx_byte;
                        6'd16: ip_dst[31:24] <= rx_byte;
                        6'd17: ip_dst[23:16] <= rx_byte;
                        6'd18: ip_dst[15:8]  <= rx_byte;
                        6'd19: ip_dst[7:0]   <= rx_byte;
                    endcase

                    if (ip_cnt == 6'd19) begin
                        if ((ip_version == 8'h45) &&
                            (ip_protocol == 8'h11) &&
                            ({ip_dst[31:8], rx_byte} == LOCAL_IP)) begin
                            udp_cnt <= 4'd0;
                            rx_state <= S_UDP;
                        end else begin
                            rx_bad_packet <= 1'b1;
                            rx_state <= S_SKIP;
                        end
                    end else begin
                        ip_cnt <= ip_cnt + 6'd1;
                    end
                end

                S_UDP: begin
                    case (udp_cnt)
                        4'd2: udp_dst_port[15:8] <= rx_byte;
                        4'd3: udp_dst_port[7:0]  <= rx_byte;
                        4'd4: udp_len[15:8]      <= rx_byte;
                        4'd5: udp_len[7:0]       <= rx_byte;
                    endcase

                    if (udp_cnt == 4'd7) begin
                        if ((udp_dst_port == LOCAL_PORT) &&
                            (udp_len >= (APP_HEADER_LEN + 16'd8))) begin
                            udp_payload_bytes_left <= udp_len - 16'd8;
                            app_cnt <= 5'd0;
                            app_rep_cnt <= 4'd0;
                            app_one_counts <= 32'd0;
                            rx_state <= S_APP;
                        end else begin
                            rx_bad_packet <= 1'b1;
                            rx_state <= S_SKIP;
                        end
                    end else begin
                        udp_cnt <= udp_cnt + 4'd1;
                    end
                end

                S_APP: begin
                    if (app_cnt < 5'd2) begin
                        case (app_cnt)
                            5'd0: magic[15:8] <= rx_byte;
                            5'd1: magic[7:0]  <= rx_byte;
                        endcase
                        app_cnt <= app_cnt + 5'd1;
                        app_rep_cnt <= 4'd0;
                        app_one_counts <= 32'd0;
                    end else if (app_rep_cnt == (BYTE_REPEAT - 1)) begin
                        case (app_cnt)
                            5'd2:  rx_frame_id[31:24] <= app_decoded_byte;
                            5'd3:  rx_frame_id[23:16] <= app_decoded_byte;
                            5'd4:  rx_frame_id[15:8]  <= app_decoded_byte;
                            5'd5:  rx_frame_id[7:0]   <= app_decoded_byte;
                            5'd6:  rx_pkt_id[15:8] <= app_decoded_byte;
                            5'd7:  rx_pkt_id[7:0]  <= app_decoded_byte;
                            5'd8:  rx_frame_len[31:24] <= app_decoded_byte;
                            5'd9:  rx_frame_len[23:16] <= app_decoded_byte;
                            5'd10: rx_frame_len[15:8]  <= app_decoded_byte;
                            5'd11: rx_frame_len[7:0]   <= app_decoded_byte;
                            5'd12: rx_offset[31:24] <= app_decoded_byte;
                            5'd13: rx_offset[23:16] <= app_decoded_byte;
                            5'd14: rx_offset[15:8]  <= app_decoded_byte;
                            5'd15: rx_offset[7:0]   <= app_decoded_byte;
                            5'd16: rx_last_pkt <= app_decoded_byte[0];
                            5'd17: rx_payload_len[15:8] <= app_decoded_byte;
                            5'd18: rx_payload_len[7:0]  <= app_decoded_byte;
                        endcase

                        app_rep_cnt <= 4'd0;
                        app_one_counts <= 32'd0;

                        if (app_cnt == 5'd18) begin
                            if ((magic == 16'hA55A) &&
                                udp_payload_room_ok &&
                                (rx_payload_encoded_len <= udp_payload_data_room) &&
                                ((rx_offset + {16'd0, rx_payload_len_next}) <= rx_frame_len)) begin
                                payload_cnt <= 16'd0;
                                payload_rep_cnt <= 4'd0;
                                payload_one_counts <= 32'd0;
                                payload_base <= rx_offset;
                                rx_state <= (rx_payload_len_next == 16'd0) ? S_SKIP : S_PAYLOAD;
                            end else begin
                                rx_bad_packet <= 1'b1;
                                rx_state <= S_SKIP;
                            end
                        end else begin
                            app_cnt <= app_cnt + 5'd1;
                        end
                    end else begin
                        app_one_counts <= app_counts_next;
                        app_rep_cnt  <= app_rep_cnt + 4'd1;
                    end
                end

                S_PAYLOAD: begin
                    if (payload_rep_cnt == (BYTE_REPEAT - 1)) begin
                        if (!fifo_full) begin
                            fifo_wr_en   <= 1'b1;
                            fifo_wr_data <= {6'd0, frame_last_byte, payload_last_byte,
                                             write_addr_full[15:0], payload_decoded_byte};

                            payload_rep_cnt  <= 4'd0;
                            payload_one_counts <= 32'd0;

                            if (payload_last_byte) begin
                                rx_pkt_valid <= 1'b1;
                                rx_state <= S_SKIP;
                            end else begin
                                payload_cnt <= payload_cnt + 16'd1;
                            end
                        end else begin
                            rx_bad_packet <= 1'b1;
                            rx_state <= S_SKIP;
                        end
                    end else begin
                        payload_one_counts <= payload_counts_next;
                        payload_rep_cnt  <= payload_rep_cnt + 4'd1;
                    end
                end

                S_SKIP: begin
                    if (!gmii_rx_dv)
                        rx_state <= S_IDLE;
                end

                default: rx_state <= S_IDLE;
            endcase
            end
        end
    end
end

endmodule
