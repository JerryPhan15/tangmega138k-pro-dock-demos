// Đổi tên từ framebuffer_rgb565_dp: module này chỉ là dual-port BRAM
// tổng quát, không liên quan đến HDMI/RGB. Giữ file để không làm hỏng tham chiếu cũ.
module packet_bram_dp #(
    parameter integer ADDR_WORD_WIDTH = 15
)(
    input  wire                        wr_clk,
    input  wire                        wr_en,
    input  wire [15:0]                 wr_addr_byte,
    input  wire [7:0]                  wr_data_byte,
    input  wire                        rd_clk,
    input  wire [ADDR_WORD_WIDTH-1:0]  rd_addr_word,
    output reg  [15:0]                 rd_data_word
);

localparam integer WORD_DEPTH = (1 << ADDR_WORD_WIDTH);

(* ram_style = "block", syn_ramstyle = "block_ram" *)
reg [7:0] frame_low  [0:WORD_DEPTH-1];

(* ram_style = "block", syn_ramstyle = "block_ram" *)
reg [7:0] frame_high [0:WORD_DEPTH-1];

wire [ADDR_WORD_WIDTH-1:0] wr_addr_word = wr_addr_byte[15:1];

always @(posedge wr_clk) begin
    if (wr_en) begin
        if (wr_addr_byte[0])
            frame_high[wr_addr_word] <= wr_data_byte;
        else
            frame_low[wr_addr_word] <= wr_data_byte;
    end
end

always @(posedge rd_clk) begin
    rd_data_word <= {frame_high[rd_addr_word], frame_low[rd_addr_word]};
end

endmodule // packet_bram_dp
