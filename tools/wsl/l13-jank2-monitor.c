// SPDX-License-Identifier: GPL-2.0
/*
 * ruby L13 jank monitor: high-rate sampler for unlock / cold-start stutter.
 *
 * Parent process: strict 20ms sampler (CPU/GPU clocks, frame IRQ deltas,
 * PSI, MemAvailable, thermal).
 * Child process (forked, low rate): process/thread CPU accounting, new/exit
 * events, watched thread run-queue wait -- so the heavy /proc walk never
 * perturbs the 20ms sampling cadence.
 */
#define _GNU_SOURCE
#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <glob.h>
#include <signal.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>

#define MAX_ZONES	32
#define MAX_PROCS	4096
#define MAX_THREADS	256
#define MAX_WATCH	8
#define TOP_PROCS	12

struct zone {
	char type[64];
	char path[160];
};

struct proc_ent {
	int pid;
	unsigned long long utime, stime;
	int seen;
	char comm[32];
};

struct thread_ent {
	int tid;
	unsigned long long cpu_ns, wait_ns;
	int seen;
	char comm[32];
};

struct watch {
	int pid;
	int nth;
	struct thread_ent th[MAX_THREADS];
};

static struct proc_ent procs[MAX_PROCS];
static struct watch watches[MAX_WATCH];
static int nwatch;

static volatile sig_atomic_t stop;
static void on_signal(int sig) { (void)sig; stop = 1; }

static long long now_ms(clockid_t clk)
{
	struct timespec ts;
	clock_gettime(clk, &ts);
	return (long long)ts.tv_sec * 1000 + ts.tv_nsec / 1000000;
}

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

static void irq_snapshot(const char *const *names, unsigned long long *vals, int n)
{
	char done[8] = { 0 };
	FILE *fp = fopen("/proc/interrupts", "r");
	char line[1024];

	memset(vals, 0, sizeof(unsigned long long) * n);
	if (!fp)
		return;
	while (fgets(line, sizeof(line), fp)) {
		for (int i = 0; i < n; i++) {
			char *p;
			unsigned long long sum = 0;

			if (done[i] || !strstr(line, names[i]))
				continue;
			p = strchr(line, ':');
			if (!p)
				continue;
			p++;
			while (*p) {
				while (*p == ' ' || *p == '\t')
					p++;
				if (!isdigit((unsigned char)*p))
					break;
				sum += strtoull(p, &p, 10);
			}
			vals[i] = sum;
			done[i] = 1;
		}
	}
	fclose(fp);
}

static void parse_pressure(const char *path, double *avg10,
			   unsigned long long *total_us)
{
	FILE *fp = fopen(path, "r");
	char line[256];

	*avg10 = 0;
	*total_us = 0;
	if (!fp)
		return;
	while (fgets(line, sizeof(line), fp)) {
		double a10, a60, a300;
		unsigned long long tot;
		if (strncmp(line, "some", 4) != 0)
			continue;
		if (sscanf(line, "some avg10=%lf avg60=%lf avg300=%lf total=%llu",
			   &a10, &a60, &a300, &tot) == 4) {
			*avg10 = a10;
			*total_us = tot;
		}
		break;
	}
	fclose(fp);
}

static void log_event(FILE *ev, const char *fmt, ...)
{
	va_list ap;

	fprintf(ev, "%lld ", now_ms(CLOCK_REALTIME));
	va_start(ap, fmt);
	vfprintf(ev, fmt, ap);
	va_end(ap);
	fputc('\n', ev);
	fflush(ev);
}

static void fast_loop(int interval_ms, int duration, FILE *fs,
		      struct zone *zones, int nz, FILE *gpu_ev)
{
	const char *irq_names[7] = {
		"14007000.rdma", "14005000.ovl", "14006000.ovl",
		"14013000.dsi-controller", "panfrost-job", "panfrost-gpu",
		"panfrost-mmu",
	};
	unsigned long long prev_idle0 = 0, prev_total0 = 0;
	unsigned long long prev_idle6 = 0, prev_total6 = 0;
	unsigned long long prev_irq[7] = { 0 };
	int have_prev = 0, sample_no = 0;
	long prev_gpu_min = -1;
	double pcpu_a10 = 0, pmem_a10 = 0, pio_a10 = 0;
	unsigned long long pcpu_t = 0, pmem_t = 0, pio_t = 0;
	long memavail = -1;
	time_t start = time(NULL);
	long long next = now_ms(CLOCK_MONOTONIC);
	unsigned long long irq[7];

