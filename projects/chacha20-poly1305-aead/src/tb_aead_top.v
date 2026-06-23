`timescale 1ns / 1ps

// ============================================================
// TESTBENCH: ChaCha20-Poly1305 AEAD (RFC 8439 Full 114-Byte Test)
// ============================================================
module tb_aead_top();

    // Khai báo tín hiệu Clock & Reset
    reg clk;
    reg rst_n;
    reg start;

    // Key & Nonce
    reg [255:0] key;
    reg [95:0]  nonce;

    // Giao tiếp ChaCha20 Core
    reg          cc_start;
    reg  [31:0]  cc_counter;
    wire [511:0] cc_keystream;
    wire         cc_done;

    chacha20_core u_chacha (
        .clk(clk), .rst_n(rst_n), .start(cc_start),
        .key(key), .nonce(nonce), .counter(cc_counter),
        .key_stream(cc_keystream), .done(cc_done),
        .dbg_state_fsm(), .dbg_state(), .dbg_init_state()
    );

    // Giao tiếp Poly1305 Core
    reg          poly_init;
    reg  [255:0] poly_key;
    reg          poly_valid;
    reg  [127:0] poly_data;
    reg          poly_last;
    wire         poly_ready;
    wire         poly_done;
    wire [127:0] mac_tag;

    poly1305_core u_poly (
        .clk(clk), .rst_n(rst_n),
        .init_start(poly_init), .poly_key(poly_key),
        .data_valid(poly_valid), .data_in(poly_data), .is_last_block(poly_last),
        .ready(poly_ready), .done(poly_done), .mac_tag(mac_tag)
    );

    // Bộ nhớ RAM nội bộ chứa Test Vector (Từng Byte)
    reg [7:0] aad_bytes [0:11];        // 12 bytes AAD
    reg [7:0] pt_bytes  [0:113];       // 114 bytes Plaintext
    reg [7:0] ct_bytes  [0:113];       // 114 bytes Ciphertext (Sau khi XOR)
    reg [7:0] keystream_bytes [0:127]; // 128 bytes Keystream (2 block ChaCha20)

    reg aead_done;
    integer i;

    // =========================================================
    // Nạp Data Test Vector chuẩn xác 100% RFC 8439
    // =========================================================
    initial begin
        key   = 256'h808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f;
        nonce = 96'h070000004041424344454647;

        // 12 Bytes AAD: 50515253c0c1c2c3c4c5c6c7
        aad_bytes[0] = 8'h50; aad_bytes[1] = 8'h51; aad_bytes[2] = 8'h52; aad_bytes[3] = 8'h53;
        aad_bytes[4] = 8'hc0; aad_bytes[5] = 8'hc1; aad_bytes[6] = 8'hc2; aad_bytes[7] = 8'hc3;
        aad_bytes[8] = 8'hc4; aad_bytes[9] = 8'hc5; aad_bytes[10]= 8'hc6; aad_bytes[11]= 8'hc7;

        // 114 Bytes Plaintext: "Ladies and Gentlemen..."
        pt_bytes[0] = 8'h4c; pt_bytes[1] = 8'h61; pt_bytes[2] = 8'h64; pt_bytes[3] = 8'h69;
        pt_bytes[4] = 8'h65; pt_bytes[5] = 8'h73; pt_bytes[6] = 8'h20; pt_bytes[7] = 8'h61;
        pt_bytes[8] = 8'h6e; pt_bytes[9] = 8'h64; pt_bytes[10] = 8'h20; pt_bytes[11] = 8'h47;
        pt_bytes[12] = 8'h65; pt_bytes[13] = 8'h6e; pt_bytes[14] = 8'h74; pt_bytes[15] = 8'h6c;
        pt_bytes[16] = 8'h65; pt_bytes[17] = 8'h6d; pt_bytes[18] = 8'h65; pt_bytes[19] = 8'h6e;
        pt_bytes[20] = 8'h20; pt_bytes[21] = 8'h6f; pt_bytes[22] = 8'h66; pt_bytes[23] = 8'h20;
        pt_bytes[24] = 8'h74; pt_bytes[25] = 8'h68; pt_bytes[26] = 8'h65; pt_bytes[27] = 8'h20;
        pt_bytes[28] = 8'h63; pt_bytes[29] = 8'h6c; pt_bytes[30] = 8'h61; pt_bytes[31] = 8'h73;
        pt_bytes[32] = 8'h73; pt_bytes[33] = 8'h20; pt_bytes[34] = 8'h6f; pt_bytes[35] = 8'h66;
        pt_bytes[36] = 8'h20; pt_bytes[37] = 8'h27; pt_bytes[38] = 8'h39; pt_bytes[39] = 8'h39;
        pt_bytes[40] = 8'h3a; pt_bytes[41] = 8'h20; pt_bytes[42] = 8'h49; pt_bytes[43] = 8'h66;
        pt_bytes[44] = 8'h20; pt_bytes[45] = 8'h49; pt_bytes[46] = 8'h20; pt_bytes[47] = 8'h63;
        pt_bytes[48] = 8'h6f; pt_bytes[49] = 8'h75; pt_bytes[50] = 8'h6c; pt_bytes[51] = 8'h64;
        pt_bytes[52] = 8'h20; pt_bytes[53] = 8'h6f; pt_bytes[54] = 8'h66; pt_bytes[55] = 8'h66;
        pt_bytes[56] = 8'h65; pt_bytes[57] = 8'h72; pt_bytes[58] = 8'h20; pt_bytes[59] = 8'h79;
        pt_bytes[60] = 8'h6f; pt_bytes[61] = 8'h75; pt_bytes[62] = 8'h20; pt_bytes[63] = 8'h6f;
        pt_bytes[64] = 8'h6e; pt_bytes[65] = 8'h6c; pt_bytes[66] = 8'h79; pt_bytes[67] = 8'h20;
        pt_bytes[68] = 8'h6f; pt_bytes[69] = 8'h6e; pt_bytes[70] = 8'h65; pt_bytes[71] = 8'h20;
        pt_bytes[72] = 8'h74; pt_bytes[73] = 8'h69; pt_bytes[74] = 8'h70; pt_bytes[75] = 8'h20;
        pt_bytes[76] = 8'h66; pt_bytes[77] = 8'h6f; pt_bytes[78] = 8'h72; pt_bytes[79] = 8'h20;
        pt_bytes[80] = 8'h74; pt_bytes[81] = 8'h68; pt_bytes[82] = 8'h65; pt_bytes[83] = 8'h20;
        pt_bytes[84] = 8'h66; pt_bytes[85] = 8'h75; pt_bytes[86] = 8'h74; pt_bytes[87] = 8'h75;
        pt_bytes[88] = 8'h72; pt_bytes[89] = 8'h65; pt_bytes[90] = 8'h2c; pt_bytes[91] = 8'h20;
        pt_bytes[92] = 8'h73; pt_bytes[93] = 8'h75; pt_bytes[94] = 8'h6e; pt_bytes[95] = 8'h73;
        pt_bytes[96] = 8'h63; pt_bytes[97] = 8'h72; pt_bytes[98] = 8'h65; pt_bytes[99] = 8'h65;
        pt_bytes[100] = 8'h6e; pt_bytes[101] = 8'h20; pt_bytes[102] = 8'h77; pt_bytes[103] = 8'h6f;
        pt_bytes[104] = 8'h75; pt_bytes[105] = 8'h6c; pt_bytes[106] = 8'h64; pt_bytes[107] = 8'h20;
        pt_bytes[108] = 8'h62; pt_bytes[109] = 8'h65; pt_bytes[110] = 8'h20; pt_bytes[111] = 8'h69;
        pt_bytes[112] = 8'h74; pt_bytes[113] = 8'h2e;
    end

    // =========================================================
    // Xung Clock
    // =========================================================
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    // =========================================================
    // FSM CONTROLLER: ĐIỀU PHỐI ĐỘNG CƠ AEAD (Mô phỏng AEAD_TOP)
    // =========================================================
    reg [3:0] fsm_state;
    integer offset;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            fsm_state <= 0;
            offset <= 0;
            cc_start <= 0;
            poly_init <= 0;
            poly_valid <= 0;
            aead_done <= 0;
        end else begin
            case (fsm_state)
                // 1. Chờ Start
                0: begin
                    if (start) begin
                        cc_counter <= 0;
                        cc_start <= 1;
                        fsm_state <= 1;
                    end
                end

                // 2. ChaCha20 [Counter=0] sinh Khóa Poly
                1: begin
                    cc_start <= 0;
                    if (cc_done) begin
                        // Lấy 32 Byte đầu tiên gán cho Poly Key (r và s)
                        for (i = 0; i < 32; i = i + 1) begin
                            poly_key[i*8 +: 8] <= cc_keystream[ (15 - i/4)*32 + (i%4)*8 +: 8 ];
                        end
                        poly_init <= 1;
                        fsm_state <= 2;
                    end
                end

                // 3. Chờ Poly1305 Ready
                2: begin
                    poly_init <= 0;
                    if (poly_ready) begin
                        cc_counter <= 1;
                        cc_start <= 1;
                        fsm_state <= 3;
                    end
                end

                // 4. ChaCha20 [Counter=1] sinh 64 byte Keystream đầu
                3: begin
                    cc_start <= 0;
                    if (cc_done) begin
                        for (i = 0; i < 64; i = i + 1) begin
                            keystream_bytes[i] = cc_keystream[ (15 - i/4)*32 + (i%4)*8 +: 8 ];
                            ct_bytes[i] = pt_bytes[i] ^ keystream_bytes[i]; // Tạo Ciphertext
                        end
                        cc_counter <= 2;
                        cc_start <= 1;
                        fsm_state <= 4;
                    end
                end

                // 5. ChaCha20 [Counter=2] sinh 50 byte Keystream còn lại
                4: begin
                    cc_start <= 0;
                    if (cc_done) begin
                        for (i = 0; i < 50; i = i + 1) begin
                            keystream_bytes[64+i] = cc_keystream[ (15 - i/4)*32 + (i%4)*8 +: 8 ];
                            ct_bytes[64+i] = pt_bytes[64+i] ^ keystream_bytes[64+i]; // Tạo Ciphertext
                        end
                        fsm_state <= 5;
                    end
                end

                // 6. Nạp AAD (12 byte) + Padding 0x00 (4 byte)
                5: begin
                    for (i = 0; i < 16; i = i + 1) begin
                        poly_data[i*8 +: 8] <= (i < 12) ? aad_bytes[i] : 8'h00; // TỰ ĐỘNG PADDING
                    end
                    poly_valid <= 1;
                    offset <= 0;
                    fsm_state <= 6;
                end

                // 7. Nhả Valid (Chỉ tạo 1 xung clock pulse)
                6: begin
                    poly_valid <= 0;
                    fsm_state <= 7;
                end

                // 8. Nạp từng Block Ciphertext 16 byte (Có Padding tự động)
                7: begin
                    for (i = 0; i < 16; i = i + 1) begin
                        poly_data[i*8 +: 8] <= ((offset + i) < 114) ? ct_bytes[offset + i] : 8'h00;
                    end
                    poly_valid <= 1;
                    fsm_state <= 8;
                end

                // 9. Tăng vòng lặp
                8: begin
                    poly_valid <= 0;
                    offset <= offset + 16;
                    if (offset + 16 < 114) begin
                        fsm_state <= 7; // Quay lại nạp block tiếp theo
                    end else begin
                        fsm_state <= 9; // Đã nạp xong 114 byte
                    end
                end

                // 10. Nạp Length Block (128-bit LE)
                // Cấu trúc: len(AAD) [64-bit] || len(CIPH) [64-bit]
                9: begin
                    poly_data <= {64'd114, 64'd12}; // Độ dài Cipher = 114, AAD = 12
                    poly_last <= 1;
                    poly_valid <= 1;
                    fsm_state <= 10;
                end

                // 11. Chờ MAC tính toán xong
                10: begin
                    poly_valid <= 0;
                    poly_last <= 0;
                    if (poly_done) begin
                        aead_done <= 1;
                        fsm_state <= 11;
                    end
                end
            endcase
        end
    end

    // =========================================================
    // Console Print & Debug
    // =========================================================
    initial begin
        rst_n = 0; start = 0;
        
        $display("================================================================");
        $display("   TESTBENCH: CHACHA20-POLY1305 AEAD (RFC 8439 - 114 BYTES)");
        $display("================================================================\n");

        #50; rst_n = 1; #20;
        start = 1; #10; start = 0;

        wait(aead_done == 1'b1);

        $display("\n================================================================");
        $display("   KẾT QUẢ ĐẦU RA (OUTPUT GÓI TIN 114 BYTES)");
        $display("================================================================");
        
        $display("CIPHERTEXT (Bản mã): ");
        for (i = 0; i < 114; i = i + 1) begin
            $write("%02x", ct_bytes[i]);
            if ((i+1) % 32 == 0) $display("");
        end
        $display("\n");
        
        $write("MAC TAG (Tem xác thực 16B): ");
        for (i = 0; i < 16; i = i + 1) begin
            $write("%02x", mac_tag[ i*8 +: 8 ]);
        end
        $display("\n================================================================");
        
        #50; $stop;
    end

    // =========================================================
    // Monitor FSM (Kể câu chuyện mã hóa)
    // =========================================================
    always @(fsm_state) begin
        case (fsm_state)
            1:  $display("[%0t ns] FSM: [ChaCha20] Chạy Counter=0 sinh khóa Poly1305...", $time);
            3:  $display("[%0t ns] FSM: [ChaCha20] Chạy Counter=1 sinh 64 byte Keystream đầu...", $time);
            4:  $display("[%0t ns] FSM: [ChaCha20] Chạy Counter=2 sinh 50 byte Keystream cuối...", $time);
            5:  $display("[%0t ns] FSM: [Poly1305] Nạp AAD (12 byte) + Tự động Padding 0x00...", $time);
            7:  $display("[%0t ns] FSM: [Poly1305] Nạp Ciphertext block (Offset = %0d)", $time, offset);
            9:  $display("[%0t ns] FSM: [Poly1305] Nạp Length Block: len(AAD)=12, len(CT)=114...", $time);
            10: $display("[%0t ns] FSM: [Poly1305] Chờ tính toán hoàn tất MAC Tag...", $time);
            11: $display("[%0t ns] FSM: ✅ HOÀN TẤT GÓI TIN AEAD!", $time);
        endcase
    end

endmodule