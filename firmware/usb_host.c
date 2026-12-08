#include "usb_host.h"
#include "xparameters.h"

/* Only the live hardware includes the MAX3421E GPIO bridge. */
#ifdef XPAR_USB_HOST_GPIO_BASEADDR
#include "sleep.h"
#include "xil_io.h"
#include "xil_printf.h"

/* MAX3421E host register numbers and USB transfer constants.
 * Analog Devices UG-3785, MAX3421E Programming Guide. */
enum {
    R_RCVFIFO = 1, R_SUDFIFO = 4, R_RCVBC = 6, R_USBIRQ = 13,
    R_USBCTL = 15, R_PINCTL = 17, R_REVISION = 18, R_IOPINS1 = 20,
    R_HIRQ = 25, R_MODE = 27, R_PERADDR = 28, R_HCTL = 29,
    R_HXFR = 30, R_HRSL = 31,
    HXFRDN = 0x80, CONDET = 0x20, RCVDAV = 0x04,
    DATA1_RECEIVE = 0x20, DATA0_RECEIVE = 0x10, DATA1_SEND = 0x80,
    SAMPLE_BUS = 0x04, BUS_RESET = 0x01,
    MODE_HOST = 0xc1, MODE_LOW = 0x02, MODE_SOF = 0x08,
    J_STATUS = 0x80, K_STATUS = 0x40, RCVD_TOGGLE = 0x10,
    TOKEN_IN = 0x00, TOKEN_SETUP = 0x10, TOKEN_IN_STATUS = 0x80,
    TOKEN_OUT_STATUS = 0xa0,
    RESULT_OK = 0, RESULT_NAK = 4, RESULT_TOGERR = 6, RESULT_TIMEOUT = 0xff,
    GPIO_OUT = 0, GPIO_IN = 8, SPI_CLOCK = 1, SPI_MOSI = 2, SPI_SS = 4,
    KEYBOARD_ADDRESS = 1, BOOT_REPORT_SIZE = 8, RX_FIFO_BUFFERS = 2,
    DESC_DEVICE = 1, DESC_CONFIGURATION = 2, DESC_INTERFACE = 4, DESC_ENDPOINT = 5,
    USB_GET_DESCRIPTOR = 6, USB_SET_ADDRESS = 5, USB_SET_CONFIGURATION = 9,
    HID_SET_PROTOCOL = 11
};

static struct {
    usb_keyboard_state keys;
    unsigned wait_ms;
    unsigned failures;
    unsigned endpoint;
    unsigned interval;
    unsigned interface;
    unsigned in_toggle;
    unsigned packet0;
    unsigned mode;
    const char *enum_step;
    unsigned enum_token;
    unsigned enum_result;
    unsigned rx_expected;
    unsigned rx_received;
    unsigned rx_packet;
    unsigned rx_irq;
    unsigned rx_discarded;
    uint8_t configuration[512];
    int ready;
    int chip_found;
} host;

static void gpio_write(unsigned pins)
{
    Xil_Out32(XPAR_USB_HOST_GPIO_BASEADDR + GPIO_OUT, pins);
}

static uint8_t spi_byte(uint8_t value)
{
    uint8_t input = 0;
    for (unsigned mask = 128; mask; mask >>= 1) {
        unsigned pins = (value & mask) ? SPI_MOSI : 0;
        gpio_write(pins);
        gpio_write(pins | SPI_CLOCK);
        input = (uint8_t)((input << 1) | (Xil_In32(XPAR_USB_HOST_GPIO_BASEADDR + GPIO_IN) & 1u));
        gpio_write(pins);
    }
    return input;
}

static void reg_write(unsigned reg, uint8_t value)
{
    gpio_write(0);
    spi_byte((uint8_t)((reg << 3) | 2u));
    spi_byte(value);
    gpio_write(SPI_SS);
}

static uint8_t reg_read(unsigned reg)
{
    gpio_write(0);
    spi_byte((uint8_t)(reg << 3));
    uint8_t value = spi_byte(0);
    gpio_write(SPI_SS);
    return value;
}

