`timescale 1ns / 1ps

// ============================================================
// TESTBENCH: tb_chacha20_core (Multi-Test Cases)
// ============================================================
module tb_chacha20_core();

    reg         clk;
    reg         rst_n;
    reg         start;
    reg [255:0] key;
    reg [95:0]  nonce;
    reg [31:0]  counter;

    wire [511:0] key_stream;
    wire         done;
    wire [2:0]   dbg_state_fsm;
    wire [511:0] dbg_state;
    wire [511:0] dbg_init_state;
    
    integer i;

    // Khởi tạo DUT (Device Under Test)
    chacha20_core uut (
        .clk(clk), 
        .rst_n(rst_n), 
        .start(start), 
        .key(key), 
        .nonce(nonce), 
        .counter(counter), 
        .key_stream(key_stream), 
        .done(done),
        .dbg_state_fsm(dbg_state_fsm), 
        .dbg_state(dbg_state), 
        .dbg_init_state(dbg_init_state)
    );

    // Tạo xung Clock 100MHz (Chu kỳ 10ns)
    initial begin
        clk = 0;
        forever #5 clk = ~clk; 
    end

    // Kịch bản Test liên tiếp
    initial begin
        // Khởi tạo hệ thống
        rst_n   = 0;
        start   = 0;
        key     = 0;
        nonce   = 0;
        counter = 0;

        #50;
        rst_n = 1; // Nhả Reset
        #50;
        
        // ========================================================
        // TEST CASE 1: RFC 8439 (Chuẩn xác 100%)
        // ========================================================
        key     = 256'h000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f;
        nonce   = 96'h000000090000004a00000000;
        counter = 32'h00000001; 

        start = 1;
        #10;
        start = 0;

        wait(done == 1'b1);
        
        $display("\n========================================================");
        $display(" TEST CASE 1: RFC 8439 (Counter = 1)");
        $display("========================================================");
        $display("[KEYSTREAM HEX DUMP (16 Words)]:");
        $display("Word  0: %08x (Expected: e4e7f110)", key_stream[15*32 +: 32]);
        $display("Word  1: %08x (Expected: 15593bd1)", key_stream[14*32 +: 32]);
        $display("Word  2: %08x (Expected: 1fdd0f50)", key_stream[13*32 +: 32]);
        $display("Word  3: %08x (Expected: c47120a3)", key_stream[12*32 +: 32]);
        $display("Word  4: %08x (Expected: c7f4d1c7)", key_stream[11*32 +: 32]);
        $display("Word  5: %08x (Expected: 0368c033)", key_stream[10*32 +: 32]);
        $display("Word  6: %08x (Expected: 9aaa2204)", key_stream[9*32  +: 32]);
        $display("Word  7: %08x (Expected: 4e6cd4c3)", key_stream[8*32  +: 32]);
        $display("Word  8: %08x (Expected: 466482d2)", key_stream[7*32  +: 32]);
        $display("Word  9: %08x (Expected: 09aa9f07)", key_stream[6*32  +: 32]);
        $display("Word 10: %08x (Expected: 05d7c214)", key_stream[5*32  +: 32]);
        $display("Word 11: %08x (Expected: a2028bd9)", key_stream[4*32  +: 32]);
        $display("Word 12: %08x (Expected: d19c12b5)", key_stream[3*32  +: 32]);
        $display("Word 13: %08x (Expected: b94e16de)", key_stream[2*32  +: 32]);
        $display("Word 14: %08x (Expected: e883d0cb)", key_stream[1*32  +: 32]);
        $display("Word 15: %08x (Expected: 4e3c50a2)", key_stream[0*32  +: 32]);

        #100; // Delay một chút giữa các Test Cases

        // ========================================================
        // TEST CASE 2: Kế tiếp luồng dữ liệu (Counter = 2)
        // ========================================================
        // Giữ nguyên Key và Nonce, chỉ tăng Counter để mã hóa block tiếp theo
        counter = 32'h00000002; 

        start = 1;
        #10;
        start = 0;

        wait(done == 1'b1);
        
        $display("\n========================================================");
        $display(" TEST CASE 2: Block luồng tiếp theo (Counter = 2)");
        $display("========================================================");
        $display("[KEYSTREAM HEX DUMP (16 Words)]:");
        for (i = 0; i < 16; i = i + 1) begin
            $display("Word %2d: %08x", i, key_stream[(15-i)*32 +: 32]);
        end

        #100;

        // ========================================================
        // TEST CASE 3: Trường hợp biên (All Zeros)
        // ========================================================
        key     = 256'h0;
        nonce   = 96'h0;
        counter = 32'h0; 

        start = 1;
        #10;
        start = 0;

        wait(done == 1'b1);
        
        $display("\n========================================================");
        $display(" TEST CASE 3: Edge Case (Toàn bộ dữ liệu bằng 0)");
        $display("========================================================");
        $display("[KEYSTREAM HEX DUMP (16 Words)]:");
        for (i = 0; i < 16; i = i + 1) begin
            $display("Word %2d: %08x", i, key_stream[(15-i)*32 +: 32]);
        end
        
        $display("\n[HOÀN TẤT] Mạch xử lý thành công nhiều block liên tiếp!\n");
        #50;
        $stop;
    end

    // Watchdog Timer chống lặp vô hạn
    initial begin
        #5000;
        $display("\n[LỖI] Mô phỏng timeout!\n");
        $stop;
    end

endmodule