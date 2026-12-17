// SPDX-License-Identifier: GPL-2.0-only
/* L1 minimal init: prove userspace reached. Mount /dev, paint whole framebuffer
 * magenta, log to kmsg/pmsg0, then sleep forever.
 * If screen turns magenta => /init executed successfully (userspace alive).
 */
#include <stdio.h>
#include <stdlib.h>
#include <fcntl.h>
#include <unistd.h>
#include <string.h>
#include <errno.h>
#include <sys/mman.h>
#include <sys/mount.h>
#include <sys/stat.h>

#define FB_PA     0x7cdfc000UL
#define FB_SIZE   0x9f6e00UL   /* ~10MB visible layer */
#define FB_STRIDE 4352

static void wr_msg(const char *path, const char *msg)
{
    int fd = open(path, O_WRONLY | O_APPEND);
    if (fd >= 0) {
        if (write(fd, msg, strlen(msg)) < 0)
            ;
        close(fd);
    }
}

static void paint(unsigned int color)
{
    int fd = open("/dev/mem", O_RDWR | O_SYNC);
    if (fd < 0) {
        wr_msg("/dev/kmsg", "RUBY-MININIT: /dev/mem open failed\n");
        wr_msg("/dev/pmsg0", "RUBY-MININIT: /dev/mem open failed\n");
        for (;;) pause();
    }
    unsigned int *p = mmap(NULL, FB_SIZE, PROT_READ | PROT_WRITE,
                           MAP_SHARED, fd, FB_PA);
    if (p == MAP_FAILED) {
        wr_msg("/dev/kmsg", "RUBY-MININIT: /dev/mem mmap failed\n");
        wr_msg("/dev/pmsg0", "RUBY-MININIT: /dev/mem mmap failed\n");
        close(fd);
        for (;;) pause();
    }
    unsigned long n = FB_SIZE / 4;
    for (unsigned long i = 0; i < n; i++)
        p[i] = color;
    munmap(p, FB_SIZE);
    close(fd);
}

int main(void)
{
    mkdir("/dev", 0755);
    mount("devtmpfs", "/dev", "devtmpfs", 0, "");
    paint(0xffff00ff);          /* magenta whole screen */
    wr_msg("/dev/kmsg", "RUBY-MININIT: painted magenta\n");
    wr_msg("/dev/pmsg0", "RUBY-MININIT: painted magenta\n");
    /* write a marker file so if we later get console we can confirm */
    int f = open("/init-ran", O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (f >= 0) { const char *m = "minimal init ran\n"; write(f, m, strlen(m)); close(f); }
    for (;;) pause();
    return 0;
}
