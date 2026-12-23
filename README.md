# Mini Cache Simulator (FPGA)

An interactive **4-line direct-mapped cache** simulator implemented in plain VHDL for **Quartus II 13.1** on the **RZ-EasyFPGA A2.2** (`EP4CE6E22C8` Cyclone IV E) development board, along with a **ModelSim/VWF** simulation version and an interactive **HTML** simulator.

## Repository Structure

- `kit_active_low/` — **Hardware version** (`TICK_CLKS = 500000`, active-low keys/LEDs/7-segment display, `2 kHz` passive buzzer tone) ready to compile and program onto the RZ-EasyFPGA A2.2 board.
- `sim_active_high/` — **VWF simulation version** (`TICK_CLKS = 10`, active-high I/O) with `cache_demo.vwf` covering all 4 lists and all 4 display views (`490 µs`).
- `simulator/cache_demo_simulator.html` — Standalone browser-based 1-for-1 behavioral simulator.

## Cache Architecture

For any 4-bit number `num` (`0..15`):
- **Cache Line (`box`):** `num mod 4` (2 low bits → boxes `0..3`)
- **Tag:** `num / 4` (2 high bits → tags `0..3`)

## Board Controls & Outputs (RZ-EasyFPGA A2.2)

- **`KEY1` (`PIN_88`):** Step one number
- **`KEY2` (`PIN_89`):** Clear and auto-run the entire list (`450 ms` per step)
- **`KEY3` (`PIN_90`):** Switch to next list (`0`–`3`), flashes `P  n` for `1.6 s`
- **`KEY4` (`PIN_91`):** Cycle display views (`0`: Box contents, `1`: Last number, `2`: Hits, `3`: Misses)
- **`RESET` (`PIN_25`):** Clear cache and counters
- **LEDs:** `LED1` (`PIN_87`) = Hit, `LED2` (`PIN_86`) = Miss, `LED4` (`PIN_84`) = Auto-running
- **Buzzer (`PIN_110`):** `180 ms` `2 kHz` beep on every miss
- **7-Segment Display:** Shared `seg[6..0]` (`PIN_128, 121, 125, 129, 132, 126, 124`) + `dig_n[3..0]` (`PIN_137, 136, 135, 133`)

## Preset Test Lists

| List | Name | Sequence | Hits | Misses | Final Boxes |
|---|---|---|---|---|---|
| `0` | Loop | `0, 1, 2, 3` × 4 (16 items) | `12` | `4` | `0123` |
| `1` | Conflict | `0, 4` × 6 (12 items) | `0` | `12` | `4---` |
| `2` | Pairs | `0, 1, 4, 5` × 4 (16 items) | `0` | `16` | `45--` |
| `3` | Random | `A, 5, A, 4, 9, 3, 7, E, d, b, 7, E, d, b, 6, C` (16 items) | `3` | `13` | `Cd6b` |

## Contributors

Created with the help of:
- **Kareem** ([@KareemMo15](https://github.com/KareemMo15))
- **Fatema Tharwat**
- **Essam Mohamed** ([@eng-essam](https://github.com/eng-essam))
- **Yousef Ashraf**