	while (!stop && time(NULL) - start < duration) {
		long long er = now_ms(CLOCK_REALTIME);
		long long mo = now_ms(CLOCK_MONOTONIC);
		FILE *st;
		char line[512];
		unsigned long long idle0 = 0, total0 = 0, idle6 = 0, total6 = 0;
		unsigned long long sum_idle0 = 0, sum_total0 = 0;
		unsigned long long sum_idle6 = 0, sum_total6 = 0;
		double busy0 = -1, busy6 = -1;
		long gpu_min = read_long("/sys/class/devfreq/13000000.gpu/min_freq");
		long gpu_cur = read_long("/sys/class/devfreq/13000000.gpu/cur_freq");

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

		irq_snapshot(irq_names, irq, 7);
		if (!have_prev)
			for (int i = 0; i < 7; i++)
				prev_irq[i] = irq[i];

		if ((sample_no % 5) == 0) {
			parse_pressure("/proc/pressure/cpu", &pcpu_a10, &pcpu_t);
			parse_pressure("/proc/pressure/memory", &pmem_a10, &pmem_t);
			parse_pressure("/proc/pressure/io", &pio_a10, &pio_t);
			memavail = -1;
			st = fopen("/proc/meminfo", "r");
			if (st) {
				while (fgets(line, sizeof(line), st)) {
					if (sscanf(line, "MemAvailable: %ld kB", &memavail) == 1)
						break;
				}
				fclose(st);
			}
		}

		fprintf(fs, "%lld,%lld,%ld,%ld,%ld,%ld",
			er, mo,
			read_long("/sys/devices/system/cpu/cpufreq/policy0/scaling_cur_freq"),
			read_long("/sys/devices/system/cpu/cpufreq/policy6/scaling_cur_freq"),
			gpu_cur, gpu_min);
		fprintf(fs, ",%.1f,%.1f", busy0, busy6);
		for (int i = 0; i < 7; i++)
			fprintf(fs, ",%llu", irq[i] - prev_irq[i]);
		for (int i = 0; i < 7; i++)
			prev_irq[i] = irq[i];
		fprintf(fs, ",%.2f,%llu,%.2f,%llu,%.2f,%llu,%ld",
			pcpu_a10, pcpu_t, pmem_a10, pmem_t, pio_a10, pio_t, memavail);
		if ((sample_no % 10) == 0)
			for (int i = 0; i < nz; i++)
				fprintf(fs, ",%ld", read_long(zones[i].path));
		else
			for (int i = 0; i < nz; i++)
				fprintf(fs, ",");
		fprintf(fs, "\n");

		if (prev_gpu_min >= 0 && gpu_min != prev_gpu_min)
			log_event(gpu_ev, "GPU_MIN %ld -> %ld", prev_gpu_min, gpu_min);
		prev_gpu_min = gpu_min;
		have_prev = 1;
		sample_no++;

		next += interval_ms;
		long long now = now_ms(CLOCK_MONOTONIC);
		if (next > now) {
			struct timespec ts = {
				.tv_sec = (next - now) / 1000,
				.tv_nsec = ((next - now) % 1000) * 1000000L,
			};
			nanosleep(&ts, NULL);
		} else {
			next = now;
		}
	}
}

