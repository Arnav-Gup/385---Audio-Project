#ifndef AUDIO_DRIVER_H
#define AUDIO_DRIVER_H
#include <stdint.h>
#include <stddef.h>

enum {
    AUDIO_CONTROL=0x00, AUDIO_MODE=0x04, AUDIO_VOLUME=0x08,
    AUDIO_CLIP_COMMAND=0x0c, AUDIO_CLIP_SLOT=0x10,
    AUDIO_PLAYBACK_SPEED=0x14,
    AUDIO_STATUS=0x18, AUDIO_INPUT_LEVEL=0x1c, AUDIO_OUTPUT_LEVEL=0x20,
    AUDIO_DEADLINE_MISSES=0x24, AUDIO_CLIP_STATUS=0x28,
    AUDIO_CLIP_DURATION=0x2c, AUDIO_CLIP_OCCUPANCY=0x30,
    AUDIO_CLIP_SELECTED=0x34, AUDIO_CLIP_DURATIONS=0x38, AUDIO_COEFF_BASE=0x40,
    AUDIO_ENABLE=1, AUDIO_MUTE=2, AUDIO_CLEAN=4,
    AUDIO_NOISE=8, AUDIO_LMS=16, AUDIO_COMPRESS=32, AUDIO_REVERB=64, AUDIO_BUSY=1,
    AUDIO_EFFECT_FIR=1, AUDIO_EFFECT_ROBOT=2, AUDIO_EFFECT_ECHO=4,
    AUDIO_SPEED_MIN=0, AUDIO_SPEED_DEFAULT=2, AUDIO_SPEED_MAX=6
};
enum { AUDIO_CLIP_OCC_MASK=7, AUDIO_CLIP_RECORDING=1u<<5,
       AUDIO_CLIP_PLAYING=1u<<6, AUDIO_CLIP_FULL=1u<<7 };
typedef struct { uintptr_t base; } audio_device;
uint32_t audio_read(const audio_device *dev, unsigned offset);
void audio_write(const audio_device *dev, unsigned offset, uint32_t value);
int audio_load_filter(audio_device *dev, const int16_t taps[16], unsigned timeout_polls);
int audio_initialize(audio_device *dev, uintptr_t base);
int audio_set_mode(audio_device *dev, unsigned mode);
void audio_set_volume(audio_device *dev, unsigned volume);
void audio_set_playback_speed(audio_device *dev, unsigned speed_code);
void audio_toggle_mute(audio_device *dev);
#endif
