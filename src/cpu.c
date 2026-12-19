/* Collatz Engine Frontier: CPU checker.
 * Usage: cef-cpu --start N --count C [--k 24] [--threads T] [--list]
 * Checks every n in [start, start+count) and prints one JSON line.
 * --list also prints one line per checked (non-sieved) n: "n glide peak" (for tests). */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <omp.h>
#include "core.h"
#include "sieve.h"
#include "u128io.h"

int main(int argc, char **argv) {
  u128 start = 0; uint64_t count = 0; int k = 24, threads = 0, list = 0;
  for (int i = 1; i < argc; i++) {
    if (!strcmp(argv[i], "--start") && i + 1 < argc) { if (!cef_parse_u128(argv[++i], &start)) { fprintf(stderr, "bad start\n"); return 2; } }
    else if (!strcmp(argv[i], "--count") && i + 1 < argc) count = strtoull(argv[++i], 0, 10);
    else if (!strcmp(argv[i], "--k") && i + 1 < argc) k = atoi(argv[++i]);
    else if (!strcmp(argv[i], "--threads") && i + 1 < argc) threads = atoi(argv[++i]);
    else if (!strcmp(argv[i], "--list")) list = 1;
    else { fprintf(stderr, "unknown arg %s\n", argv[i]); return 2; }
  }
  if (start < 2 || count == 0 || k < 2 || k > 34) { fprintf(stderr, "need --start >= 2, --count > 0, 2 <= k <= 34\n"); return 2; }
  if (threads > 0) omp_set_num_threads(threads);

  double t0 = omp_get_wtime();
  uint64_t *surv; uint64_t ns = cef_build_sieve(k, start, &surv);
  double t1 = omp_get_wtime();

  u128 end = start + count;              /* exclusive */
  u128 mod = (u128)1 << k;
  u128 base0 = start - (start % mod);
  uint64_t chunks = (uint64_t)((end - base0 + mod - 1) / mod);

  uint64_t checked = 0, overflows = 0, sum_glide = 0;
  uint32_t best_glide = 0; u128 best_glide_n = 0;
  u128 best_peak = 0, best_peak_n = 0;
  u128 ovf_first = 0;

  #pragma omp parallel
  {
    uint64_t l_checked = 0, l_ovf = 0, l_sum = 0; uint32_t l_bg = 0; u128 l_bgn = 0, l_bp = 0, l_bpn = 0, l_of = 0;
    #pragma omp for schedule(dynamic, 1)
    for (uint64_t c = 0; c < chunks; c++) {
      u128 base = base0 + (u128)c * mod;
      for (uint64_t i = 0; i < ns; i++) {
        u128 n = base + surv[i];
        if (n < start) continue;
        if (n >= end) break;
        cef_result r = cef_glide(n);
        l_checked++;
        if (r.overflow) { l_ovf++; if (!l_of || n < l_of) l_of = n; continue; }
        l_sum += r.glide;
        if (r.glide > l_bg || (r.glide == l_bg && n < l_bgn)) { l_bg = r.glide; l_bgn = n; }
        if (r.peak > l_bp) { l_bp = r.peak; l_bpn = n; }
        if (list) {
          char a[48], b[48]; cef_fmt_u128(n, a); cef_fmt_u128(r.peak, b);
          #pragma omp critical
          printf("L %s %u %s\n", a, r.glide, b);
        }
      }
    }
    #pragma omp critical
    {
      checked += l_checked; overflows += l_ovf; sum_glide += l_sum;
      if (l_bg > best_glide || (l_bg == best_glide && l_bg && l_bgn < best_glide_n)) { best_glide = l_bg; best_glide_n = l_bgn; }
      if (l_bp > best_peak) { best_peak = l_bp; best_peak_n = l_bpn; }
      if (l_of && (!ovf_first || l_of < ovf_first)) ovf_first = l_of;
    }
  }
  double t2 = omp_get_wtime();
  char s_start[48], s_end[48], s_bgn[48], s_bp[48], s_bpn[48], s_of[48];
  cef_fmt_u128(start, s_start); cef_fmt_u128(end - 1, s_end); cef_fmt_u128(best_glide_n, s_bgn);
  cef_fmt_u128(best_peak, s_bp); cef_fmt_u128(best_peak_n, s_bpn); cef_fmt_u128(ovf_first, s_of);
  double secs = t2 - t1;
  printf("{\"tool\":\"cef-cpu\",\"start\":\"%s\",\"end\":\"%s\",\"count\":%llu,\"k\":%d,\"sieve_survivors\":%llu,"
         "\"checked_directly\":%llu,\"overflows\":%llu,\"first_overflow\":\"%s\",\"glide_sum\":%llu,"
         "\"max_glide\":%u,\"max_glide_n\":\"%s\",\"max_peak\":\"%s\",\"max_peak_n\":\"%s\","
         "\"sieve_seconds\":%.3f,\"check_seconds\":%.3f,\"numbers_per_second\":%.0f,\"threads\":%d}\n",
         s_start, s_end, (unsigned long long)count, k, (unsigned long long)ns,
         (unsigned long long)checked, (unsigned long long)overflows, s_of, (unsigned long long)sum_glide,
         best_glide, s_bgn, s_bp, s_bpn, t1 - t0, secs, secs > 0 ? (double)count / secs : 0.0, omp_get_max_threads());
  free(surv);
  return 0;
}
