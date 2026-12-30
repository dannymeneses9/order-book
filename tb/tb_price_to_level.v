`timescale 1ns/1ps
module tb_price_to_level;

/// define clk, rst
reg clk = 0, rst = 1;
always #5 clk = ~clk;

/// instantiate design

reg [31:0] price = 0;
wire [7:0] level;
wire in_range;
integer p;
price_to_level dut (.price(price), .level(level), .in_range(in_range));

/// 

integer errors = 0;
task check(input [31:0] got, input [31:0] exp);
  if (got !== exp) begin
    if (errors < 10) $display("FAIL t=%0t: got %0d, expected %0d", $time, got, exp);
    errors = errors + 1;
  end
endtask

initial begin
  $dumpfile("build/wave.vcd");
  $dumpvars(0, tb_price_to_level);
  #20 rst = 0;

  /// stimulus and check() calls

  price = 100500; #1;            // $10.05
  check(in_range, 1);
  check(level, 105);

  price = 500000; #1;            // $50.00, no light
  check(in_range, 0);

  for (p = 0; p < 200000; p = p + 1) begin
    price = p; #1;
    check(in_range, p >= 90000 && p < 115600);
    if (in_range) check(level, (p - 90000) / 100);
  end

  /// 

  if (errors == 0) $display("PASS");
  else $display("FAILED with %0d errors", errors);
  $finish;
end

endmodule