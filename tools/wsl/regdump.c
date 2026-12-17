// SPDX-License-Identifier: GPL-2.0-only
// Static aarch64 register dumper: mmap /dev/mem and dump a range to stdout.
// usage: regdump <base> <len>   (both parsed as hex with 0x prefix or auto)
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/mman.h>

int main(int argc, char **argv)
{
	unsigned long base, len, page, off;
	size_t maplen;
	int fd;
	void *map;

	if (argc != 3) {
		fprintf(stderr, "usage: %s <base> <len>\n", argv[0]);
		return 2;
	}
	base = strtoul(argv[1], NULL, 0);
	len = strtoul(argv[2], NULL, 0);
	if (!len)
		return 2;

	page = sysconf(_SC_PAGESIZE);
	off = base & (page - 1);
	maplen = (len + off + page - 1) & ~(page - 1);

	fd = open("/dev/mem", O_RDONLY | O_SYNC);
	if (fd < 0) {
		perror("open /dev/mem");
		return 1;
	}
	map = mmap(NULL, maplen, PROT_READ, MAP_SHARED, fd, base - off);
	if (map == MAP_FAILED) {
		perror("mmap");
		return 1;
	}
	if (fwrite((char *)map + off, 1, len, stdout) != len) {
		perror("fwrite");
		return 1;
	}
	return 0;
}
