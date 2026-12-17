// SPDX-License-Identifier: GPL-2.0-only
// L7.0 init: M2.3 base (fb console + NCM + ssh/telnet lifeline)
// + switch_root into UFS rootfs and exec systemd as PID 1.
#include <arpa/inet.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <net/if.h>
#include <net/route.h>
#include <netinet/in.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/mount.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#include "font8x16.h"

#define FB_PA     0x7cdfc000UL
#define FB_SIZE   0x9f6e00UL
#define FB_STRIDE 4352
#define FB_H      2400
#define CHAR_W    8
#define LINE_H    16
#define COLS      (1080 / CHAR_W)
#define ROWS      (FB_H / LINE_H)
#define FG        0xffffffffU
#define BG        0xff101018U
#define HDR_BG    0xff203040U
#define CFG       "/sys/kernel/config"

static volatile uint32_t *fb;
static char grid[ROWS][COLS + 1];
static int cur_line = 1;
static int draw_on;
static int kmsg_fd = -1;
static int ip_done;
static int sr_log_fd = -1;
static int root_mounted;
static pid_t g_ssh22 = -1;
static char g_udc[128];

static void wr(const char *path, const char *s)
{
	int fd = open(path, O_WRONLY | O_APPEND);

	if (fd >= 0) {
		if (write(fd, s, strlen(s)) < 0)
			;
		close(fd);
	}
}

static void wfile(const char *path, const char *val)
{
	int fd = open(path, O_WRONLY);

	if (fd >= 0) {
		if (write(fd, val, strlen(val)) < 0)
			;
		close(fd);
	}
}

static int soft_connect(int on)
{
	char p[256];

	if (!g_udc[0])
		return -1;
	snprintf(p, sizeof(p), "/sys/class/udc/%s/soft_connect", g_udc);
	wfile(p, on ? "connect" : "disconnect");
	return 0;
}

static void logf(const char *fmt, ...)
{
	char buf[220];
	va_list ap;
	int n;

	va_start(ap, fmt);
	n = vsnprintf(buf, sizeof(buf) - 2, fmt, ap);
	va_end(ap);
	if (n < 0)
		return;
	buf[n++] = '\n';
	buf[n] = 0;
	wr("/dev/kmsg", buf);
	wr("/dev/pmsg0", buf);
	if (sr_log_fd >= 0 && write(sr_log_fd, buf, n) < 0)
		;
}

static void pixel(int x, int y, uint32_t c)
{
	fb[y * (FB_STRIDE / 4) + x] = c;
}

static void draw_char(int cx, int cy, unsigned char ch)
{
	const unsigned char *g = &m1_font[ch * 16];
	int r, b;

	for (r = 0; r < 16; r++)
		for (b = 0; b < 8; b++)
			if (g[r] & (0x80 >> b))
				pixel(cx * CHAR_W + b, cy * LINE_H + r, FG);
}

static void draw_line(int row)
{
	int c, x, y;

	for (c = 0; c <= COLS; c++)
		for (y = 0; y < LINE_H; y++)
			for (x = c * CHAR_W; x < (c + 1) * CHAR_W && x < 1080; x++)
				pixel(x, row * LINE_H + y,
				      row == 0 ? HDR_BG : BG);
	for (c = 0; c < COLS && grid[row][c]; c++)
		draw_char(c, row, grid[row][c]);
}

static void scroll(void)
{
	if (draw_on) {
		void *base = (void *)fb;
		size_t top = LINE_H * FB_STRIDE;
		size_t move = (size_t)(ROWS - 2) * LINE_H * FB_STRIDE;

		memmove((char *)base + top,
			(char *)base + top + LINE_H * FB_STRIDE, move);
	}
	memmove(&grid[1][0], &grid[2][0], (ROWS - 2) * (COLS + 1));
	memset(&grid[ROWS - 1][0], 0, COLS + 1);
	if (draw_on)
		draw_line(ROWS - 1);
}

