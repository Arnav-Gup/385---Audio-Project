#ifndef VOICELAB_USB_INPUT_H
#define VOICELAB_USB_INPUT_H
#include "audio_driver.h"
typedef struct { uint8_t previous[6]; } usb_keyboard_state;
/* Dispatch a standard 8-byte USB HID boot keyboard report to the audio UI. */
int usb_input_report(usb_keyboard_state *state, audio_device *dev, const uint8_t report[8]);
#endif
