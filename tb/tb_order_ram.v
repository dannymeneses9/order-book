`timescale 1ns/1ps
module tb_order_ram;

/// define clk, rst
reg clk = 0, rst = 1;
always #5 clk = ~clk;

/// instantiate design
reg we = 0;
reg [7:0] addr = 0;
reg [65:0] din = 0;
wire [65:0] dout;
order_ram dut (.clk(clk), .we(we), .addr(addr), .din(din), .dout(dout));
/// 

integer errors = 0;
task check(input [65:0] got, input [65:0] exp);
  if (got !== exp) begin
    $display("FAIL t=%0t: got %0d, expected %0d", $time, got, exp);
    errors = errors + 1;
  end
endtask

initial begin
  $dumpfile("build/wave.vcd");
  $dumpvars(0, tb_order_ram);
  #20 rst = 0;

  /// stimulus and check() calls
  @(negedge clk); we = 1; addr = 5; din = 100;      // save 100 in drawer 5
  @(negedge clk); we = 0;                           // stop saving
  @(negedge clk); check(dout, 100);                 // drawer 5 came out

  @(negedge clk); we = 1; addr = 6; din = 250;      // save 250 in drawer 6
  @(negedge clk); we = 0; addr = 5;                 // stop saving
  @(negedge clk); check(dout, 100);                 // check drawer 5 is unchanged

  @(negedge clk); addr = 6; #1; check(dout, 100);   // check drawer 5
  @(negedge clk); check(dout, 250);                 // check drawer 6

  @(negedge clk); din = 50;                         // we is 0
  @(negedge clk);
  @(negedge clk); check(dout, 250);
  
  /// 

  if (errors == 0) $display("PASS");
  else $display("FAILED with %0d errors", errors);
  $finish;
end

endmodule