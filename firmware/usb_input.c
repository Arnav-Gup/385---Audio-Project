#include "usb_input.h"
#include "ui.h"
int usb_input_report(usb_keyboard_state *state, audio_device *dev, const uint8_t report[8])
{
    unsigned i,j;
    int result=0;
    /* HID error/rollover reports do not release previously held keys. */
    for (i=2;i<8;++i) if (report[i] >= 1 && report[i] <= 3) return -1;
    for (i=2;i<8;++i) {
        uint8_t key=report[i];
        char ascii=0;
        int held=0;
        for (j=0;j<6;++j) if (state->previous[j]==key) held=1;
        for (j=2;j<i;++j) if (report[j]==key) held=1;
        if (!key || held) continue;
        switch (key) {
        case 0x1e: ascii='1'; break;
        case 0x23: ascii='6'; break;
        case 0x24: ascii='7'; break;
        case 0x1f: ascii='2'; break;
        case 0x2e: ascii='+'; break;
        case 0x2d: ascii='-'; break;
        case 0x2f: ascii='['; break;
        case 0x30: ascii=']'; break;
        case 0x10: ascii='m'; break;
        case 0x06: ascii='c'; break;
        case 0x19: ascii='v'; break;
        case 0x17: ascii='t'; break;
        case 0x08: ascii='e'; break;
        case 0x07: ascii='d'; break;
        case 0x11: ascii='n'; break;
        case 0x04: ascii='a'; break;
        case 0x0f: ascii='l'; break;
        case 0x0b: ascii='h'; break;
        case 0x20: ascii='3'; break;
        case 0x21: ascii='4'; break;
        case 0x22: ascii='5'; break;
        case 0x15: ascii='r'; break;
        case 0x13: ascii='p'; break;
        case 0x1b: ascii='x'; break;
        default: break;
        }
        if (ascii && ui_key(dev,ascii)) result=-2;
    }
    for (i=0;i<6;++i) state->previous[i]=report[i+2];
    return result;
}
