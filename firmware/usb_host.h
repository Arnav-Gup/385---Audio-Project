#ifndef VOICELAB_USB_HOST_H
#define VOICELAB_USB_HOST_H

#include "usb_input.h"

/* The caller invokes poll once per millisecond from the application loop. */
void usb_host_init(void);
void usb_host_poll(audio_device *audio);
/* Print a bus snapshot on UART when requested by the user. */
void usb_host_print_status(void);

#endif
