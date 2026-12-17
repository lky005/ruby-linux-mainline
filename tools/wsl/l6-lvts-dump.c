// SPDX-License-Identifier: GPL-2.0-only
// L6: read-only MT6877 LVTS snapshot (no writes; /dev/mem read-only mmap).
// Layout from vendor tscpu_lvts_config.h / mtk_lvts_tc.c:
//   therm_ctrl base 0x1100b000; AP controllers at +0x0/+0x100/+0x200,
//   MCU controllers at +0x26D000/+0x26D100; RDATA0..3 at +0xB0..+0xBC.
// temp_mC = (-250460 * raw) >> 14 + golden*500 + 250460 (golden default 50).
#include <stdio.h>
#include <stdint.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/mman.h>

#define THERM_BASE 0x1100b000UL
static int golden = 50;

static int temp_mc(uint32_t raw)
{
	long long t = ((long long)-250460 * (long long)raw) >> 14;
	return (int)(t + golden * 500 + 250460);
}

static void dump_ctrl(volatile uint8_t *base, uint32_t off, const char *tag)
{
	volatile uint32_t *r = (volatile uint32_t *)(base + off);
	printf("== %s off=0x%x: MONCTL0=%08x MONCTL1=%08x MONCTL2=%08x ID=%08x CAL=%08x CFG=%08x\n",
	       tag, off, r[0x00 / 4], r[0x04 / 4], r[0x08 / 4],
	       r[0x4C / 4], r[0x48 / 4], r[0x50 / 4]);
	for (int i = 0; i < 4; i++) {
		uint32_t v = r[(0xB0 + 4 * i) / 4];
		unsigned valid = (v >> 16) & 1, raw = v & 0xFFFF;
		printf("   S%d RDATA=%08x valid=%u raw=%u temp=%d.%03d C%s\n",
		       i, v, valid, raw, temp_mc(raw) / 1000,
		       (temp_mc(raw) % 1000 + 1000) % 1000,
		       valid ? "" : " (invalid)");
	}
}

int main(void)
{
	int fd = open("/dev/mem", O_RDONLY | O_SYNC);
	if (fd < 0) { perror("open /dev/mem"); return 1; }

	volatile uint8_t *ap = mmap(NULL, 0x1000, PROT_READ, MAP_SHARED,
				    fd, THERM_BASE);
	if (ap == MAP_FAILED) { perror("mmap AP therm"); return 1; }
	printf("AP thermal block @ %#lx\n", THERM_BASE);
	dump_ctrl(ap, 0x000, "LVTS3 GPU/CAM/VP");
	dump_ctrl(ap, 0x100, "LVTS4 VPU");
	dump_ctrl(ap, 0x200, "LVTS5 MD");

	volatile uint8_t *mcu = mmap(NULL, 0x1000, PROT_READ, MAP_SHARED,
				     fd, THERM_BASE + 0x26D000);
	if (mcu == MAP_FAILED) { perror("mmap MCU therm"); return 1; }
	printf("MCU thermal block @ %#lx (golden assumed %d)\n",
	       THERM_BASE + 0x26D000, golden);
	dump_ctrl(mcu, 0x000, "LVTS1 MCU_BIG");
	dump_ctrl(mcu, 0x100, "LVTS2 MCU_LITTLE");
	close(fd);
	return 0;
}
