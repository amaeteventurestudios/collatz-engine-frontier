#!/usr/bin/env python3
"""Collatz Engine Frontier runner.

Checks blocks in order, starting exactly at the world line, and never skips ahead.
For each finished block it:
  1. appends one JSON line to log/YYYY-MM-DD.jsonl (the public logbook),
  2. updates state.json (where to start next),
  3. sends progress and any new record to the site's database, if keys are set.

Usage:
  python3 runner/run.py --checker bin/cef-cpu [--block 68719476736] [--k 24] [--hours 0]
Environment (optional, for the live page):
  SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY
  CEF_MACHINE  short label shown on the page, e.g. "server" or "gpu"
Stops on any overflow or error: a block is only logged when every number in it was checked.
"""
import argparse, datetime, json, os, subprocess, sys, time, urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LINE = 2075 * 2**60  # 2,392,312,122,059,207,475,200: all n below it verified (Barina, 2025)
DATA = os.environ.get("CEF_DATA", ROOT)  # keep state + logs outside the code folder on servers
STATE = os.path.join(DATA, "state.json")
LOGDIR = os.path.join(DATA, "log")


def full_path(n):
    """Steps to 1 and highest point, for a standout (slow, exact)."""
    x, steps, peak = n, 0, n
    while x != 1:
        x = 3 * x + 1 if x & 1 else x >> 1
        steps += 1
        if x > peak:
            peak = x
    return steps, peak


def load_state():
    if os.path.exists(STATE):
        with open(STATE) as f:
            return json.load(f)
    return {"next": str(LINE), "checked": "0", "blocks": 0, "best_glide": 0, "best_glide_n": None,
            "best_peak": "0", "best_peak_n": None, "started_at": None}


def save_state(st):
    tmp = STATE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(st, f, indent=1)
    os.replace(tmp, STATE)


def supabase(path, payload, method="POST", prefer="resolution=merge-duplicates"):
    url = os.environ.get("SUPABASE_URL") or os.environ.get("NEXT_PUBLIC_SUPABASE_URL")
    key = os.environ.get("SUPABASE_SERVICE_ROLE_KEY")
    if not url or not key:
        return
    req = urllib.request.Request(url.rstrip("/") + "/rest/v1/" + path, data=json.dumps(payload).encode(), method=method,
                                 headers={"apikey": key, "Authorization": "Bearer " + key,
                                          "Content-Type": "application/json", "Prefer": prefer})
    try:
        urllib.request.urlopen(req, timeout=20).read()
    except Exception as e:  # the run never stops because the page is down
        print("database update failed:", e, file=sys.stderr)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--checker", required=True)
    ap.add_argument("--block", type=int, default=2**36)
    ap.add_argument("--k", type=int, default=24)
    ap.add_argument("--hours", type=float, default=0, help="stop after this many hours (0 = never)")
    a = ap.parse_args()
    machine = os.environ.get("CEF_MACHINE", "server")
    os.makedirs(LOGDIR, exist_ok=True)
    st = load_state()
    if st["started_at"] is None:
        st["started_at"] = datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds")
    deadline = time.time() + a.hours * 3600 if a.hours else None
    while deadline is None or time.time() < deadline:
        start = int(st["next"])
        out = subprocess.run([a.checker, "--start", str(start), "--count", str(a.block), "--k", str(a.k)],
                             capture_output=True, text=True)
        if out.returncode != 0:
            sys.exit("checker failed: " + out.stderr.strip())
        r = json.loads(out.stdout.strip().splitlines()[-1])
        if int(r["start"]) != start or int(r["end"]) != start + a.block - 1:
            sys.exit("checker answered for the wrong block; stopping")
        if r["overflows"]:
            sys.exit(f"overflow at {r['first_overflow']}: needs a big-number recheck before going on; stopping")
        now = datetime.datetime.now(datetime.timezone.utc)
        r["machine"] = machine
        r["finished_at"] = now.isoformat(timespec="seconds")
        new_records = []
        if r["max_glide"] > st["best_glide"]:
            n = int(r["max_glide_n"]); steps, peak = full_path(n)
            st["best_glide"], st["best_glide_n"] = r["max_glide"], str(n)
            new_records.append({"kind": "longest_climb", "n": str(n), "climb_steps": r["max_glide"],
                                "steps_to_1": steps, "peak": str(peak)})
        if int(r["max_peak"]) > int(st["best_peak"]):
            n = int(r["max_peak_n"]); steps, peak = full_path(n)
            st["best_peak"], st["best_peak_n"] = r["max_peak"], str(n)
            g = r["max_glide"] if r["max_glide_n"] == r["max_peak_n"] else None
            new_records.append({"kind": "highest_peak", "n": str(n), "climb_steps": g,
                                "steps_to_1": steps, "peak": str(peak)})
        r["new_records"] = new_records
        with open(os.path.join(LOGDIR, now.strftime("%Y-%m-%d") + ".jsonl"), "a") as f:
            f.write(json.dumps(r, separators=(",", ":")) + "\n")
        st["next"] = str(start + a.block)
        st["checked"] = str(int(st["checked"]) + a.block)
        st["blocks"] += 1
        st["last_rate"] = r["numbers_per_second"]
        st["updated_at"] = r["finished_at"]
        save_state(st)
        supabase("frontier_state", {"id": "main", "line": str(LINE), "frontier": str(start + a.block - 1),
                                    "checked": st["checked"], "blocks": st["blocks"], "numbers_per_second": r["numbers_per_second"],
                                    "machine": machine, "started_at": st["started_at"], "updated_at": st["updated_at"],
                                    "best_glide": st["best_glide"], "best_glide_n": st["best_glide_n"],
                                    "best_peak": st["best_peak"], "best_peak_n": st["best_peak_n"], "counterexamples": 0})
        for rec in new_records:
            supabase("frontier_records", dict(rec, found_at=r["finished_at"], machine=machine), prefer="return=minimal")
        print(f"{r['finished_at']} block {start}..{start + a.block - 1} ok, {r['numbers_per_second']:.3g}/s,"
              f" climb {r['max_glide']}, records {len(new_records)}", flush=True)


if __name__ == "__main__":
    main()