static void proc_loop(int proc_ms, int duration, FILE *fp, FILE *ft, FILE *ev)
{
	int scan_no = 0;
	time_t start = time(NULL);
	long long next = now_ms(CLOCK_MONOTONIC);

	while (!stop && time(NULL) - start < duration) {
		long long er = now_ms(CLOCK_REALTIME);
		long long mo = now_ms(CLOCK_MONOTONIC);

		if (mo >= next) {
			struct dirent *de;
			DIR *dir = opendir("/proc");
			static int cur_seen[MAX_PROCS];
			static unsigned long long d_ut[MAX_PROCS], d_st[MAX_PROCS];
			int nd = 0;
			double tick_ms = 1000.0 / sysconf(_SC_CLK_TCK);

			next = mo + proc_ms;
			scan_no++;
			if (dir) {
				for (int i = 0; i < MAX_PROCS; i++)
					procs[i].seen = 0;
				while ((de = readdir(dir)) != NULL) {
					int pid;
					char p[160], buf[1024], *rp, *tok;
					FILE *pf;
					int ti = 0, slot = -1;
					unsigned long long ut = 0, stt = 0;

					if (!isdigit((unsigned char)de->d_name[0]))
						continue;
					pid = atoi(de->d_name);
					snprintf(p, sizeof(p), "/proc/%d/stat", pid);
					pf = fopen(p, "r");
					if (!pf)
						continue;
					if (!fgets(buf, sizeof(buf), pf)) {
						fclose(pf);
						continue;
					}
					fclose(pf);
					rp = strrchr(buf, ')');
					if (!rp)
						continue;
					tok = strtok(rp + 2, " ");
					while (tok) {
						if (ti == 11) ut = strtoull(tok, NULL, 10);
						else if (ti == 12) stt = strtoull(tok, NULL, 10);
						ti++;
						tok = strtok(NULL, " ");
					}
					for (int i = 0; i < MAX_PROCS; i++) {
						if (procs[i].pid == pid) {
							slot = i;
							break;
						}
						if (slot < 0 && procs[i].pid == 0)
							slot = i;
					}
					if (slot < 0)
						continue;
					if (procs[slot].pid != pid) {
						procs[slot].pid = pid;
						procs[slot].utime = ut;
						procs[slot].stime = stt;
						procs[slot].seen = 2;
						memset(procs[slot].comm, 0, sizeof(procs[slot].comm));
						{
							char cb[64];
							snprintf(p, sizeof(p), "/proc/%d/comm", pid);
							if (read_file(p, cb, sizeof(cb)) == 0)
								snprintf(procs[slot].comm,
									 sizeof(procs[slot].comm), "%s", cb);
						}
						if (scan_no > 1) {
							char cmdbuf[256] = "";
							snprintf(p, sizeof(p), "/proc/%d/cmdline", pid);
							FILE *cf = fopen(p, "r");
							if (cf) {
								size_t r = fread(cmdbuf, 1, sizeof(cmdbuf) - 1, cf);
								cmdbuf[r] = '\0';
								for (size_t k = 0; k < r; k++)
									if (!cmdbuf[k])
										cmdbuf[k] = ' ';
								fclose(cf);
							}
							log_event(ev, "NEW pid=%d comm=%s cmd=%s", pid,
								  procs[slot].comm, cmdbuf);
						}
						d_ut[slot] = 0;
						d_st[slot] = 0;
						cur_seen[nd++] = slot;
					} else {
						unsigned long long du = ut - procs[slot].utime;
						unsigned long long ds = stt - procs[slot].stime;
						d_ut[slot] = (unsigned long long)(du * tick_ms);
						d_st[slot] = (unsigned long long)(ds * tick_ms);
						procs[slot].utime = ut;
						procs[slot].stime = stt;
						procs[slot].seen = 1;
						cur_seen[nd++] = slot;
					}
				}
				closedir(dir);

				for (int i = 0; i < MAX_PROCS; i++) {
					if (procs[i].pid && procs[i].seen == 0) {
						if (scan_no > 1 && procs[i].comm[0])
							log_event(ev, "EXIT pid=%d comm=%s",
								  procs[i].pid, procs[i].comm);
						procs[i].pid = 0;
						procs[i].comm[0] = '\0';
					}
				}

				for (int n = 0; n < TOP_PROCS && nd > 0; n++) {
					int best = -1;
					for (int k = 0; k < nd; k++) {
						int s = cur_seen[k];
						if (d_ut[s] == (unsigned long long)-1)
							continue;
						if (best < 0 ||
						    d_ut[s] + d_st[s] > d_ut[cur_seen[best]] + d_st[cur_seen[best]])
							best = k;
					}
					if (best < 0 || d_ut[cur_seen[best]] + d_st[cur_seen[best]] == 0)
						break;
					int s = cur_seen[best];
					fprintf(fp, "%lld,%lld,%d,%s,%llu,%llu,%llu,0\n",
						er, mo, procs[s].pid, procs[s].comm,
						d_ut[s], d_st[s], d_ut[s] + d_st[s]);
					d_ut[s] = (unsigned long long)-1;
				}
				for (int i = 0; i < MAX_PROCS; i++) {
					unsigned long long du, ds;
					if (!procs[i].pid || procs[i].seen == 0)
						continue;
					if (strcmp(procs[i].comm, "kwin_wayland") &&
					    strcmp(procs[i].comm, "plasmashell") &&
					    strncmp(procs[i].comm, "kscreenlocker", 13) &&
					    strcmp(procs[i].comm, "plasma-settings"))
						continue;
					du = d_ut[i] == (unsigned long long)-1 ? 0 : d_ut[i];
					ds = d_ut[i] == (unsigned long long)-1 ? 0 : d_st[i];
					fprintf(fp, "%lld,%lld,%d,%s,%llu,%llu,%llu,1\n",
						er, mo, procs[i].pid, procs[i].comm,
						du, ds, du + ds);
				}
			}

			/* watched-process thread deltas */
			for (int i = 0; i < MAX_PROCS && nwatch < MAX_WATCH; i++) {
				int found = 0;
				if (!procs[i].pid || procs[i].seen == 0)
					continue;
				if (strcmp(procs[i].comm, "kwin_wayland") &&
				    strcmp(procs[i].comm, "plasmashell") &&
				    strncmp(procs[i].comm, "kscreenlocker", 13))
					continue;
				for (int w = 0; w < nwatch; w++)
					if (watches[w].pid == procs[i].pid)
						found = 1;
				if (!found) {
					watches[nwatch].pid = procs[i].pid;
					watches[nwatch].nth = 0;
					nwatch++;
				}
			}
			for (int w = 0; w < nwatch; w++) {
				char tp[128];
				DIR *td;
				struct dirent *tde;

				if (watches[w].pid == 0)
					continue;
				snprintf(tp, sizeof(tp), "/proc/%d/task", watches[w].pid);
				td = opendir(tp);
				if (!td)
					continue;
				for (int k = 0; k < watches[w].nth; k++)
					watches[w].th[k].seen = 0;
				while ((tde = readdir(td)) != NULL) {
					int tid, found = -1;
					char p2[160], cb[64];
					FILE *pf;
					unsigned long long cpu_ns = 0, wait_ns = 0;

					if (!isdigit((unsigned char)tde->d_name[0]))
						continue;
					tid = atoi(tde->d_name);
					snprintf(p2, sizeof(p2), "/proc/%d/task/%d/schedstat",
						 watches[w].pid, tid);
					pf = fopen(p2, "r");
					if (!pf)
						continue;
					if (fscanf(pf, "%llu %llu", &cpu_ns, &wait_ns) != 2) {
						cpu_ns = 0;
						wait_ns = 0;
					}
					fclose(pf);
					for (int k = 0; k < watches[w].nth; k++)
						if (watches[w].th[k].tid == tid) {
							found = k;
							break;
						}
					if (found < 0 && watches[w].nth < MAX_THREADS) {
						found = watches[w].nth++;
						watches[w].th[found].tid = tid;
						watches[w].th[found].cpu_ns = cpu_ns;
						watches[w].th[found].wait_ns = wait_ns;
						watches[w].th[found].seen = 1;
						snprintf(p2, sizeof(p2), "/proc/%d/task/%d/comm",
							 watches[w].pid, tid);
						if (read_file(p2, cb, sizeof(cb)) == 0)
							snprintf(watches[w].th[found].comm,
								 sizeof(watches[w].th[found].comm), "%s", cb);
					} else if (found >= 0) {
						unsigned long long dc = cpu_ns - watches[w].th[found].cpu_ns;
						unsigned long long dw = wait_ns - watches[w].th[found].wait_ns;
						watches[w].th[found].cpu_ns = cpu_ns;
						watches[w].th[found].wait_ns = wait_ns;
						watches[w].th[found].seen = 1;
						fprintf(ft, "%lld,%lld,%d,%d,%s,%.1f,%.1f\n",
							er, mo, watches[w].pid, tid,
							watches[w].th[found].comm,
							dc / 1e6, dw / 1e6);
					}
				}
				closedir(td);
			}
		}

		struct timespec ts = { .tv_sec = 0, .tv_nsec = 20000000L };
		nanosleep(&ts, NULL);
	}
}

