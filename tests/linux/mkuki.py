"""Create a synthetic UKI for the release replicas. The image is never booted."""

import pathlib
import struct
import sys
import time

kernel, release, output = sys.argv[1:]
sections = [
    (b".linux", pathlib.Path(kernel).read_bytes()),
    (b".uname", release.encode() + b"\0"),
    (b".initrd", str(time.time_ns()).encode()),
]
header = bytearray(512)
header[:2] = b"MZ"
struct.pack_into("<I", header, 0x3c, 0x80)
struct.pack_into("<4sHH", header, 0x80, b"PE\0\0", 0xaa64, len(sections))
struct.pack_into("<H2xH", header, 0x94, 0xf0, 0x20b)
with pathlib.Path(output).open("wb") as f:
    f.seek(len(header))
    for i, (name, payload) in enumerate(sections):
        raw_size = (len(payload) + 511) // 512 * 512
        struct.pack_into("<8sIIII", header, 0x188 + 40 * i,
                         name, len(payload), (i + 1) * 4096, raw_size, f.tell())
        f.write(payload.ljust(raw_size, b"\0"))
    f.seek(0)
    f.write(header)
