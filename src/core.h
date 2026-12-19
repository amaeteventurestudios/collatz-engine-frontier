/* Collatz Engine Frontier: shared core (CPU and GPU).
 *
 * Checks that every n in a block falls below its own starting value.
 * That is enough to prove n reaches 1 ONLY IF every smaller number is
 * already known to reach 1, so blocks must be run in order from a line
 * below which everything is verified.
 *
 * Steps are counted the standard way: 3n+1 is one step, each halving is one step.
 */
#ifndef CEF_CORE_H
#define CEF_CORE_H
#include <stdint.h>

#ifdef __CUDACC__
#define CEF_FN __host__ __device__ static inline
#else
#define CEF_FN static inline
#endif

typedef unsigned __int128 u128;

#define CEF_U128_MAX (~(u128)0)
/* 3x+1 overflows u128 when x > (MAX-1)/3 */
#define CEF_TRIPLE_LIMIT ((CEF_U128_MAX - 1) / 3)

typedef struct {
  uint32_t glide;    /* steps until the value first drops below n */
  uint32_t overflow; /* 1 if the path left 128-bit range: must be rechecked with big numbers */
  u128 peak;         /* highest value reached before dropping below n */
} cef_result;

CEF_FN int cef_ctz128(u128 x) {
  uint64_t lo = (uint64_t)x;
  if (lo) {
#ifdef __CUDA_ARCH__
    return __ffsll((long long)lo) - 1;
#else
    return __builtin_ctzll(lo);
#endif
  }
  uint64_t hi = (uint64_t)(x >> 64);
#ifdef __CUDA_ARCH__
  return 64 + __ffsll((long long)hi) - 1;
#else
  return 64 + __builtin_ctzll(hi);
#endif
}

/* Follow n until it falls below n. n must be > 1. */
CEF_FN cef_result cef_glide(u128 n) {
  cef_result r;
  r.glide = 0; r.overflow = 0; r.peak = n;
  u128 x = n;
  while (x >= n) {
    if (x & 1) {
      if (x > CEF_TRIPLE_LIMIT) { r.overflow = 1; return r; }
      x = 3 * x + 1;
      r.glide++;
      if (x > r.peak) r.peak = x;
    }
    int s = cef_ctz128(x);
    u128 y = x >> s;
    if (y >= n) { x = y; r.glide += (uint32_t)s; }
    else {
      while (x >= n) { x >>= 1; r.glide++; }
    }
  }
  return r;
}
#endif