static void fifo_write(unsigned reg, const uint8_t *data, unsigned length)
{
    gpio_write(0);
    spi_byte((uint8_t)((reg << 3) | 2u));
    for (unsigned i = 0; i < length; ++i) spi_byte(data[i]);
    gpio_write(SPI_SS);
}

/* Drain exactly one MAX3421E packet, even if a device sends extra bytes. */
static unsigned receive_packet(uint8_t *data, unsigned capacity)
{
    unsigned length = reg_read(R_RCVBC);
    gpio_write(0);
    spi_byte(R_RCVFIFO << 3);
    for (unsigned i = 0; i < length; ++i) {
        uint8_t byte = spi_byte(0);
        if (i < capacity) data[i] = byte;
    }
    gpio_write(SPI_SS);
    reg_write(R_HIRQ, RCVDAV);
    return length;
}

static unsigned transaction(unsigned token, unsigned endpoint)
{
    reg_write(R_HIRQ, HXFRDN);
    reg_write(R_HXFR, (uint8_t)(token | endpoint));
    for (unsigned i = 0; i < 200; ++i) {
        if (reg_read(R_HIRQ) & HXFRDN) {
            reg_write(R_HIRQ, HXFRDN);
            return reg_read(R_HRSL) & 0x0f;
        }
    }
    return RESULT_TIMEOUT;
}

static int control_token(unsigned token)
{
    host.enum_token = token;
    for (unsigned i = 0; i < 30; ++i) {
        unsigned result = transaction(token, 0);
        host.enum_result = result;
        if (result != RESULT_NAK) return result == RESULT_OK ? 0 : -1;
        usleep(1000);
    }
    return -1;
}

/* Enumeration uses control reads and no-data writes, each with a status phase. */
static int control(unsigned type, unsigned request, unsigned value, unsigned index,
                   uint8_t *data, unsigned length)
{
    uint8_t setup[8] = {type, request, value & 0xff, value >> 8,
                        index & 0xff, index >> 8, length & 0xff, length >> 8};
    host.rx_expected = length;
    host.rx_received = 0;
    host.rx_packet = 0;
    host.rx_irq = 0;
    host.rx_discarded = 0;
    /* A failed request can leave up to two packets queued. Clear them before SETUP. */
    for (unsigned i = 0; i < RX_FIFO_BUFFERS && (reg_read(R_HIRQ) & RCVDAV); ++i) {
        receive_packet(0, 0);
        ++host.rx_discarded;
    }
    host.rx_irq = reg_read(R_HIRQ);
    if (host.rx_irq & RCVDAV) {
        host.enum_result = RESULT_TIMEOUT;
        return -1;
    }
    fifo_write(R_SUDFIFO, setup, sizeof setup);
    if (control_token(TOKEN_SETUP)) return -1;

    unsigned received = 0;
    if (type & 0x80u) {
        reg_write(R_HCTL, DATA1_RECEIVE);
        while (received < length) {
            if (control_token(TOKEN_IN)) return -1;
            /* Read the FIFO only after the controller publishes the packet. */
            for (unsigned i = 0; i < 32; ++i) {
                host.rx_irq = reg_read(R_HIRQ);
                if (host.rx_irq & RCVDAV) break;
            }
            if (!(host.rx_irq & RCVDAV)) return -1;
            unsigned packet = receive_packet(data + received, length - received);
            host.rx_packet = packet;
            if (packet > length - received) return -1;
            received += packet;
            host.rx_received = received;
            if (packet < host.packet0) break;
        }
        reg_write(R_HCTL, DATA1_SEND);
        if (control_token(TOKEN_OUT_STATUS)) return -1;
    } else {
        reg_write(R_HCTL, DATA1_RECEIVE);
        if (control_token(TOKEN_IN_STATUS)) return -1;
    }
    return (int)received;
}

