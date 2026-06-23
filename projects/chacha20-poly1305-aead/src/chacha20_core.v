`timescale 1ns / 1ps

// ============================================================
// ChaCha20 Core - RFC 8439 Compliant (Siêu tối ưu - Đã tách sub-module)
// ============================================================
module chacha20_core (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         start,
    
    input  wire [255:0] key,      
    input  wire [95:0]  nonce,    
    input  wire [31:0]  counter,  
    
    output reg  [511:0] key_stream,  
    output reg          done,
    
    output wire [2:0]    dbg_state_fsm,
    output wire [511:0]  dbg_state,
    output wire [511:0]  dbg_init_state
);

localparam S_IDLE      = 3'd0;
localparam S_INIT      = 3'd1;
localparam S_ROUND_COL = 3'd2;
localparam S_ROUND_DIA = 3'd3;
localparam S_DONE      = 3'd4;

reg [2:0] state_fsm;
reg [3:0] round_count;
integer i;

reg [31:0] state [0:15];

assign dbg_state_fsm = state_fsm;

// ============================================================
// Đảo Byte cho Key và Nonce bằng mạch tổ hợp
// ============================================================
wire [31:0] key_le [0:7];
wire [31:0] nonce_le [0:2];

generate
    genvar k;
    for (k = 0; k < 8; k = k + 1) begin : gen_key_swap
        be_to_le_32 inst_key_swap (.be_in(key[(7-k)*32 +: 32]), .le_out(key_le[k]));
    end
    for (k = 0; k < 3; k = k + 1) begin : gen_nonce_swap
        be_to_le_32 inst_nonce_swap (.be_in(nonce[(2-k)*32 +: 32]), .le_out(nonce_le[k]));
    end
endgenerate

// ============================================================
// Tín hiệu Debug
// ============================================================
generate
    genvar j;
    for (j = 0; j < 16; j = j + 1) begin : gen_dbg_state
        assign dbg_state[(j+1)*32-1 : j*32] = state[j];
    end
endgenerate

// Thay vì lưu init_state tốn 512 thanh ghi, ta cấp thẳng từ Input ra Debug!
assign dbg_init_state = {
    32'h61707865, 32'h3320646e, 32'h79622d32, 32'h6b206574,
    key_le[0], key_le[1], key_le[2], key_le[3],
    key_le[4], key_le[5], key_le[6], key_le[7],
    counter,
    nonce_le[0], nonce_le[1], nonce_le[2]
};

// ============================================================
// Kết nối Quarter Round
// ============================================================
wire [31:0] qr_a_out [0:3], qr_b_out [0:3], qr_c_out [0:3], qr_d_out [0:3];
reg  [31:0] qr_a_in [0:3],  qr_b_in [0:3],  qr_c_in [0:3],  qr_d_in [0:3];

chacha20_qr qr_inst0 (.a_in(qr_a_in[0]), .b_in(qr_b_in[0]), .c_in(qr_c_in[0]), .d_in(qr_d_in[0]), .a_out(qr_a_out[0]), .b_out(qr_b_out[0]), .c_out(qr_c_out[0]), .d_out(qr_d_out[0]));
chacha20_qr qr_inst1 (.a_in(qr_a_in[1]), .b_in(qr_b_in[1]), .c_in(qr_c_in[1]), .d_in(qr_d_in[1]), .a_out(qr_a_out[1]), .b_out(qr_b_out[1]), .c_out(qr_c_out[1]), .d_out(qr_d_out[1]));
chacha20_qr qr_inst2 (.a_in(qr_a_in[2]), .b_in(qr_b_in[2]), .c_in(qr_c_in[2]), .d_in(qr_d_in[2]), .a_out(qr_a_out[2]), .b_out(qr_b_out[2]), .c_out(qr_c_out[2]), .d_out(qr_d_out[2]));
chacha20_qr qr_inst3 (.a_in(qr_a_in[3]), .b_in(qr_b_in[3]), .c_in(qr_c_in[3]), .d_in(qr_d_in[3]), .a_out(qr_a_out[3]), .b_out(qr_b_out[3]), .c_out(qr_c_out[3]), .d_out(qr_d_out[3]));

wire round_is_col = (state_fsm == S_ROUND_COL);
always @(*) begin
    if (round_is_col) begin
        qr_a_in[0] = state[0]; qr_b_in[0] = state[4]; qr_c_in[0] = state[8];  qr_d_in[0] = state[12];
        qr_a_in[1] = state[1]; qr_b_in[1] = state[5]; qr_c_in[1] = state[9];  qr_d_in[1] = state[13];
        qr_a_in[2] = state[2]; qr_b_in[2] = state[6]; qr_c_in[2] = state[10]; qr_d_in[2] = state[14];
        qr_a_in[3] = state[3]; qr_b_in[3] = state[7]; qr_c_in[3] = state[11]; qr_d_in[3] = state[15];
    end else begin
        qr_a_in[0] = state[0]; qr_b_in[0] = state[5]; qr_c_in[0] = state[10]; qr_d_in[0] = state[15];
        qr_a_in[1] = state[1]; qr_b_in[1] = state[6]; qr_c_in[1] = state[11]; qr_d_in[1] = state[12];
        qr_a_in[2] = state[2]; qr_b_in[2] = state[7]; qr_c_in[2] = state[8];  qr_d_in[2] = state[13];
        qr_a_in[3] = state[3]; qr_b_in[3] = state[4]; qr_c_in[3] = state[9];  qr_d_in[3] = state[14];
    end
end

// ============================================================
// MAIN FSM
// ============================================================
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        state_fsm   <= S_IDLE;
        done        <= 1'b0;
        key_stream  <= 512'b0;
        round_count <= 4'd0;
        for (i = 0; i < 16; i = i + 1) begin
            state[i] <= 32'b0;
        end
    end else begin
        case (state_fsm)
            S_IDLE: begin
                done <= 1'b0;
                if (start) begin
                    state_fsm   <= S_INIT;
                    round_count <= 4'd0;
                end
            end

            S_INIT: begin
                // Chỉ gán State
                state[0] <= 32'h61707865; state[1] <= 32'h3320646e; state[2] <= 32'h79622d32; state[3] <= 32'h6b206574;
                state[4] <= key_le[0];    state[5] <= key_le[1];    state[6] <= key_le[2];    state[7] <= key_le[3];
                state[8] <= key_le[4];    state[9] <= key_le[5];    state[10]<= key_le[6];    state[11]<= key_le[7];
                state[12]<= counter;
                state[13]<= nonce_le[0];  state[14]<= nonce_le[1];  state[15]<= nonce_le[2];

                state_fsm <= S_ROUND_COL;
            end

            S_ROUND_COL: begin
                state[0]  <= qr_a_out[0]; state[4]  <= qr_b_out[0]; state[8]  <= qr_c_out[0]; state[12] <= qr_d_out[0];
                state[1]  <= qr_a_out[1]; state[5]  <= qr_b_out[1]; state[9]  <= qr_c_out[1]; state[13] <= qr_d_out[1];
                state[2]  <= qr_a_out[2]; state[6]  <= qr_b_out[2]; state[10] <= qr_c_out[2]; state[14] <= qr_d_out[2];
                state[3]  <= qr_a_out[3]; state[7]  <= qr_b_out[3]; state[11] <= qr_c_out[3]; state[15] <= qr_d_out[3];
                state_fsm <= S_ROUND_DIA;
            end

            S_ROUND_DIA: begin
                state[0]  <= qr_a_out[0]; state[5]  <= qr_b_out[0]; state[10] <= qr_c_out[0]; state[15] <= qr_d_out[0];
                state[1]  <= qr_a_out[1]; state[6]  <= qr_b_out[1]; state[11] <= qr_c_out[1]; state[12] <= qr_d_out[1];
                state[2]  <= qr_a_out[2]; state[7]  <= qr_b_out[2]; state[8]  <= qr_c_out[2]; state[13] <= qr_d_out[2];
                state[3]  <= qr_a_out[3]; state[4]  <= qr_b_out[3]; state[9]  <= qr_c_out[3]; state[14] <= qr_d_out[3];

                if (round_count == 4'd9) begin
                    state_fsm <= S_DONE;
                    round_count <= 4'd0;
                end else begin
                    round_count <= round_count + 4'd1;
                    state_fsm <= S_ROUND_COL;
                end
            end

            S_DONE: begin
                // CỘNG THẲNG STATE VỚI HẰNG SỐ VÀ INPUT
                key_stream[511:480] <= state[0] + 32'h61707865;
                key_stream[479:448] <= state[1] + 32'h3320646e;
                key_stream[447:416] <= state[2] + 32'h79622d32;
                key_stream[415:384] <= state[3] + 32'h6b206574;
                
                key_stream[383:352] <= state[4] + key_le[0];
                key_stream[351:320] <= state[5] + key_le[1];
                key_stream[319:288] <= state[6] + key_le[2];
                key_stream[287:256] <= state[7] + key_le[3];
                key_stream[255:224] <= state[8] + key_le[4];
                key_stream[223:192] <= state[9] + key_le[5];
                key_stream[191:160] <= state[10] + key_le[6];
                key_stream[159:128] <= state[11] + key_le[7];
                
                key_stream[127:96]  <= state[12] + counter;
                
                key_stream[95:64]   <= state[13] + nonce_le[0];
                key_stream[63:32]   <= state[14] + nonce_le[1];
                key_stream[31:0]    <= state[15] + nonce_le[2];

                done <= 1'b1;
                state_fsm <= S_IDLE;
            end

            default: state_fsm <= S_IDLE;
        endcase
    end
end

endmodule