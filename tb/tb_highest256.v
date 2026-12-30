`timescale 1ns/1ps
module tb_highest256;

/// define clk, rst
reg clk = 0, rst = 1;
always #5 clk = ~clk;

/// instantiate design

reg [255:0] lights = 0;
wire found;
wire [7:0] index;
integer a, b;
highest256 dut (.lights(lights), .found(found), .index(index));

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
  $dumpvars(0, tb_highest256);
  #20 rst = 0;

  /// stimulus and check() calls

  lights = 0; lights[37] = 1; lights[200] = 1; #1;
  check(found, 1);
  check(index, 200);

  for (a = 0; a < 256; a = a + 1) begin
    for (b = 0; b <= a; b = b + 1) begin
      lights = 0;
      lights[a] = 1; lights[b] = 1; #1;
      check(found, 1); check(index, a);
    end
  end

  lights = 0; #1;            // empty book
  check(found, 0);



  /// 

  if (errors == 0) $display("PASS");
  else $display("FAILED with %0d errors", errors);
  $finish;
end

endmodule