#include "ui.h"
#include "filter_presets.h"
int ui_key(audio_device *dev, char key)
{
    unsigned volume = audio_read(dev, AUDIO_VOLUME) & 255u;
    switch (key) {
    case '1': return audio_set_mode(dev, 0);
    case '2': return audio_set_mode(dev, 1);
    case '6': return audio_set_mode(dev, 2);
    case '7': return audio_set_mode(dev, 3);
    case '+': case '=': audio_set_volume(dev, volume > 247 ? 255 : volume+8); break;
    case '-': audio_set_volume(dev, volume < 8 ? 0 : volume-8); break;
    case 'm': case 'M': audio_toggle_mute(dev); break;
    case 'c': case 'C': audio_write(dev, AUDIO_CONTROL, audio_read(dev, AUDIO_CONTROL) ^ AUDIO_CLEAN); break;
    case 'n': case 'N': audio_write(dev, AUDIO_CONTROL, audio_read(dev, AUDIO_CONTROL) ^ AUDIO_NOISE); break;
    case 'a': case 'A': audio_write(dev, AUDIO_CONTROL, audio_read(dev, AUDIO_CONTROL) ^ AUDIO_LMS); break;
    case 'e': case 'E': audio_write(dev, AUDIO_CONTROL,
        (audio_read(dev, AUDIO_CONTROL) & (AUDIO_CLEAN|AUDIO_NOISE|AUDIO_LMS)) | AUDIO_ENABLE); break;
    case 'd': case 'D': audio_write(dev, AUDIO_CONTROL,
        (audio_read(dev, AUDIO_CONTROL) & (AUDIO_CLEAN|AUDIO_NOISE|AUDIO_LMS)) | AUDIO_MUTE); break;
    case '3': case '4': case '5':
        if (audio_read(dev,AUDIO_CLIP_STATUS)&(AUDIO_CLIP_RECORDING|AUDIO_CLIP_PLAYING)) return -1;
        audio_write(dev, AUDIO_CLIP_SLOT, (unsigned)(key-'3'));
        break;
    case 'r': case 'R': {
        uint32_t status=audio_read(dev,AUDIO_CLIP_STATUS);
        unsigned slot;
        if (status & AUDIO_CLIP_RECORDING) {
            audio_write(dev,AUDIO_CLIP_COMMAND,1u); /* Stop; the current sample edge is included. */
            break;
        }
        if (status & AUDIO_CLIP_PLAYING) return -1;
        for (slot=0; slot<3; ++slot) if (!(status & (1u<<slot))) break;
        if (slot==3) return -1; /* Never overwrite a saved clip implicitly. */
        audio_write(dev,AUDIO_CLIP_SLOT,slot);
        audio_write(dev,AUDIO_CLIP_COMMAND,1u);
        break;
    }
    case 'p': case 'P': {
        unsigned slot=audio_read(dev,AUDIO_CLIP_SELECTED)&3u;
        uint32_t control=audio_read(dev,AUDIO_CONTROL);
        uint32_t status=audio_read(dev,AUDIO_CLIP_STATUS);
        if ((status&(AUDIO_CLIP_RECORDING|AUDIO_CLIP_PLAYING)) ||
            !(audio_read(dev,AUDIO_CLIP_OCCUPANCY)&(1u<<slot))) return -1;
        audio_write(dev,AUDIO_CONTROL,control|AUDIO_ENABLE); /* Preserve user mute. */
        audio_write(dev,AUDIO_CLIP_COMMAND,2u);
        break;
    }
    case 'x': case 'X':
        if (audio_read(dev,AUDIO_CLIP_STATUS)&(AUDIO_CLIP_RECORDING|AUDIO_CLIP_PLAYING)) return -1;
        audio_write(dev,AUDIO_CLIP_COMMAND,4u); break;
    case 'l': case 'L': return audio_load_filter(dev, filter_lowpass, 100000);
    case 'h': case 'H': return audio_load_filter(dev, filter_highpass, 100000);
    default: break;
    }
    return 0;
}