int main(int argc, char **argv)
{
	const char *outdir = "/var/log/ruby-jank";
	int interval_ms = 20;
	int proc_ms = 1000;
	int duration = 300;
	int opt, nz = 0;
	struct zone zones[MAX_ZONES];
	FILE *fs = NULL, *fp = NULL, *ft = NULL, *ev = NULL, *fg = NULL;
	char path[256];
	glob_t g;
	pid_t child;

	while ((opt = getopt(argc, argv, "o:i:p:d:h")) != -1) {
		switch (opt) {
		case 'o': outdir = optarg; break;
		case 'i': interval_ms = atoi(optarg); break;
		case 'p': proc_ms = atoi(optarg); break;
		case 'd': duration = atoi(optarg); break;
		default:
			fprintf(stderr, "usage: %s [-o dir] [-i ms] [-p ms] [-d s]\n", argv[0]);
			return 1;
		}
	}

	signal(SIGINT, on_signal);
	signal(SIGTERM, on_signal);
	signal(SIGHUP, on_signal);

	memset(&g, 0, sizeof(g));
	if (glob("/sys/class/thermal/thermal_zone*", 0, NULL, &g) == 0) {
		for (size_t i = 0; i < g.gl_pathc && nz < MAX_ZONES; i++) {
			snprintf(path, sizeof(path), "%s/type", g.gl_pathv[i]);
			if (read_file(path, zones[nz].type, sizeof(zones[nz].type)))
				continue;
			snprintf(zones[nz].path, sizeof(zones[nz].path),
				 "%s/temp", g.gl_pathv[i]);
			nz++;
		}
	}
	globfree(&g);

	snprintf(path, sizeof(path), "%s/zones.txt", outdir);
	FILE *fz = fopen(path, "w");
	if (fz) {
		for (int i = 0; i < nz; i++)
			fprintf(fz, "%d %s\n", i, zones[i].type);
		fclose(fz);
	}

	snprintf(path, sizeof(path), "%s/samples.csv", outdir);
	fs = fopen(path, "w");
	snprintf(path, sizeof(path), "%s/procs.csv", outdir);
	fp = fopen(path, "w");
	snprintf(path, sizeof(path), "%s/threads.csv", outdir);
	ft = fopen(path, "w");
	snprintf(path, sizeof(path), "%s/events.log", outdir);
	ev = fopen(path, "w");
	snprintf(path, sizeof(path), "%s/gpu_events.log", outdir);
	fg = fopen(path, "w");
	if (!fs || !fp || !ft || !ev || !fg) {
		fprintf(stderr, "open output files under %s: %s\n", outdir, strerror(errno));
		return 3;
	}
	setvbuf(fs, NULL, _IOLBF, 0);
	setvbuf(fp, NULL, _IOLBF, 0);
	setvbuf(ft, NULL, _IOLBF, 0);
	setvbuf(ev, NULL, _IOLBF, 0);
	setvbuf(fg, NULL, _IOLBF, 0);

	fprintf(fs, "epoch_ms,mono_ms,cpu0_khz,cpu6_khz,gpu_hz,gpu_min_hz,"
		"busy0_pct,busy6_pct,irq_rdma,irq_ovl0,irq_ovl1,irq_dsi,"
		"irq_pf_job,irq_pf_gpu,irq_pf_mmu,psi_cpu_avg10,psi_cpu_total_us,"
		"psi_mem_avg10,psi_mem_total_us,psi_io_avg10,psi_io_total_us,mem_avail_kb");
	for (int i = 0; i < nz; i++)
		fprintf(fs, ",temp_%s", zones[i].type);
	fprintf(fs, "\n");
	fprintf(fp, "epoch_ms,mono_ms,pid,comm,utime_ms,stime_ms,total_ms,key\n");
	fprintf(ft, "epoch_ms,mono_ms,pid,tid,comm,cpu_ms,wait_ms\n");

	printf("READY outdir=%s interval=%dms proc=%dms duration=%ds zones=%d\n",
	       outdir, interval_ms, proc_ms, duration, nz);
	fflush(stdout);

	child = fork();
	if (child == 0) {
		fclose(fs);
		fclose(fg);
		proc_loop(proc_ms, duration, fp, ft, ev);
		fclose(fp); fclose(ft); fclose(ev);
		_exit(0);
	}
	fclose(fp); fclose(ft); fclose(ev);
	fast_loop(interval_ms, duration, fs, zones, nz, fg);
	fclose(fs); fclose(fg);
	if (child > 0)
		waitpid(child, NULL, 0);
	printf("DONE outdir=%s\n", outdir);
	return 0;
}
