module sfp_rx_fsm #(
    parameter [16:0] FRAME_BUFFER_BYTES   = 17'd65536,
    parameter [15:0] MAX_PAYLOAD_BYTES    = 16'd512,
    parameter [16:0] EXPECTED_FRAME_BYTES = 17'd512
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire [7:0]  rx_word,
    input  wire        rx_word_valid,

    output reg         fb_wr_en,
    output reg  [15:0] fb_wr_addr,
    output reg  [7:0]  fb_wr_data,

    output reg         sof_detected,
    output reg         pkt_valid,
    output reg         crc_ok,
    output reg  [31:0] frame_id_dbg,
    output reg  [15:0] pkt_id_dbg,
    output reg  [15:0] payload_len_dbg,
    output reg         last_pkt_dbg,
    output reg  [15:0] crc16_value,
    output reg         frame_done,
    output reg         frame_ok,
    output reg         frame_toggle,
    output reg  [3:0]  rx_state
);

localparam [3:0] ST_SEARCH      = 4'd0;
localparam [3:0] ST_FRAME_ID    = 4'd1;
localparam [3:0] ST_PKT_ID      = 4'd2;
localparam [3:0] ST_PAYLOAD_LEN = 4'd3;
localparam [3:0] ST_LAST_PKT    = 4'd4;
localparam [3:0] ST_PAYLOAD     = 4'd5;
localparam [3:0] ST_CRC_HI      = 4'd6;
localparam [3:0] ST_CRC_LO      = 4'd7;

reg        prev_a5_seen;
reg [1:0]  field_count;
reg [15:0] payload_index;
reg [16:0] payload_base_offset;
reg [15:0] crc16_running;
reg [15:0] crc16_recv;

reg [31:0] header_frame_id;
reg [15:0] header_pkt_id;
reg [15:0] header_payload_len;
reg        header_last_pkt;

reg [31:0] active_frame_id;
reg [15:0] expected_pkt_id;
reg        frame_error_seen;
reg [16:0] frame_size_bytes;
reg [16:0] next_frame_size;
reg [16:0] final_frame_size;
reg [15:0] crc_candidate;
reg        crc_match;
reg        data_valid;
reg [7:0]  data_byte;
reg [7:0]  prev_byte;
reg        prev_valid;
reg [16:0] write_offset;

function automatic [15:0] next_crc16_ccitt;
    input [15:0] crc_seed;
    input [7:0]  data_in;
    reg   [15:0] crc_work;
    integer bit_idx;