static int find_boot_keyboard(const uint8_t *data, unsigned length)
{
    int boot_interface = 0;
    for (unsigned pos = 0; pos + 2 <= length;) {
        const uint8_t *desc = &data[pos];
        unsigned descriptor_length = desc[0];
        if (descriptor_length < 2 || descriptor_length > length - pos) return -1;
        if (desc[1] == DESC_INTERFACE) {
            boot_interface = descriptor_length >= 9 && desc[3] == 0 &&
                             desc[5] == 3 && desc[6] == 1 && desc[7] == 1;
            if (boot_interface) host.interface = desc[2];
        }
        if (boot_interface && desc[1] == DESC_ENDPOINT && descriptor_length >= 7 &&
            (desc[2] & 0x80) && (desc[2] & 0x0f) && (desc[3] & 3) == 3 &&
            desc[4] >= BOOT_REPORT_SIZE && !desc[5]) {
            host.endpoint = desc[2] & 0x0f;
            host.interval = desc[6] ? desc[6] : 10;
            return 0;
        }
        pos += descriptor_length;
    }
    return -1;
}

static int enumerate(void)
{
    uint8_t device[18];
    uint8_t *config = host.configuration;
    reg_write(R_PERADDR, 0);
    host.packet0 = 8;
    host.enum_step = "device-header";
    if (control(0x80, USB_GET_DESCRIPTOR, DESC_DEVICE << 8, 0, device, 8) != 8 ||
        device[1] != DESC_DEVICE) return -1;
    host.packet0 = device[7];
    if (host.packet0 != 8 && host.packet0 != 16 && host.packet0 != 32 && host.packet0 != 64)
        return -1;
    host.enum_step = "set-address";
    if (control(0, USB_SET_ADDRESS, KEYBOARD_ADDRESS, 0, 0, 0) < 0) return -1;
    usleep(2000);
    reg_write(R_PERADDR, KEYBOARD_ADDRESS);
    host.enum_step = "device-descriptor";
    if (control(0x80, USB_GET_DESCRIPTOR, DESC_DEVICE << 8, 0, device, sizeof device) != (int)sizeof device ||
        device[1] != DESC_DEVICE) return -1;

    for (unsigned i = 0; i < device[17]; ++i) {
        unsigned descriptor = (DESC_CONFIGURATION << 8) | i;
        host.enum_step = "config-header";
        if (control(0x80, USB_GET_DESCRIPTOR, descriptor, 0, config, 9) != 9 ||
            config[1] != DESC_CONFIGURATION) return -1;
        unsigned length = config[2] | ((unsigned)config[3] << 8);
        if (length < 9 || length > sizeof host.configuration) continue;
        host.enum_step = "config-descriptor";
        if (control(0x80, USB_GET_DESCRIPTOR, descriptor, 0, config, length) != (int)length)
            continue;
        host.enum_step = "find-boot-interface";
        if (find_boot_keyboard(config, length)) continue;
        host.enum_step = "set-configuration";
        if (control(0, USB_SET_CONFIGURATION, config[5], 0, 0, 0) < 0) return -1;
        host.enum_step = "set-boot-protocol";
        if (control(0x21, HID_SET_PROTOCOL, 0, host.interface, 0, 0) < 0) return -1;
        host.in_toggle = DATA0_RECEIVE;
        host.enum_step = "configured";
        return 0;
    }
    return -1;
}

void usb_host_print_status(void)
{
    unsigned revision = reg_read(R_REVISION);
    unsigned mode = reg_read(R_MODE);
    unsigned irq = reg_read(R_HIRQ);
    unsigned port_enabled = reg_read(R_IOPINS1) & 1u;
    unsigned control = reg_read(R_HCTL);
    unsigned status = reg_read(R_HRSL);

    xil_printf("USB diag rev=%x ready=%d mode=%x irq=%x vbus_ctl=%d bus=%d hctl=%x result=%x\r\n",
               revision, host.ready, mode, irq, port_enabled, status & 0xc0, control, status & 0x0f);
    if (host.enum_step)
        xil_printf("USB enum step=%s token=%x result=%x\r\n",
                   host.enum_step, host.enum_token, host.enum_result);
    if (host.rx_expected)
        xil_printf("USB rx got=%d want=%d packet=%d max=%d irq=%x discarded=%d\r\n",
                   host.rx_received, host.rx_expected, host.rx_packet, host.packet0,
                   host.rx_irq, host.rx_discarded);
}

static void set_mode(unsigned mode)
{
    host.mode = mode;
    reg_write(R_MODE, (uint8_t)mode);
}

