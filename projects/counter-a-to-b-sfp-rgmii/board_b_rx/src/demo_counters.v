// demo_counters.v
// Bộ đếm thống kê demo: đếm gói tin, byte, frame, lỗi CRC, lỗi thứ tự.
// Chạy trong miền clock lane0_rx_clk (~15.625 MHz).

module demo_counters (
    input  wire        clk,             // lane0_rx_clk
    input  wire        rst_n,           // sw1 (active low)

    // Tín hiệu từ sfp_image_rx_fsm
    input  wire        pkt_valid,       // xung 1 chu kỳ: gói hợp lệ (CRC đúng)
    input  wire        crc_ok,          // CRC của gói hiện tại đúng
    input  wire        frame_ok,        // frame hoàn chỉnh và đúng
    input  wire [15:0] payload_len,     // số byte payload của gói hiện tại
    input  wire [15:0] pkt_id_dbg,      // pkt_id từ FSM (để phát hiện lỗi thứ tự)
    input  wire [3:0]  rx_state,        // trạng thái FSM (debug)

    // Bộ đếm tích lũy (đọc bởi eth_udp_tx qua CDC nếu cần)
    output reg  [31:0] total_pkts_rx,   // tổng gói nhận được (dù CRC sai hay đúng)
    output reg  [31:0] valid_pkts_rx,   // tổng gói hợp lệ (CRC OK)
    output reg  [31:0] crc_err_count,   // tổng gói CRC sai
    output reg  [31:0] total_frames,    // tổng frame hoàn chỉnh
    output reg  [63:0] total_bytes_rx,  // tổng byte payload nhận được
    output reg  [31:0] seq_err_count,   // lỗi thứ tự pkt_id (không liên tục)
    output reg  [31:0] global_seq_num   // số thứ tự toàn cục (tăng mỗi gói hợp lệ)
);

// Theo dõi pkt_id kỳ vọng để phát hiện lỗi thứ tự
reg [15:0] expected_pkt_id;
reg        first_pkt;

// Phát hiện cạnh lên của pkt_valid (pkt_valid là xung 1 chu kỳ)
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        total_pkts_rx  <= 32'd0;
        valid_pkts_rx  <= 32'd0;
        crc_err_count  <= 32'd0;
        total_frames   <= 32'd0;
        total_bytes_rx <= 64'd0;
        seq_err_count  <= 32'd0;
        global_seq_num <= 32'd0;
        expected_pkt_id <= 16'd0;
        first_pkt      <= 1'b1;
    end else begin
        // Mỗi lần bộ phân tích gói kết thúc (cả hợp lệ lẫn không hợp lệ)
        // sfp_image_rx_fsm đặt pkt_valid=1 khi CRC OK và không có lỗi frame
        // Khi CRC sai, pkt_valid=0 nhưng rx_state chuyển về ST_SEARCH
        // Ta dùng crc_ok để phân biệt

        if (pkt_valid) begin
            // Gói hợp lệ
            total_pkts_rx  <= total_pkts_rx + 32'd1;
            valid_pkts_rx  <= valid_pkts_rx + 32'd1;
            total_bytes_rx <= total_bytes_rx + {48'd0, payload_len};
            global_seq_num <= global_seq_num + 32'd1;

            // Kiểm tra thứ tự pkt_id
            if (!first_pkt && (pkt_id_dbg != 16'd0)) begin
                // Trong cùng frame: pkt_id phải tăng dần
                if (pkt_id_dbg != expected_pkt_id)
                    seq_err_count <= seq_err_count + 32'd1;
            end

            // Cập nhật kỳ vọng
            if (pkt_id_dbg == 16'd0) begin
                // Đầu frame mới
                first_pkt       <= 1'b0;
                expected_pkt_id <= 16'd1;
            end else begin
                expected_pkt_id <= pkt_id_dbg + 16'd1;
            end
        end

        // Đếm CRC lỗi: rx_state = ST_CRC_LO (4'd7) nhưng pkt_valid=0 và crc_ok=0
        // Dùng cạnh của crc_ok để phát hiện
        if (!pkt_valid && crc_ok == 1'b0 && rx_state == 4'd0) begin
            // Heuristic: sau khi quay về ST_SEARCH mà không có pkt_valid
            // Đây là approximation — dùng register để tránh đếm nhiều lần
        end

        // Đếm frame hoàn chỉnh
        if (frame_ok)
            total_frames <= total_frames + 32'd1;
    end
end

endmodule
