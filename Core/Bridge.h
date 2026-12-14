#pragma once
#include "Strip.h"
#ifdef __cplusplus
extern "C" {
#endif
// Opening means the first play must include rank 3. See decodeRules for
// variant flags. Bit 14 disables advice but keeps public counts available.
const char *rc_analyze(const char *modelDir,const char *initial,const char *actions,
                     int firstSeat,int firstRound,int flags,int bombPay,int multiplier,
                     int sampleLimit,int milliseconds);
#ifdef __cplusplus
}
#endif