begin
    crc_work = crc_seed ^ {data_in, 8'h00};
    for (bit_idx = 0; bit_idx < 8; bit_idx = bit_idx + 1) begin
        if (crc_work[15])
            crc_work = {crc_work[14:0], 1'b0} ^ 16'h1021;
        else
            crc_work = {crc_work[14:0], 1'b0};
    end
    next_crc16_ccitt = crc_work;
end
endfunction

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        fb_wr_en         <= 1'b0;
        fb_wr_addr       <= 16'd0;
        fb_wr_data       <= 8'd0;
        sof_detected     <= 1'b0;
        pkt_valid        <= 1'b0;
        crc_ok           <= 1'b0;
        frame_id_dbg     <= 32'd0;
        pkt_id_dbg       <= 16'd0;
        payload_len_dbg  <= 16'd0;
        last_pkt_dbg     <= 1'b0;
        crc16_value      <= 16'd0;
        frame_done       <= 1'b0;
        frame_ok         <= 1'b0;
        frame_toggle     <= 1'b0;
        rx_state         <= ST_SEARCH;
        prev_a5_seen     <= 1'b0;
        field_count      <= 2'd0;
        payload_index    <= 16'd0;
        payload_base_offset <= 17'd0;
        crc16_running    <= 16'hFFFF;
        crc16_recv       <= 16'd0;
        header_frame_id  <= 32'd0;
        header_pkt_id    <= 16'd0;
        header_payload_len <= 16'd0;
        header_last_pkt  <= 1'b0;
        active_frame_id  <= 32'd0;
        expected_pkt_id  <= 16'd0;
        frame_error_seen <= 1'b0;
        frame_size_bytes <= 17'd0;
        final_frame_size <= 17'd0;
        prev_byte        <= 8'h00;
        prev_valid       <= 1'b0;
        write_offset     <= 17'd0;
    end else begin
        fb_wr_en      <= 1'b0;
        sof_detected  <= 1'b0;
        pkt_valid     <= 1'b0;
        crc_ok        <= 1'b0;
        frame_done    <= 1'b0;

        if (rx_word_valid) begin
            prev_byte  <= rx_word;
            prev_valid <= 1'b1;
        end else begin
            prev_valid <= 1'b0;
        end

        data_valid = rx_word_valid;
        data_byte  = rx_word[7:0];

        if (data_valid) begin
            case (rx_state)
                ST_SEARCH: begin
                    // Tìm SOF: 0xA5 0x5A (có thể nằm ở 2 byte liên tiếp)
                    if (prev_valid && (prev_byte == 8'hA5) && (data_byte == 8'h5A)) begin
                        sof_detected       <= 1'b1;
                        rx_state           <= ST_FRAME_ID;
                        field_count        <= 2'd0;
                        payload_index      <= 16'd0;
                        crc16_recv         <= 16'd0;
                        crc16_running      <= next_crc16_ccitt(next_crc16_ccitt(16'hFFFF, 8'hA5), 8'h5A);
                        header_frame_id    <= 32'd0;
                        header_pkt_id      <= 16'd0;
                        header_payload_len <= 16'd0;
                        header_last_pkt    <= 1'b0;
                        prev_a5_seen       <= 1'b0;
                    end
                end

                ST_FRAME_ID: begin
                    crc16_running   <= next_crc16_ccitt(crc16_running, data_byte);
                    header_frame_id <= {header_frame_id[23:0], data_byte};
                    if (field_count == 2'd3) begin
                        field_count <= 2'd0;
                        rx_state    <= ST_PKT_ID;
                    end else begin
                        field_count <= field_count + 2'd1;
                    end
                end

                ST_PKT_ID: begin
                    crc16_running <= next_crc16_ccitt(crc16_running, data_byte);
                    header_pkt_id <= {header_pkt_id[7:0], data_byte};
                    if (field_count == 2'd1) begin
                        field_count <= 2'd0;
                        rx_state    <= ST_PAYLOAD_LEN;
                    end else begin
                        field_count <= field_count + 2'd1;
                    end
                end

                ST_PAYLOAD_LEN: begin
                    crc16_running    <= next_crc16_ccitt(crc16_running, data_byte);
                    header_payload_len <= {header_payload_len[7:0], data_byte};
                    if (field_count == 2'd1) begin
                        field_count <= 2'd0;
                        rx_state    <= ST_LAST_PKT;
                    end else begin
                        field_count <= field_count + 2'd1;
                    end
                end

                ST_LAST_PKT: begin
                    crc16_running      <= next_crc16_ccitt(crc16_running, data_byte);
                    header_last_pkt    <= data_byte[0];
                    payload_index      <= 16'd0;
                    payload_base_offset <= {1'b0, header_pkt_id} << 9;

                    frame_id_dbg    <= header_frame_id;
                    pkt_id_dbg      <= header_pkt_id;
                    payload_len_dbg <= header_payload_len;
                    last_pkt_dbg    <= data_byte[0];

                    if (header_pkt_id == 16'd0) begin
                        active_frame_id  <= header_frame_id;
                        expected_pkt_id  <= 16'd0;
                        frame_error_seen <= 1'b0;
                        frame_size_bytes <= 17'd0;
                        final_frame_size <= 17'd0;
                        frame_ok         <= 1'b0;
                    end else begin
                        if ((header_frame_id != active_frame_id) || (header_pkt_id != expected_pkt_id))
                            frame_error_seen <= 1'b1;
                    end

                    final_frame_size <= ({1'b0, header_pkt_id} << 9) + {1'b0, header_payload_len};
                    if ((header_payload_len > MAX_PAYLOAD_BYTES) ||
                        ((({1'b0, header_pkt_id} << 9) + header_payload_len) > FRAME_BUFFER_BYTES)) begin
                        frame_error_seen <= 1'b1;
                    end

                    if (header_payload_len == 16'd0)
                        rx_state <= ST_CRC_HI;
                    else
                        rx_state <= ST_PAYLOAD;
                end

                ST_PAYLOAD: begin
                    crc16_running <= next_crc16_ccitt(crc16_running, data_byte);
                    write_offset = payload_base_offset + payload_index;

                    if (write_offset < FRAME_BUFFER_BYTES) begin
                        fb_wr_en   <= 1'b1;
                        fb_wr_addr <= write_offset[15:0];
                        fb_wr_data <= data_byte;
                    end else begin
                        frame_error_seen <= 1'b1;
                    end

                    next_frame_size = write_offset + 17'd1;
                    if (next_frame_size > frame_size_bytes)
                        frame_size_bytes <= next_frame_size;

                    if (payload_index + 16'd1 >= header_payload_len)
                        rx_state <= ST_CRC_HI;
                    else
                        payload_index <= payload_index + 16'd1;
                end

                ST_CRC_HI: begin
                    crc16_recv <= {data_byte, 8'h00};
                    rx_state   <= ST_CRC_LO;
                end

                ST_CRC_LO: begin
                    crc_candidate = {crc16_recv[15:8], data_byte};
                    crc_match     = (crc_candidate == crc16_running);
                    crc16_value   <= crc16_running;
                    crc_ok        <= crc_match;
                    pkt_valid     <= crc_match && !frame_error_seen;

                    if (crc_match && !frame_error_seen) begin
                        expected_pkt_id <= header_pkt_id + 16'd1;
                        if (header_last_pkt) begin
                            frame_done <= 1'b1;
                            frame_ok   <= (final_frame_size == EXPECTED_FRAME_BYTES);
                            if (final_frame_size == EXPECTED_FRAME_BYTES)
                                frame_toggle <= ~frame_toggle;
                        end
                    end else begin
                        frame_error_seen <= 1'b1;
                        frame_ok         <= 1'b0;
                    end

                    rx_state     <= ST_SEARCH;
                end

                default: begin
                    rx_state <= ST_SEARCH;
                end
            endcase
        end
    end
end

endmodule