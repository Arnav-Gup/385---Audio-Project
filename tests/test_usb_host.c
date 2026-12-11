/* Exercise the actual SPI bit stream with an independent MAX3421E mock:
 * attach, USB control transfer ordering, direct boot HID, lower-speed mode,
 * held-key filtering, no-data interrupt polls, detach and reconnect. */
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "ui.h"
#include "usb_host.h"
#include "xil_io.h"
#include "xparameters.h"

static unsigned pins = 4, bit_count, byte_count, command, tx_byte, rx_byte, miso;
static unsigned progress, input_pos, fifo_pos, setup_pos, toggle;
static unsigned receive_irq_delay;
static unsigned wire_speed, attached, next_key, key_available, calls, last_key;
static uint8_t registers[32], setup[8], rcv_fifo[64];

static const uint8_t device_desc[] = {
    18,1,0,2,0,0,0,8,0x34,0x12,0x78,0x56,0,1,0,0,0,1
};
static const uint8_t configuration_desc[] = {
    9,2,34,0,1,1,0,0x80,50,
    9,4,0,0,1,3,1,1,0,
    9,0x21,0x11,1,0,1,0x22,63,0,
    7,5,0x81,3,8,0,10
};

void usleep(unsigned long useconds) { (void)useconds; }
void xil_printf(const char *format, ...) { (void)format; }
int ui_key(audio_device *audio, char key)
{
    (void)audio;
    last_key = (unsigned char)key;
    ++calls;
    return 0;
}

static void fifo_from(const uint8_t *data, unsigned length)
{
    memcpy(rcv_fifo, data, length);
    fifo_pos = 0;
    registers[6] = length;
    registers[25] |= 0x04;
}

static void transfer(unsigned token)
{
    registers[25] |= 0x80;
    registers[31] &= 0xc0;
    assert(attached && wire_speed == !!(registers[27] & 2));
    if (token == 0x10) {
        input_pos = 0;
        assert(setup_pos == sizeof setup);
        assert(!(registers[25] & 0x04));
        if (setup[1] == 5) assert(progress == 0 && registers[28] == 0 && setup[2] == 1);
        if (setup[1] == 9) assert(progress == 1 && registers[28] == 1 && setup[2] == 1);
        if (setup[1] == 11) assert(progress == 2 && setup[0] == 0x21 && setup[2] == 0);
    } else if (token == 0x00) {
        const uint8_t *desc = setup[3] == 1 ? device_desc : configuration_desc;
        unsigned length = setup[6] | ((unsigned)setup[7] << 8);
        unsigned packet = length - input_pos > 8 ? 8 : length - input_pos;
        assert(setup[0] == 0x80 && setup[1] == 6 && packet != 0);
        fifo_from(desc + input_pos, packet);
        registers[25] &= ~0x04;
        receive_irq_delay = 3;  /* Publish RCVDAV after the transfer-complete IRQ. */
        input_pos += packet;
    } else if (token == 0x80) {
        assert(setup[1] == 5 || setup[1] == 9 || setup[1] == 11);
        ++progress;
    } else if (token == 0xa0) {
        assert(setup[1] == 6 && input_pos == (setup[6] | ((unsigned)setup[7] << 8)));
    } else if (token == 0x01) {
        assert(progress == 3);
        assert(!!(registers[29] & 0x20) == toggle);
        if (key_available) {
            uint8_t report[8] = {0,0,next_key};
            fifo_from(report, sizeof report);
            toggle ^= 1;
            registers[31] |= toggle ? 0x10 : 0;
            key_available = 0;
        } else registers[31] |= 4;
    } else assert(!"unexpected HXFR token");
}

static void update_bus_state(void)
{
    unsigned expected_j = wire_speed == !!(registers[27] & 2);
    unsigned line_state = attached ? (expected_j ? 0x80 : 0x40) : 0;
    registers[31] = (registers[31] & 0x3f) | line_state;
}

static void set_device(unsigned present, unsigned low_speed)
{
    attached = present;
    wire_speed = low_speed;
    update_bus_state();
    registers[25] |= 0x20;
}