static void putch(unsigned char ch)
{
	int len;

	if (ch == '\n') {
		if (draw_on)
			draw_line(cur_line);
		cur_line++;
		if (cur_line >= ROWS - 1) {
			scroll();
			cur_line = ROWS - 1;
		}
		memset(&grid[cur_line][0], 0, COLS + 1);
		return;
	}
	if (ch < 32 || ch > 126)
		ch = '.';
	len = strlen(grid[cur_line]);
	if (len >= COLS - 1)
		return;
	grid[cur_line][len] = ch;
}

static void feed(const char *buf, int n)
{
	const char *msg = buf;
	int i;

	for (i = 0; i < n; i++)
		if (buf[i] == ';') {
			msg = &buf[i + 1];
			break;
		}
	for (i = 0; msg + i < buf + n; i++)
		putch(msg[i]);
}

static void fb_init(void)
{
	int fd = open("/dev/mem", O_RDWR | O_SYNC);
	void *m;
	int i;

	if (fd < 0) {
		wr("/dev/kmsg", "RUBY-M1: /dev/mem open failed\n");
		return;
	}
	m = mmap(NULL, FB_SIZE, PROT_READ | PROT_WRITE, MAP_SHARED, fd, FB_PA);
	close(fd);
	if (m == MAP_FAILED) {
		wr("/dev/kmsg", "RUBY-M1: fb mmap failed\n");
		return;
	}
	fb = m;
	for (i = 0; i < (int)(FB_SIZE / 4); i++)
		fb[i] = BG;
	snprintf(grid[0], COLS + 1, "RUBY-M1 M2 console 1080x2400");
	draw_line(0);
}

static void drain_kmsg(void)
{
	static char buf[4096];
	int n;

	while ((n = read(kmsg_fd, buf, sizeof(buf) - 1)) > 0)
		feed(buf, n);
}

static void repaint(void)
{
	int r;

	for (r = 1; r < ROWS; r++)
		draw_line(r);
	draw_on = 1;
}

static void dump_deferred(void)
{
	char b[4096];
	char *p;
	int fd, n, cnt = 0;

	fd = open("/sys/kernel/debug/devices_deferred", O_RDONLY);
	if (fd < 0) {
		logf("DFR: no list errno=%d", errno);
		return;
	}
	n = read(fd, b, sizeof(b) - 1);
	close(fd);
	if (n <= 0) {
		logf("DFR: empty");
		return;
	}
	b[n] = 0;
	p = b;
	while (*p && cnt < 20) {
		char *e = strchr(p, '\n');

		if (e)
			*e = 0;
		logf("DFR: %.120s", p);
		cnt++;
		if (!e)
			break;
		p = e + 1;
	}
}

static void probe_udc(void)
{
	DIR *d = opendir("/sys/class/udc");
	struct dirent *de;
	int n = 0;

	if (!d) {
		logf("M2 udc: /sys/class/udc missing");
		return;
	}
	while ((de = readdir(d))) {
		if (de->d_name[0] == '.')
			continue;
		logf("M2 udc: %.100s", de->d_name);
		n++;
	}
	closedir(d);
	if (!n)
		logf("M2 udc: none");
}

static int mkdir_ok(const char *p)
{
	if (mkdir(p, 0755) == 0 || errno == EEXIST)
		return 0;
	logf("M2 gadget: mkdir %.120s fail errno=%d", p, errno);
	return -1;
}

