module price_to_level (
    input wire [31:0] price,
    output wire [7:0] level,
    output wire in_range
);

wire [31:0] offset = price - 90000;                  // how far above $9.00
wire [31:0] scaled = offset * 32'd5243;
assign level = scaled[26:19];                // the shift by 19, keeping 8 bits
assign in_range = (price >= 90000) && (price < 115600);                     // does this price have a light?
endmodule