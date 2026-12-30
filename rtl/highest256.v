module highest256 (
    input wire [255:0] lights,
    output wire found,
    output wire [7:0] index
);

reg [15:0] floor_on;
integer f;
always @(*) begin
    for (f = 0; f < 16; f = f + 1)
        floor_on[f] = |lights[f*16 +: 16];
end

wire [3:0] floor;
wire [3:0] room;

highest16 find_floor (.lights(floor_on), .found(found), .index(floor));

wire [15:0] rooms = lights[floor*16 +: 16];

highest16 find_room (.lights(rooms), .found(), .index(room));

assign index = {floor, room};

endmodule