# Order Book

An order book in Verilog, in progress: it keeps track of every order waiting to trade in one stock, so it can show the best price to buy and to sell at any moment.
It takes its input from my [market data parser](https://github.com/dannymeneses9/market-data-parser), which decodes a subset of Nasdaq's [TotalView-ITCH 5.0](https://nasdaqtrader.com/content/technicalsupport/specifications/dataproducts/NQTVITCHspecification.pdf) messages, and will run on a Basys 3 (100 MHz clock).

Built and tested one piece at a time:

| Piece | File | Status |
|---|---|---|
| Parser blocks (reused) | `rtl/uart_rx.v`, `rtl/framer.v`, `rtl/field_extractor.v` | Complete |
| Order memory | `rtl/order_ram.v` | Complete |
| Order store | `rtl/order_store.v` | Complete in simulation |
| Best prices | | Next |
| Display blocks (reused) | `rtl/bin_to_bcd.v`, `rtl/seven_seg.v` | Complete |
| Basys 3 top module | | Planned |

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
parser --message fields--> order_store --changes--> best prices --price--> display
                              |    ^                 (next)
                              v    |
                            order_ram
```

- **`order_ram`** holds one order at each address.
- **`order_store`** reads each message and adds, reduces or removes the order it refers to.
- **Best prices** (next) will track the highest buy price and the lowest sell price.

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

### Tests

The self-checking testbench (`tb/tb_order_store.v`) sends messages with a `send` task and checks the words in memory:
- The last address is cleared after reset
- A buy and a sell order are stored with every field in place
- An execute and a cancel that each take some of an order's shares, one on a buy and one on a sell
- A cancel for more shares than are left, which empties the order
- A delete
- An execute for an order that was never added, which changes nothing

The tests were confirmed to catch bugs by breaking the design (skipping the WAIT state, turning every partly filled order into a buy, only emptying an order when the shares match exactly) and checking for FAILED output.

## Limits

- **One stock.** The stock name in the message is not checked.
- **256 orders.** The address is the lowest 8 bits of the 64-bit order number, so two active orders that share those bits (44 and 300, for example) would overwrite each other.

## Running it

Requires [Icarus Verilog](https://steveicarus.github.io/iverilog/) and [GTKWave](https://gtkwave.sourceforge.net/).

```bash
make sim                      # order store testbench (default), prints PASS or FAILED
make sim TOP=tb_order_ram     # order memory testbench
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
