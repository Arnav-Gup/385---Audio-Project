#include "xparameters.h"
#include "xil_printf.h"
#include "xuartlite_l.h"
#include "sleep.h"
#include "audio_driver.h"
#include "ui.h"
#include "usb_host.h"

/* Select ONLY a generated symbol, never a guessed MMIO base address. */
#if defined(XPAR_VOICELAB_0_BASEADDR)
#define AUDIO_BASE XPAR_VOICELAB_0_BASEADDR
#elif defined(XPAR_VOICELAB_0_S_AXI_BASEADDR)
#define AUDIO_BASE XPAR_VOICELAB_0_S_AXI_BASEADDR
#else
#error "Select the actual VoiceLab BASEADDR from the matching BSP xparameters.h"
#endif
#if defined(XPAR_AXI_UARTLITE_0_BASEADDR)
#define UART_BASE XPAR_AXI_UARTLITE_0_BASEADDR
#else
#error "Select the actual UARTLite BASEADDR from the matching BSP xparameters.h"
#endif

int main(void)
{
    audio_device audio;
    if (audio_initialize(&audio,AUDIO_BASE)) {
        xil_printf("VoiceLab initialization FAILED; audio remains disabled.\r\n");
        return 1;
    }
    if (audio_read(&audio,AUDIO_CLIP_STATUS) & (1u << 31))
        xil_printf("VoiceLab: E/D enable, 1 clear FX/C/A/V/T, 2/6/7 toggle FIR/Robot/Echo, [/] clip speed, +/- volume, M mute, C clean, V compression, T reverb, N noise, A LMS\r\n");
    else
        xil_printf("VoiceLab: E/D enable, 1 clear FX/C/V/T, 2/6/7 toggle FIR/Robot/Echo, [/] clip speed, +/- volume, M mute, C clean, V compression, T reverb\r\n");
    xil_printf("Effects stack independently; speed changes saved-clip playback only. R record/stop, 3-5 select, P play/stop, X delete; S status.\r\n");
    usb_host_init();
    while (1) {
        if (!XUartLite_IsReceiveEmpty(UART_BASE)) {
            char key=(char)XUartLite_RecvByte(UART_BASE);
            if (ui_key(&audio,key)) xil_printf("Control failed; check status.\r\n");
            if (key=='s' || key=='S') {
                uint32_t clips=audio_read(&audio,AUDIO_CLIP_STATUS);
                uint32_t duration=audio_read(&audio,AUDIO_CLIP_DURATION);
                { unsigned rate_hundredths = 50u + 25u*(audio_read(&audio,AUDIO_PLAYBACK_SPEED)&7u);
                xil_printf("ctrl=%x fx=%d speed=%d.%02dx vol=%d clean=%d comp=%d reverb=%d noise=%d lms=%d in=%d out=%d missed=%d\r\n",
                    audio_read(&audio,AUDIO_CONTROL),audio_read(&audio,AUDIO_MODE),
                    rate_hundredths/100u,rate_hundredths%100u,
                    audio_read(&audio,AUDIO_VOLUME),!!(audio_read(&audio,AUDIO_CONTROL)&AUDIO_CLEAN),
                    !!(audio_read(&audio,AUDIO_CONTROL)&AUDIO_COMPRESS),
                    !!(audio_read(&audio,AUDIO_CONTROL)&AUDIO_REVERB),
                    !!(audio_read(&audio,AUDIO_CONTROL)&AUDIO_NOISE),
                    !!(audio_read(&audio,AUDIO_CONTROL)&AUDIO_LMS),
                    audio_read(&audio,AUDIO_INPUT_LEVEL),
                    audio_read(&audio,AUDIO_OUTPUT_LEVEL),audio_read(&audio,AUDIO_DEADLINE_MISSES));
                }
                xil_printf("clips=%d%d%d rec=%d play=%d ",
                    !!(clips&4),!!(clips&2),!!(clips&1),!!(clips&AUDIO_CLIP_RECORDING),
                    !!(clips&AUDIO_CLIP_PLAYING));
                if (clips & (1u << 31))
                    xil_printf("DDR ready=%d error=%d rate=40000 duration=%d s\r\n",
                        !!(duration & (1u << 9)), !!(duration & (1u << 8)), duration & 0xffu);
                else
                    xil_printf("BRAM rate=16000 duration=%d.%02d s\r\n",
                        duration/100, duration%100);
            }
            if (key=='u' || key=='U') usb_host_print_status();
        }
        usb_host_poll(&audio);
        usleep(1000);
    }
}
