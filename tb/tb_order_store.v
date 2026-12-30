`timescale 1ns/1ps
module tb_order_store;

/// define clk, rst
reg clk = 0, rst = 1;
always #5 clk = ~clk;

/// instantiate design
reg [7:0] msg_type = 0, side = 0;
reg [63:0] order_ref = 0;
reg [31:0] shares = 0, price = 0;
reg fields_valid = 0;
wire ready;
wire upd_valid, upd_add, upd_buy;
wire [31:0] upd_shares, upd_price;

order_store dut (.clk(clk), .rst(rst), .msg_type(msg_type), .side(side),
    .order_ref(order_ref), .shares(shares), .price(price), .fields_valid(fields_valid), 
    .ready(ready), .upd_valid(upd_valid), .upd_add(upd_add), .upd_buy(upd_buy),
    .upd_shares(upd_shares), .upd_price(upd_price));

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

integer pulses = 0;
always @(posedge clk) if (upd_valid) pulses = pulses + 1;   // count the reports

task check_update(input add, input buy, input [31:0] sh, input [31:0] p);
  begin
    check(upd_add, add);
    check(upd_buy, buy);
    check(upd_shares, sh);
    check(upd_price, p);
  end
endtask

initial begin
  $dumpfile("build/wave.vcd");
  $dumpvars(0, tb_order_store);
  #20 rst = 0;

  /// stimulus and check() calls

  wait (ready);                          // clearing is finished
  check(dut.ram.mem[255], 0);            // the last drawer was cleared
  send("A", "B", 1, 100, 100000);        // order 1: buy 100 at $10.00
  check_update(1, 1, 100, 100000);       // added, buy, 100 shares, $10.00
  check(pulses, 1);                      // reported exactly once
  check(dut.ram.mem[1], {1'b1, 1'b1, 32'd100, 32'd100000});

  send("A", "S", 3, 80, 101000);         // order 3: sell 80 at $10.10
  check_update(1, 0, 80, 101000);
  check(pulses, 2);
  check(dut.ram.mem[3], {1'b1, 1'b0, 32'd80, 32'd101000});

  send("E", 0, 1, 40, 0);                // execute 40 of order 1
  check_update(0, 1, 40, 100000);
  check(pulses, 3);
  check(dut.ram.mem[1], {1'b1, 1'b1, 32'd60, 32'd100000});

  send("X", 0, 3, 30, 0);                // cancel 30 of order 3
  check_update(0, 0, 30, 101000);
  check(pulses, 4);
  check(dut.ram.mem[3], {1'b1, 1'b0, 32'd50, 32'd101000});

  send("X", 0, 3, 80, 0);                // cancel 80 of order 3
  check_update(0, 0, 50, 101000);
  check(pulses, 5);
  check(dut.ram.mem[3], 0);

  send("D", 0, 1, 0, 0);                 // delete order 1
  check_update(0, 1, 60, 100000);
  check(pulses, 6);
  check(dut.ram.mem[1], 0);

  send("E", 0, 9, 10, 0);                // execute 10 of order 9 (never added)
  check(pulses, 6);
  check(dut.ram.mem[9], 0);

  /// 

  if (errors == 0) $display("PASS");
  else $display("FAILED with %0d errors", errors);
  $finish;
end

endmodule