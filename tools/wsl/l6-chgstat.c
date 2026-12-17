// SPDX-License-Identifier: GPL-2.0-only
// L6: MT6360 charger read-only status snapshot (no writes).
// Regs/decoding from vendor mt6360_pmu.h + mt6360_charger.c.
#include <stdio.h>
#include <stdint.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <linux/i2c.h>
#include <linux/i2c-dev.h>

static int rd(int fd, uint8_t reg, uint8_t *buf, int len)
{
	struct i2c_msg m[2] = {
		{ .addr = 0x34, .flags = 0, .len = 1, .buf = &reg },
		{ .addr = 0x34, .flags = I2C_M_RD, .len = (uint16_t)len, .buf = buf },
	};
	struct i2c_rdwr_ioctl_data d = { .msgs = m, .nmsgs = 2 };
	return ioctl(fd, I2C_RDWR, &d) == 2 ? 0 : -1;
}

int main(void)
{
	int fd = open("/dev/i2c-0", O_RDWR);
	if (fd < 0) { perror("open"); return 1; }
	uint8_t chrdet = 0, chgstat = 0, usb = 0, h = 0, l = 0, devtype = 0, aicc = 0;

	if (rd(fd, 0xE7, &chrdet, 1)) perror("chrdet");
	if (rd(fd, 0x4A, &chgstat, 1)) perror("chgstat");
	if (rd(fd, 0x27, &usb, 1)) perror("usbstat");
	if (rd(fd, 0x22, &devtype, 1)) perror("devtype");
	if (rd(fd, 0x21, &aicc, 1)) perror("aicc");
	if (rd(fd, 0x52, &h, 1) || rd(fd, 0x53, &l, 1)) perror("vbat");

	int vbus = (chrdet >> 4) & 1;
	int st = (chgstat >> 6) & 3;
	int vbat_lvl = (chgstat >> 5) & 1;
	int utype = (usb >> 4) & 7;
	const char *st_s[] = {"not-charging", "charging", "full", "fault"};
	const char *usb_s[] = {"none(no-vbus)", "under-going", "SDP", "SDP-nonstd",
			       "DCP", "CDP", "?", "?"};
	unsigned ocv_uv = 1250u * ((h << 8) | l);

	printf("MT6360 charger (read-only):\n");
	printf("  CHRDET(0xE7)      = 0x%02x  VBUS_present=%d\n", chrdet, vbus);
	printf("  CHG_STAT(0x4A)    = 0x%02x  status=%s VBAT_LVL=%d\n",
	       chgstat, st_s[st], vbat_lvl);
	printf("  USB_STATUS1(0x27) = 0x%02x  type=%s\n", usb, usb_s[utype]);
	printf("  DEVICE_TYPE(0x22) = 0x%02x\n", devtype);
	printf("  AICC_RESULT(0x21) = 0x%02x\n", aicc);
	printf("  ADC_BAT(0x52/53)  = 0x%02x%02x  OCV=%u uV (%u mV)\n",
	       h, l, ocv_uv, ocv_uv / 1000);
	close(fd);
	return 0;
}
