module rgmii_rx_to_gmii (
    input        RGMII_RXCLK,
    input  [3:0] RGMII_RXD,
    input        RGMII_RXDV,
    output reg [7:0] gmii_rxd,
    output reg       gmii_rx_dv,
    output reg       gmii_rx_er
);

wire [3:0] rxd_rise;
wire [3:0] rxd_fall;
wire       ctl_rise;
wire       ctl_fall;

reg [3:0] rxd_rise_d = 4'd0;
reg       ctl_rise_d = 1'b0;
reg       align_valid = 1'b0;
reg       align_same_cycle = 1'b0;

wire [7:0] byte_same_cycle = {rxd_fall, rxd_rise};
wire [7:0] byte_prev_rise  = {rxd_fall, rxd_rise_d};
wire       dv_same_cycle   = ctl_rise;
wire       dv_prev_rise    = ctl_rise_d;
wire       er_same_cycle   = ctl_rise ^ ctl_fall;
wire       er_prev_rise    = ctl_rise_d ^ ctl_fall;

genvar i;
generate
    for (i = 0; i < 4; i = i + 1) begin : gen_rx_iddr
        IDDR u_iddr_d (
            .Q0  (rxd_rise[i]),
            .Q1  (rxd_fall[i]),
            .D   (RGMII_RXD[i]),
            .CLK (RGMII_RXCLK)
        );
    end
endgenerate

IDDR u_iddr_ctl (
    .Q0  (ctl_rise),
    .Q1  (ctl_fall),
    .D   (RGMII_RXDV),
    .CLK (RGMII_RXCLK)
);

always @(posedge RGMII_RXCLK) begin
    rxd_rise_d <= rxd_rise;
    ctl_rise_d <= ctl_rise;

    if (!dv_same_cycle && !dv_prev_rise) begin
        align_valid      <= 1'b0;
        align_same_cycle <= 1'b0;
        gmii_rxd         <= 8'd0;
        gmii_rx_dv       <= 1'b0;
        gmii_rx_er       <= 1'b0;
    end else if (!align_valid) begin
        if (dv_same_cycle && (byte_same_cycle == 8'hD5)) begin
            align_valid      <= 1'b1;
            align_same_cycle <= 1'b1;
            gmii_rxd         <= byte_same_cycle;
            gmii_rx_dv       <= 1'b1;
            gmii_rx_er       <= er_same_cycle;
        end else if (dv_prev_rise && (byte_prev_rise == 8'hD5)) begin
            align_valid      <= 1'b1;
            align_same_cycle <= 1'b0;
            gmii_rxd         <= byte_prev_rise;
            gmii_rx_dv       <= 1'b1;
            gmii_rx_er       <= er_prev_rise;
        end else begin
            gmii_rxd   <= 8'd0;
            gmii_rx_dv <= 1'b0;
            gmii_rx_er <= 1'b0;
        end
    end else if (align_same_cycle) begin
        gmii_rxd   <= byte_same_cycle;
        gmii_rx_dv <= dv_same_cycle;
        gmii_rx_er <= er_same_cycle;
    end else begin
        gmii_rxd   <= byte_prev_rise;
        gmii_rx_dv <= dv_prev_rise;
        gmii_rx_er <= er_prev_rise;
    end
end

endmodule