static void drop_keyboard(void)
{
    if (host.ready) xil_printf("USB keyboard disconnected\r\n");
    host.ready = 0;
    host.failures = 0;
    host.keys = (usb_keyboard_state){{0}};
    set_mode(MODE_HOST);
    reg_write(R_HCTL, SAMPLE_BUS);
}

void usb_host_init(void)
{
    gpio_write(SPI_SS);
    reg_write(R_PINCTL, 0x10);  /* Use separate MOSI and MISO. */
    reg_write(R_USBCTL, 0x20);  /* Reset the MAX3421E SIE. */
    reg_write(R_USBCTL, 0);
    usleep(5000);
    unsigned revision = reg_read(R_REVISION);
    if (!(reg_read(R_USBIRQ) & 1u) || (revision != 0x12 && revision != 0x13)) {
        xil_printf("USB host not responding (revision %x)\r\n", revision);
        return;
    }
    reg_write(R_IOPINS1, 1);   /* Urbana GPOUT0 enables the USB-A power switch. */
    set_mode(MODE_HOST);
    reg_write(R_HIRQ, 0xff);
    reg_write(R_HCTL, SAMPLE_BUS);
    host.wait_ms = 100;
    host.chip_found = 1;
    xil_printf("USB host ready (revision %x)\r\n", revision);
}

void usb_host_poll(audio_device *audio)
{
    if (!host.chip_found) return;
    if (host.wait_ms) { --host.wait_ms; return; }
    if (host.ready) {
        host.wait_ms = host.interval - 1;
        if (reg_read(R_HIRQ) & CONDET) {
            unsigned state = reg_read(R_HRSL) & 0xc0;
            reg_write(R_HIRQ, CONDET);
            if (state != J_STATUS) { drop_keyboard(); return; }
        }
        reg_write(R_HCTL, (uint8_t)host.in_toggle);
        unsigned result = transaction(TOKEN_IN, host.endpoint);
        if (result == RESULT_NAK) { host.failures = 0; return; }
        unsigned next_toggle = (reg_read(R_HRSL) & RCVD_TOGGLE) ? DATA1_RECEIVE : DATA0_RECEIVE;
        if (result == RESULT_OK && (reg_read(R_HIRQ) & RCVDAV)) {
            uint8_t report[BOOT_REPORT_SIZE];
            host.in_toggle = next_toggle;
            host.failures = 0;
            if (receive_packet(report, sizeof report) == sizeof report)
                usb_input_report(&host.keys, audio, report);
        } else {
            if (result == RESULT_TOGERR) host.in_toggle = next_toggle ^ 0x30;
            if (++host.failures >= 3) drop_keyboard();
        }
        return;
    }

    host.wait_ms = 100;
    // HRSL latches the bus state on attach and detach (CONDET).
    // A startup sample also covers a keyboard that is already plugged in.
    unsigned state = reg_read(R_HRSL) & 0xc0;
    if (state != J_STATUS && state != K_STATUS) return;
    if (state == K_STATUS) set_mode(host.mode ^ MODE_LOW);
    host.enum_step = "bus-reset";
    host.enum_token = 0;
    host.enum_result = 0;
    usleep(100000);  /* Debounce attach before resetting the device. */
    reg_write(R_HCTL, BUS_RESET);
    for (unsigned i = 0; i < 50 && (reg_read(R_HCTL) & BUS_RESET); ++i) usleep(1000);
    if (!(reg_read(R_HCTL) & BUS_RESET)) {
        set_mode(host.mode | MODE_SOF);
        usleep(20000);  /* Device recovery after bus reset. */
        if (enumerate() == 0) {
            reg_write(R_HIRQ, CONDET);
            host.ready = 1;
            host.wait_ms = host.interval - 1;
            xil_printf("USB keyboard connected\r\n");
            return;
        }
    }
    drop_keyboard();
    host.wait_ms = 1000;
    xil_printf("USB host could not configure a boot keyboard\r\n");
}

#else
void usb_host_init(void) { }
void usb_host_poll(audio_device *audio) { (void)audio; }
void usb_host_print_status(void) { }
#endif
