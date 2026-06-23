// Dual-mode bit-rotation aligner + de-whitener.
//
// Problem: Gowin GTR12 CUSTOMIZED mode (8B10B disabled, word_align disabled).
// CDR locks at arbitrary bit-phase k (0-7), so all received bytes are left-rotated
// by k relative to transmitted bytes. Recovery: right_rotate(raw, k) XOR 0x55.
//
// Mode 1 — IDLE detection (primary, fast lock):
//   Board A sends {10{8'hFA}} raw (not whitened) for 100 ms startup.
//   Board B scans all 8 right-rotations of raw[7:0]; the rotation k that yields
//   0xFA for IDLE_LOCK_THR consecutive cycles is the CDR bit-phase offset.
//   Locks within ~2 us after CDR lock (if STARTUP_TRAIN_WORDS is long enough).
//
// Mode 2 — SOF detection (fallback for independent Board B reset):
//   Board A whitens SOF bytes: 0xA5 XOR 0x55 = 0xF0, 0x5A XOR 0x55 = 0x0F.
//   Wire: {10{lrot(0xF0,k)}}, {10{lrot(0x0F,k)}} = {10{lrot(0xF0,k)}}, {10{~lrot(0xF0,k)}}.
//   Board B detects two consecutive raw bytes where byte[N+1] == ~byte[N] and
//   byte[N] is one of the 8 rotations of 0xF0. Determines k from byte[N].
//   One packet is missed after Mode 2 lock; all subsequent packets are correct.
//
// Board A IDLE encoding:  {10{8'hFA}}        (raw, not whitened)
// Board A DATA encoding:  {10{byte ^ 8'h55}} (whitened)
// Board B recovery:       rrot(raw[7:0], k) ^ 8'h55
module rx_word_align (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [79:0] rx_data_raw,
    input  wire        rx_valid_raw,
    output reg  [7:0]  aligned_byte,
    output reg         aligned_valid,
    output reg         aligned
);

localparam [7:0] IDLE_BYTE    = 8'hFA;
localparam [4:0] IDLE_LOCK_THR = 5'd31; // 32 consecutive IDLE matches

// Right-rotate 8-bit value by k positions
function [7:0] rrot;
    input [7:0] d;
    input [2:0] k;
    begin
        case (k)
            3'd0: rrot = d;
            3'd1: rrot = {d[0],   d[7:1]};
            3'd2: rrot = {d[1:0], d[7:2]};
            3'd3: rrot = {d[2:0], d[7:3]};
            3'd4: rrot = {d[3:0], d[7:4]};
            3'd5: rrot = {d[4:0], d[7:5]};
            3'd6: rrot = {d[5:0], d[7:6]};
            3'd7: rrot = {d[6:0], d[7]  };
        endcase
    end
endfunction

// Check if byte is one of the 8 rotations of 0xF0 = 11110000
// Rotations: F0 E1 C3 87 0F 1E 3C 78
function is_f0_rotation;
    input [7:0] b;
    begin
        is_f0_rotation = (b == 8'hF0) | (b == 8'hE1) | (b == 8'hC3) | (b == 8'h87) |
                         (b == 8'h0F) | (b == 8'h1E) | (b == 8'h3C) | (b == 8'h78);
    end
endfunction

// Return which left-rotation of 0xF0 produces byte b (= CDR bit-phase k)
function [2:0] f0_rotation_index;
    input [7:0] b;
    begin
        case (b)
            8'hF0:   f0_rotation_index = 3'd0;
            8'hE1:   f0_rotation_index = 3'd1;
            8'hC3:   f0_rotation_index = 3'd2;
            8'h87:   f0_rotation_index = 3'd3;
            8'h0F:   f0_rotation_index = 3'd4;
            8'h1E:   f0_rotation_index = 3'd5;
            8'h3C:   f0_rotation_index = 3'd6;
            8'h78:   f0_rotation_index = 3'd7;
            default: f0_rotation_index = 3'd0;
        endcase
    end
endfunction

reg [4:0] confidence [0:7]; // per-rotation confidence (Mode 1)
reg [2:0] locked_k;
reg [7:0] prev_raw;         // previous raw byte (Mode 2)
reg       prev_valid;

integer i;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        aligned       <= 1'b0;
        aligned_valid <= 1'b0;
        aligned_byte  <= 8'h00;
        locked_k      <= 3'd0;
        prev_raw      <= 8'h00;
        prev_valid    <= 1'b0;
        for (i = 0; i < 8; i = i + 1)
            confidence[i] <= 5'd0;
    end else begin
        aligned_valid <= 1'b0;

        if (rx_valid_raw) begin
            if (!aligned) begin
                // ── Mode 1: IDLE-based lock ──────────────────────────────
                // Find k where rrot(raw, k) == 0xFA for 32 consecutive cycles
                for (i = 0; i < 8; i = i + 1) begin
                    if (rrot(rx_data_raw[7:0], i[2:0]) == IDLE_BYTE) begin
                        if (confidence[i] == IDLE_LOCK_THR) begin
                            locked_k <= i[2:0];
                            aligned  <= 1'b1;
                        end else
                            confidence[i] <= confidence[i] + 5'd1;
                    end else
                        confidence[i] <= 5'd0;
                end

                // ── Mode 2: SOF-based lock ───────────────────────────────
                // SOF_HI (0xA5) whitened = 0xF0, SOF_LO (0x5A) whitened = 0x0F = ~0xF0
                // On wire: {10{lrot(0xF0,k)}}, {10{lrot(0x0F,k)}} = {10{~lrot(0xF0,k)}}
                // Detect: prev_raw is rotation of 0xF0 AND curr_raw == ~prev_raw
                if (prev_valid &&
                    is_f0_rotation(prev_raw) &&
                    (rx_data_raw[7:0] == ~prev_raw)) begin
                    locked_k <= f0_rotation_index(prev_raw);
                    aligned  <= 1'b1;
                    // Note: SOF_HI byte is lost (was in SEARCHING state).
                    // Parser sees from SOF_LO onwards; misses this packet's SOF.
                    // Next packet's SOF will be detected correctly.
                end

                prev_raw   <= rx_data_raw[7:0];
                prev_valid <= 1'b1;
            end else begin
                // ── LOCKED: de-rotate + de-whiten ───────────────────────
                aligned_byte  <= rrot(rx_data_raw[7:0], locked_k) ^ 8'h55;
                aligned_valid <= 1'b1;
            end
        end else begin
            prev_valid <= 1'b0;
        end
    end
end

endmodule
