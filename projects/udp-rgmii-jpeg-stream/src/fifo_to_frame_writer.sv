module fifo_to_frame_writer (
    input             clk,
    input             rst_n,

    output reg        fifo_rd_en,
    input      [31:0] fifo_rd_data,
    input             fifo_empty,

    output reg        ram_wr_en,
    output reg [15:0] ram_wr_addr,
    output reg [7:0]  ram_wr_data,

    output reg [15:0] frame_len_reg,
    output reg        jpeg_header_ok,
    output reg        jpeg_tail_ok,
    output reg        rx_frame_done,
    output reg        frame_ready_toggle,

    output reg [7:0]  fifo_rd_data_dbg
);

reg rd_en_d1;
reg rd_en_d2;
reg [7:0] prev_byte;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        fifo_rd_en         <= 1'b0;
        rd_en_d1           <= 1'b0;
        rd_en_d2           <= 1'b0;
        
        ram_wr_en          <= 1'b0;
        ram_wr_addr        <= 16'd0;
        ram_wr_data        <= 8'd0;
        
        frame_len_reg      <= 16'd0;
        jpeg_header_ok     <= 1'b0;
        jpeg_tail_ok       <= 1'b0;
        rx_frame_done      <= 1'b0;
        frame_ready_toggle <= 1'b0;
        fifo_rd_data_dbg   <= 8'd0;
        prev_byte          <= 8'd0;
    end else begin
        // Mặc định xóa cờ xung đơn
        ram_wr_en     <= 1'b0;
        rx_frame_done <= 1'b0;

        // Đọc FIFO liên tục không nghỉ
        fifo_rd_en <= !fifo_empty;
        rd_en_d1   <= fifo_rd_en;
        rd_en_d2   <= rd_en_d1; // Đợi 2 cycle cho data FIFO ra ngoài

        if (rd_en_d2) begin
            fifo_rd_data_dbg <= fifo_rd_data[7:0];

            ram_wr_en   <= 1'b1;
            ram_wr_addr <= fifo_rd_data[23:8];
            ram_wr_data <= fifo_rd_data[7:0];

            // Bắt Header FF D8 ở địa chỉ 0 và 1
            if (fifo_rd_data[23:8] == 16'd0)
                jpeg_header_ok <= (fifo_rd_data[7:0] == 8'hFF);
            else if (fifo_rd_data[23:8] == 16'd1)
                jpeg_header_ok <= jpeg_header_ok && (fifo_rd_data[7:0] == 8'hD8);

            // Xoá cờ tail cho frame mới
            if (fifo_rd_data[23:8] == 16'd0) begin
                 jpeg_tail_ok <= 1'b0;
            end

            // QUAN TRỌNG: Bắt Tail FF D9 MỌI LÚC (Không phụ thuộc vào biến frame_last_byte)
            if ((prev_byte == 8'hFF) && (fifo_rd_data[7:0] == 8'hD9)) begin
                frame_len_reg <= fifo_rd_data[23:8] + 16'd1;
                jpeg_tail_ok  <= 1'b1;
                rx_frame_done <= 1'b1;

                if (jpeg_header_ok) begin
                    frame_ready_toggle <= ~frame_ready_toggle; // Báo hiệu đã có hình!
                end
            end

            prev_byte <= fifo_rd_data[7:0];
        end
    end
end

endmodule