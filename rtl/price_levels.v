module price_levels (
    input wire clk, rst,
    input wire upd_valid, upd_add,
    input wire [7:0] upd_level,
    input wire [31:0] upd_shares,
    output reg [255:0] lights
);

reg [31:0] total [0:255];

wire [31:0] old_total = lights[upd_level] ? total[upd_level] : 0;

wire [31:0] new_total = upd_add ? old_total + upd_shares : old_total - upd_shares;

always @(posedge clk) begin
    if (rst) lights <= 0;
    else begin
        if (upd_valid) begin
            total[upd_level] <= new_total;
            lights[upd_level] <= (new_total != 0);
        end
    end
end
endmodule