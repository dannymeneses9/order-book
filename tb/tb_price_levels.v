`timescale 1ns/1ps
module tb_price_levels;

/// define clk, rst
reg clk = 0, rst = 1;
always #5 clk = ~clk;

/// instantiate design

reg upd_valid = 0, upd_add = 0;
reg [7:0] upd_level = 0;
reg [31:0] upd_shares = 0;
wire [255:0] lights;
price_levels dut (.clk(clk), .rst(rst), .upd_valid(upd_valid), .upd_add(upd_add),
    .upd_level(upd_level), .upd_shares(upd_shares), .lights(lights));

/// 


// send one update: add or remove shares at a level
task update(input add, input [7:0] level, input [31:0] sh);
  begin
    @(negedge clk);
    upd_add = add; upd_level = level; upd_shares = sh; upd_valid = 1;
    @(negedge clk); upd_valid = 0;
  end
endtask

integer errors = 0;
task check(input [31:0] got, input [31:0] exp);
  if (got !== exp) begin
    $display("FAIL t=%0t: got %0d, expected %0d", $time, got, exp);
    errors = errors + 1;
  end
endtask


initial begin
  $dumpfile("build/wave.vcd");
  $dumpvars(0, tb_price_levels);
  #20 rst = 0;

  /// stimulus and check() calls

  update(1, 105, 50);              // add 50 at $10.05
  check(lights[105], 1);
  check(dut.total[105], 50);

  update(1, 105, 30);              // add 30 at $10.05
  check(lights[105], 1);
  check(dut.total[105], 80);

  update(1, 100, 40);              // add 40 at $10.00
  check(lights[100], 1);
  check(dut.total[100], 40);

  update(0, 105, 50);              // remove 50 from $10.05
  check(lights[105], 1);
  check(dut.total[105], 30);

  update(0, 105, 30);              // remove 30 from $10.05
  check(lights[105], 0);
  check(lights[100], 1);            // light 100 should stay on
  check(dut.total[105], 0);

  @(negedge clk); rst = 1;
  @(negedge clk); rst = 0;
  check(lights[100], 0);
  update(1, 100, 20);
  check(dut.total[100], 20);

  /// 

  if (errors == 0) $display("PASS");
  else $display("FAILED with %0d errors", errors);
  $finish;
end

endmodule