module highest16 (
    input wire [15:0] lights,
    output reg found,
    output reg [3:0] index
);

integer i;

always @(*) begin
    found = 0;
    index = 0;
    for (i = 0; i < 16; i = i + 1) begin
        if (lights[i]) begin
            found = 1;
            index = i;
        end
    end
end
endmodule