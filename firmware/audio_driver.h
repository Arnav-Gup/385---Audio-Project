#ifndef AUDIO_DRIVER_H
#define AUDIO_DRIVER_H
#include <stdint.h>
#include <stddef.h>

enum {
    AUDIO_CONTROL=0x00, AUDIO_MODE=0x04, AUDIO_VOLUME=0x08,
    AUDIO_STATUS=0x18, AUDIO_INPUT_LEVEL=0x1c, AUDIO_OUTPUT_LEVEL=0x20,
    AUDIO_DEADLINE_MISSES=0x24, AUDIO_COEFF_BASE=0x40,
    AUDIO_ENABLE=1, AUDIO_MUTE=2, AUDIO_BUSY=1
};
typedef struct { uintptr_t base; } audio_device;
uint32_t audio_read(const audio_device *dev, unsigned offset);
void audio_write(const audio_device *dev, unsigned offset, uint32_t value);
int audio_load_filter(audio_device *dev, const int16_t taps[16], unsigned timeout_polls);
int audio_initialize(audio_device *dev, uintptr_t base);
int audio_set_mode(audio_device *dev, unsigned mode);
void audio_set_volume(audio_device *dev, unsigned volume);
void audio_toggle_mute(audio_device *dev);
#endif
