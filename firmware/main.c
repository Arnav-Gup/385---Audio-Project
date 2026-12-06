#include "xparameters.h"
#include "xil_printf.h"
#include "xuartlite_l.h"
#include "sleep.h"
#include "audio_driver.h"
#include "ui.h"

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
    xil_printf("VoiceLab: E enable, D disable, 1 normal, 2 FIR, +/- volume, M mute\r\n");
    xil_printf("L moving-average, H high-pass, S status. Synthetic build is graphics-only.\r\n");
    while (1) {
        if (!XUartLite_IsReceiveEmpty(UART_BASE)) {
            char key=(char)XUartLite_RecvByte(UART_BASE);
            if (ui_key(&audio,key)) xil_printf("Control failed; check status.\r\n");
            if (key=='s' || key=='S') {
                xil_printf("ctrl=%x mode=%d vol=%d in=%d out=%d missed=%d\r\n",
                    audio_read(&audio,AUDIO_CONTROL),audio_read(&audio,AUDIO_MODE),
                    audio_read(&audio,AUDIO_VOLUME),audio_read(&audio,AUDIO_INPUT_LEVEL),
                    audio_read(&audio,AUDIO_OUTPUT_LEVEL),audio_read(&audio,AUDIO_DEADLINE_MISSES));
            }
        }
        /* Add real USB host service here when its hardware/library is supplied.
         * Dispatch reports with usb_input_report(); CPU never handles PCM. */
        usleep(1000);
    }
}
