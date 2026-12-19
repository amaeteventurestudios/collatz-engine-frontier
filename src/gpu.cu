/* Collatz Engine Frontier: GPU checker (CUDA).
 * Same math as cpu.c (shared core.h / sieve.h) and the same JSON line, so CPU and GPU
 * results can be compared block by block.
 * Usage: cef-gpu --start N --count C [--k 24] [--device D] [--blocks B] */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <cuda_runtime.h>
#include "core.h"
#include "sieve.h"
#include "u128io.h"

#define CK(x) do { cudaError_t e_ = (x); if (e_ != cudaSuccess) { fprintf(stderr, "CUDA error %s at %s:%d\n", cudaGetErrorString(e_), __FILE__, __LINE__); exit(3); } } while (0)
#define TPB 256

struct BlockOut {
  unsigned long long checked, overflows, glide_sum, first_ovf_off;
  unsigned long long best_glide_off, best_peak_off;
  unsigned int best_glide, pad;
  u128 best_peak;
};

__global__ void kern(const uint64_t *__restrict__ surv, uint64_t ns, int k, u128 base0, u128 start, u128 end,
                     uint64_t total, BlockOut *out) {
  __shared__ unsigned long long s_chk[TPB], s_ovf[TPB], s_sum[TPB], s_fo[TPB], s_bgo[TPB], s_bpo[TPB];
  __shared__ unsigned int s_bg[TPB];
  __shared__ u128 s_bp[TPB];
  unsigned long long chk = 0, ovf = 0, sum = 0, fo = ~0ULL, bgo = ~0ULL, bpo = 0;
  unsigned int bg = 0; u128 bp = 0;
  uint64_t stride = (uint64_t)gridDim.x * blockDim.x;
  for (uint64_t idx = (uint64_t)blockIdx.x * blockDim.x + threadIdx.x; idx < total; idx += stride) {
    uint64_t c = idx / ns, i = idx - c * ns;
    u128 n = base0 + ((u128)c << k) + surv[i];
    if (n < start || n >= end) continue;
    unsigned long long off = (unsigned long long)(n - start);
    cef_result r = cef_glide(n);
    chk++;
    if (r.overflow) { ovf++; if (off < fo) fo = off; continue; }
    sum += r.glide;
    if (r.glide > bg || (r.glide == bg && off < bgo)) { bg = r.glide; bgo = off; }
    if (r.peak > bp) { bp = r.peak; bpo = off; }
  }
  int t = threadIdx.x;
  s_chk[t] = chk; s_ovf[t] = ovf; s_sum[t] = sum; s_fo[t] = fo; s_bg[t] = bg; s_bgo[t] = bgo; s_bp[t] = bp; s_bpo[t] = bpo;
  __syncthreads();
  for (int h = TPB / 2; h > 0; h >>= 1) {
    if (t < h) {
      int u = t + h;
      s_chk[t] += s_chk[u]; s_ovf[t] += s_ovf[u]; s_sum[t] += s_sum[u];
      if (s_fo[u] < s_fo[t]) s_fo[t] = s_fo[u];
      if (s_bg[u] > s_bg[t] || (s_bg[u] == s_bg[t] && s_bgo[u] < s_bgo[t])) { s_bg[t] = s_bg[u]; s_bgo[t] = s_bgo[u]; }
      if (s_bp[u] > s_bp[t]) { s_bp[t] = s_bp[u]; s_bpo[t] = s_bpo[u]; }
    }
    __syncthreads();
  }
  if (t == 0) {
    BlockOut o; o.checked = s_chk[0]; o.overflows = s_ovf[0]; o.glide_sum = s_sum[0]; o.first_ovf_off = s_fo[0];
    o.best_glide = s_bg[0]; o.best_glide_off = s_bgo[0]; o.best_peak = s_bp[0]; o.best_peak_off = s_bpo[0]; o.pad = 0;
    out[blockIdx.x] = o;
  }
}

static double now(void) { struct timespec ts; clock_gettime(CLOCK_MONOTONIC, &ts); return ts.tv_sec + ts.tv_nsec * 1e-9; }