static void gadget_setup(void)
{
	char p[256];
	DIR *d;
	struct dirent *de;
	char udc[128] = "";

	mkdir_ok("/sys/kernel/config");
	if (mount("configfs", "/sys/kernel/config", "configfs", 0, "") != 0 &&
	    errno != EBUSY)
		logf("M2 gadget: mount configfs fail errno=%d", errno);
	snprintf(p, sizeof(p), "%s/usb_gadget", CFG);
	mkdir_ok(p);
	snprintf(p, sizeof(p), "%s/usb_gadget/g1", CFG);
	if (mkdir_ok(p))
		return;
	wfile(CFG "/usb_gadget/g1/idVendor", "0x1d6b");
	wfile(CFG "/usb_gadget/g1/idProduct", "0x0104");
	wfile(CFG "/usb_gadget/g1/bcdUSB", "0x0200");
	wfile(CFG "/usb_gadget/g1/bcdDevice", "0x0100");
	mkdir_ok(CFG "/usb_gadget/g1/strings/0x409");
	wfile(CFG "/usb_gadget/g1/strings/0x409/serialnumber", "ruby0001");
	wfile(CFG "/usb_gadget/g1/strings/0x409/manufacturer", "ruby");
	wfile(CFG "/usb_gadget/g1/strings/0x409/product", "ruby-m1");
	mkdir_ok(CFG "/usb_gadget/g1/configs/c.1");
	mkdir_ok(CFG "/usb_gadget/g1/configs/c.1/strings/0x409");
	wfile(CFG "/usb_gadget/g1/configs/c.1/strings/0x409/configuration",
	      "NCM");
	mkdir_ok(CFG "/usb_gadget/g1/functions/ncm.usb0");
	if (symlink(CFG "/usb_gadget/g1/functions/ncm.usb0",
		    CFG "/usb_gadget/g1/configs/c.1/ncm.usb0") != 0 &&
	    errno != EEXIST)
		logf("M2 gadget: symlink fail errno=%d", errno);
	d = opendir("/sys/class/udc");
	if (!d) {
		logf("M2 gadget: no udc dir");
		return;
	}
	g_udc[0] = 0;
	while ((de = readdir(d))) {
		if (de->d_name[0] == '.')
			continue;
		snprintf(udc, sizeof(udc), "%s", de->d_name);
		break;
	}
	closedir(d);
	if (!udc[0]) {
		logf("M2 gadget: no udc to bind");
		return;
	}
	logf("M2 gadget: binding UDC=%.80s", udc);
	wfile(CFG "/usb_gadget/g1/UDC", udc);
	logf("M2 gadget: bound UDC=%.80s", udc);
	snprintf(g_udc, sizeof(g_udc), "%s", udc);
}

static int set_usb0_ip(void)
{
	struct ifreq ifr;
	struct sockaddr_in *sin;
	struct rtentry rt;
	int s = socket(AF_INET, SOCK_DGRAM, 0);

	if (s < 0)
		return -1;
	memset(&ifr, 0, sizeof(ifr));
	strncpy(ifr.ifr_name, "usb0", IFNAMSIZ - 1);
	sin = (struct sockaddr_in *)&ifr.ifr_addr;
	sin->sin_family = AF_INET;
	inet_pton(AF_INET, "192.168.7.2", &sin->sin_addr);
	if (ioctl(s, SIOCSIFADDR, &ifr) != 0) {
		close(s);
		return -1;
	}
	sin = (struct sockaddr_in *)&ifr.ifr_netmask;
	sin->sin_family = AF_INET;
	inet_pton(AF_INET, "255.255.255.0", &sin->sin_addr);
	if (ioctl(s, SIOCSIFNETMASK, &ifr) != 0) {
		close(s);
		return -1;
	}
	if (ioctl(s, SIOCGIFFLAGS, &ifr) == 0) {
		ifr.ifr_flags |= IFF_UP | IFF_RUNNING;
		ioctl(s, SIOCSIFFLAGS, &ifr);
	}
	/* default route via the host side of the NCM link */
	memset(&rt, 0, sizeof(rt));
	sin = (struct sockaddr_in *)&rt.rt_gateway;
	sin->sin_family = AF_INET;
	inet_pton(AF_INET, "192.168.7.1", &sin->sin_addr);
	sin = (struct sockaddr_in *)&rt.rt_dst;
	sin->sin_family = AF_INET;
	sin->sin_addr.s_addr = INADDR_ANY;
	sin = (struct sockaddr_in *)&rt.rt_genmask;
	sin->sin_family = AF_INET;
	sin->sin_addr.s_addr = INADDR_ANY;
	rt.rt_flags = RTF_UP | RTF_GATEWAY;
	rt.rt_dev = "usb0";
	ioctl(s, SIOCADDRT, &rt);	/* EEXIST is fine */
	close(s);
	return 0;
}

