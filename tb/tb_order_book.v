`timescale 1ns/1ps
module tb_order_book;

/// define clk, rst
reg clk = 0, rst = 1;
always #5 clk = ~clk;

/// instantiate design
reg [7:0] msg_type = 0, side = 0;
reg [63:0] order_ref = 0;
reg [31:0] shares = 0, price = 0;
reg fields_valid = 0;
wire ready;
wire bid_found, ask_found;
wire [7:0] bid_level, ask_level;

order_book dut (.clk(clk), .rst(rst), .msg_type(msg_type), .side(side),
    .order_ref(order_ref), .shares(shares), .price(price), .fields_valid(fields_valid), 
    .ready(ready), .bid_found(bid_found), .bid_level(bid_level), .ask_found(ask_found), .ask_level(ask_level));

// pretend to be the parser: send one message
task send(input [7:0] t, input [7:0] s, input [63:0] r, input [31:0] sh, input [31:0] p);
  begin
    @(negedge clk);
    msg_type = t; side = s; order_ref = r; shares = sh; price = p;
    fields_valid = 1;
    @(negedge clk); fields_valid = 0;
    repeat (5) @(negedge clk);
  end
endtask

/// 

integer errors = 0;
task check(input [65:0] got, input [65:0] exp);
  if (got !== exp) begin
    $display("FAIL t=%0t: got %h, expected %h", $time, got, exp);
    errors = errors + 1;
  end
endtask

task check_book(input bf, input [7:0] bl, input af, input [7:0] al);
  begin
    check(bid_found, bf);
    if (bf) check(bid_level, bl);
    check(ask_found, af);
    if (af) check(ask_level, al);
  end
endtask

initial begin
  $dumpfile("build/wave.vcd");
  $dumpvars(0, tb_order_book);
  #20 rst = 0;

  /// stimulus and check() calls

    wait (ready);                         // clearing is finished
    send("A", "B", 1, 100, 100500);       // buy 100 at $10.05
    check_book(1, 105, 0, 0);             // best buy is level 105, no sellers

    send("A", "S", 2, 50, 100800);        // sell 50 at $10.08
    check_book(1, 105, 1, 108);           // best buy is level 105, best sell is 108

    send("A", "B", 3, 30, 100600);        // buy 30 at $10.06
    check_book(1, 106, 1, 108);           // best buy is level 105, best sell is 108

    send("D", 0, 3, 0, 0);                // delete order 3
    check_book(1, 105, 1, 108);             // best buy is level 105, best sell is 108

  /// 

  if (errors == 0) $display("PASS");
  else $display("FAILED with %0d errors", errors);
  $finish;
end

endmodule