module rx_stream_fifo #(
    parameter WIDTH = 32,
    parameter ADDR_WIDTH = 11
)(
    input                   clk,
    input                   rst_n,
    input                   wr_en,
    input      [WIDTH-1:0]  wr_data,
    input                   rd_en,
    output     [WIDTH-1:0]  rd_data,
    output                  empty,
    output                  full,
    output     [ADDR_WIDTH:0] level
);

    assign level = {ADDR_WIDTH+1{1'b0}};

    wire almost_empty_unused;
    wire almost_full_unused;

    jpeg_rx_fifo_ip u_jpeg_rx_fifo_ip (
        .Data         (wr_data),
        .WrClk        (clk),
        .RdClk        (clk),
        .WrEn         (wr_en & rst_n),
        .RdEn         (rd_en & rst_n),
        .Almost_Empty (almost_empty_unused),
        .Almost_Full  (almost_full_unused),
        .Q            (rd_data),
        .Empty        (empty),
        .Full         (full)
    );

endmodule
