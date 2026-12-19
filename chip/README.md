# The Collatz checker chip (simulated design)

Our own chip for the same check the CPU and GPU versions run, built straight into digital logic
and designed in Daedyl. A simulated design, not a fabricated part.

<p align="center"><img src="../docs/img/chips-3d.jpg" alt="Two Collatz checker chips under glass, each holding the real finished layout of one tile" width="100%"></p>

## What it does

- Many small checkers ("lanes") side by side. Each lane takes several Collatz steps every clock tick.
- A filter in front skips numbers that are already known to fall, so lanes only work on the ones that matter.
- A tile is a filter plus a few lanes, and a full chip repeats the tile many times.

## Results (one 2-lane tile, open 130 nm process, simulated)

| | |
|---|---|
| Size | 0.74 × 0.75 mm (0.56 mm²), 114,037 cells |
| Layout checks | 0 design-rule errors, 0 layout-vs-schematic errors, 0 antenna violations |
| Clock | about 51 MHz typical, about 26 MHz at the slowest corner (hot, low voltage) |
| Power | about 3.3 mW |
| Throughput | 190 to 370 million numbers a second per tile |
| Same answers as the CPU checker | Yes, in simulation |

![Finished layout of one 2-lane tile](layout/cef_chip_2lane_sky130.jpg)

One small tile on an old process is already in the range of a CPU core while using milliwatts.
Speed comes from many tiles side by side and a modern process.

The chip's design files are not part of this public repo. The checker software here is fully open (MIT).
More at [collatzengine.com/beyond](https://collatzengine.com/beyond).