int main(int argc, char **argv) {
  u128 start = 0; uint64_t count = 0; int k = 24, dev = 0, blocks = 0;
  for (int i = 1; i < argc; i++) {
    if (!strcmp(argv[i], "--start") && i + 1 < argc) { if (!cef_parse_u128(argv[++i], &start)) { fprintf(stderr, "bad start\n"); return 2; } }
    else if (!strcmp(argv[i], "--count") && i + 1 < argc) count = strtoull(argv[++i], 0, 10);
    else if (!strcmp(argv[i], "--k") && i + 1 < argc) k = atoi(argv[++i]);
    else if (!strcmp(argv[i], "--device") && i + 1 < argc) dev = atoi(argv[++i]);
    else if (!strcmp(argv[i], "--blocks") && i + 1 < argc) blocks = atoi(argv[++i]);
    else { fprintf(stderr, "unknown arg %s\n", argv[i]); return 2; }
  }
  if (start < 2 || count == 0 || k < 2 || k > 34) { fprintf(stderr, "need --start >= 2, --count > 0, 2 <= k <= 34\n"); return 2; }
  CK(cudaSetDevice(dev));
  cudaDeviceProp prop; CK(cudaGetDeviceProperties(&prop, dev));
  if (blocks <= 0) blocks = prop.multiProcessorCount * 32;

  double t0 = now();
  uint64_t *surv; uint64_t ns = cef_build_sieve(k, start, &surv);
  double t1 = now();

  u128 end = start + count, mod = (u128)1 << k, base0 = start - (start % mod);
  uint64_t chunks = (uint64_t)((end - base0 + mod - 1) / mod);
  uint64_t total = chunks * ns;

  uint64_t *d_surv; BlockOut *d_out;
  CK(cudaMalloc(&d_surv, ns * sizeof(uint64_t)));
  CK(cudaMemcpy(d_surv, surv, ns * sizeof(uint64_t), cudaMemcpyHostToDevice));
  CK(cudaMalloc(&d_out, (size_t)blocks * sizeof(BlockOut)));
  double t2 = now();
  kern<<<blocks, TPB>>>(d_surv, ns, k, base0, start, end, total, d_out);
  CK(cudaGetLastError());
  CK(cudaDeviceSynchronize());
  double t3 = now();
  BlockOut *h = (BlockOut *)malloc((size_t)blocks * sizeof(BlockOut));
  CK(cudaMemcpy(h, d_out, (size_t)blocks * sizeof(BlockOut), cudaMemcpyDeviceToHost));

  unsigned long long checked = 0, overflows = 0, gsum = 0, fo = ~0ULL, bgo = ~0ULL, bpo = 0; unsigned int bg = 0; u128 bp = 0;
  for (int b = 0; b < blocks; b++) {
    checked += h[b].checked; overflows += h[b].overflows; gsum += h[b].glide_sum;
    if (h[b].first_ovf_off < fo) fo = h[b].first_ovf_off;
    if (h[b].best_glide > bg || (h[b].best_glide == bg && h[b].best_glide_off < bgo)) { bg = h[b].best_glide; bgo = h[b].best_glide_off; }
    if (h[b].best_peak > bp) { bp = h[b].best_peak; bpo = h[b].best_peak_off; }
  }
  char s_start[48], s_end[48], s_bgn[48], s_bp[48], s_bpn[48], s_of[48];
  cef_fmt_u128(start, s_start); cef_fmt_u128(end - 1, s_end); cef_fmt_u128(bg ? start + bgo : 0, s_bgn);
  cef_fmt_u128(bp, s_bp); cef_fmt_u128(bp ? start + bpo : 0, s_bpn); cef_fmt_u128(overflows ? start + fo : 0, s_of);
  double secs = t3 - t2;
  printf("{\"tool\":\"cef-gpu\",\"start\":\"%s\",\"end\":\"%s\",\"count\":%llu,\"k\":%d,\"sieve_survivors\":%llu,"
         "\"checked_directly\":%llu,\"overflows\":%llu,\"first_overflow\":\"%s\",\"glide_sum\":%llu,"
         "\"max_glide\":%u,\"max_glide_n\":\"%s\",\"max_peak\":\"%s\",\"max_peak_n\":\"%s\","
         "\"sieve_seconds\":%.3f,\"check_seconds\":%.3f,\"numbers_per_second\":%.0f,\"gpu\":\"%s\"}\n",
         s_start, s_end, (unsigned long long)count, k, (unsigned long long)ns, checked, overflows, s_of, gsum,
         bg, s_bgn, s_bp, s_bpn, t1 - t0, secs, secs > 0 ? (double)count / secs : 0.0, prop.name);
  cudaFree(d_surv); cudaFree(d_out); free(surv); free(h);
  return 0;
}
