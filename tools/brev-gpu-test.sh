#!/usr/bin/env bash
# Rents one GPU on Brev, proves the GPU checker gives the same answers as the CPU checker on the
# same numbers past the world line, measures its speed, prints a summary, and deletes the GPU.
# Run from any machine with direct internet (e.g. the Hetzner server):
#   bash frontier/tools/brev-gpu-test.sh            (default GPU type: massedcompute_L40S)
#   GPU_TYPE=hyperstack_H100 bash frontier/tools/brev-gpu-test.sh
set -euo pipefail
GPU_TYPE=${GPU_TYPE:-massedcompute_L40S}
NAME=cef-gpu-$(date +%s)
HERE=$(cd "$(dirname "$0")/.." && pwd)            # the frontier folder

if ! command -v brev >/dev/null; then
  echo "installing the Brev command line tool..."
  bash <(curl -fsSL https://raw.githubusercontent.com/brevdev/brev-cli/main/bin/install-latest.sh) >/dev/null
  hash -r
fi
brev ls >/dev/null 2>&1 || { echo; echo "Brev isn't logged in. Run:  brev login --api-key <your key>   then run this again."; exit 1; }

cleanup() { echo "deleting the GPU machine $NAME..."; brev delete "$NAME" >/dev/null 2>&1 || echo "!! could not delete $NAME: delete it at brev.nvidia.com"; }
trap cleanup EXIT

echo "renting one $GPU_TYPE (a few minutes)..."
brev create "$NAME" --type "$GPU_TYPE" --startup-script 'sudo shutdown -h +120' >/dev/null
tar czf /tmp/cef-frontier.tgz -C "$HERE" --exclude=bin --exclude=log --exclude=state.json --exclude=chip src tests runner Makefile
brev copy /tmp/cef-frontier.tgz "$NAME":cef.tgz >/dev/null

cat > /tmp/cef-remote.sh <<'REMOTE'
set -e
mkdir -p ~/cef && tar xzf ~/cef.tgz -C ~/cef && cd ~/cef
export PATH=$PATH:/usr/local/cuda/bin
if ! command -v nvcc >/dev/null; then
  sudo apt-get update -qq && sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq nvidia-cuda-toolkit build-essential >/dev/null
fi
make -s bin/cef-cpu
make -s bin/cef-gpu 2>/dev/null || make -s bin/cef-gpu NVFLAGS="-O3 -arch=sm_80"   # older nvcc: sm_80 code runs on all 8.x GPUs
echo "GPU: $(nvidia-smi --query-gpu=name --format=csv,noheader | head -1); CPU cores: $(nproc); nvcc: $(nvcc --version | tail -1)"
echo "== known-number tests (CPU checker) =="; python3 tests/test_known.py | tail -1
L=2392312122059207475200
S2=$(python3 -c "print($L + 2**36)")
echo "== same 68.7 billion numbers past the line on CPU and GPU =="
./bin/cef-cpu --start $L --count 68719476736 --k 24 > cpu.json
./bin/cef-gpu --start $L --count 68719476736 --k 24 > gpu.json
python3 - <<'PY'
import json
c, g = json.load(open("cpu.json")), json.load(open("gpu.json"))
keys = ["count", "sieve_survivors", "overflows", "glide_sum", "max_glide", "max_glide_n", "max_peak", "max_peak_n"]
bad = [k for k in keys if str(c.get(k)) != str(g.get(k))]
print("MATCH" if not bad else "MISMATCH in " + ", ".join(bad))
for k in keys: print(f"  {k:16} cpu={c.get(k)}  gpu={g.get(k)}")
print(f"  speed: cpu {c['numbers_per_second']:.3e}/s   gpu {g['numbers_per_second']:.3e}/s")
PY
echo "== GPU speed on 1.1 trillion numbers =="
./bin/cef-gpu --start $S2 --count 1099511627776 --k 24 | python3 -c "import json,sys; d=json.load(sys.stdin); print(f\"  {d['numbers_per_second']:.3e} numbers/s, longest climb {d['max_glide']} at {d['max_glide_n']}, overflows {d['overflows']}\")"
REMOTE
brev copy /tmp/cef-remote.sh "$NAME":cef-remote.sh >/dev/null
echo "building and testing on the GPU..."
brev exec "$NAME" "bash cef-remote.sh" 2>&1 | grep -v "waiting for SSH" | tee /tmp/cef-gpu-result.txt
echo; echo "=== done (copy of the result: /tmp/cef-gpu-result.txt) ==="
