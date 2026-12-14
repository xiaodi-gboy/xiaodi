#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
enum { RC_STRIP_WIDTH = 1536, RC_STRIP_HEIGHT = 176 };
// A null text requests a rounded fill. Otherwise draw a centred, scaled label.
// All text pointers live only for the duration of the synchronous call.
typedef void (*RCPaint)(int x,int y,int w,int h,int size,uint32_t rgb,const char *text);
// 13 pool digits and hand counts in engine seat order (self, next, previous).
// Plays and recommendations use the same rank notation as rc_analyze.
void rc_strip(RCPaint paint,const int32_t *pool,const int32_t *counts,
              int first,int turn,const char *plays,const char *suggestions,const char *status);
#ifdef __cplusplus
}
#endif
