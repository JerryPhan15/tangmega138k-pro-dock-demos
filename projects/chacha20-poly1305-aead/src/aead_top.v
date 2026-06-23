// ============================================================
// MODULE: ChaCha20-Poly1305 AEAD Top-Level (ENCODE)
// Trình diễn FSM ghép nối 2 khối mã hóa và xác thực
// ============================================================
module aead_top (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         start,
    
    // Inputs (Giao tiếp giống như mạch ChaCha cũ)
    input  wire [255:0] key,
    input  wire [95:0]  nonce,
    
    // Dữ liệu cần mã hóa (Để đơn giản hóa Top module, ta hardcode test 1 block AAD và 1 block Plaintext)
    input  wire [127:0] aad_block,
    input  wire [511:0] plaintext_block,
    
    // Outputs
    output reg  [511:0] ciphertext_block,
    output wire [127:0] mac_tag,
    output reg          aead_done
);

    // =========================================================
    // DÂY KẾT NỐI CHACHA20
    // =========================================================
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

    // =========================================================
    // DÂY KẾT NỐI POLY1305
    // =========================================================
    reg          poly_init;
    reg  [255:0] poly_key;
    reg          poly_valid;
    reg  [127:0] poly_data;
    reg          poly_last;
    wire         poly_ready;
    wire         poly_done;

    poly1305_core u_poly (
        .clk(clk), .rst_n(rst_n),
        .init_start(poly_init), .poly_key(poly_key),
        .data_valid(poly_valid), .data_in(poly_data), .is_last_block(poly_last),
        .ready(poly_ready), .done(poly_done), .mac_tag(mac_tag)
    );

    // =========================================================
    // AEAD TOP FSM (LUỒNG QUẢN LÝ ENCODE)
    // =========================================================
    localparam ST_IDLE          = 0;
    localparam ST_GEN_POLY_KEY  = 1;
    localparam ST_WAIT_POLY_KEY = 2;
    localparam ST_GEN_CIPHER    = 3;
    localparam ST_WAIT_CIPHER   = 4;
    localparam ST_FEED_AAD      = 5;
    localparam ST_FEED_CIPH_1   = 6;
    localparam ST_FEED_CIPH_2   = 7;
    localparam ST_FEED_CIPH_3   = 8;
    localparam ST_FEED_CIPH_4   = 9;
    localparam ST_FEED_LEN      = 10;
    localparam ST_WAIT_MAC      = 11;
    localparam ST_FINISH        = 12;

    reg [3:0] state;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= ST_IDLE;
            aead_done <= 0;
            cc_start <= 0;
            poly_init <= 0;
            poly_valid <= 0;
        end else begin
            case (state)
                ST_IDLE: begin
                    aead_done <= 0;
                    if (start) begin
                        // Bước 1: Gọi ChaCha sinh khóa Poly
                        cc_counter <= 32'd0;
                        cc_start <= 1'b1;
                        state <= ST_GEN_POLY_KEY;
                    end
                end

                ST_GEN_POLY_KEY: begin
                    cc_start <= 1'b0;
                    if (cc_done) begin
                        // Lấy 256 bit đầu tiên (32 byte) làm Poly Key (Little Endian chuẩn)
                        poly_key <= cc_keystream[255:0]; 
                        poly_init <= 1'b1; // Kích hoạt Poly1305
                        state <= ST_WAIT_POLY_KEY;
                    end
                end

                ST_WAIT_POLY_KEY: begin
                    poly_init <= 1'b0;
                    if (poly_ready) begin
                        // Bước 2: Gọi ChaCha mã hóa Data
                        cc_counter <= 32'd1;
                        cc_start <= 1'b1;
                        state <= ST_GEN_CIPHER;
                    end
                end

                ST_GEN_CIPHER: begin
                    cc_start <= 1'b0;
                    if (cc_done) begin
                        // XOR Plaintext với Keystream để ra Ciphertext
                        ciphertext_block <= plaintext_block ^ cc_keystream;
                        state <= ST_FEED_AAD;
                    end
                end

                // GIAI ĐOẠN NUỐT DATA VÀO POLY1305 (Mỗi chu kỳ 1 block 16-byte = 128 bit)
                ST_FEED_AAD: begin
                    poly_data <= aad_block; // Nuốt AAD
                    poly_valid <= 1'b1;
                    state <= ST_FEED_CIPH_1;
                end

                ST_FEED_CIPH_1: begin
                    poly_data <= ciphertext_block[127:0]; // Nuốt Cipher phần 1
                    state <= ST_FEED_CIPH_2;
                end
                
                ST_FEED_CIPH_2: begin
                    poly_data <= ciphertext_block[255:128]; // Nuốt Cipher phần 2
                    state <= ST_FEED_CIPH_3;
                end

                ST_FEED_CIPH_3: begin
                    poly_data <= ciphertext_block[383:256]; // Nuốt Cipher phần 3
                    state <= ST_FEED_CIPH_4;
                end

                ST_FEED_CIPH_4: begin
                    poly_data <= ciphertext_block[511:384]; // Nuốt Cipher phần 4
                    state <= ST_FEED_LEN;
                end

                ST_FEED_LEN: begin
                    // Block cuối cùng: Độ dài AAD và Độ dài Ciphertext (Tính theo Byte, 64-bit Little Endian)
                    // AAD 128 bit = 16 bytes. Ciphertext 512 bit = 64 bytes.
                    poly_data <= {64'd64, 64'd16}; 
                    poly_last <= 1'b1; // Báo cờ Last Block
                    state <= ST_WAIT_MAC;
                end

                ST_WAIT_MAC: begin
                    poly_valid <= 1'b0;
                    poly_last <= 1'b0;
                    if (poly_done) begin
                        state <= ST_FINISH;
                    end
                end

                ST_FINISH: begin
                    aead_done <= 1'b1;
                    state <= ST_IDLE;
                end
            endcase
        end
    end
endmodule