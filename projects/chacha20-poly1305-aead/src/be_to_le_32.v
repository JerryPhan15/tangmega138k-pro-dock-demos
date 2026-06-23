module be_to_le_32 (
    input  wire [31:0] be_in,
    output wire [31:0] le_out
);
    // Hoán đổi vị trí các byte (Byte Swap)
    assign le_out = {be_in[7:0], be_in[15:8], be_in[23:16], be_in[31:24]};
endmodule