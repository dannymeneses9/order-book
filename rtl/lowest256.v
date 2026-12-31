module lowest256 (
    input wire [255:0] lights,
    output wire found,
    output wire [7:0] index
);

integer i;
reg [255:0] mirrored;

always @(*) begin
    for (i = 0; i < 256; i = i + 1) begin
        mirrored[i] = lights[255-i];
    end
end

wire [7:0] mirrored_index;
highest256 inst1 (.lights(mirrored), .found(found), .index(mirrored_index));

assign index = 255 - mirrored_index;
endmodule