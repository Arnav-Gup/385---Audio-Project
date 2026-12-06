#include "ui.h"
#include "filter_presets.h"
int ui_key(audio_device *dev, char key)
{
    unsigned volume = audio_read(dev, AUDIO_VOLUME) & 255u;
    switch (key) {
    case '1': return audio_set_mode(dev, 0);
    case '2': return audio_set_mode(dev, 1);
    case '+': case '=': audio_set_volume(dev, volume > 247 ? 255 : volume+8); break;
    case '-': audio_set_volume(dev, volume < 8 ? 0 : volume-8); break;
    case 'm': case 'M': audio_toggle_mute(dev); break;
    case 'e': case 'E': audio_write(dev, AUDIO_CONTROL, AUDIO_ENABLE); break;
    case 'd': case 'D': audio_write(dev, AUDIO_CONTROL, AUDIO_MUTE); break;
    case 'l': case 'L': return audio_load_filter(dev, filter_lowpass, 100000);
    case 'h': case 'H': return audio_load_filter(dev, filter_highpass, 100000);
    default: break;
    }
    return 0;
}