static void reg_write(unsigned reg, uint8_t value)
{
    if (reg == 25) registers[25] &= ~value;
    else if (reg == 4) {
        assert(setup_pos < sizeof setup);
        setup[setup_pos++] = value;
    } else if (reg == 30) transfer(value);
    else if (reg == 29 && value == 4) {
        update_bus_state();
        /* Reproduce Urbana: SAMPLEBUS reads back set while HRSL is valid. */
        registers[29] = value;
    } else if (reg == 29 && value == 1) {
        const uint8_t stale_packet[] = {0, 1};
        progress = 0;
        toggle = 0;
        registers[29] = 0;
        /* Model an unread descriptor tail left by a failed control read. */
        fifo_from(stale_packet, sizeof stale_packet);
    } else registers[reg] = value;
}

uint32_t Xil_In32(uintptr_t address)
{
    assert(address == XPAR_USB_HOST_GPIO_BASEADDR + 8);
    return miso;
}

void Xil_Out32(uintptr_t address, uint32_t value)
{
    assert(address == XPAR_USB_HOST_GPIO_BASEADDR);
    if (value & 4) {
        assert(bit_count == 0);
        byte_count = 0;
    } else if ((value & 1) && !(pins & 1)) {
        if (!bit_count) {
            unsigned reg = command >> 3;
            rx_byte = 0;
            if (byte_count && !(command & 2)) {
                if (reg == 25 && receive_irq_delay && --receive_irq_delay == 0)
                    registers[25] |= 0x04;
                rx_byte = reg == 1 ? rcv_fifo[fifo_pos++] : registers[reg];
            }
            tx_byte = 0;
        }
        miso = (rx_byte >> (7 - bit_count)) & 1;
        tx_byte = (tx_byte << 1) | ((value >> 1) & 1);
        if (++bit_count == 8) {
            bit_count = 0;
            if (!byte_count) {
                command = tx_byte;
                if (command == ((4 << 3) | 2)) setup_pos = 0;
            } else if (command & 2) reg_write(command >> 3, (uint8_t)tx_byte);
            ++byte_count;
        }
    }
    pins = value;
}

static void tick(unsigned n)
{
    audio_device unused = {0};
    for (unsigned i = 0; i < n; ++i) usb_host_poll(&unused);
}

static void send_key(unsigned key)
{
    key_available = 1;
    next_key = key;
    tick(20);
    assert(!key_available);
}

int main(void)
{
    registers[13] = 1;
    registers[18] = 0x13;
    usb_host_init();
    assert(registers[20] == 1);
    tick(220);
    assert(progress == 0 && calls == 0);
    set_device(1, 0);
    tick(105);
    assert(progress == 3);
    send_key(0x08); /* Enable. */
    assert(calls == 1 && last_key == 'e');
    send_key(0x08); /* Held: no second event. */
    assert(calls == 1);
    send_key(0);   /* Release. */
    send_key(0x1f);
    assert(calls == 2 && last_key == '2');
    send_key(0x23); /* Top-row 6 selects Robot. */
    assert(calls == 3 && last_key == '6');
    send_key(0x24); /* Top-row 7 selects Echo. */
    assert(calls == 4 && last_key == '7');
    send_key(0x06); /* C toggles audio cleanup. */
    assert(calls == 5 && last_key == 'c');
    send_key(0x11); /* HID 0x11 maps to N noise toggle. */
    assert(calls == 6 && last_key == 'n');
    send_key(0x04); /* HID 0x04 maps to A LMS toggle. */
    assert(calls == 7 && last_key == 'a');
    send_key(0x17); /* T toggles the Schroeder reverb. */
    assert(calls == 8 && last_key == 't');

    set_device(0, 0);
    tick(20);
    set_device(1, 1);
    tick(120);
    assert(progress == 3);
    send_key(0x1f); /* Reconnect clears held-key state. */
    assert(calls == 9 && last_key == '2');
    send_key(0x13); /* P now toggles saved-clip playback/stop. */
    assert(calls == 10 && last_key == 'p');
    puts("PASS: USB SPI, full/low-speed boot enumeration, key delivery and hotplug");
    return 0;
}
