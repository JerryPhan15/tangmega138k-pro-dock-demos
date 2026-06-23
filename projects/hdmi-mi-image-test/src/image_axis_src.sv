module image_axis_src #(
    parameter integer SRC_WIDTH  = 160,
    parameter integer SRC_HEIGHT = 120,
    parameter integer OUT_WIDTH  = 640,
    parameter integer OUT_HEIGHT = 480
)(
    input  wire        clk,
    input  wire        resetn,
    input  wire        frame_valid,

    output reg  [14:0] rd_addr_word,
    input  wire [15:0] rd_data_word,

    output reg         out_axis_tvalid,
    input  wire        out_axis_tready,
    output reg  [23:0] out_axis_tdata,
    output reg  [0:0]  out_axis_tuser
);

reg [9:0] out_x;
reg [9:0] out_y;
reg [9:0] next_x;
reg [9:0] next_y;
reg       primed;

function automatic [14:0] src_word_addr;
    input [9:0] x;
    input [9:0] y;
    reg [7:0] sx;
    reg [7:0] sy;
begin
    sx = x[9:2];
    sy = y[9:2];
    src_word_addr = (sy * SRC_WIDTH) + sx;
end
endfunction

function automatic [23:0] rgb565_to_bgr888;
    input [15:0] rgb565;
    reg [4:0] r5;
    reg [5:0] g6;
    reg [4:0] b5;
    reg [7:0] r8;
    reg [7:0] g8;
    reg [7:0] b8;
begin
    r5 = rgb565[15:11];
    g6 = rgb565[10:5];
    b5 = rgb565[4:0];

    r8 = {r5, r5[4:2]};
    g8 = {g6, g6[5:4]};
    b8 = {b5, b5[4:2]};

    rgb565_to_bgr888 = {b8, g8, r8};
end
endfunction

always @(posedge clk or negedge resetn) begin
    if (!resetn) begin
        rd_addr_word    <= 15'd0;
        out_axis_tvalid <= 1'b0;
        out_axis_tdata  <= 24'd0;
        out_axis_tuser  <= 1'b0;
        out_x           <= 10'd0;
        out_y           <= 10'd0;
        primed          <= 1'b0;
    end else if (!primed) begin
        rd_addr_word    <= src_word_addr(10'd0, 10'd0);
        out_axis_tvalid <= 1'b0;
        out_x           <= 10'd0;
        out_y           <= 10'd0;
        primed          <= 1'b1;
    end else if (!out_axis_tvalid || out_axis_tready) begin
        out_axis_tvalid   <= 1'b1;
        out_axis_tdata    <= frame_valid ? rgb565_to_bgr888(rd_data_word) : 24'd0;
        out_axis_tuser[0] <= (out_x == 10'd0) && (out_y == 10'd0);

        if (out_x == (OUT_WIDTH - 1)) begin
            next_x = 10'd0;
            if (out_y == (OUT_HEIGHT - 1))
                next_y = 10'd0;
            else
                next_y = out_y + 10'd1;
        end else begin
            next_x = out_x + 10'd1;
            next_y = out_y;
        end

        out_x        <= next_x;
        out_y        <= next_y;
        rd_addr_word <= src_word_addr(next_x, next_y);
    end
end

endmodule
