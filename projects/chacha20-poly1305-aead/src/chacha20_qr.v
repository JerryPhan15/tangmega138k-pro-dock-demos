module chacha20_qr (
    input  wire [31:0] a_in,
    input  wire [31:0] b_in,
    input  wire [31:0] c_in,
    input  wire [31:0] d_in,
    output wire [31:0] a_out,
    output wire [31:0] b_out,
    output wire [31:0] c_out,
    output wire [31:0] d_out
);

    // ĐÃ SỬA LỖI IMPLICIT 1-BIT WIRE BẰNG CÁCH KHAI BÁO ĐẦY ĐỦ
    wire [31:0] a1, b1, c1, d1;
    wire [31:0] a2, b2, c2, d2;
    wire [31:0] a3, b3, c3, d3;
    wire [31:0] a4, b4, c4, d4;
    wire [31:0] d1_rot, b2_rot, d3_rot, b4_rot; 

    // Step 1: a += b; d ^= a; d = d <<< 16
    assign a1 = a_in + b_in;
    assign d1 = d_in ^ a1;
    assign d1_rot = {d1[15:0], d1[31:16]};   // rotate left 16

    // Step 2: c += d; b ^= c; b = b <<< 12
    assign c2 = c_in + d1_rot;
    assign b2 = b_in ^ c2;
    assign b2_rot = {b2[19:0], b2[31:20]};   // rotate left 12

    // Step 3: a += b; d ^= a; d = d <<< 8
    assign a3 = a1 + b2_rot;
    assign d3 = d1_rot ^ a3;
    assign d3_rot = {d3[23:0], d3[31:24]};   // rotate left 8

    // Step 4: c += d; b ^= c; b = b <<< 7
    assign c4 = c2 + d3_rot;
    assign b4 = b2_rot ^ c4;
    assign b4_rot = {b4[24:0], b4[31:25]};   // rotate left 7

    // Final outputs
    assign a_out = a3;
    assign b_out = b4_rot;
    assign c_out = c4;
    assign d_out = d3_rot;

endmodule
