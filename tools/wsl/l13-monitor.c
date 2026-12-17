// SPDX-License-Identifier: GPL-2.0
/*
 * ruby L13 lightweight monitor.
 *
 * Sampling is intentionally tiny: one CSV line per second with the CPU/GPU
 * frequencies, the MCUPM CUR_FREQ/WFI_S slots, per-cluster busy% and the LVTS
 * temperatures.  Run it with SCHED_IDLE so it only gets CPU when nothing else
 * needs it.
 */
#define _GNU_SOURCE
#include <ctype.h>
#include <errno.h>
#include <fcntl.h>
#include <glob.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/types.h>

#define CSRAM_PHYS	0x11bc00UL
#define PAGE_SIZE	4096UL
#define CSRAM_MAP_BASE	(CSRAM_PHYS & ~(PAGE_SIZE - 1))
#define CSRAM_MAP_OFF	(CSRAM_PHYS - CSRAM_MAP_BASE)
#define OFF_CUR_FREQ	0x354
#define OFF_WFI		0x37c
#define NR_CLUSTER	3

struct zone {
	char type[64];
	char path[160];
};

static volatile sig_atomic_t stop;
static void on_signal(int sig) { (void)sig; stop = 1; }

static long read_long(const char *path)
{
	char buf[64];
	int fd = open(path, O_RDONLY);
	ssize_t n;

	if (fd < 0)
		return -1;
	n = read(fd, buf, sizeof(buf) - 1);
	close(fd);
	if (n <= 0)
		return -1;
	buf[n] = '\0';
	return strtol(buf, NULL, 0);
}

static int read_file(const char *path, char *buf, size_t len)
{
	int fd = open(path, O_RDONLY);
	ssize_t n;

	if (fd < 0)
		return -1;
	n = read(fd, buf, len - 1);
	close(fd);
	if (n <= 0)
		return -1;
	buf[n] = '\0';
	while (n > 0 && (buf[n - 1] == '\n' || buf[n - 1] == '\r'))
		buf[--n] = '\0';
	return 0;
}

static int read_busy(const char *line, unsigned long long *idle,
		     unsigned long long *total)
{
	unsigned long long v[8] = { 0 };
	int n = sscanf(line, "cpu%*d %llu %llu %llu %llu %llu %llu %llu %llu",
		       &v[0], &v[1], &v[2], &v[3], &v[4], &v[5], &v[6], &v[7]);
	if (n < 4)
		return -1;
	*idle = v[3] + v[4];
	*total = 0;
	for (int i = 0; i < n && i < 8; i++)
		*total += v[i];
	return 0;
}

static void usage(const char *p)
{
	fprintf(stderr, "usage: %s [-o out.csv] [-i ms] [-d seconds]\n", p);
}

