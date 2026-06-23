// ============================================================
// MODULE: Poly1305 MAC Core FSM
// ============================================================
module poly1305_core (
    input  wire         clk,
    input  wire         rst_n,
    
    // Interface khởi tạo
    input  wire         init_start,
    input  wire [255:0] poly_key,  // Khóa 32-byte từ ChaCha20
    
    // Interface nhận Data (Streaming)
    input  wire         data_valid,
    input  wire [127:0] data_in,   // Block 16 byte
    input  wire         is_last_block, // Cờ báo hiệu block cuối cùng (Block chứa Length)
    
    // Output
    output reg          ready,     // Báo hiệu sẵn sàng nhận Data
    output reg          done,      // Báo hiệu đã tính xong MAC
    output reg  [127:0] mac_tag    // Tem niêm phong 16 byte
);

    // Trạng thái FSM
    localparam IDLE    = 2'd0;
    localparam RUNNING = 2'd1;
    localparam FINISH  = 2'd2;
    
    reg [1:0] state;

    // Thanh ghi nội bộ
    reg [129:0] acc;  // Accumulator (A)
    reg [129:0] r;    // Phần R của khóa
    reg [127:0] s;    // Phần S của khóa

    // Kết nối mạch Toán học
    wire [129:0] math_m;
    wire [129:0] math_out;
    
    // Đệm thêm bit 1 vào byte thứ 17 của Message block
    assign math_m = {2'b01, data_in}; 

    poly1305_math u_math (
        .a(acc),
        .m(math_m),
        .r(r),
        .out(math_out)
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            acc   <= 0;
            r     <= 0;
            s     <= 0;
            ready <= 0;
            done  <= 0;
            mac_tag <= 0;
        end else begin
            case (state)
                IDLE: begin
                    done <= 0;
                    if (init_start) begin
                        // Tách khóa 32-byte thành r và s (Little Endian chuẩn)
                        // Kẹp khóa (Clamping) R theo chuẩn RFC 8439
                        // Mask: 0x0ffffffc0ffffffc0ffffffc0fffffff
                        r <= {2'b00, poly_key[127:0]} & 130'h000ffffffc0ffffffc0ffffffc0fffffff;
                        s <= poly_key[255:128];
                        acc <= 0;
                        ready <= 1'b1;
                        state <= RUNNING;
                    end
                end

                RUNNING: begin
                    if (data_valid) begin
                        // Nạp giá trị mới từ mạch tổ hợp Toán học vào Accumulator
                        acc <= math_out;
                        
                        if (is_last_block) begin
                            ready <= 1'b0;
                            state <= FINISH;
                        end
                    end
                end

                FINISH: begin
                    // Bước cuối cùng: Tag = (A + S) mod 2^128
                    // Chỉ lấy 128 bit thấp
                    mac_tag <= acc[127:0] + s;
                    done    <= 1'b1;
                    state   <= IDLE;
                end
            endcase
        end
    end
endmodule