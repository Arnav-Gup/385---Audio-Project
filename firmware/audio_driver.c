#include "audio_driver.h"
#include "filter_presets.h"
#include "xil_io.h"

uint32_t audio_read(const audio_device *dev, unsigned offset)
{
    return Xil_In32(dev->base + offset);
}
void audio_write(const audio_device *dev, unsigned offset, uint32_t value)
{
    Xil_Out32(dev->base + offset, value);
}
int audio_set_mode(audio_device *dev, unsigned mode)
{
    if (mode > 7) return -1; /* Bit mask: FIR=1, Robot=2, Echo=4; combinations stack. */
    audio_write(dev, AUDIO_MODE, mode);
    return audio_read(dev, AUDIO_MODE) == mode ? 0 : -1;
}
void audio_set_volume(audio_device *dev, unsigned volume)
{
    audio_write(dev, AUDIO_VOLUME, volume > 255 ? 255 : volume);
}
void audio_set_playback_speed(audio_device *dev, unsigned speed_code)
{
    audio_write(dev, AUDIO_PLAYBACK_SPEED,
        speed_code > AUDIO_SPEED_MAX ? AUDIO_SPEED_MAX : speed_code);
}
void audio_toggle_mute(audio_device *dev)
{
    audio_write(dev, AUDIO_CONTROL, audio_read(dev, AUDIO_CONTROL) ^ AUDIO_MUTE);
}
int audio_load_filter(audio_device *dev, const int16_t taps[16], unsigned timeout_polls)
{
    uint32_t saved_control = audio_read(dev, AUDIO_CONTROL);
    unsigned i;
    audio_write(dev, AUDIO_CONTROL,
        (saved_control & (AUDIO_CLEAN|AUDIO_NOISE|AUDIO_LMS|AUDIO_COMPRESS|AUDIO_REVERB)) | AUDIO_MUTE);
    while (audio_read(dev, AUDIO_STATUS) & AUDIO_BUSY) {
        if (timeout_polls == 0) return -1; /* Remain disabled/muted on failure. */
        --timeout_polls;
    }
    for (i=0; i<16; ++i) {
        audio_write(dev, AUDIO_COEFF_BASE + 4*i, (uint16_t)taps[i]);
        if ((uint16_t)audio_read(dev, AUDIO_COEFF_BASE + 4*i) != (uint16_t)taps[i])
            return -2; /* Keep partially updated bank disabled. */
    }
    audio_write(dev, AUDIO_CONTROL,
        saved_control & (AUDIO_ENABLE | AUDIO_MUTE | AUDIO_CLEAN | AUDIO_NOISE | AUDIO_LMS | AUDIO_COMPRESS | AUDIO_REVERB));
    return 0;
}
int audio_initialize(audio_device *dev, uintptr_t base)
{
    dev->base = base;
    audio_write(dev, AUDIO_CONTROL, AUDIO_MUTE);
    audio_set_volume(dev, 128);
    if (audio_set_mode(dev, 0) || audio_load_filter(dev, filter_lowpass, 100000)) return -1;
    /* Stay disabled/muted until the user presses E after board checks. */
    return 0;
}
