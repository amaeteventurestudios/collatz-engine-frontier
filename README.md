<p align="center"><a href="https://collatzengine.com/beyond"><img src="docs/img/banner.jpg" alt="No one has ever checked these numbers. We are." width="100%"></a></p>

<p align="center">
<a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-d9b54a"></a>
<a href="https://collatzengine.com/beyond"><img alt="Live" src="https://img.shields.io/badge/status-live%2C%20nonstop-d9b54a"></a>
<img alt="Speed" src="https://img.shields.io/badge/speed-~1.5%20billion%20numbers%2Fs%20(4%20cores)-222">
<img alt="Tests" src="https://img.shields.io/badge/make%20test-ALL%20PASS-222">
</p>

<p align="center">
<a href="https://collatzengine.com/beyond"><b>Watch it live</b></a> ·
<a href="https://collatzengine.com/records">Records</a> ·
<a href="https://collatzengine.com/open-source">Open source page</a> ·
<a href="https://collatzengine.com/contribute">Contribute</a>
</p>

# Collatz Engine Frontier

The open checker behind the "Beyond the Record" page on [collatzengine.com](https://collatzengine.com/beyond). MIT licensed.

**The puzzle:** take any whole number. If it is even, halve it. If it is odd, triple it and add 1. Repeat. Every number anyone has ever tried ends at 1, but no one has proven that every number does. One number that never reaches 1 would break the puzzle.

A fast checker for the 3n + 1 problem that continues **past the world verification line**:
every whole number below 2,392,312,122,059,207,475,200 (2075 × 2^60) is already known to reach 1
(Barina, 2025). This checker starts exactly there and goes up, one block at a time, with no gaps.

## What's inside

| | |
|---|---|
| **The checker** | Fast C code, about 1.5 billion numbers a second on 4 CPU cores |
| **The GPU version** | The same math for graphics cards, with the same output line, so the two can be compared |
| **The nonstop runner** | Starts at the world line, checks block after block forever, saves its place, posts every block to the live page |
| **The chip** | Results and pictures of our own checker chip, a simulated design ([chip/README.md](chip/README.md)) |

## Live run

The runner has been going nonstop on our server since December 2026, starting at the line. The current
frontier, total checked, speed and longest climbs are on [collatzengine.com/beyond](https://collatzengine.com/beyond)
and in the API at [`/api/frontier`](https://collatzengine.com/api/frontier). Zero numbers so far have failed to reach 1.

## Why it can be fast

1. **Sieve.** For each pattern of the last *k* binary digits, it works out in advance whether every number
   with that ending must drop below its start within *k* steps. About 98% of numbers are cleared this way
   without being run.
2. **Stop below the start.** Once a number drops below where it started, every number there is already known
   to reach 1, so it is done. This is why the run must start exactly at the line and never skip ahead.
3. **Chop the zeros.** In binary, halving is just dropping trailing zeros, done many at once.

Steps are counted the standard way: 3n + 1 is one step, each halving is one step.

## Files

| Path | What it is |
|---|---|
| `src/core.h` | the per-number check, shared by CPU and GPU |
| `src/sieve.h` | the sieve, sound for every n at or above the block start |
| `src/cpu.c` | multi-core CPU checker (OpenMP) |
| `src/gpu.cu` | CUDA GPU checker, same math and same output line |
| `runner/run.py` | runs blocks in order, keeps `state.json`, writes the daily log in `log/`, updates the live page |
| `tests/test_known.py` | compares every result with a slow, obvious version |
| `tools/brev-gpu-test.sh` | rents a GPU, checks GPU against CPU on the same numbers, measures speed, deletes the machine |
| `chip/` | results and pictures of our checker chip ([chip/README.md](chip/README.md)); the design files are kept private |

## Use

```bash
make            # CPU checker
make test       # must print ALL PASS
make bin/cef-gpu   # needs the CUDA toolkit
python3 runner/run.py --checker bin/cef-cpu          # run forever from the line
```

Each block prints one JSON line: range, how many numbers were run directly, the longest climb and highest peak
in the block, a sum of all climbs (so anyone can rerun a block and compare), and the speed.
A block with any 128-bit overflow is never logged; the runner stops instead.

## Tests

`make test` checks, against a plain Python version:
- every number from 2 to 200,000 with four sieve sizes,
- known longest climbs (27, 703, 10087, 35655, 270271, 362343),
- 100,000 numbers just past the world line, one by one,
- random blocks between 2^60 and the line, and far above it (2^80 to 2^90),
- that overflow is flagged, and that sieve size and thread count never change the answer.

Measured: about 1.5 billion numbers a second on 4 CPU cores.

## The chip

<p align="center"><img src="docs/img/chips-3d.jpg" alt="Two Collatz checker chips under glass, each holding the real finished layout of one tile" width="100%"></p>

Each lane does eight Collatz steps every clock. One two-lane tile is fully laid out on an open 130 nm process:
0.56 mm², 114,037 cells, zero errors in every layout check, about 3 mW, and 190 to 370 million numbers a
second, giving the same answers as the CPU checker in simulation. A simulated design, not a fabricated part.
Details in [chip/README.md](chip/README.md).

## Contribute

- **Run it** and compare a block with ours: every block's line includes a sum of all climbs, so two runs of the same range must match exactly.
- **Find a bug** or a faster way: open an issue or a pull request. `make test` must print ALL PASS.
- **Ideas, questions, results:** [collatzengine.com/contribute](https://collatzengine.com/contribute).

## Credits and license

The world line is from D. Bařina, "Improved verification limit for the convergence of the Collatz conjecture"
(The Journal of Supercomputing, 2025). Our run continues from his published limit.

MIT license, see [LICENSE](LICENSE).

This is a computer search, not a proof. It does not claim the conjecture is true.
