# Order Book

An order book in Verilog, in progress: it keeps track of every order waiting to trade in one stock, so it can show the best price to buy and to sell at any moment.
It takes its input from my [market data parser](https://github.com/dannymeneses9/market-data-parser), which decodes a subset of Nasdaq's [TotalView-ITCH 5.0](https://nasdaqtrader.com/content/technicalsupport/specifications/dataproducts/NQTVITCHspecification.pdf) messages, and will run on a Basys 3 (100 MHz clock).

Built and tested one piece at a time:

| Piece | File | Status |
|---|---|---|
| Parser blocks (reused) | `rtl/uart_rx.v`, `rtl/framer.v`, `rtl/field_extractor.v` | Complete |
| Order memory | `rtl/order_ram.v` | Complete |
| Order store | `rtl/order_store.v` | Complete in simulation |
| Price to level converter | `rtl/price_to_level.v` | Complete in simulation |
| Price levels | `rtl/price_levels.v` | Complete in simulation |
| Priority encoders | `rtl/highest16.v`, `rtl/highest256.v`, `rtl/lowest256.v` | Complete in simulation |
| Order book (connects the blocks) | `rtl/order_book.v` | Complete in simulation |
| Display blocks (reused) | `rtl/bin_to_bcd.v`, `rtl/seven_seg.v` | Complete |
| Basys 3 top module | | Next |

## Why it needs memory

Only an add message carries a side and a price. The other three give an order number, so the book has to look up that order to know what changed:

| Message | Meaning | What it carries |
|---|---|---|
| `A` | Add: a new order | order number, side, shares, price |
| `E` | Execute: some or all of an order traded | order number, shares |
| `X` | Cancel: some of an order's shares removed | order number, shares |
| `D` | Delete: the whole order removed | order number |

## How it fits together

```
parser --message fields--> order_store --changes--> price_to_level --level--> price_levels --lights--> priority encoder --best level--> display
                              |    ^                                          (one per side)           (one per side)
                              v    |
                            order_ram
```

- **`order_ram`** holds one order at each address.
- **`order_store`** reads each message, adds, reduces or removes the order it refers to, and reports what changed.
- **`price_to_level`** turns a price into a level number from 0 to 255.
- **`price_levels`** keeps the total shares at each level and one "light" per level that is on while anyone is waiting there.
- **Priority encoders** find the best price from the lights: the highest one that is on for buyers, and the lowest for sellers.

`order_book` connects all of these, and works in simulation. The Basys 3 top module, which adds the parser and the display, is the next step.

### Why lights instead of a search

The simplest way to find the best price is to check all 256 orders one per clock, which takes about 257 clocks after every message. Keeping one bit per price lets a priority encoder look at all 256 prices at once, with no clock-by-clock search, and the time doesn't grow with the number of orders.

In simulation, the new best prices are ready 2 clocks after `fields_valid` for an add, and 4 clocks after it for any other message.

## Order memory

`order_ram` is a memory of 256 words, 66 bits each, written to match the FPGA's block RAM: one address, with synchronous writes and reads.

| Bits | Field |
|---|---|
| 65 | Valid: 1 if this address holds an order |
| 64 | Buy: 1 for a buy order, 0 for a sell |
| 63-32 | Shares |
| 31-0 | Price in dollars x 10,000 |

- **Reads take one clock.** The data for an address appears on `dout` after the next clock edge.
- **There is no reset,** because a block RAM can't clear every word at once. `order_store` clears it one address at a time.

### Interface

| Port | Direction | Description |
|---|---|---|
| `clk` | input | System clock (100 MHz on the Basys 3) |
| `we` | input | Write enable |
| `addr[7:0]` | input | Address to read or write |
| `din[65:0]` | input | Data to write |
| `dout[65:0]` | output | Data read, one clock after the address |

### Tests

The self-checking testbench (`tb/tb_order_ram.v`) checks that:
- A value written to one address can be read back
- Writing to one address leaves another unchanged
- `dout` still holds the old data after `addr` changes, and the new data one clock later
- Nothing is written while `we` is low

The tests were confirmed to catch bugs by breaking the design (ignoring `we`, removing the one-clock read delay) and checking for FAILED output.

## Order store

`order_store` is a 4-state FSM:

```
CLEAR --all 256 addresses cleared--> IDLE --E, X or D--> WAIT --> UPDATE --> IDLE
                                     IDLE --A: write the order--> IDLE
```

- **CLEAR:** after reset, writes 0 to every address, then raises `ready`.
- **IDLE:** waits for `fields_valid`. An add is written straight away. Any other message sets the address of its order and goes to WAIT.
- **WAIT:** gives the memory one clock to return the order.
- **UPDATE:** subtracts the shares and writes the order back, or writes 0 if it is deleted or has no shares left. A message for an order that isn't in the book is ignored.

Each change is also reported on the `upd_` outputs for one clock, as the number of shares added or removed. For anything but an add, the side and price come from the order in memory, because the message doesn't carry them.

An add is in memory 2 clocks after `fields_valid`, and any other change after 4.

If a message removes more shares than the order has, the order is emptied instead of the count wrapping around.

### Interface

| Port | Direction | Description |
|---|---|---|
| `clk` | input | System clock |
| `rst` | input | Synchronous reset, active high |
| `msg_type[7:0]` | input | `A`, `E`, `X` or `D` in ASCII |
| `side[7:0]` | input | `B` (buy) or `S` (sell) in ASCII |
| `order_ref[63:0]` | input | Order reference number |
| `shares[31:0]` | input | Shares added, executed or cancelled |
| `price[31:0]` | input | Price in dollars x 10,000 |
| `fields_valid` | input | One-cycle pulse when the fields above are a new message |
| `ready` | output | High once the memory has been cleared |
| `upd_valid` | output | One-cycle pulse when the book has changed |
| `upd_add` | output | 1 if shares were added, 0 if they were removed |
| `upd_buy` | output | 1 for the buy side, 0 for the sell side |
| `upd_shares[31:0]` | output | Number of shares added or removed |
| `upd_price[31:0]` | output | Price they were added or removed at |

### Tests

The self-checking testbench (`tb/tb_order_store.v`) sends messages with a `send` task, then checks the word in memory, the reported change, and that it was reported exactly once:
- The last address is cleared after reset
- A buy and a sell order are stored with every field in place
- An execute and a cancel that each take some of an order's shares, one on a buy and one on a sell
- A cancel for more shares than are left, which empties the order
- A delete
- An execute for an order that was never added, which changes nothing and reports nothing

The tests were confirmed to catch bugs by breaking the design (skipping the WAIT state, turning every partly filled order into a buy, only emptying an order when the shares match exactly, reporting changes for orders that don't exist, reporting the shares in the message instead of the shares removed) and checking for FAILED output.

## Price to level converter

`price_to_level` gives each price a number: level 0 is $9.00 and each level is one cent, so $10.05 is level 105. It is combinational.

The level is `(price - 90000) / 100`. Division is slow in hardware, so it multiplies by 5243 and shifts right by 19 instead. 5243 / 2^19 is very close to 1/100, and the result matches the division for every price in range.

`in_range` is high from $9.00 up to, but not including, $11.56. Without it, an order at $50.00 would wrap around to level 4, which is $9.04.

### Interface

| Port | Direction | Description |
|---|---|---|
| `price[31:0]` | input | Price in dollars x 10,000 |
| `level[7:0]` | output | Level number, valid when `in_range` is high |
| `in_range` | output | High if the price has a level |

### Tests

The self-checking testbench (`tb/tb_price_to_level.v`) tries all 200,000 prices from $0 up to $20 and compares the result with a normal division.

The tests were confirmed to catch bugs by breaking the design (5242 instead of 5243, a range one price too long) and checking for FAILED output.

## Price levels

`price_levels` keeps the total shares at each of the 256 levels for one side of the book. A level's light is on while its total isn't 0. Each update takes one clock.

- **The totals are read without a clock of delay,** unlike `order_ram`, so an update needs no waiting state.
- **Reset only turns off the lights.** When a light is off, the stored total is ignored and treated as 0, so the 256 totals never need clearing.

### Interface

| Port | Direction | Description |
|---|---|---|
| `clk` | input | System clock |
| `rst` | input | Synchronous reset, active high |
| `upd_valid` | input | One-cycle pulse for each update |
| `upd_add` | input | 1 to add shares, 0 to remove them |
| `upd_level[7:0]` | input | Level to update |
| `upd_shares[31:0]` | input | Number of shares |
| `lights[255:0]` | output | One bit per level, high while it has shares |

### Tests

The self-checking testbench (`tb/tb_price_levels.v`) checks the light and total after each update:
- Two adds at one level, and one at another
- A partial removal, where the light stays on
- Removing the last shares, where the light goes off and the other level's stays on
- A reset, then a new add at a level that had shares before it

The tests were confirmed to catch bugs by breaking the design (a light that never turns off, adding when it should subtract, ignoring `upd_valid`) and checking for FAILED output.

## Priority encoders

`highest16` finds the highest of 16 lights that is on. `highest256` uses it twice to cover all 256, like finding the highest lit room in a building with 16 floors of 16 rooms:

1. OR each group of 16 lights together to see which floors have any light on.
2. The first `highest16` finds the highest lit floor.
3. The second finds the highest lit room on that floor.
4. The floor and room, side by side, are the 8-bit answer.

`lowest256` finds the lowest light by reusing `highest256`. It flips the row of lights end to end, like a mirror, so the lowest light becomes the highest. The answer is then `255 - index` to get back to the real light.

All three are combinational.

### Interface

| Port | Direction | Description |
|---|---|---|
| `lights[15:0]` or `lights[255:0]` | input | One bit per level |
| `found` | output | High if any light is on |
| `index[3:0]` or `index[7:0]` | output | Highest light that is on (lowest for `lowest256`). Only valid when `found` is high |

### Tests

- `tb/tb_highest16.v` tries all 65,536 inputs. Shifting the lights right by `index` must leave exactly 1, which is only true for the highest light.
- `tb/tb_highest256.v` tries every pair of lights and every single light (32,896 cases), and all lights off.
- `tb/tb_lowest256.v` tries the same cases and expects the lower light of each pair.

The tests were confirmed to catch bugs by breaking the designs (skipping the last light, finding the lowest instead of the highest, `found` always on, swapping floor and room, always looking at floor 0, leaving out the mirror or the `255 -`) and checking for FAILED output.

## Order book

`order_book` connects the blocks above. Buyers and sellers each have their own `price_levels`, and both see every change that `order_store` reports. A separate valid signal for each side decides which one acts on it:

```verilog
wire buy_valid  = upd_valid && in_range && upd_buy;
wire sell_valid = upd_valid && in_range && !upd_buy;
```

The buyers' lights go to `highest256`, because the best buyer pays the most. The sellers' lights go to `lowest256`, because the best seller asks the least.

### Interface

| Port | Direction | Description |
|---|---|---|
| `clk` | input | System clock |
| `rst` | input | Synchronous reset, active high |
| `msg_type`, `side`, `order_ref`, `shares`, `price` | input | Message fields from the parser |
| `fields_valid` | input | One-cycle pulse when the fields are ready |
| `ready` | output | High once the memory has been cleared |
| `bid_found` | output | High if there are any buyers |
| `bid_level[7:0]` | output | Best (highest) buy price level |
| `ask_found` | output | High if there are any sellers |
| `ask_level[7:0]` | output | Best (lowest) sell price level |

### Tests

The self-checking testbench (`tb/tb_order_book.v`) has two parts:

1. **A short story checked by hand.** A buyer, a seller and a better buyer arrive, then the better buyer's order is deleted, so the best buy price has to fall back to the first buyer.
2. **5,000 random messages checked against a reference model.** The testbench keeps its own copy of every order, and after each message it finds the best prices by looping over all 256 of them. That is slow, but simple and very different from the design, so the two are unlikely to share a mistake. The prices run from $8.90 to $11.69, so some fall outside the range and must be ignored.

The tests were confirmed to catch bugs by breaking the design (adding sells to the buy side, adding buys to the sell side, swapping the encoders, ignoring `in_range`, a light that never turns off, being off by one in `lowest256`) and checking for FAILED output.

## Limits

- **One stock.** The stock name in the message is not checked.
- **256 orders.** The address is the lowest 8 bits of the 64-bit order number, so two active orders that share those bits (44 and 300, for example) would overwrite each other.
- **256 prices.** The levels cover $9.00 to $11.55 in one-cent steps. Orders outside that are stored but don't count toward the best prices.

## Running it

Requires [Icarus Verilog](https://steveicarus.github.io/iverilog/) and [GTKWave](https://gtkwave.sourceforge.net/).

```bash
make sim                      # price to level testbench (default), prints PASS or FAILED
make sim TOP=tb_order_book    # whole order book, with the random test
make sim TOP=tb_order_ram     # order memory testbench
make sim TOP=tb_order_store   # order store testbench
make sim TOP=tb_price_levels  # price levels testbench
make sim TOP=tb_highest16     # 16-bit priority encoder testbench
make sim TOP=tb_highest256    # 256-bit priority encoder testbench (highest)
make sim TOP=tb_lowest256     # 256-bit priority encoder testbench (lowest)
make wave                     # open the waveforms in GTKWave
make clean
```

## Repo layout

```
rtl/        synthesizable design
tb/         self-checking testbenches
Makefile
```

## What I learned

- **Block RAM answers one clock late.** Without the WAIT state, an update used the data from the previous address, so an execute on order 1 wrote back order 3's side and price.
- **Verilog cuts off extra bits without an error.** I packed the 8-bit `side` letter into a 1-bit field. The word became 73 bits wide, the top 7 were dropped, and every buy was stored as a sell.
- **The left side of `<=` is what changes.** I wrote `mem[addr] <= dout` for the read, which overwrote the memory with its own output.
- **An execute message has no price.** My first UPDATE state saved the message's side and price, which are 0 for an execute. They have to come from the order in memory.
- **Test both sides.** My first partial fill was on a buy order, so a design that turned every partly filled order into a buy still passed. A partial cancel on a sell order catches it.
- **Report what changed, not what's left.** My order store first reported the shares left in the order. The price levels do their own subtracting, so they need the number removed.
- **A one-clock pulse needs a way back to 0.** I set `upd_valid` to 1 and never cleared it, so the same change would have been counted again on every clock.
- **A binary shift doesn't drop decimal digits.** I expected shifting right twice to divide by 100, but it divides by 4. Multiplying first, then shifting, gets the right answer.
- **A test can pass for the wrong reason.** I tested removing shares by adding a negative number. The totals came out right, but the subtraction in the design was never used.
- **Check the ends of a loop.** `a < 255` never turned on light 255, so a design that ignored the top light still passed.
- **Compiling doesn't mean it's connected right.** My first `order_book` compiled without a warning, but every order was added to both sides, and the best buy and sell prices were swapped.
- **The test can be the part that's wrong.** My random test failed thousands of checks because its own copy of the book compared the message's shares with themselves instead of with the shares left in the order. The design was right.
- **Random tests only cover what they generate.** With every random price in range, a design that ignored `in_range` still passed. Letting some prices fall outside the range caught it.