int main(int argc, char **argv)
{
	const char *out = "/var/log/ruby-monitor.csv";
	int interval_ms = 1000;
	int duration = 3600;
	int opt;
	FILE *fp;
	void *map;
	uint8_t *csram;
	struct zone zones[32];
	int nz = 0;
	glob_t g;
	unsigned long long prev_idle0 = 0, prev_total0 = 0;
	unsigned long long prev_idle6 = 0, prev_total6 = 0;
	int have_prev = 0;
	time_t start;

	while ((opt = getopt(argc, argv, "o:i:d:h")) != -1) {
		switch (opt) {
		case 'o': out = optarg; break;
		case 'i': interval_ms = atoi(optarg); break;
		case 'd': duration = atoi(optarg); break;
		default: usage(argv[0]); return 1;
		}
	}

	signal(SIGINT, on_signal);
	signal(SIGTERM, on_signal);
	signal(SIGHUP, on_signal);

	map = mmap(NULL, PAGE_SIZE, PROT_READ, MAP_SHARED,
		   open("/dev/mem", O_RDONLY | O_SYNC), CSRAM_MAP_BASE);
	if (map == MAP_FAILED) {
		fprintf(stderr, "mmap /dev/mem @%#lx failed: %s\n",
			CSRAM_MAP_BASE, strerror(errno));
		return 2;
	}
	csram = (uint8_t *)map + CSRAM_MAP_OFF;

	memset(&g, 0, sizeof(g));
	if (glob("/sys/class/thermal/thermal_zone*", 0, NULL, &g) == 0) {
		for (size_t i = 0; i < g.gl_pathc && nz < (int)(sizeof(zones)/sizeof(zones[0])); i++) {
			char path[160];
			snprintf(path, sizeof(path), "%s/type", g.gl_pathv[i]);
			if (read_file(path, zones[nz].type, sizeof(zones[nz].type)))
				continue;
			snprintf(zones[nz].path, sizeof(zones[nz].path),
				 "%s/temp", g.gl_pathv[i]);
			nz++;
		}
	}
	globfree(&g);

	fp = fopen(out, "w");
	if (!fp) {
		fprintf(stderr, "open %s: %s\n", out, strerror(errno));
		return 3;
	}
	setvbuf(fp, NULL, _IOLBF, 0);
	fprintf(fp, "epoch_ms,uptime_s,cpu0_khz,cpu6_khz,gpu_hz,cur0,cur1,cur2,wfi0,wfi1,wfi2,busy0_pct,busy6_pct");
	for (int i = 0; i < nz; i++)
		fprintf(fp, ",temp_%s", zones[i].type);
	fprintf(fp, "\n");

	printf("READY out=%s interval=%dms duration=%ds zones=%d\n",
	       out, interval_ms, duration, nz);
	fflush(stdout);
	start = time(NULL);

	while (!stop && time(NULL) - start < duration) {
		struct timespec now;
		FILE *st;
		char line[512];
		unsigned long long idle0 = 0, total0 = 0, idle6 = 0, total6 = 0;
		unsigned long long sum_idle0 = 0, sum_total0 = 0;
		unsigned long long sum_idle6 = 0, sum_total6 = 0;
		double busy0 = -1, busy6 = -1;
		long up = read_long("/proc/uptime");

		st = fopen("/proc/stat", "r");
		if (st) {
			while (fgets(line, sizeof(line), st)) {
				int cpu;
				if (strncmp(line, "cpu", 3) ||
				    !isdigit((unsigned char)line[3]))
					continue;
				cpu = atoi(line + 3);
				if (read_busy(line, cpu < 6 ? &idle0 : &idle6,
					      cpu < 6 ? &total0 : &total6))
					continue;
				if (cpu < 6) {
					sum_idle0 += idle0;
					sum_total0 += total0;
				} else {
					sum_idle6 += idle6;
					sum_total6 += total6;
				}
			}
			fclose(st);
		}
		if (have_prev) {
			if (sum_total0 > prev_total0)
				busy0 = 100.0 * (1.0 - (double)(sum_idle0 - prev_idle0) /
						 (double)(sum_total0 - prev_total0));
			if (sum_total6 > prev_total6)
				busy6 = 100.0 * (1.0 - (double)(sum_idle6 - prev_idle6) /
						 (double)(sum_total6 - prev_total6));
		}
		prev_idle0 = sum_idle0; prev_total0 = sum_total0;
		prev_idle6 = sum_idle6; prev_total6 = sum_total6;
		have_prev = 1;

		clock_gettime(CLOCK_REALTIME, &now);
		fprintf(fp, "%lld,%ld,%ld,%ld,%ld,%u,%u,%u,%u,%u,%u,%.1f,%.1f",
			(long long)now.tv_sec * 1000 + now.tv_nsec / 1000000,
			up,
			read_long("/sys/devices/system/cpu/cpufreq/policy0/scaling_cur_freq"),
			read_long("/sys/devices/system/cpu/cpufreq/policy6/scaling_cur_freq"),
			read_long("/sys/class/devfreq/13000000.gpu/cur_freq"),
			*(volatile uint32_t *)(csram + OFF_CUR_FREQ + 0 * 4),
			*(volatile uint32_t *)(csram + OFF_CUR_FREQ + 1 * 4),
			*(volatile uint32_t *)(csram + OFF_CUR_FREQ + 2 * 4),
			*(volatile uint32_t *)(csram + OFF_WFI + 0 * 4),
			*(volatile uint32_t *)(csram + OFF_WFI + 1 * 4),
			*(volatile uint32_t *)(csram + OFF_WFI + 2 * 4),
			busy0, busy6);
		for (int i = 0; i < nz; i++)
			fprintf(fp, ",%ld", read_long(zones[i].path));
		fprintf(fp, "\n");
		fflush(fp);

		struct timespec ts = {
			.tv_sec = interval_ms / 1000,
			.tv_nsec = (long)(interval_ms % 1000) * 1000000L,
		};
		nanosleep(&ts, NULL);
	}

	fclose(fp);
	munmap(map, PAGE_SIZE);
	fprintf(stdout, "DONE out=%s\n", out);
	return 0;
}