static void start_dropbear(void)
{
	pid_t pid = fork();

	if (pid == 0) {
		int fd = open("/dev/kmsg", O_WRONLY);

		if (fd >= 0) {
			dup2(fd, 1);
			dup2(fd, 2);
		}
		execl("/sbin/dropbear", "dropbear", "-R", "-s", "-p", "22",
		      "-F", (char *)NULL);
		logf("M2.3 sshd: exec fail errno=%d", errno);
		_exit(127);
	}
	if (pid < 0) {
		logf("M2.3 sshd: fork fail errno=%d", errno);
		return;
	}
	logf("M2.3 sshd: started pid=%d port=22", (int)pid);
	g_ssh22 = pid;
}

static void start_telnetd(void)
{
	pid_t pid = fork();

	if (pid == 0) {
		execl("/bin/busybox", "busybox", "telnetd",
		      "-l", "/bin/sh", "-p", "23", (char *)NULL);
		logf("M2.3 telnetd: exec fail errno=%d", errno);
		_exit(127);
	}
	if (pid < 0) {
		logf("M2.3 telnetd: fork fail errno=%d", errno);
		return;
	}
	logf("M2.3 telnetd: started pid=%d port=23", (int)pid);
}

static int wait_block(const char *path, int seconds){
	int i;

	for (i = 0; i < seconds * 10; i++) {
		if (access(path, F_OK) == 0)
			return 0;
		usleep(100000);
	}
	return -1;
}

static int mount_rootfs(void)
{
	const char *devs[] = { "/dev/sda78", "/dev/sdb78", "/dev/sdc78" };
	const char *dev = NULL;
	int i, rc;

	for (i = 0; i < 3; i++) {
		if (wait_block(devs[i], 8) == 0) {
			dev = devs[i];
			break;
		}
	}
	if (!dev) {
		logf("M3 root: no UFS block dev yet");
		return -1;
	}
	mkdir("/newroot", 0755);
	rc = mount(dev, "/newroot", "ext4", MS_RELATIME, "");
	if (rc != 0) {
		logf("M3 root: mount %s failed errno=%d", dev, errno);
		return -1;
	}
	mkdir("/newroot/dev", 0755);
	mkdir("/newroot/dev/pts", 0755);
	mkdir("/newroot/proc", 0755);
	mkdir("/newroot/sys", 0755);
	mkdir("/newroot/run", 0755);
	logf("M3 root: mounted %s rw", dev);
	return 0;
}

/*
 * L7: switch_root into the UFS rootfs and exec systemd as PID 1.
 * The initramfs dropbear :22 / telnetd listeners are deliberately left
 * alive as a bring-up lifeline: they keep their FDs and, after MS_MOVE,
 * resolve paths against the UFS root, independent of systemd's health.
 * Expected side effect: systemd ssh.service fails on the :22 conflict.
 * After the /dev move, kmsg path logging stops; switchroot.log (sr_log_fd)
 * keeps capturing the rest of the switch sequence.
 */
static void switch_to_systemd(void) __attribute__((noreturn));

static void switch_to_systemd(void)
{
	char *argv[] = { "/sbin/init", NULL };
	char *envp[] = { "HOME=/", "TERM=linux",
			 "PATH=/sbin:/bin:/usr/sbin:/usr/bin", NULL };

	if (mount("/dev", "/newroot/dev", NULL, MS_MOVE, NULL) != 0)
		logf("L7 switch: move /dev errno=%d", errno);
	if (mount("/proc", "/newroot/proc", NULL, MS_MOVE, NULL) != 0)
		logf("L7 switch: move /proc errno=%d", errno);
	if (mount("/sys", "/newroot/sys", NULL, MS_MOVE, NULL) != 0)
		logf("L7 switch: move /sys errno=%d", errno);
	if (chdir("/newroot") != 0)
		logf("L7 switch: chdir errno=%d", errno);
	if (mount("/newroot", "/", NULL, MS_MOVE, NULL) != 0)
		logf("L7 switch: move root errno=%d", errno);
	if (chroot(".") != 0)
		logf("L7 switch: chroot errno=%d", errno);
	if (chdir("/") != 0)
		logf("L7 switch: chdir / errno=%d", errno);
	logf("L7 switch: exec /sbin/init (systemd PID1)");
	execve("/sbin/init", argv, envp);
	logf("L7 switch: exec failed errno=%d", errno);
	for (;;)
		sleep(3600);
}

