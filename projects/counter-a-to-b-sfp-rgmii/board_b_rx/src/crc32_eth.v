// crc32_eth.v
// Tính CRC32 chuẩn Ethernet (IEEE 802.3).
// Polynomial: 0x04C11DB7 (reflected: 0xEDB88320)
// Input/Output: reflected (LSB first), init = 0xFFFFFFFF, final XOR = 0xFFFFFFFF.
// Cập nhật 1 byte mỗi chu kỳ clock.
// Gửi FCS theo thứ tự: crc_out[7:0], [15:8], [23:16], [31:24] (little-endian).

module crc32_eth (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        init,        // xung reset CRC về 0xFFFFFFFF
    input  wire        valid,       // 1 = xử lý data_in chu kỳ này
    input  wire [7:0]  data_in,     // byte đầu vào
    output wire [31:0] crc_result   // ~crc_reg (FCS chuẩn IEEE 802.3)
);

reg [31:0] crc_reg;

// Tính CRC32 cho 1 byte, reflected polynomial
function automatic [31:0] crc32_byte;
    input [31:0] crc;
    input [7:0]  data;
    reg   [31:0] c;
    integer i;
begin
    c = crc ^ {24'h0, data};
    for (i = 0; i < 8; i = i + 1) begin
        if (c[0])
            c = (c >> 1) ^ 32'hEDB88320;
        else
            c = c >> 1;
    end
    crc32_byte = c;
end
endfunction

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        crc_reg <= 32'hFFFFFFFF;
    end else if (init) begin
        crc_reg <= 32'hFFFFFFFF;
    end else if (valid) begin
        crc_reg <= crc32_byte(crc_reg, data_in);
    end
end

assign crc_result = ~crc_reg;

endmodule
