#ifndef FILTER_PRESETS_H
#define FILTER_PRESETS_H
#include <stdint.h>
/* Q1.15, tap 0 multiplies newest sample. Simple bring-up presets. */
static const int16_t filter_lowpass[16] = {
    2048,2048,2048,2048,2048,2048,2048,2048,
    2048,2048,2048,2048,2048,2048,2048,2048
};
static const int16_t filter_highpass[16] = {
    30720,-2048,-2048,-2048,-2048,-2048,-2048,-2048,
    -2048,-2048,-2048,-2048,-2048,-2048,-2048,-2048
};
#endif
