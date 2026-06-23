`timescale 1ns / 1ps

// ============================================================
// MODULE: ChaCha20-Poly1305 AEAD Top-Level (DECRYPT)
// Mo ta:
//   - Demo giai ma va xac thuc cho vector RFC 8439 muc 2.8.2.
//   - AAD co dinh 12 byte, ciphertext/plaintext co dinh 114 byte.
//   - Module tinh lai Poly1305 tren AAD + ciphertext truoc.
//   - Chi khi tag dung moi chay ChaCha20 counter=1,2 de khoi phuc plaintext.
// ============================================================
module aead_decrypt_top #(
    parameter AAD_LEN = 12,
    parameter CT_LEN  = 114
) (
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire                  start,

    input  wire [255:0]          key,
    input  wire [95:0]           nonce,
    input  wire [AAD_LEN*8-1:0]  aad_in,
    input  wire [CT_LEN*8-1:0]   ciphertext_in,
    input  wire [127:0]          received_tag,

    output reg  [CT_LEN*8-1:0]   plaintext_out,
    output reg                   tag_valid,
    output reg                   plaintext_valid,
    output reg                   auth_failed,
    output reg                   done,
    output wire                  auth_ok,
    output wire                  decrypt_done,

    output wire [4:0]            dbg_state,
    output wire [127:0]          dbg_calc_tag,
    output reg  [31:0]           dbg_chacha_counter
);

    // =========================================================
    // Day ket noi ChaCha20
    // =========================================================
    reg          cc_start;
    reg  [31:0] cc_counter;
    wire [511:0] cc_keystream;
    wire         cc_done;

    chacha20_core u_chacha_dec (
        .clk(clk), .rst_n(rst_n), .start(cc_start),
        .key(key), .nonce(nonce), .counter(cc_counter),
        .key_stream(cc_keystream), .done(cc_done),
        .dbg_state_fsm(), .dbg_state(), .dbg_init_state()
    );

    // =========================================================
    // Day ket noi Poly1305
    // =========================================================
    reg          poly_init;
    reg  [255:0] poly_key;
    reg          poly_valid;
    reg  [127:0] poly_data;
    reg          poly_last;
    wire         poly_ready;
    wire         poly_done;
    wire [127:0] calc_tag;

    poly1305_core u_poly_dec (
        .clk(clk), .rst_n(rst_n),
        .init_start(poly_init), .poly_key(poly_key),
        .data_valid(poly_valid), .data_in(poly_data), .is_last_block(poly_last),
        .ready(poly_ready), .done(poly_done), .mac_tag(calc_tag)
    );

    assign dbg_calc_tag = calc_tag;
    assign auth_ok = tag_valid & plaintext_valid & ~auth_failed;
    assign decrypt_done = done;

    // =========================================================
    // FSM giai ma
    // =========================================================
    localparam ST_IDLE            = 5'd0;
    localparam ST_GEN_POLY_KEY    = 5'd1;
    localparam ST_WAIT_POLY_READY = 5'd2;
    localparam ST_FEED_AAD        = 5'd3;
    localparam ST_DROP_VALID_AAD  = 5'd4;
    localparam ST_FEED_CT         = 5'd5;
    localparam ST_DROP_VALID_CT   = 5'd6;
    localparam ST_FEED_LEN        = 5'd7;
    localparam ST_WAIT_MAC        = 5'd8;
    localparam ST_CHECK_TAG       = 5'd9;
    localparam ST_DEC_BLOCK_0     = 5'd10;
    localparam ST_WAIT_DEC_0      = 5'd11;
    localparam ST_DEC_BLOCK_1     = 5'd12;
    localparam ST_WAIT_DEC_1      = 5'd13;
    localparam ST_SUCCESS         = 5'd14;
    localparam ST_FAIL            = 5'd15;

    reg [4:0] state;
    integer i;
    integer offset;

    assign dbg_state = state;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state              <= ST_IDLE;
            cc_start           <= 1'b0;
            cc_counter         <= 32'd0;
            dbg_chacha_counter <= 32'd0;
            poly_init          <= 1'b0;
            poly_key           <= 256'd0;
            poly_valid         <= 1'b0;
            poly_data          <= 128'd0;
            poly_last          <= 1'b0;
            plaintext_out      <= {CT_LEN*8{1'b0}};
            tag_valid          <= 1'b0;
            plaintext_valid    <= 1'b0;
            auth_failed        <= 1'b0;
            done               <= 1'b0;
            offset             <= 0;
        end else begin
            case (state)
                ST_IDLE: begin
                    cc_start        <= 1'b0;
                    poly_init       <= 1'b0;
                    poly_valid      <= 1'b0;
                    poly_last       <= 1'b0;
                    done            <= 1'b0;

                    if (start) begin
                        plaintext_out   <= {CT_LEN*8{1'b0}};
                        tag_valid       <= 1'b0;
                        plaintext_valid <= 1'b0;
                        auth_failed     <= 1'b0;
                        offset          <= 0;
                        cc_counter      <= 32'd0;
                        dbg_chacha_counter <= 32'd0;
                        cc_start        <= 1'b1;
                        state           <= ST_GEN_POLY_KEY;
                    end
                end

                // Sinh one-time key Poly1305 bang ChaCha20 counter=0.
                ST_GEN_POLY_KEY: begin
                    cc_start <= 1'b0;
                    if (cc_done) begin
                        for (i = 0; i < 32; i = i + 1) begin
                            poly_key[i*8 +: 8] <= cc_keystream[(15 - i/4)*32 + (i%4)*8 +: 8];
                        end
                        poly_init <= 1'b1;
                        state     <= ST_WAIT_POLY_READY;
                    end
                end

                ST_WAIT_POLY_READY: begin
                    poly_init <= 1'b0;
                    if (poly_ready) begin
                        state <= ST_FEED_AAD;
                    end
                end

                // Nap AAD 12 byte va pad 4 byte 0 theo RFC 8439.
                ST_FEED_AAD: begin
                    for (i = 0; i < 16; i = i + 1) begin
                        if (i < AAD_LEN) begin
                            poly_data[i*8 +: 8] <= aad_in[i*8 +: 8];
                        end else begin
                            poly_data[i*8 +: 8] <= 8'h00;
                        end
                    end
                    poly_valid <= 1'b1;
                    offset     <= 0;
                    state      <= ST_DROP_VALID_AAD;
                end

                ST_DROP_VALID_AAD: begin
                    poly_valid <= 1'b0;
                    state      <= ST_FEED_CT;
                end

                // Nap tung block ciphertext 16 byte, block cuoi tu dong pad 0.
                ST_FEED_CT: begin
                    for (i = 0; i < 16; i = i + 1) begin
                        if ((offset + i) < CT_LEN) begin
                            poly_data[i*8 +: 8] <= ciphertext_in[(offset + i)*8 +: 8];
                        end else begin
                            poly_data[i*8 +: 8] <= 8'h00;
                        end
                    end
                    poly_valid <= 1'b1;
                    state      <= ST_DROP_VALID_CT;
                end

                ST_DROP_VALID_CT: begin
                    poly_valid <= 1'b0;
                    offset     <= offset + 16;
                    if ((offset + 16) < CT_LEN) begin
                        state <= ST_FEED_CT;
                    end else begin
                        state <= ST_FEED_LEN;
                    end
                end

                // Length block: len(AAD)=12, len(ciphertext)=114, little-endian theo convention cua core hien co.
                ST_FEED_LEN: begin
                    poly_data  <= {64'd114, 64'd12};
                    poly_last  <= 1'b1;
                    poly_valid <= 1'b1;
                    state      <= ST_WAIT_MAC;
                end

                ST_WAIT_MAC: begin
                    poly_valid <= 1'b0;
                    poly_last  <= 1'b0;
                    if (poly_done) begin
                        state <= ST_CHECK_TAG;
                    end
                end

                ST_CHECK_TAG: begin
                    if (calc_tag == received_tag) begin
                        tag_valid          <= 1'b1;
                        cc_counter         <= 32'd1;
                        dbg_chacha_counter <= 32'd1;
                        cc_start           <= 1'b1;
                        state              <= ST_DEC_BLOCK_0;
                    end else begin
                        tag_valid       <= 1'b0;
                        plaintext_valid <= 1'b0;
                        auth_failed     <= 1'b1;
                        plaintext_out   <= {CT_LEN*8{1'b0}};
                        state           <= ST_FAIL;
                    end
                end

                ST_DEC_BLOCK_0: begin
                    cc_start <= 1'b0;
                    state    <= ST_WAIT_DEC_0;
                end

                // Khoi phuc 64 byte dau tien bang ChaCha20 counter=1.
                ST_WAIT_DEC_0: begin
                    if (cc_done) begin
                        for (i = 0; i < 64; i = i + 1) begin
                            plaintext_out[i*8 +: 8] <= ciphertext_in[i*8 +: 8] ^
                                cc_keystream[(15 - i/4)*32 + (i%4)*8 +: 8];
                        end
                        cc_counter         <= 32'd2;
                        dbg_chacha_counter <= 32'd2;
                        cc_start           <= 1'b1;
                        state              <= ST_DEC_BLOCK_1;
                    end
                end

                ST_DEC_BLOCK_1: begin
                    cc_start <= 1'b0;
                    state    <= ST_WAIT_DEC_1;
                end

                // Khoi phuc 50 byte con lai bang ChaCha20 counter=2.
                ST_WAIT_DEC_1: begin
                    if (cc_done) begin
                        for (i = 0; i < (CT_LEN - 64); i = i + 1) begin
                            plaintext_out[(64+i)*8 +: 8] <= ciphertext_in[(64+i)*8 +: 8] ^
                                cc_keystream[(15 - i/4)*32 + (i%4)*8 +: 8];
                        end
                        plaintext_valid <= 1'b1;
                        auth_failed     <= 1'b0;
                        state           <= ST_SUCCESS;
                    end
                end

                ST_SUCCESS: begin
                    done  <= 1'b1;
                    state <= ST_IDLE;
                end

                ST_FAIL: begin
                    done  <= 1'b1;
                    state <= ST_IDLE;
                end

                default: begin
                    state <= ST_IDLE;
                end
            endcase
        end
    end

endmodule
