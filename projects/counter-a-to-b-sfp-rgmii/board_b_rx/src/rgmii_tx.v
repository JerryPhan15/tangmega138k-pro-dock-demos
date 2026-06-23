// rgmii_tx.v — RGMII TX interface for 1Gbps Ethernet
// Nhận byte stream từ eth_udp_tx, xuất RGMII 4-bit DDR.
//
// RGMII 1Gbps:
//   TXC  : 125 MHz clock output (ODDR D0=1/D1=0)
//   TXD  : 4-bit, 2 nibbles/cycle — rising=low nibble, falling=high nibble
//   TXEN : DDR, both edges driven same value
//
// Gowin GW5AST ODDR port list: D0, D1, TX, CLK → Q0, Q1
//   Q0 = DDR output to pin   (rising=D0, falling=D1)
//   TX = tristate enable (0 = enabled, 1 = high-Z)

module rgmii_tx (
    input  wire        clk_125,
    input  wire        rst_n,

    input  wire [7:0]  tx_byte,
    input  wire        tx_valid,
    input  wire        tx_sof,
    input  wire        tx_eof,

    output wire [3:0]  rgmii_txd,
    output wire        rgmii_txen,
    output wire        rgmii_txc
);

reg [3:0] txd_rise;
reg [3:0] txd_fall;
reg       txen_val;

always @(posedge clk_125 or negedge rst_n) begin
    if (!rst_n) begin
        txd_rise <= 4'h0;
        txd_fall <= 4'h0;
        txen_val <= 1'b0;
    end else begin
        if (tx_valid) begin
            txd_rise <= tx_byte[3:0];
            txd_fall <= tx_byte[7:4];
            txen_val <= 1'b1;
        end else begin
            txd_rise <= 4'h0;
            txd_fall <= 4'h0;
            txen_val <= 1'b0;
        end
    end
end

// ── Gowin GW5AST ODDR: TXD[3:0] ─────────────────────────────────────────
// Q0 = DDR output, TX=0 (always enabled)
genvar i;
generate
    for (i = 0; i < 4; i = i + 1) begin : gen_oddr_txd
        ODDR u_oddr_txd (
            .D0  (txd_rise[i]),
            .D1  (txd_fall[i]),
            .TX  (1'b0),
            .CLK (clk_125),
            .Q0  (rgmii_txd[i])
        );
    end
endgenerate

// ── TXEN (DDR, both edges = same value) ──────────────────────────────────
ODDR u_oddr_txen (
    .D0  (txen_val),
    .D1  (txen_val),
    .TX  (1'b0),
    .CLK (clk_125),
    .Q0  (rgmii_txen)
);

// ── TXC: 125 MHz clock output (D0=1 rising, D1=0 falling) ────────────────
ODDR u_oddr_txc (
    .D0  (1'b1),
    .D1  (1'b0),
    .TX  (1'b0),
    .CLK (clk_125),
    .Q0  (rgmii_txc)
);

endmodule
