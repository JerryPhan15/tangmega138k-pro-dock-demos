module reset_sync (
    input  wire clk,
    input  wire ext_reset,
    output reg  resetn
);

reg [3:0] cnt;

always @(posedge clk or negedge ext_reset) begin
    if (!ext_reset) begin
        cnt    <= 4'd0;
        resetn <= 1'b0;
    end else begin
        if (cnt == 4'hF) begin
            resetn <= 1'b1;
        end else begin
            cnt <= cnt + 1'b1;
        end
    end
end

endmodule
