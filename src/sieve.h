/* Sieve: residues r mod 2^k whose numbers are proven to drop below their start
 * within k compressed steps, for every n >= nmin. Those are skipped.
 * Sound: a residue is killed only when (a*n + b)/2^j < n holds for all n >= nmin,
 * where a = 3^odd_steps, j = compressed steps taken. */
#ifndef CEF_SIEVE_H
#define CEF_SIEVE_H
#include <stdint.h>
#include <stdlib.h>
#include "core.h"

/* returns number of survivors, fills *out (malloc'd) with surviving residues */
static uint64_t cef_build_sieve(int k, u128 nmin, uint64_t **out) {
  uint64_t size = 1ULL << k, cap = size / 16 + 1024, cnt = 0;
  uint64_t *surv = (uint64_t *)malloc(cap * sizeof(uint64_t));
  for (uint64_t r = 0; r < size; r++) {
    u128 a = 1, b = 0; /* value after j steps = (a*n + b) / 2^j */
    int killed = 0;
    for (int j = 0; j < k; j++) {
      u128 val = ((a * r + b) >> j);
      if (val & 1) { b = 3 * b + ((u128)1 << j); a = 3 * a; }
      int jj = j + 1;
      u128 p = (u128)1 << jj;
      if (a < p) {
        /* need b < (2^jj - a) * nmin */
        u128 d = p - a;
        if (b / d < nmin) { killed = 1; break; }
      }
    }
    if (!killed) {
      if (cnt == cap) { cap *= 2; surv = (uint64_t *)realloc(surv, cap * sizeof(uint64_t)); }
      surv[cnt++] = r;
    }
  }
  *out = surv;
  return cnt;
}
#endif
