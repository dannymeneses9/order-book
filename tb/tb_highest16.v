`timescale 1ns/1ps
module tb_highest16;

/// define clk, rst
reg clk = 0, rst = 1;
always #5 clk = ~clk;

/// instantiate design

reg [15:0] lights = 0;
wire found;
wire [3:0] index;
integer n;
highest16 dut (.lights(lights), .found(found), .index(index));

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
  $dumpvars(0, tb_highest16);
  #20 rst = 0;

  /// stimulus and check() calls

  lights = 16'b0000_0000_0010_0001; #1;   // bits 5 and 0 are on
  check(found, 1);
  check(index, 5);

  for (n = 0; n < 65536; n = n + 1) begin
    lights = n; #1;
    check(found, n != 0);
    if (n != 0) check(lights >> index, 1);
  end

  /// 

  if (errors == 0) $display("PASS");
  else $display("FAILED with %0d errors", errors);
  $finish;
end

endmodule