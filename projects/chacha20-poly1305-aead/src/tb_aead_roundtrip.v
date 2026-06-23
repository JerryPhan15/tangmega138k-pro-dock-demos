`timescale 1ns / 1ps

// ============================================================
// TESTBENCH: Demo round-trip ChaCha20-Poly1305 AEAD
// Mo ta:
//   plaintext goc -> encrypt -> ciphertext + tag
//   ciphertext + tag -> decrypt + verify -> plaintext khoi phuc
//   Them test am tinh bang cach lat 1 bit cua tag.
// ============================================================
module tb_aead_roundtrip();

    // Clock, reset, start
    reg clk;
    reg rst_n;
    reg start_encrypt;
    reg start_decrypt;

    // Key, nonce theo RFC 8439 section 2.8.2
    reg [255:0] key;
    reg [95:0]  nonce;

    // Du lieu dang byte de de nhin va so sanh
    reg [7:0] aad_bytes [0:11];
    reg [7:0] pt_bytes_original [0:113];
    reg [7:0] ct_bytes [0:113];
    reg [7:0] ct_expected_bytes [0:113];
    reg [7:0] tag_expected_bytes [0:15];
    reg [7:0] keystream_bytes [0:127];
    reg [1023:0] keystream_bus;

    // Bus phuc vu waveform va cong vao module decrypt
    reg  [95:0]  aad_bus;
    reg  [911:0] plaintext_original_bus;
    reg  [911:0] ciphertext_bus;
    reg  [911:0] ciphertext_expected_bus;
    reg  [127:0] tag_expected_bus;
    wire [911:0] plaintext_recovered_bus;

    // =========================================================
    // Khoi encrypt: dung lai dung luong FSM cua tb_aead_top.v
    // =========================================================
    reg          enc_cc_start;
    reg  [31:0] enc_cc_counter;
    wire [511:0] enc_cc_keystream;
    wire         enc_cc_done;

    chacha20_core u_chacha_encrypt (
        .clk(clk), .rst_n(rst_n), .start(enc_cc_start),
        .key(key), .nonce(nonce), .counter(enc_cc_counter),
        .key_stream(enc_cc_keystream), .done(enc_cc_done),
        .dbg_state_fsm(), .dbg_state(), .dbg_init_state()
    );

    reg          enc_poly_init;
    reg  [255:0] enc_poly_key;
    reg          enc_poly_valid;
    reg  [127:0] enc_poly_data;
    reg          enc_poly_last;
    wire         enc_poly_ready;
    wire         enc_poly_done;
    wire [127:0] mac_tag;

    poly1305_core u_poly_encrypt (
        .clk(clk), .rst_n(rst_n),
        .init_start(enc_poly_init), .poly_key(enc_poly_key),
        .data_valid(enc_poly_valid), .data_in(enc_poly_data), .is_last_block(enc_poly_last),
        .ready(enc_poly_ready), .done(enc_poly_done), .mac_tag(mac_tag)
    );

    reg [3:0] encrypt_state;
    reg       encrypt_done;
    integer   enc_offset;
    integer   i;

    // =========================================================
    // Khoi decrypt moi
    // =========================================================
    reg [127:0] decrypt_received_tag;
    wire        decrypt_tag_valid;
    wire        decrypt_plaintext_valid;
    wire        decrypt_auth_failed;
    wire        decrypt_done;
    wire        decrypt_auth_ok;
    wire        decrypt_done_alias;
    wire [4:0]  decrypt_state;
    wire [127:0] decrypt_calc_tag;
    wire [31:0] decrypt_chacha_counter;

    aead_decrypt_top #(
        .AAD_LEN(12),
        .CT_LEN(114)
    ) u_decrypt (
        .clk(clk),
        .rst_n(rst_n),
        .start(start_decrypt),
        .key(key),
        .nonce(nonce),
        .aad_in(aad_bus),
        .ciphertext_in(ciphertext_bus),
        .received_tag(decrypt_received_tag),
        .plaintext_out(plaintext_recovered_bus),
        .tag_valid(decrypt_tag_valid),
        .plaintext_valid(decrypt_plaintext_valid),
        .auth_failed(decrypt_auth_failed),
        .done(decrypt_done),
        .auth_ok(decrypt_auth_ok),
        .decrypt_done(decrypt_done_alias),
        .dbg_state(decrypt_state),
        .dbg_calc_tag(decrypt_calc_tag),
        .dbg_chacha_counter(decrypt_chacha_counter)
    );

    // =========================================================
    // Clock
    // =========================================================
    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    // =========================================================
    // Nap vector RFC 8439
    // =========================================================
    task load_vectors;
        begin
            key   = 256'h808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f;
            nonce = 96'h070000004041424344454647;

            aad_bytes[0] = 8'h50; aad_bytes[1] = 8'h51; aad_bytes[2] = 8'h52; aad_bytes[3] = 8'h53;
            aad_bytes[4] = 8'hc0; aad_bytes[5] = 8'hc1; aad_bytes[6] = 8'hc2; aad_bytes[7] = 8'hc3;
            aad_bytes[8] = 8'hc4; aad_bytes[9] = 8'hc5; aad_bytes[10]= 8'hc6; aad_bytes[11]= 8'hc7;

            pt_bytes_original[0] = 8'h4c; pt_bytes_original[1] = 8'h61; pt_bytes_original[2] = 8'h64; pt_bytes_original[3] = 8'h69;
            pt_bytes_original[4] = 8'h65; pt_bytes_original[5] = 8'h73; pt_bytes_original[6] = 8'h20; pt_bytes_original[7] = 8'h61;
            pt_bytes_original[8] = 8'h6e; pt_bytes_original[9] = 8'h64; pt_bytes_original[10] = 8'h20; pt_bytes_original[11] = 8'h47;
            pt_bytes_original[12] = 8'h65; pt_bytes_original[13] = 8'h6e; pt_bytes_original[14] = 8'h74; pt_bytes_original[15] = 8'h6c;
            pt_bytes_original[16] = 8'h65; pt_bytes_original[17] = 8'h6d; pt_bytes_original[18] = 8'h65; pt_bytes_original[19] = 8'h6e;
            pt_bytes_original[20] = 8'h20; pt_bytes_original[21] = 8'h6f; pt_bytes_original[22] = 8'h66; pt_bytes_original[23] = 8'h20;
            pt_bytes_original[24] = 8'h74; pt_bytes_original[25] = 8'h68; pt_bytes_original[26] = 8'h65; pt_bytes_original[27] = 8'h20;
            pt_bytes_original[28] = 8'h63; pt_bytes_original[29] = 8'h6c; pt_bytes_original[30] = 8'h61; pt_bytes_original[31] = 8'h73;
            pt_bytes_original[32] = 8'h73; pt_bytes_original[33] = 8'h20; pt_bytes_original[34] = 8'h6f; pt_bytes_original[35] = 8'h66;
            pt_bytes_original[36] = 8'h20; pt_bytes_original[37] = 8'h27; pt_bytes_original[38] = 8'h39; pt_bytes_original[39] = 8'h39;
            pt_bytes_original[40] = 8'h3a; pt_bytes_original[41] = 8'h20; pt_bytes_original[42] = 8'h49; pt_bytes_original[43] = 8'h66;
            pt_bytes_original[44] = 8'h20; pt_bytes_original[45] = 8'h49; pt_bytes_original[46] = 8'h20; pt_bytes_original[47] = 8'h63;
            pt_bytes_original[48] = 8'h6f; pt_bytes_original[49] = 8'h75; pt_bytes_original[50] = 8'h6c; pt_bytes_original[51] = 8'h64;
            pt_bytes_original[52] = 8'h20; pt_bytes_original[53] = 8'h6f; pt_bytes_original[54] = 8'h66; pt_bytes_original[55] = 8'h66;
            pt_bytes_original[56] = 8'h65; pt_bytes_original[57] = 8'h72; pt_bytes_original[58] = 8'h20; pt_bytes_original[59] = 8'h79;
            pt_bytes_original[60] = 8'h6f; pt_bytes_original[61] = 8'h75; pt_bytes_original[62] = 8'h20; pt_bytes_original[63] = 8'h6f;
            pt_bytes_original[64] = 8'h6e; pt_bytes_original[65] = 8'h6c; pt_bytes_original[66] = 8'h79; pt_bytes_original[67] = 8'h20;
            pt_bytes_original[68] = 8'h6f; pt_bytes_original[69] = 8'h6e; pt_bytes_original[70] = 8'h65; pt_bytes_original[71] = 8'h20;
            pt_bytes_original[72] = 8'h74; pt_bytes_original[73] = 8'h69; pt_bytes_original[74] = 8'h70; pt_bytes_original[75] = 8'h20;
            pt_bytes_original[76] = 8'h66; pt_bytes_original[77] = 8'h6f; pt_bytes_original[78] = 8'h72; pt_bytes_original[79] = 8'h20;
            pt_bytes_original[80] = 8'h74; pt_bytes_original[81] = 8'h68; pt_bytes_original[82] = 8'h65; pt_bytes_original[83] = 8'h20;
            pt_bytes_original[84] = 8'h66; pt_bytes_original[85] = 8'h75; pt_bytes_original[86] = 8'h74; pt_bytes_original[87] = 8'h75;
            pt_bytes_original[88] = 8'h72; pt_bytes_original[89] = 8'h65; pt_bytes_original[90] = 8'h2c; pt_bytes_original[91] = 8'h20;
            pt_bytes_original[92] = 8'h73; pt_bytes_original[93] = 8'h75; pt_bytes_original[94] = 8'h6e; pt_bytes_original[95] = 8'h73;
            pt_bytes_original[96] = 8'h63; pt_bytes_original[97] = 8'h72; pt_bytes_original[98] = 8'h65; pt_bytes_original[99] = 8'h65;
            pt_bytes_original[100] = 8'h6e; pt_bytes_original[101] = 8'h20; pt_bytes_original[102] = 8'h77; pt_bytes_original[103] = 8'h6f;
            pt_bytes_original[104] = 8'h75; pt_bytes_original[105] = 8'h6c; pt_bytes_original[106] = 8'h64; pt_bytes_original[107] = 8'h20;
            pt_bytes_original[108] = 8'h62; pt_bytes_original[109] = 8'h65; pt_bytes_original[110] = 8'h20; pt_bytes_original[111] = 8'h69;
            pt_bytes_original[112] = 8'h74; pt_bytes_original[113] = 8'h2e;

            // Ciphertext va tag mong doi theo RFC 8439 section 2.8.2.
            ct_expected_bytes[0] = 8'hd3; ct_expected_bytes[1] = 8'h1a; ct_expected_bytes[2] = 8'h8d; ct_expected_bytes[3] = 8'h34;
            ct_expected_bytes[4] = 8'h64; ct_expected_bytes[5] = 8'h8e; ct_expected_bytes[6] = 8'h60; ct_expected_bytes[7] = 8'hdb;
            ct_expected_bytes[8] = 8'h7b; ct_expected_bytes[9] = 8'h86; ct_expected_bytes[10] = 8'haf; ct_expected_bytes[11] = 8'hbc;
            ct_expected_bytes[12] = 8'h53; ct_expected_bytes[13] = 8'hef; ct_expected_bytes[14] = 8'h7e; ct_expected_bytes[15] = 8'hc2;
            ct_expected_bytes[16] = 8'ha4; ct_expected_bytes[17] = 8'had; ct_expected_bytes[18] = 8'hed; ct_expected_bytes[19] = 8'h51;
            ct_expected_bytes[20] = 8'h29; ct_expected_bytes[21] = 8'h6e; ct_expected_bytes[22] = 8'h08; ct_expected_bytes[23] = 8'hfe;
            ct_expected_bytes[24] = 8'ha9; ct_expected_bytes[25] = 8'he2; ct_expected_bytes[26] = 8'hb5; ct_expected_bytes[27] = 8'ha7;
            ct_expected_bytes[28] = 8'h36; ct_expected_bytes[29] = 8'hee; ct_expected_bytes[30] = 8'h62; ct_expected_bytes[31] = 8'hd6;
            ct_expected_bytes[32] = 8'h3d; ct_expected_bytes[33] = 8'hbe; ct_expected_bytes[34] = 8'ha4; ct_expected_bytes[35] = 8'h5e;
            ct_expected_bytes[36] = 8'h8c; ct_expected_bytes[37] = 8'ha9; ct_expected_bytes[38] = 8'h67; ct_expected_bytes[39] = 8'h12;
            ct_expected_bytes[40] = 8'h82; ct_expected_bytes[41] = 8'hfa; ct_expected_bytes[42] = 8'hfb; ct_expected_bytes[43] = 8'h69;
            ct_expected_bytes[44] = 8'hda; ct_expected_bytes[45] = 8'h92; ct_expected_bytes[46] = 8'h72; ct_expected_bytes[47] = 8'h8b;
            ct_expected_bytes[48] = 8'h1a; ct_expected_bytes[49] = 8'h71; ct_expected_bytes[50] = 8'hde; ct_expected_bytes[51] = 8'h0a;
            ct_expected_bytes[52] = 8'h9e; ct_expected_bytes[53] = 8'h06; ct_expected_bytes[54] = 8'h0b; ct_expected_bytes[55] = 8'h29;
            ct_expected_bytes[56] = 8'h05; ct_expected_bytes[57] = 8'hd6; ct_expected_bytes[58] = 8'ha5; ct_expected_bytes[59] = 8'hb6;
            ct_expected_bytes[60] = 8'h7e; ct_expected_bytes[61] = 8'hcd; ct_expected_bytes[62] = 8'h3b; ct_expected_bytes[63] = 8'h36;
            ct_expected_bytes[64] = 8'h92; ct_expected_bytes[65] = 8'hdd; ct_expected_bytes[66] = 8'hbd; ct_expected_bytes[67] = 8'h7f;
            ct_expected_bytes[68] = 8'h2d; ct_expected_bytes[69] = 8'h77; ct_expected_bytes[70] = 8'h8b; ct_expected_bytes[71] = 8'h8c;
            ct_expected_bytes[72] = 8'h98; ct_expected_bytes[73] = 8'h03; ct_expected_bytes[74] = 8'hae; ct_expected_bytes[75] = 8'he3;
            ct_expected_bytes[76] = 8'h28; ct_expected_bytes[77] = 8'h09; ct_expected_bytes[78] = 8'h1b; ct_expected_bytes[79] = 8'h58;
            ct_expected_bytes[80] = 8'hfa; ct_expected_bytes[81] = 8'hb3; ct_expected_bytes[82] = 8'h24; ct_expected_bytes[83] = 8'he4;
            ct_expected_bytes[84] = 8'hfa; ct_expected_bytes[85] = 8'hd6; ct_expected_bytes[86] = 8'h75; ct_expected_bytes[87] = 8'h94;
            ct_expected_bytes[88] = 8'h55; ct_expected_bytes[89] = 8'h85; ct_expected_bytes[90] = 8'h80; ct_expected_bytes[91] = 8'h8b;
            ct_expected_bytes[92] = 8'h48; ct_expected_bytes[93] = 8'h31; ct_expected_bytes[94] = 8'hd7; ct_expected_bytes[95] = 8'hbc;
            ct_expected_bytes[96] = 8'h3f; ct_expected_bytes[97] = 8'hf4; ct_expected_bytes[98] = 8'hde; ct_expected_bytes[99] = 8'hf0;
            ct_expected_bytes[100] = 8'h8e; ct_expected_bytes[101] = 8'h4b; ct_expected_bytes[102] = 8'h7a; ct_expected_bytes[103] = 8'h9d;
            ct_expected_bytes[104] = 8'he5; ct_expected_bytes[105] = 8'h76; ct_expected_bytes[106] = 8'hd2; ct_expected_bytes[107] = 8'h65;
            ct_expected_bytes[108] = 8'h86; ct_expected_bytes[109] = 8'hce; ct_expected_bytes[110] = 8'hc6; ct_expected_bytes[111] = 8'h4b;
            ct_expected_bytes[112] = 8'h61; ct_expected_bytes[113] = 8'h16;

            tag_expected_bytes[0] = 8'h1a; tag_expected_bytes[1] = 8'he1; tag_expected_bytes[2] = 8'h0b; tag_expected_bytes[3] = 8'h59;
            tag_expected_bytes[4] = 8'h4f; tag_expected_bytes[5] = 8'h09; tag_expected_bytes[6] = 8'he2; tag_expected_bytes[7] = 8'h6a;
            tag_expected_bytes[8] = 8'h7e; tag_expected_bytes[9] = 8'h90; tag_expected_bytes[10] = 8'h2e; tag_expected_bytes[11] = 8'hcb;
            tag_expected_bytes[12] = 8'hd0; tag_expected_bytes[13] = 8'h60; tag_expected_bytes[14] = 8'h06; tag_expected_bytes[15] = 8'h91;

            for (i = 0; i < 12; i = i + 1) begin
                aad_bus[i*8 +: 8] = aad_bytes[i];
            end
            for (i = 0; i < 114; i = i + 1) begin
                plaintext_original_bus[i*8 +: 8] = pt_bytes_original[i];
                ciphertext_bus[i*8 +: 8] = 8'h00;
                ciphertext_expected_bus[i*8 +: 8] = ct_expected_bytes[i];
                ct_bytes[i] = 8'h00;
            end
            for (i = 0; i < 16; i = i + 1) begin
                tag_expected_bus[i*8 +: 8] = tag_expected_bytes[i];
            end
            for (i = 0; i < 128; i = i + 1) begin
                keystream_bytes[i] = 8'h00;
                keystream_bus[i*8 +: 8] = 8'h00;
            end
        end
    endtask

    task pack_ciphertext_bus;
        begin
            for (i = 0; i < 114; i = i + 1) begin
                ciphertext_bus[i*8 +: 8] = ct_bytes[i];
            end
        end
    endtask

    // =========================================================
    // FSM Encrypt
    // =========================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            encrypt_state  <= 4'd0;
            enc_offset     <= 0;
            enc_cc_start   <= 1'b0;
            enc_cc_counter <= 32'd0;
            enc_poly_init  <= 1'b0;
            enc_poly_valid <= 1'b0;
            enc_poly_last  <= 1'b0;
            enc_poly_data  <= 128'd0;
            enc_poly_key   <= 256'd0;
            encrypt_done   <= 1'b0;
        end else begin
            case (encrypt_state)
                4'd0: begin
                    encrypt_done   <= 1'b0;
                    enc_cc_start   <= 1'b0;
                    enc_poly_init  <= 1'b0;
                    enc_poly_valid <= 1'b0;
                    enc_poly_last  <= 1'b0;
                    if (start_encrypt) begin
                        enc_cc_counter <= 32'd0;
                        enc_cc_start   <= 1'b1;
                        encrypt_state  <= 4'd1;
                    end
                end

                4'd1: begin
                    enc_cc_start <= 1'b0;
                    if (enc_cc_done) begin
                        for (i = 0; i < 32; i = i + 1) begin
                            enc_poly_key[i*8 +: 8] <= enc_cc_keystream[(15 - i/4)*32 + (i%4)*8 +: 8];
                        end
                        enc_poly_init <= 1'b1;
                        encrypt_state <= 4'd2;
                    end
                end

                4'd2: begin
                    enc_poly_init <= 1'b0;
                    if (enc_poly_ready) begin
                        enc_cc_counter <= 32'd1;
                        enc_cc_start   <= 1'b1;
                        encrypt_state  <= 4'd3;
                    end
                end

                4'd3: begin
                    enc_cc_start <= 1'b0;
                    if (enc_cc_done) begin
                        for (i = 0; i < 64; i = i + 1) begin
                            keystream_bytes[i] = enc_cc_keystream[(15 - i/4)*32 + (i%4)*8 +: 8];
                            keystream_bus[i*8 +: 8] = keystream_bytes[i];
                            ct_bytes[i] = pt_bytes_original[i] ^ keystream_bytes[i];
                        end
                        enc_cc_counter <= 32'd2;
                        enc_cc_start   <= 1'b1;
                        encrypt_state  <= 4'd4;
                    end
                end

                4'd4: begin
                    enc_cc_start <= 1'b0;
                    if (enc_cc_done) begin
                        for (i = 0; i < 50; i = i + 1) begin
                            keystream_bytes[64+i] = enc_cc_keystream[(15 - i/4)*32 + (i%4)*8 +: 8];
                            keystream_bus[(64+i)*8 +: 8] = keystream_bytes[64+i];
                            ct_bytes[64+i] = pt_bytes_original[64+i] ^ keystream_bytes[64+i];
                        end
                        encrypt_state <= 4'd5;
                    end
                end

                4'd5: begin
                    for (i = 0; i < 16; i = i + 1) begin
                        enc_poly_data[i*8 +: 8] <= (i < 12) ? aad_bytes[i] : 8'h00;
                    end
                    enc_poly_valid <= 1'b1;
                    enc_offset     <= 0;
                    encrypt_state  <= 4'd6;
                end

                4'd6: begin
                    enc_poly_valid <= 1'b0;
                    encrypt_state  <= 4'd7;
                end

                4'd7: begin
                    for (i = 0; i < 16; i = i + 1) begin
                        if ((enc_offset + i) < 114) begin
                            enc_poly_data[i*8 +: 8] <= ct_bytes[enc_offset + i];
                        end else begin
                            enc_poly_data[i*8 +: 8] <= 8'h00;
                        end
                    end
                    enc_poly_valid <= 1'b1;
                    encrypt_state  <= 4'd8;
                end

                4'd8: begin
                    enc_poly_valid <= 1'b0;
                    enc_offset     <= enc_offset + 16;
                    if ((enc_offset + 16) < 114) begin
                        encrypt_state <= 4'd7;
                    end else begin
                        encrypt_state <= 4'd9;
                    end
                end

                4'd9: begin
                    enc_poly_data  <= {64'd114, 64'd12};
                    enc_poly_last  <= 1'b1;
                    enc_poly_valid <= 1'b1;
                    encrypt_state  <= 4'd10;
                end

                4'd10: begin
                    enc_poly_valid <= 1'b0;
                    enc_poly_last  <= 1'b0;
                    if (enc_poly_done) begin
                        encrypt_done  <= 1'b1;
                        encrypt_state <= 4'd11;
                    end
                end

                4'd11: begin
                    encrypt_state <= 4'd0;
                end

                default: begin
                    encrypt_state <= 4'd0;
                end
            endcase
        end
    end

    // =========================================================
    // Kich ban chay tong the
    // =========================================================
    reg [7:0] recovered_byte;
    integer mismatch_count;
    integer ciphertext_mismatch_count;
    integer tag_mismatch_count;
    integer plaintext_mismatch_count;
    reg [7:0] demo_phase;
    reg [8*64-1:0] demo_phase_name;
    reg encrypt_rfc_pass;
    reg decrypt_roundtrip_pass;
    reg tag_tamper_pass;
    reg ciphertext_tamper_pass;
    reg confidentiality_demo_pass;
    reg overall_pass;
    reg sim_finished;

    task set_phase;
        input [7:0] phase_id;
        input [8*64-1:0] phase_name;
        begin
            demo_phase = phase_id;
            demo_phase_name = phase_name;
            $display("[%0t ns] PHASE %0d: %0s", $time, phase_id, phase_name);
        end
    endtask

    initial begin
        sim_finished = 1'b0;
        demo_phase = 8'd0;
        demo_phase_name = "RESET / LOAD RFC 8439 VECTOR";
        encrypt_rfc_pass = 1'b0;
        decrypt_roundtrip_pass = 1'b0;
        tag_tamper_pass = 1'b0;
        ciphertext_tamper_pass = 1'b0;
        confidentiality_demo_pass = 1'b0;
        overall_pass = 1'b0;
        ciphertext_mismatch_count = 0;
        tag_mismatch_count = 0;
        plaintext_mismatch_count = 0;
        rst_n = 1'b0;
        start_encrypt = 1'b0;
        start_decrypt = 1'b0;
        decrypt_received_tag = 128'd0;
        load_vectors();

        $display("================================================================");
        $display("   DEMO ROUND-TRIP CHACHA20-POLY1305 AEAD - RFC 8439");
        $display("================================================================");

        #50;
        rst_n = 1'b1;
        #20;

        set_phase(8'd1, "ENCRYPT: POLY KEY, KEYSTREAM, CIPHERTEXT, TAG");
        $display("[%0t ns] BAT DAU ENCRYPT: plaintext goc -> ciphertext + tag", $time);
        start_encrypt = 1'b1;
        #10 start_encrypt = 1'b0;

        wait(encrypt_done == 1'b1);
        pack_ciphertext_bus();
        decrypt_received_tag = mac_tag;

        $display("[%0t ns] ENCRYPT XONG", $time);
        $display("Ciphertext 114 byte:");
        for (i = 0; i < 114; i = i + 1) begin
            $write("%02x", ct_bytes[i]);
            if ((i + 1) % 32 == 0) $display("");
        end
        $display("");
        $write("MAC tag: ");
        for (i = 0; i < 16; i = i + 1) begin
            $write("%02x", mac_tag[i*8 +: 8]);
        end
        $display("");

        mismatch_count = 0;
        ciphertext_mismatch_count = 0;
        tag_mismatch_count = 0;
        for (i = 0; i < 114; i = i + 1) begin
            if (ct_bytes[i] !== ct_expected_bytes[i]) begin
                $display("[FAIL] Ciphertext sai byte %0d: RTL=%02x, RFC=%02x",
                         i, ct_bytes[i], ct_expected_bytes[i]);
                mismatch_count = mismatch_count + 1;
                ciphertext_mismatch_count = ciphertext_mismatch_count + 1;
            end
        end
        for (i = 0; i < 16; i = i + 1) begin
            if (mac_tag[i*8 +: 8] !== tag_expected_bytes[i]) begin
                $display("[FAIL] MAC tag sai byte %0d: RTL=%02x, RFC=%02x",
                         i, mac_tag[i*8 +: 8], tag_expected_bytes[i]);
                mismatch_count = mismatch_count + 1;
                tag_mismatch_count = tag_mismatch_count + 1;
            end
        end
        if (mismatch_count == 0) begin
            encrypt_rfc_pass = 1'b1;
            $display("[PASS] Encrypt khop RFC 8439: ciphertext 114/114 byte va tag 16/16 byte");
        end else begin
            encrypt_rfc_pass = 1'b0;
            $display("[FAIL] Encrypt khong khop RFC 8439, tong loi=%0d", mismatch_count);
        end

        if (ciphertext_bus !== plaintext_original_bus) begin
            confidentiality_demo_pass = 1'b1;
            $display("[PASS] Truc quan bao mat: ciphertext khac plaintext tren bus 114 byte");
        end else begin
            confidentiality_demo_pass = 1'b0;
            $display("[FAIL] Ciphertext trung plaintext tren bus 114 byte");
        end

        #30;
        set_phase(8'd2, "DECRYPT VALID: VERIFY TAG THEN RECOVER PLAINTEXT");
        $display("[%0t ns] BAT DAU DECRYPT HOP LE: ciphertext + tag dung", $time);
        start_decrypt = 1'b1;
        #10 start_decrypt = 1'b0;

        wait(decrypt_done == 1'b1);
        #10;

        mismatch_count = 0;
        plaintext_mismatch_count = 0;
        if (decrypt_tag_valid !== 1'b1 || decrypt_plaintext_valid !== 1'b1) begin
            $display("[FAIL] Decrypt hop le nhung tag_valid/plaintext_valid khong dung. tag_valid=%0b plaintext_valid=%0b",
                     decrypt_tag_valid, decrypt_plaintext_valid);
            mismatch_count = mismatch_count + 1;
            plaintext_mismatch_count = plaintext_mismatch_count + 1;
        end

        for (i = 0; i < 114; i = i + 1) begin
            recovered_byte = plaintext_recovered_bus[i*8 +: 8];
            if (recovered_byte !== pt_bytes_original[i]) begin
                $display("[FAIL] Sai byte %0d: goc=%02x, khoi_phuc=%02x",
                         i, pt_bytes_original[i], recovered_byte);
                mismatch_count = mismatch_count + 1;
                plaintext_mismatch_count = plaintext_mismatch_count + 1;
            end
        end

        if (mismatch_count == 0) begin
            decrypt_roundtrip_pass = 1'b1;
            $display("[PASS] Round-trip thanh cong: plaintext khoi phuc khop 100%% voi plaintext goc (114/114 byte)");
        end else begin
            decrypt_roundtrip_pass = 1'b0;
            $display("[FAIL] Round-trip co %0d loi so sanh", mismatch_count);
        end

        #40;
        set_phase(8'd3, "AUTH NEGATIVE: FLIP ONE TAG BIT");
        $display("[%0t ns] BAT DAU TEST AM TINH: lat 1 bit cua tag truoc khi decrypt", $time);
        decrypt_received_tag = mac_tag ^ 128'h00000000000000000000000000000001;
        start_decrypt = 1'b1;
        #10 start_decrypt = 1'b0;

        wait(decrypt_done == 1'b1);
        #10;

        if (decrypt_tag_valid == 1'b0 && decrypt_auth_failed == 1'b1 && decrypt_plaintext_valid == 1'b0) begin
            tag_tamper_pass = 1'b1;
            $display("[PASS] Test tag sai thanh cong: tag_valid=0, auth_failed=1, plaintext_valid=0");
        end else begin
            tag_tamper_pass = 1'b0;
            $display("[FAIL] Test tag sai khong dung: tag_valid=%0b auth_failed=%0b plaintext_valid=%0b",
                     decrypt_tag_valid, decrypt_auth_failed, decrypt_plaintext_valid);
        end

        #40;
        set_phase(8'd4, "AUTH NEGATIVE: FLIP ONE CIPHERTEXT BIT");
        $display("[%0t ns] BAT DAU TEST AM TINH: lat 1 bit ciphertext nhung giu tag goc", $time);
        pack_ciphertext_bus();
        ciphertext_bus[0] = ~ciphertext_bus[0];
        decrypt_received_tag = mac_tag;
        start_decrypt = 1'b1;
        #10 start_decrypt = 1'b0;

        wait(decrypt_done == 1'b1);
        #10;

        if (decrypt_tag_valid == 1'b0 && decrypt_auth_failed == 1'b1 && decrypt_plaintext_valid == 1'b0) begin
            ciphertext_tamper_pass = 1'b1;
            $display("[PASS] Test ciphertext sai thanh cong: tag_valid=0, auth_failed=1, plaintext_valid=0");
        end else begin
            ciphertext_tamper_pass = 1'b0;
            $display("[FAIL] Test ciphertext sai khong dung: tag_valid=%0b auth_failed=%0b plaintext_valid=%0b",
                     decrypt_tag_valid, decrypt_auth_failed, decrypt_plaintext_valid);
        end
        pack_ciphertext_bus();

        // Giu Phase 4 them mot khoang de waveform thay ro ciphertext_tamper_pass.
        #80;

        overall_pass = encrypt_rfc_pass &
                       decrypt_roundtrip_pass &
                       tag_tamper_pass &
                       ciphertext_tamper_pass &
                       confidentiality_demo_pass;

        set_phase(8'd5, "FINAL VERDICT");
        if (overall_pass) begin
            $display("[PASS] OVERALL: RFC match + round-trip + tag tamper reject + ciphertext tamper reject");
        end else begin
            $display("[FAIL] OVERALL: encrypt=%0b decrypt=%0b tag_tamper=%0b ct_tamper=%0b confidentiality_demo=%0b",
                     encrypt_rfc_pass, decrypt_roundtrip_pass, tag_tamper_pass,
                     ciphertext_tamper_pass, confidentiality_demo_pass);
        end

        $display("================================================================");
        $display("   KET THUC DEMO ROUND-TRIP");
        $display("================================================================");
        sim_finished = 1'b1;
        #50;
        $finish;
    end

    // Watchdog tranh mo phong treo vo han.
    initial begin
        #200000;
        if (!sim_finished) begin
            $display("[TIMEOUT] Mo phong vuot qua 200000 ns. Kiem tra FSM encrypt/decrypt.");
            $finish;
        end
    end

    // Monitor ngan gon de xem tien trinh tren console.
    always @(encrypt_state) begin
        case (encrypt_state)
            4'd1:  $display("[%0t ns] ENCRYPT FSM: ChaCha20 counter=0 sinh khoa Poly1305", $time);
            4'd3:  $display("[%0t ns] ENCRYPT FSM: ChaCha20 counter=1 sinh 64 byte keystream dau", $time);
            4'd4:  $display("[%0t ns] ENCRYPT FSM: ChaCha20 counter=2 sinh 50 byte keystream cuoi", $time);
            4'd5:  $display("[%0t ns] ENCRYPT FSM: Poly1305 nap AAD + padding", $time);
            4'd7:  $display("[%0t ns] ENCRYPT FSM: Poly1305 nap ciphertext offset=%0d", $time, enc_offset);
            4'd9:  $display("[%0t ns] ENCRYPT FSM: Poly1305 nap length block", $time);
            4'd10: $display("[%0t ns] ENCRYPT FSM: Cho MAC tag", $time);
            4'd11: $display("[%0t ns] ENCRYPT FSM: Hoan tat encrypt", $time);
        endcase
    end

    always @(decrypt_state) begin
        case (decrypt_state)
            5'd1:  $display("[%0t ns] DECRYPT FSM: ChaCha20 counter=0 sinh khoa Poly1305", $time);
            5'd3:  $display("[%0t ns] DECRYPT FSM: Poly1305 nap AAD + padding", $time);
            5'd5:  $display("[%0t ns] DECRYPT FSM: Poly1305 nap ciphertext", $time);
            5'd7:  $display("[%0t ns] DECRYPT FSM: Poly1305 nap length block", $time);
            5'd9:  $display("[%0t ns] DECRYPT FSM: So sanh tag", $time);
            5'd10: $display("[%0t ns] DECRYPT FSM: Tag dung, ChaCha20 counter=1", $time);
            5'd12: $display("[%0t ns] DECRYPT FSM: ChaCha20 counter=2", $time);
            5'd14: $display("[%0t ns] DECRYPT FSM: Hoan tat decrypt hop le", $time);
            5'd15: $display("[%0t ns] DECRYPT FSM: Tag sai, tu choi plaintext", $time);
        endcase
    end

endmodule
