module order_book (
    input wire clk, rst,
    input wire [7:0] msg_type, side,
    input wire [63:0] order_ref,
    input wire [31:0] shares, price,
    input wire fields_valid,
    output wire ready, bid_found,
    output wire [7:0] bid_level,
    output wire ask_found,
    output wire [7:0] ask_level
);

wire in_range;
wire [7:0] level;
wire [255:0] lights_buy, lights_sell;
wire [31:0] upd_price, upd_shares;
wire upd_valid, upd_add, upd_buy;

wire buy_valid = upd_valid && in_range && upd_buy;
wire sell_valid = upd_valid && in_range && !upd_buy;

order_store store (.clk(clk), .rst(rst), .msg_type(msg_type), .side(side), .order_ref(order_ref), 
                   .shares(shares), .price(price), .fields_valid(fields_valid), .ready(ready), 
                   .upd_valid(upd_valid), .upd_add(upd_add), .upd_buy(upd_buy), .upd_shares(upd_shares), .upd_price(upd_price));

price_to_level ptl (.price(upd_price), .level(level), .in_range(in_range));

price_levels buy (.clk(clk), .rst(rst), .upd_valid(buy_valid), .upd_add(upd_add), .upd_level(level), .upd_shares(upd_shares), .lights(lights_buy));
price_levels sell (.clk(clk), .rst(rst), .upd_valid(sell_valid), .upd_add(upd_add), .upd_level(level), .upd_shares(upd_shares), .lights(lights_sell));

highest256 high (.lights(lights_buy), .found(bid_found), .index(bid_level));
lowest256 low (.lights(lights_sell), .found(ask_found), .index(ask_level));
endmodule