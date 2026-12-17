#!/usr/bin/env python3
"""Rewrite uid/gid to 0:0 in an uncompressed newc (070701) cpio archive."""
import pathlib
import sys


def fix_cpio_uid0(path: pathlib.Path) -> tuple[int, int]:
    data = bytearray(path.read_bytes())
    pos = 0
    total = 0
    changed = 0
    n = len(data)
    while pos + 110 <= n:
        magic = bytes(data[pos : pos + 6])
        if magic != b"070701":
            raise SystemExit(f"Unsupported cpio magic {magic!r} at {pos:#x}")
        filesize = int(data[pos + 54 : pos + 62], 16)
        namesize = int(data[pos + 94 : pos + 102], 16)
        name_start = pos + 110
        name = bytes(data[name_start : name_start + namesize - 1]).decode("utf-8", "replace")
        if name != "TRAILER!!!":
            total += 1
            if data[pos + 22 : pos + 38] != b"0000000000000000":
                data[pos + 22 : pos + 30] = b"00000000"
                data[pos + 30 : pos + 38] = b"00000000"
                changed += 1
        data_start = (name_start + namesize + 3) & ~3
        pos = (data_start + filesize + 3) & ~3
        if name == "TRAILER!!!":
            break
    else:
        raise SystemExit("TRAILER!!! not found in cpio archive")
    path.write_bytes(bytes(data))
    return total, changed


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit(f"Usage: {sys.argv[0]} <initramfs.cpio>")
    p = pathlib.Path(sys.argv[1])
    total, changed = fix_cpio_uid0(p)
    print(f"cpio {p}: {changed}/{total} entries rewritten to 0:0")
