module top(
  input clk,
  input resetn,

  output       tmds_clk_n_0,
  output       tmds_clk_p_0,
  output [2:0] tmds_d_n_0,
  output [2:0] tmds_d_p_0,

  output       tmds_clk_n_1,
  output       tmds_clk_p_1,
  output [2:0] tmds_d_n_1,
  output [2:0] tmds_d_p_1,
  output       led_j14
);

// Khai báo dây nối
wire clk_p5;   // Clock 5x pixel (TMDS serializer clock)
wire clk_p;    // Pixel clock
wire pll_lock; // Tín hiệu Lock của PLL
wire sys_resetn; // Reset hệ thống đã đồng bộ
wire clk_aux;  // Clock phụ từ PLL (không dùng trong thiết kế này)
reg  [27:0] hb_counter;

// 1. PLL
// - clkout1: clock nhanh (5x pixel) -> đưa vào CLKDIV để chia 5
// - init_clk: phải được nối, nếu không PLL_INIT sẽ bị sweep và lock sai
Gowin_PLL Gowin_PLL_inst(
    .clkin(clk),
    .init_clk(clk),
    .clkout0(clk_aux),
    .clkout1(clk_p5),
    .lock(pll_lock)
);

// 2. CLKDIV: Chia 5 để tạo pixel clock từ clock 5x
// (Cấu hình IP Core CLKDIV là "Divide by 5")
gowin_clkdiv gowin_clkdiv_inst(
    .clkout(clk_p),    // SỬA: Tên chân đúng là clkout
    .hclkin(clk_p5),   // SỬA: Tên chân đúng là hclkin
    .resetn(pll_lock)  // SỬA: Tên chân đúng là resetn
);

// 3. Reset Sync: Đồng bộ tín hiệu Reset
Reset_Sync u_Reset_Sync (
  .clk(clk_p),
  .ext_reset(resetn & pll_lock),
  .resetn(sys_resetn)
);
 
// 4. HDMI Instance 0
svo_hdmi svo_hdmi_inst_0 (
    .clk(clk_p),
    .resetn(sys_resetn),
    .clk_pixel(clk_p),
    .clk_5x_pixel(clk_p5),
    .locked(pll_lock),
    .tmds_clk_n(tmds_clk_n_0),
    .tmds_clk_p(tmds_clk_p_0),
    .tmds_d_n(tmds_d_n_0),
    .tmds_d_p(tmds_d_p_0)
);
 
// 5. HDMI Instance 1
svo_hdmi svo_hdmi_inst_1 (
    .clk(clk_p),
    .resetn(sys_resetn),
    .clk_pixel(clk_p),
    .clk_5x_pixel(clk_p5),
    .locked(pll_lock),
    .tmds_clk_n(tmds_clk_n_1),
    .tmds_clk_p(tmds_clk_p_1),
    .tmds_d_n(tmds_d_n_1),
    .tmds_d_p(tmds_d_p_1)
);

// LED debug chan J14
// - Nhan reset (resetn=0): LED sang lien tuc
// - PLL chua lock: LED nhay nhanh
// - PLL lock: LED nhay cham
always @(posedge clk or negedge resetn) begin
    if (!resetn)
        hb_counter <= 28'd0;
    else
        hb_counter <= hb_counter + 1'b1;
end

assign led_j14 = !resetn ? 1'b1 : (pll_lock ? hb_counter[26] : hb_counter[23]);

endmodule

// Module Reset Sync (Code chuẩn)
module Reset_Sync (
 input clk,
 input ext_reset,
 output reg resetn
);
 reg [3:0] cnt; 
 always @(posedge clk or negedge ext_reset) begin
     if (!ext_reset) begin
         cnt <= 4'd0;
         resetn <= 1'b0;
     end else begin
         if (cnt == 4'hF) 
             resetn <= 1'b1;
         else 
             cnt <= cnt + 1'b1;
     end
 end
endmodule
