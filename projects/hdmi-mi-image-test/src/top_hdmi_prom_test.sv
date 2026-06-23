module top (
    output wire        sfp_tx_disable_ln0,
    output wire        sfp_tx_disable_ln1,
    output wire        led_lck1,
    output wire        led_lck0,
    output wire        led_ln1,
    output wire        led_ln0,
    input  wire        sys_clk,
    input  wire        sw1,

    output wire        tmds_clk_n_0,
    output wire        tmds_clk_p_0,
    output wire [2:0]  tmds_d_n_0,
    output wire [2:0]  tmds_d_p_0
);

localparam integer FRAME_WIDTH  = 160;
localparam integer FRAME_HEIGHT = 120;
localparam integer FRAME_BYTES  = FRAME_WIDTH * FRAME_HEIGHT * 2; // RGB565

wire clk_aux;
wire clk_5x_pixel;
wire clk_pixel;
wire pll_lock;
wire hdmi_resetn;

(* keep = "true" *) reg [15:0] rom_addr;
(* keep = "true" *) wire [7:0] rom_data;

(* keep = "true" *) reg        fb_wr_en;
(* keep = "true" *) reg [15:0] fb_wr_addr;
(* keep = "true" *) reg [7:0]  fb_wr_data;

wire [14:0] fb_rd_addr_word;
wire [15:0] fb_rd_data_word;

wire axis_tvalid;
wire axis_tready;
wire [23:0] axis_tdata;
wire [0:0]  axis_tuser;

(* keep = "true" *) reg [16:0] dbg_issue_count;
(* keep = "true" *) reg [16:0] dbg_write_count;
(* keep = "true" *) reg [15:0] dbg_rom_addr_d;
(* keep = "true" *) reg        dbg_rom_valid_d;
(* keep = "true" *) reg        dbg_load_done;
(* keep = "true" *) wire       dbg_hdmi_resetn = hdmi_resetn;
(* keep = "true" *) wire       dbg_pll_lock = pll_lock;

reg [25:0] sys_hb_cnt = 26'd0;
reg [25:0] pix_hb_cnt = 26'd0;

assign sfp_tx_disable_ln0 = 1'b1;
assign sfp_tx_disable_ln1 = 1'b1;

assign led_ln0  = sys_hb_cnt[25];
assign led_ln1  = pix_hb_cnt[24];
assign led_lck0 = ~pll_lock;
assign led_lck1 = ~dbg_load_done;

Gowin_PLL u_gowin_pll (
    .clkin    (sys_clk),
    .init_clk (sys_clk),
    .clkout0  (clk_aux),
    .clkout1  (clk_5x_pixel),
    .lock     (pll_lock)
);

gowin_clkdiv u_gowin_clkdiv (
    .clkout (clk_pixel),
    .hclkin (clk_5x_pixel),
    .resetn (pll_lock)
);

reset_sync u_reset_sync (
    .clk       (clk_pixel),
    .ext_reset (sw1 & pll_lock),
    .resetn    (hdmi_resetn)
);

jpeg_rom u_jpeg_rom (
    .dout  (rom_data),
    .clk   (clk_pixel),
    .oce   (1'b1),
    .ce    (1'b1),
    .reset (1'b0),
    .ad    (rom_addr)
);

framebuffer_rgb565_dp #(
    .ADDR_WORD_WIDTH(15)
) u_framebuffer_rgb565_dp (
    .wr_clk       (clk_pixel),
    .wr_en        (fb_wr_en),
    .wr_addr_byte (fb_wr_addr),
    .wr_data_byte (fb_wr_data),
    .rd_clk       (clk_pixel),
    .rd_addr_word (fb_rd_addr_word),
    .rd_data_word (fb_rd_data_word)
);

image_axis_src #(
    .SRC_WIDTH (FRAME_WIDTH),
    .SRC_HEIGHT(FRAME_HEIGHT),
    .OUT_WIDTH (640),
    .OUT_HEIGHT(480)
) u_image_axis_src (
    .clk            (clk_pixel),
    .resetn         (hdmi_resetn),
    .frame_valid    (dbg_load_done),
    .rd_addr_word   (fb_rd_addr_word),
    .rd_data_word   (fb_rd_data_word),
    .out_axis_tvalid(axis_tvalid),
    .out_axis_tready(axis_tready),
    .out_axis_tdata (axis_tdata),
    .out_axis_tuser (axis_tuser)
);

svo_hdmi_image u_svo_hdmi_image (
    .clk           (clk_pixel),
    .resetn        (hdmi_resetn),
    .clk_pixel     (clk_pixel),
    .clk_5x_pixel  (clk_5x_pixel),
    .locked        (pll_lock),
    .in_axis_tvalid(axis_tvalid),
    .in_axis_tready(axis_tready),
    .in_axis_tdata (axis_tdata),
    .in_axis_tuser (axis_tuser),
    .tmds_clk_n    (tmds_clk_n_0),
    .tmds_clk_p    (tmds_clk_p_0),
    .tmds_d_n      (tmds_d_n_0),
    .tmds_d_p      (tmds_d_p_0)
);

always @(posedge sys_clk or negedge sw1) begin
    if (!sw1)
        sys_hb_cnt <= 26'd0;
    else
        sys_hb_cnt <= sys_hb_cnt + 26'd1;
end

always @(posedge clk_pixel) begin
    if (!hdmi_resetn)
        pix_hb_cnt <= 26'd0;
    else
        pix_hb_cnt <= pix_hb_cnt + 26'd1;
end

always @(posedge clk_pixel) begin
    if (!hdmi_resetn) begin
        rom_addr         <= 16'd0;
        fb_wr_en         <= 1'b0;
        fb_wr_addr       <= 16'd0;
        fb_wr_data       <= 8'd0;
        dbg_issue_count  <= 17'd0;
        dbg_write_count  <= 17'd0;
        dbg_rom_addr_d   <= 16'd0;
        dbg_rom_valid_d  <= 1'b0;
        dbg_load_done    <= 1'b0;
    end else begin
        fb_wr_en <= 1'b0;

        if (!dbg_load_done) begin
            if (dbg_rom_valid_d) begin
                fb_wr_en   <= 1'b1;
                fb_wr_addr <= dbg_rom_addr_d;
                fb_wr_data <= rom_data;

                if (dbg_write_count == (FRAME_BYTES - 1))
                    dbg_load_done <= 1'b1;
                else
                    dbg_write_count <= dbg_write_count + 17'd1;
            end

            if (dbg_issue_count < FRAME_BYTES) begin
                rom_addr        <= dbg_issue_count[15:0];
                dbg_rom_addr_d  <= dbg_issue_count[15:0];
                dbg_rom_valid_d <= 1'b1;
                dbg_issue_count <= dbg_issue_count + 17'd1;
            end else begin
                dbg_rom_valid_d <= 1'b0;
            end
        end
    end
end

wire unused_clk_aux = clk_aux;

endmodule
