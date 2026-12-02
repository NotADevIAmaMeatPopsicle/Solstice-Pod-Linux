#!/usr/bin/env python3
"""Temporarily test eight bytes of TC358840 EDID RAM without asserting HPD.

Requires the verified Linux CCI bus and the bridge already out of reset. The
test changes volatile receiver registers; it restores the bytes and EDID mode
it read beforehand. It must not be run while a capture driver owns the bridge.
"""
import argparse
import os
import time
from pathlib import Path
from read_registers import read_register, write_register


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("bus", help="verified CCI bus, e.g. /dev/i2c-4")
    parser.add_argument("--wake", action="store_true", help="temporarily clear the receiver sleep bit")
    parser.add_argument("--length", action="store_true", help="temporarily set the EDID length to 128 bytes")
    parser.add_argument("--single", action="store_true", help="access EDID RAM one byte at a time")
    parser.add_argument("--edid-file", help="test a validated 128-byte EDID; requires --single --wake --length")
    args = parser.parse_args()
    fd = os.open(args.bus, os.O_RDWR | os.O_CLOEXEC)
    old_mode = None
    original = None
    old_sysctl = None
    old_length = None
    pattern = bytes.fromhex("00 ff ff ff ff ff ff 00")
    if args.edid_file:
        if not (args.single and args.wake and args.length):
            raise ValueError("a full EDID test requires --single --wake --length")
        pattern = Path(args.edid_file).read_bytes()
        if (len(pattern) != 128 or pattern[:8] != bytes.fromhex("00 ff ff ff ff ff ff 00")
                or sum(pattern) % 256 or pattern[126] != 0):
            raise ValueError("EDID must be one valid, checksummed base block")

    def read_scratch():
        if args.single:
            return b"".join(read_register(fd, 0x8c00 + i, 1) for i in range(len(pattern)))
        return read_register(fd, 0x8c00, len(pattern))

    def write_scratch(data):
        if args.single:
            for i, value in enumerate(data):
                write_register(fd, 0x8c00 + i, bytes([value]))
        else:
            write_register(fd, 0x8c00, data)
    try:
        if read_register(fd, 0x0000, 2) != b"\x00\x47":
            raise RuntimeError("bridge ID does not match verified target")
        if read_register(fd, 0x8544, 1)[0] & 1:
            raise RuntimeError("HPD is asserted; scratch test requires HPD low")
        if args.wake:
            old_sysctl = read_register(fd, 0x0002, 2)
            write_register(fd, 0x0002, bytes([old_sysctl[0] & ~1, old_sysctl[1]]))
            if read_register(fd, 0x0002, 2) != bytes([old_sysctl[0] & ~1, old_sysctl[1]]):
                raise RuntimeError("receiver wake readback failed")
            time.sleep(0.05)
        old_mode = read_register(fd, 0x85e0, 1)
        ram_mode = bytes([(old_mode[0] & ~3) | 1])
        write_register(fd, 0x85e0, ram_mode)
        if read_register(fd, 0x85e0, 1) != ram_mode:
            raise RuntimeError("EDID RAM mode readback failed")
        if args.length:
            old_length = read_register(fd, 0x85e3, 1) + read_register(fd, 0x85e4, 1)
            write_register(fd, 0x85e3, b"\x80")
            write_register(fd, 0x85e4, b"\x00")
            if read_register(fd, 0x85e3, 1) + read_register(fd, 0x85e4, 1) != b"\x80\x00":
                raise RuntimeError("EDID length readback failed")
        original = read_scratch()
        write_scratch(pattern)
        result = read_scratch()
        print("EDID scratch readback:", len(result), "bytes", "match" if result == pattern else "mismatch")
        if result != pattern:
            raise RuntimeError("EDID scratch readback mismatch")
    finally:
        try:
            try:
                if original is not None:
                    write_scratch(original)
                    if read_scratch() != original:
                        raise RuntimeError("EDID scratch restoration failed")
            finally:
                try:
                    try:
                        if old_length is not None:
                            write_register(fd, 0x85e3, old_length[:1])
                            write_register(fd, 0x85e4, old_length[1:])
                            if read_register(fd, 0x85e3, 1) + read_register(fd, 0x85e4, 1) != old_length:
                                raise RuntimeError("EDID length restoration failed")
                    finally:
                        if old_mode is not None:
                            write_register(fd, 0x85e0, old_mode)
                            if read_register(fd, 0x85e0, 1) != old_mode:
                                raise RuntimeError("EDID mode restoration failed")
                finally:
                    if old_sysctl is not None:
                        write_register(fd, 0x0002, old_sysctl)
                        if read_register(fd, 0x0002, 2) != old_sysctl:
                            raise RuntimeError("receiver sleep-state restoration failed")
        finally:
            os.close(fd)


if __name__ == "__main__":
    main()