static void pump(pid_t child)
{
	char buf[4096];
	time_t last = 0;
	time_t start = time(NULL);
	time_t next_net = 0, next_wd = 0;
	int tick = 0, reaped = 0, tmo = 0;

	for (;;) {
		int n, st;
		pid_t w;

		while ((n = read(kmsg_fd, buf, sizeof(buf) - 1)) > 0)
			feed(buf, n);
		if (time(NULL) - last >= 10) {
			logf("RUBY-M1 tick %d ip=%d root=%d", tick++, ip_done,
			     root_mounted);
			last = time(NULL);
		}

		/* network watchdog: keep usb0 at 192.168.7.2 */
		if (time(NULL) >= next_net) {
			char s[32] = "";
			int fd = open("/sys/class/net/usb0/operstate", O_RDONLY);
			int up = 0;

			if (fd >= 0) {
				n = read(fd, s, sizeof(s) - 1);
				close(fd);
				if (n > 0 && s[0] == 'u')
					up = 1;
			}
			if (!up || !ip_done) {
				if (set_usb0_ip() == 0 && !ip_done) {
					logf("M2 net: usb0 192.168.7.2/24 up");
					ip_done = 1;
				}
			}
			next_net = time(NULL) + 3;
		}

		/* mount rootfs then switch_root into systemd (never returns) */
		if (ip_done && !root_mounted) {
			if (mount_rootfs() == 0) {
				root_mounted = 1;
				sr_log_fd = open("/newroot/root/switchroot.log",
						 O_WRONLY | O_CREAT | O_APPEND,
						 0600);
				logf("L7 root: ready, switch_root to systemd");
				switch_to_systemd();
			}
		}

		/* ssh watchdogs: restart any exited listener */
		if (time(NULL) >= next_wd) {
			if (g_ssh22 > 0) {
				w = waitpid(g_ssh22, &st, WNOHANG);
				if (w == g_ssh22) {
					logf("M2.3 sshd: exited, restarting");
					g_ssh22 = -1;
				}
			}
			if (g_ssh22 <= 0)
				start_dropbear();
			next_wd = time(NULL) + 3;
		}

		if (child > 0 && !reaped) {
			w = waitpid(child, &st, WNOHANG);
			if (w == child) {
				logf("M2 gadget: child exit status=%d",
				     WIFEXITED(st) ? WEXITSTATUS(st) : -1);
				reaped = 1;
			} else if (!tmo && time(NULL) - start > 15) {
				logf("M2 gadget: TIMEOUT/hung");
				tmo = 1;
			}
		}
		usleep(500000);
	}
}

int main(void)
{
	pid_t pid;

	mkdir("/dev", 0755);
	mkdir("/proc", 0755);
	mkdir("/sys", 0755);
	mount("devtmpfs", "/dev", "devtmpfs", 0, "");
	mount("proc", "/proc", "proc", 0, "");
	mount("sysfs", "/sys", "sysfs", 0, "");
	mkdir("/sys/kernel/debug", 0755);
	mount("debugfs", "/sys/kernel/debug", "debugfs", 0, "");
	mkdir("/dev/pts", 0755);
	mount("devpts", "/dev/pts", "devpts", 0, "mode=0620,gid=5");

	wr("/dev/kmsg", "RUBY-M1: init alive\n");
	wr("/dev/pmsg0", "RUBY-M1: pmsg alive\n");
	fb_init();
	kmsg_fd = open("/dev/kmsg", O_RDONLY | O_NONBLOCK);
	drain_kmsg();
	wr("/dev/kmsg", "RUBY-M1: fb console up\n");
	draw_on = 1;
	repaint();

	pid = fork();
	if (pid == 0) {
		dump_deferred();
		probe_udc();
		gadget_setup();
		if (g_udc[0]) {
			logf("M2 gadget: detach 150ms (UDC soft_connect)");
			soft_connect(0);
			usleep(150000);
			soft_connect(1);
			logf("M2 gadget: re-attached");
		}
		start_dropbear();
		start_telnetd();
		logf("M2 gadget: child done");		_exit(0);
	}
	pump(pid);
}