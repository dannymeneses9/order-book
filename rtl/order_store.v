module order_store (
    input wire clk, rst,
    input wire [7:0] msg_type, side,
    input wire [63:0] order_ref,
    input wire [31:0] shares, price,
    input wire fields_valid,
    output reg ready
);

localparam CLEAR = 2'b00, IDLE = 2'b01, WAIT = 2'b10, UPDATE = 2'b11;
reg [1:0] state; 

reg we;
reg [7:0] addr;
reg [65:0] din;
wire [65:0] dout;
order_ram ram (.clk(clk), .we(we), .addr(addr), .din(din), .dout(dout));

wire old_valid = dout[65];
wire old_buy = dout[64];
wire [31:0] old_shares = dout[63:32];
wire [31:0] old_price = dout[31:0];

always @(posedge clk) begin
    if (rst) begin
        we <= 1; addr <= 0; din <= 0; ready <= 0; state <= CLEAR;
    end else begin
        we <= 0;
        case (state)
        CLEAR: begin
            if (addr == 8'd255) begin
                ready <= 1;
                state <= IDLE;
            end else begin
                we <= 1;
                addr <= addr + 1;
            end
        end
        IDLE: begin
            if (fields_valid && msg_type == "A") begin
                addr <= order_ref [7:0];
                din <= {1'b1, side == "B", shares, price};
                we <= 1;
            end else if (fields_valid) begin   // E, X or D
                addr <= order_ref[7:0];        // ask for the drawer
                state <= WAIT;
            end
        end
        WAIT: state <= UPDATE;             // the drawer's contents are arriving
        UPDATE: begin
            state <= IDLE;
            if (old_valid) begin
                we <= 1;
                if (msg_type == "D" || shares >= old_shares) din <= 0;
                else din <= {1'b1, old_buy, old_shares - shares, old_price};
            end
        end
        endcase
    end
end
endmodule