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
integer n;
reg [7:0] num;            // which order
reg [31:0] amt, cost;     // random shares and price
reg is_buy;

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

// the testbench's own copy of the book
reg        m_valid [0:255];
reg        m_buy   [0:255];
reg [31:0] m_shares[0:255];
reg [31:0] m_price [0:255];

reg exp_bf, exp_af;          // expected: any buyers? any sellers?
reg [7:0] exp_bl, exp_al;    // expected: best levels
reg [7:0] lvl;
integer i;

task find_best;
  begin
    exp_bf = 0; exp_bl = 0;
    exp_af = 0; exp_al = 0;
    for (i = 0; i < 256; i = i + 1) begin
      if (m_valid[i] && m_price[i] >= 90000 && m_price[i] < 115600) begin
        lvl = (m_price[i] - 90000) / 100;
        if (m_buy[i]) begin
          if (!exp_bf || lvl > exp_bl) exp_bl = lvl;
          exp_bf = 1;
        end
        else begin
          if (!exp_af || lvl < exp_al) exp_al = lvl;
          exp_af = 1;
        end
      end
    end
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

    send("D", 0, 1, 0, 0);
    send("D", 0, 2, 0, 0);
    check_book(0, 0, 0, 0);                        // the book is empty again

    for (i = 0; i < 256; i = i + 1) m_valid[i] = 0;

    for (n = 0; n < 5000; n = n + 1) begin
        num    = $urandom % 256;
        amt    = 1 + $urandom % 100;                 // 1 to 100 shares
        cost   = 89000 + 100 * ($urandom % 280);     // $8.90 to 11.69
        is_buy = $urandom % 2;

        if (!m_valid[num]) begin                     // empty drawer: add
            send("A", is_buy ? "B" : "S", num, amt, cost);
            m_valid[num] = 1;     m_buy[num] = is_buy;
            m_shares[num] = amt;  m_price[num] = cost;
        end
        else if ($urandom % 3 == 0) begin            // delete
            send("D", 0, num, 0, 0);
            m_valid[num] = 0;
        end
        else begin                                   // execute or cancel
            send($urandom % 2 ? "E" : "X", 0, num, amt, 0);
            m_valid[num] = (amt >= m_shares[num]) ? 0 : 1;
            m_shares[num] = m_shares[num] - amt;
        end

        find_best;
        check_book(exp_bf, exp_bl, exp_af, exp_al);
    end

  /// 

  if (errors == 0) $display("PASS");
  else $display("FAILED with %0d errors", errors);
  $finish;
end

endmodule