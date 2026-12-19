#ifndef CEF_U128IO_H
#define CEF_U128IO_H
#include <stdio.h>
#include <string.h>
#include "core.h"
static int cef_parse_u128(const char *s, u128 *out) {
  u128 v = 0; if (!*s) return 0;
  for (; *s; s++) {
    if (*s == '_' || *s == ',') continue;
    if (*s < '0' || *s > '9') return 0;
    u128 nv = v * 10 + (u128)(*s - '0');
    if (nv / 10 != v && v) return 0;
    v = nv;
  }
  *out = v; return 1;
}
static void cef_fmt_u128(u128 v, char *buf) {
  char t[48]; int i = 0;
  if (!v) { strcpy(buf, "0"); return; }
  while (v) { t[i++] = (char)('0' + (int)(v % 10)); v /= 10; }
  for (int j = 0; j < i; j++) buf[j] = t[i - 1 - j];
  buf[i] = 0;
}
#endif
