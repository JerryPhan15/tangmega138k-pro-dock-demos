
// ============================================================
// MODULE: Poly1305 Math (Combinational Modulo Multiplier)
// Thực hiện: OUT = (A + M) * R mod (2^130 - 5)
// ============================================================
module poly1305_math (
    input  wire [129:0] a,   // Accumulator hiện tại
    input  wire [129:0] m,   // Message block (đã đệm bit 1)
    input  wire [129:0] r,   // Khóa R (đã clamp)
    output wire [129:0] out  // Accumulator mới
);

    // Bước 1: Cộng A + M (Kết quả tối đa 131 bit)
    wire [130:0] sum = a + m;

    // Bước 2: Nhân với R (131 bit * 130 bit = 261 bit)
    wire [260:0] mult = sum * r;

    // Bước 3: Rút gọn Modulo 2^130 - 5
    // Công thức toán học: X = X_hi * 2^130 + X_lo  => X = X_lo + X_hi * 5
    wire [129:0] mult_lo = mult[129:0];
    wire [130:0] mult_hi = mult[260:130];
    
    // Rút gọn lần 1 (130 bit + 131 bit * 5)
    wire [133:0] red1 = mult_lo + (mult_hi * 5);
    
    // Rút gọn lần 2 (để triệt tiêu phần dư)
    wire [129:0] red1_lo = red1[129:0];
    wire [3:0]   red1_hi = red1[133:130];
    wire [130:0] red2 = red1_lo + (red1_hi * 5);
    
    // Bước 4: Trừ đi 2^130 - 5 nếu kết quả vẫn lớn hơn
    // 2^130 - 5 = 130'h3FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFB
    wire [129:0] limit = 130'h3FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFB;
    
    assign out = (red2 >= limit) ? (red2 - limit) : red2[129:0];

endmodule