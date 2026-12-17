// SPDX-License-Identifier: GPL-2.0-only
// Minimal mmap-based devmem for ruby bring-up diagnostics (static aarch64).
// Usage: devmem <phys_hex> [count] [write_value_hex]
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

int main(int argc, char **argv)
{
	unsigned long phys, count = 1, value = 0;
	int write_mode = 0;
	int fd;
	volatile unsigned int *map;
	unsigned long page, off, i;

	if (argc < 2) {
		fprintf(stderr, "usage: %s phys [count] [value]\n", argv[0]);
		return 1;
	}
	phys = strtoul(argv[1], NULL, 0);
	if (argc >= 3)
		count = strtoul(argv[2], NULL, 0);
	if (argc >= 4) {
		value = strtoul(argv[3], NULL, 0);
		write_mode = 1;
	}

	fd = open("/dev/mem", write_mode ? (O_RDWR | O_SYNC) : (O_RDONLY | O_SYNC));
	if (fd < 0) {
		perror("open /dev/mem");
		return 1;
	}

	page = phys & ~0xffful;
	off = phys - page;
	map = mmap(NULL, off + count * 4, PROT_READ | (write_mode ? PROT_WRITE : 0),
		   MAP_SHARED, fd, page);
	if (map == MAP_FAILED) {
		perror("mmap");
		return 1;
	}

	for (i = 0; i < count; i++) {
		volatile unsigned int *p = (unsigned int *)((char *)map + off + i * 4);
		if (write_mode)
			*p = value;
		printf("%08lx: %08x\n", phys + i * 4, *p);
	}
	munmap((void *)map, off + count * 4);
	close(fd);
	return 0;
}