module crc16_ccitt_byte (
    input  wire [15:0] crc_in,
    input  wire [7:0]  data_in,
    output wire [15:0] crc_out
);

function automatic [15:0] next_crc16_ccitt;
    input [15:0] crc_seed;
    input [7:0]  data_byte;

    reg [15:0] crc_work;
    integer bit_idx;
begin
    crc_work = crc_seed ^ {data_byte, 8'h00};
    for (bit_idx = 0; bit_idx < 8; bit_idx = bit_idx + 1) begin
        if (crc_work[15])
            crc_work = {crc_work[14:0], 1'b0} ^ 16'h1021;
        else
            crc_work = {crc_work[14:0], 1'b0};
    end
    next_crc16_ccitt = crc_work;
end
endfunction

assign crc_out = next_crc16_ccitt(crc_in, data_in);

endmodule
