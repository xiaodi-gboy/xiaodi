#pragma once
#ifdef __cplusplus
extern "C" {
#endif
// Packed 1280 x 591 BGRA. Result valid until next call on this thread.
const char *rc_screen(const unsigned char *pixels);
#ifdef __cplusplus
}
#endif
