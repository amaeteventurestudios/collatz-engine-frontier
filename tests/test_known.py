#!/usr/bin/env python3
"""Checks the frontier checker against a slow, obvious Python version.

Every test must pass before any run past the world line counts.
Run: make test   (or: python3 tests/test_known.py)
"""
import json, os, random, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
BIN = os.path.join(HERE, "..", "bin", "cef-cpu")
LINE = 2075 * 2**60  # world verification line (Barina, 2025): all n below it are known to reach 1

def glide(n):
    """Slow reference: standard steps until the value first drops below n, and the highest value seen."""
    x, steps, peak = n, 0, n
    while x >= n:
        if x % 2:
            x = 3 * x + 1
            peak = max(peak, x)
        else:
            x //= 2
        steps += 1
    return steps, peak

def run(start, count, k, listing=True):
    args = [BIN, "--start", str(start), "--count", str(count), "--k", str(k)]
    if listing:
        args.append("--list")
    out = subprocess.run(args, check=True, capture_output=True, text=True).stdout.splitlines()
    rows = {}
    summary = None
    for line in out:
        if line.startswith("L "):
            _, n, g, p = line.split()
            rows[int(n)] = (int(g), int(p))
        else:
            summary = json.loads(line)
    return rows, summary

failures = []
def check(cond, msg):
    print(("PASS " if cond else "FAIL ") + msg)
    if not cond:
        failures.append(msg)

def full_compare(start, count, k):
    rows, s = run(start, count, k)
    bad = 0
    best = (0, 0)
    peak = (0, 0)
    for n in range(start, start + count):
        g, p = glide(n)
        if (g, n) > (best[0], -best[1]) and (g > best[0] or (g == best[0] and n < best[1])):
            best = (g, n)
        if p > peak[0]:
            peak = (p, n)
        if n in rows:
            if rows[n] != (g, p):
                bad += 1
        else:
            # skipped by the sieve: must truly drop below n quickly (at most 2k standard steps)
            if g > 2 * k:
                bad += 1
    check(bad == 0, f"every n in [{start}, {start+count}) matches the slow version (k={k})")
    check(s["max_glide"] == best[0] and int(s["max_glide_n"]) == best[1],
          f"longest climb in [{start}, {start+count}) = {best[0]} steps at n={best[1]} (checker: {s['max_glide']} at {s['max_glide_n']})")
    check(int(s["max_peak"]) == peak[0], f"highest peak in [{start}, {start+count}) = {peak[0]} (checker: {s['max_peak']})")
    check(s["overflows"] == 0, "no overflows")
    return s

if __name__ == "__main__":
    if not os.path.exists(BIN):
        sys.exit("build first: make")
    # 1. Every number, small ranges, several sieve sizes
    for k in (4, 8, 12, 16):
        full_compare(2, 200_000, k)
    # 2. Known longest climbs ("glide records") the checker must find
    known = {27: 96, 703: 132, 10087: 171, 35655: 220, 270271: 267, 362343: 269}
    for n, g in known.items():
        check(glide(n)[0] == g, f"slow version: n={n} climbs {g} steps")
        _, s = run(n, 1, 12, listing=False)
        check(s["max_glide"] == g, f"checker: n={n} climbs {g} steps (got {s['max_glide']})")
    # 3. Just past the world line: 100,000 numbers, every one compared
    s = full_compare(LINE, 100_000, 16)
    check(s["max_glide"] == 269 and int(s["max_glide_n"]) == LINE + 47771, "past the line: longest climb 269 at L+47771 (matches the page)")
    # 4. Random blocks between 2^60 and the line, and far above it
    rnd = random.Random(1234)
    for _ in range(3):
        st = rnd.randrange(2**60, LINE)
        full_compare(st, 20_000, 20)
    for _ in range(2):
        st = rnd.randrange(2**80, 2**90)
        full_compare(st, 20_000, 20)
    # 5. Paths that leave 128-bit range are flagged, never silently passed
    _, s = run(2**127 - 1, 1, 8, listing=False)
    check(s["overflows"] == 1, "a number whose path leaves 128-bit range is flagged as overflow")
    # 6. Same answer whatever the sieve size and thread count
    sums = set()
    for k in (16, 20, 24):
        for t in ("1", "4"):
            out = subprocess.run([BIN, "--start", str(LINE), "--count", "5000000", "--k", str(k), "--threads", t],
                                 check=True, capture_output=True, text=True).stdout
            s = json.loads(out)
            sums.add((s["max_glide"], s["max_glide_n"], s["max_peak"]))
    check(len(sums) == 1, f"5 million numbers past the line give one answer for every sieve size and thread count: {sums}")
    print()
    print("ALL PASS" if not failures else f"{len(failures)} FAILED")
    sys.exit(1 if failures else 0)
