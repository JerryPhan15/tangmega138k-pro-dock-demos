module jpeg_frame_ram #(
    parameter ADDR_WIDTH = 16
)(
    input                       wr_clk,
    input                       wr_en,
    input      [ADDR_WIDTH-1:0] wr_addr,
    input      [7:0]            wr_data,

    input                       rd_clk,
    input      [ADDR_WIDTH-1:0] rd_addr,
    output     [7:0]            rd_data
);

    wire [7:0] unused_douta;

    jpeg_frame_ram_ip u_jpeg_frame_ram_ip (
        .dina   (wr_data),
        .dinb   (8'd0),
        .douta  (unused_douta),
        .doutb  (rd_data),
        .ada    (wr_addr),
        .adb    (rd_addr),
        .clka   (wr_clk),
        .clkb   (rd_clk),
        .ocea   (1'b1),
        .oceb   (1'b1),
        .cea    (1'b1),
        .ceb    (1'b1),
        .reseta (1'b0),
        .resetb (1'b0),
        .wrea   (wr_en),
        .wreb   (1'b0)
    );

endmodule
