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
    ui_key(&d,'C'); assert(regs[0]==(AUDIO_MUTE|AUDIO_CLEAN));
    ui_key(&d,'e'); assert(regs[0]==(AUDIO_ENABLE|AUDIO_CLEAN));
    ui_key(&d,'2'); assert(regs[AUDIO_MODE/4]==1);
    assert(audio_set_mode(&d,2)==0 && regs[AUDIO_MODE/4]==2);
    ui_key(&d,'7'); assert(regs[AUDIO_MODE/4]==6); /* Echo toggles independently. */
    ui_key(&d,'6'); assert(regs[AUDIO_MODE/4]==4); /* Robot toggle leaves Echo on. */
    ui_key(&d,'2'); assert(regs[AUDIO_MODE/4]==5);
    assert(audio_set_mode(&d,7)==0 && regs[AUDIO_MODE/4]==7);
    assert(audio_set_mode(&d,8)==-1);
    regs[AUDIO_PLAYBACK_SPEED/4]=2;
    ui_key(&d,'['); assert(regs[AUDIO_PLAYBACK_SPEED/4]==1);
    ui_key(&d,']'); assert(regs[AUDIO_PLAYBACK_SPEED/4]==2);
    audio_set_playback_speed(&d,0); assert(regs[AUDIO_PLAYBACK_SPEED/4]==0);
    ui_key(&d,'['); assert(regs[AUDIO_PLAYBACK_SPEED/4]==0);
    ui_key(&d,']'); assert(regs[AUDIO_PLAYBACK_SPEED/4]==1);
    audio_set_playback_speed(&d,6); assert(regs[AUDIO_PLAYBACK_SPEED/4]==6);
    ui_key(&d,']'); assert(regs[AUDIO_PLAYBACK_SPEED/4]==6);
    audio_set_playback_speed(&d,99); assert(regs[AUDIO_PLAYBACK_SPEED/4]==6);
    ui_key(&d,'N'); ui_key(&d,'A'); ui_key(&d,'V'); ui_key(&d,'T');
    assert((regs[0] & AUDIO_COMPRESS) && (regs[0] & AUDIO_NOISE) && (regs[0] & AUDIO_LMS) && (regs[0] & AUDIO_REVERB));
    ui_key(&d,'V');
    assert(regs[0]==(AUDIO_ENABLE|AUDIO_CLEAN|AUDIO_NOISE|AUDIO_LMS|AUDIO_REVERB));
    ui_key(&d,'1');
    assert(regs[AUDIO_MODE/4]==0 && regs[0]==(AUDIO_ENABLE|AUDIO_NOISE));
    assert(regs[AUDIO_PLAYBACK_SPEED/4]==6 && regs[AUDIO_VOLUME/4]==128);
    ui_key(&d,'C'); ui_key(&d,'A');
    assert(regs[0]==(AUDIO_ENABLE|AUDIO_CLEAN|AUDIO_NOISE|AUDIO_LMS));
    ui_key(&d,'V');
    assert(audio_load_filter(&d,filter_highpass,10)==0);
    assert(regs[0] & AUDIO_COMPRESS);
    ui_key(&d,'D'); assert(regs[0] & AUDIO_COMPRESS);
    ui_key(&d,'E'); assert(regs[0] & AUDIO_COMPRESS);
    ui_key(&d,'T'); assert(regs[0] & AUDIO_REVERB);
    assert(audio_load_filter(&d,filter_highpass,10)==0);
    assert(regs[0] & AUDIO_REVERB);
    ui_key(&d,'D'); assert((regs[0] & (AUDIO_REVERB|AUDIO_MUTE)) == (AUDIO_REVERB|AUDIO_MUTE));
    ui_key(&d,'E'); assert((regs[0] & (AUDIO_REVERB|AUDIO_ENABLE)) == (AUDIO_REVERB|AUDIO_ENABLE));
    ui_key(&d,'T');
    ui_key(&d,'V');
    assert(regs[0]==(AUDIO_ENABLE|AUDIO_CLEAN|AUDIO_NOISE|AUDIO_LMS) && regs[31]==(uint16_t)-2048);
    ui_key(&d,'D'); assert(regs[0]==(AUDIO_MUTE|AUDIO_CLEAN|AUDIO_NOISE|AUDIO_LMS));
    ui_key(&d,'M'); assert(regs[0]==(AUDIO_CLEAN|AUDIO_NOISE|AUDIO_LMS));
    ui_key(&d,'E'); assert(regs[0]==(AUDIO_ENABLE|AUDIO_CLEAN|AUDIO_NOISE|AUDIO_LMS));
    ui_key(&d,'C'); assert(regs[0]==(AUDIO_ENABLE|AUDIO_NOISE|AUDIO_LMS));
    ui_key(&d,'C'); assert(regs[0]==(AUDIO_ENABLE|AUDIO_CLEAN|AUDIO_NOISE|AUDIO_LMS));
    for(int i=0;i<40;++i) ui_key(&d,'+');
    assert(regs[AUDIO_VOLUME/4]==255);
    for(int i=0;i<40;++i) ui_key(&d,'-');
    assert(regs[AUDIO_VOLUME/4]==0);
    regs[AUDIO_CLIP_STATUS/4]=0;
    assert(ui_key(&d,'R')==0);
    assert(regs[AUDIO_CLIP_SLOT/4]==0 && regs[AUDIO_CLIP_COMMAND/4]==1);
    regs[AUDIO_CLIP_STATUS/4]=AUDIO_CLIP_RECORDING|1u;
    assert(ui_key(&d,'R')==0 && regs[AUDIO_CLIP_COMMAND/4]==1);
    regs[AUDIO_CLIP_STATUS/4]=1u;
    ui_key(&d,'4'); assert(regs[AUDIO_CLIP_SLOT/4]==1);
    regs[AUDIO_CLIP_STATUS/4]=1u;
    regs[AUDIO_CLIP_SELECTED/4]=1u;
    regs[AUDIO_CLIP_OCCUPANCY/4]=1u<<1;
    regs[AUDIO_CONTROL/4]=AUDIO_MUTE; /* Startup state: disabled and muted. */
    assert(ui_key(&d,'P')==0 && regs[AUDIO_CONTROL/4]==(AUDIO_ENABLE|AUDIO_MUTE));
    assert(regs[AUDIO_CLIP_COMMAND/4]==2); /* Play auto-enables and preserves mute. */
      regs[AUDIO_CLIP_STATUS/4]=1u|AUDIO_CLIP_PLAYING;
      regs[AUDIO_CLIP_COMMAND/4]=0;
      assert(ui_key(&d,'P')==0 && regs[AUDIO_CLIP_COMMAND/4]==2);
      assert(regs[AUDIO_CONTROL/4]==(AUDIO_ENABLE|AUDIO_MUTE)); /* P while playing stops; it preserves mute. */
      regs[AUDIO_CLIP_STATUS/4]=1u|AUDIO_CLIP_RECORDING;
      assert(ui_key(&d,'P')==-1); /* P cannot interrupt an active recording. */
      regs[AUDIO_CLIP_STATUS/4]=1u;
    ui_key(&d,'X'); assert(regs[AUDIO_CLIP_COMMAND/4]==4);
    regs[AUDIO_CLIP_STATUS/4]=7u|AUDIO_CLIP_FULL;
    assert(ui_key(&d,'R')==-1); /* Full library never overwrites an existing clip. */
    regs[AUDIO_CONTROL/4]=AUDIO_ENABLE;
    report[2]=0x19; assert(usb_input_report(&keyboard,&d,report)==0);
    assert(regs[0]==(AUDIO_ENABLE|AUDIO_COMPRESS));
    assert(usb_input_report(&keyboard,&d,report)==0 && (regs[0]&AUDIO_COMPRESS));
    report[2]=0; usb_input_report(&keyboard,&d,report);
    ui_key(&d,'1'); assert(regs[0]==AUDIO_ENABLE);
    report[2]=0x06; usb_input_report(&keyboard,&d,report);
    assert(regs[0]==(AUDIO_ENABLE|AUDIO_CLEAN)); /* HID C toggles Clean. */
    report[2]=0; usb_input_report(&keyboard,&d,report);
    report[2]=0x06; usb_input_report(&keyboard,&d,report);
    assert(regs[0]==AUDIO_ENABLE);
    report[2]=0; usb_input_report(&keyboard,&d,report);
    report[2]=0x11; usb_input_report(&keyboard,&d,report);
    assert(regs[0]==(AUDIO_ENABLE|AUDIO_NOISE)); /* HID N toggles demo noise. */
    usb_input_report(&keyboard,&d,report); assert(regs[0]==(AUDIO_ENABLE|AUDIO_NOISE)); /* held key */
    report[2]=0; usb_input_report(&keyboard,&d,report);
    report[2]=0x04; usb_input_report(&keyboard,&d,report);
    assert(regs[0]==(AUDIO_ENABLE|AUDIO_NOISE|AUDIO_LMS)); /* HID A toggles LMS independently. */
    report[2]=0; usb_input_report(&keyboard,&d,report);
    report[2]=0x11; usb_input_report(&keyboard,&d,report);
    assert(regs[0]==(AUDIO_ENABLE|AUDIO_LMS)); /* N does not implicitly clear LMS. */
    report[2]=0; usb_input_report(&keyboard,&d,report);
    report[2]=0x04; usb_input_report(&keyboard,&d,report);
    assert(regs[0]==AUDIO_ENABLE);
    report[2]=0; usb_input_report(&keyboard,&d,report);
    report[2]=0x10; usb_input_report(&keyboard,&d,report);
    assert(regs[0]==3);
    usb_input_report(&keyboard,&d,report);assert(regs[0]==3); /* held key */
    report[2]=1;assert(usb_input_report(&keyboard,&d,report)==-1);
    report[2]=0;usb_input_report(&keyboard,&d,report);
    report[2]=0x10;usb_input_report(&keyboard,&d,report);assert(regs[0]==1);
    report[2]=0; usb_input_report(&keyboard,&d,report);
    report[2]=0x23; usb_input_report(&keyboard,&d,report);
    assert(regs[AUDIO_MODE/4]==2); /* USB top-row 6 toggles Robot. */
    report[2]=0; usb_input_report(&keyboard,&d,report);
    report[2]=0x24; usb_input_report(&keyboard,&d,report);
    assert(regs[AUDIO_MODE/4]==6); /* USB top-row 7 stacks Echo. */
    report[2]=0; usb_input_report(&keyboard,&d,report);
    report[2]=0x2f; usb_input_report(&keyboard,&d,report);
    assert(regs[AUDIO_PLAYBACK_SPEED/4]==5); /* HID [ decreases speed. */
    report[2]=0; usb_input_report(&keyboard,&d,report);
    report[2]=0x30; usb_input_report(&keyboard,&d,report);
    assert(regs[AUDIO_PLAYBACK_SPEED/4]==6); /* HID ] increases speed. */
    report[2]=0; usb_input_report(&keyboard,&d,report);
    regs[AUDIO_CLIP_STATUS/4]=0;
    report[2]=0x22; usb_input_report(&keyboard,&d,report);
    assert(regs[AUDIO_CLIP_SLOT/4]==2); /* HID 5 selects the third slot. */
    report[2]=0; usb_input_report(&keyboard,&d,report);
    report[2]=0x15; usb_input_report(&keyboard,&d,report);
    assert(regs[AUDIO_CLIP_COMMAND/4]==1); /* HID R starts recording. */
    force_busy=1;coeff_writes=0;busy_reads=0;
    assert(audio_load_filter(&d,filter_lowpass,3)==-1);
    assert(coeff_writes==0 && bad_writes==0 && regs[0]==AUDIO_MUTE && busy_reads==4);
    puts("PASS firmware driver, presets, controls, USB edge detection, busy timeout");
    return 0;
}
