#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "audio_driver.h"
#include "filter_presets.h"
#include "ui.h"
#include "usb_input.h"
static uint32_t regs[32];
static unsigned coeff_writes, bad_writes, busy_reads;
static int force_busy;
uint32_t Xil_In32(uintptr_t addr)
{
    if(addr==AUDIO_STATUS) {
        ++busy_reads;
        return force_busy ? 1 : 0;
    }
    return regs[addr/4];
}
void Xil_Out32(uintptr_t addr,uint32_t data)
{
    if(addr>=AUDIO_COEFF_BASE) {
        if((regs[0]&AUDIO_ENABLE) || force_busy) ++bad_writes;
        ++coeff_writes;
    }
    regs[addr/4]=data;
}
int main(void)
{
    audio_device d;
    usb_keyboard_state keyboard={{0}};
    uint8_t report[8]={0};
    assert(audio_initialize(&d,0)==0);
    assert(regs[0]==AUDIO_MUTE && regs[AUDIO_VOLUME/4]==128);
    assert(coeff_writes==16 && bad_writes==0);
    ui_key(&d,'e'); assert(regs[0]==AUDIO_ENABLE);
    ui_key(&d,'2'); assert(regs[AUDIO_MODE/4]==1);
    assert(audio_set_mode(&d,2)==-1);
    assert(audio_load_filter(&d,filter_highpass,10)==0);
    assert(regs[0]==AUDIO_ENABLE && regs[31]==(uint16_t)-2048);
    for(int i=0;i<40;++i) ui_key(&d,'+');
    assert(regs[AUDIO_VOLUME/4]==255);
    for(int i=0;i<40;++i) ui_key(&d,'-');
    assert(regs[AUDIO_VOLUME/4]==0);
    report[2]=0x10; usb_input_report(&keyboard,&d,report);
    assert(regs[0]==3);
    usb_input_report(&keyboard,&d,report);assert(regs[0]==3); /* held key */
    report[2]=1;assert(usb_input_report(&keyboard,&d,report)==-1);
    report[2]=0;usb_input_report(&keyboard,&d,report);
    report[2]=0x10;usb_input_report(&keyboard,&d,report);assert(regs[0]==1);
    force_busy=1;coeff_writes=0;busy_reads=0;
    assert(audio_load_filter(&d,filter_lowpass,3)==-1);
    assert(coeff_writes==0 && bad_writes==0 && regs[0]==AUDIO_MUTE && busy_reads==4);
    puts("PASS firmware driver, presets, controls, USB edge detection, busy timeout");
    return 0;
}
