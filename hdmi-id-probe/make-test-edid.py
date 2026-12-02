#!/usr/bin/env python3
"""Create an anonymous, 1080p60 EDID base block for receiver bring-up."""
from pathlib import Path
import sys

edid = bytearray(128)
edid[:8] = bytes.fromhex("00 ff ff ff ff ff ff 00")
manufacturer = (3 << 10) | (15 << 5) | 4  # COD
edid[8:10] = manufacturer.to_bytes(2, "big")
edid[10:12] = (0x8096).to_bytes(2, "little")
edid[16:18] = bytes([1, 36])  # Week 1, 2026
edid[18:25] = bytes([1, 4, 0x80, 0, 0, 120, 0x06])
edid[25:35] = bytes.fromhex("ee 91 a3 54 4c 99 26 0f 50 54")
edid[35:38] = bytes([0, 0, 0])
edid[38:54] = bytes([1, 1] * 8)  # Unused standard timings
# CEA 1080p60, 148.5 MHz; physical display dimensions are unspecified.
edid[54:72] = bytes.fromhex("02 3a 80 18 71 38 2d 40 58 2c 45 00 00 00 00 00 00 1e")
edid[72:90] = bytes.fromhex("00 00 00 fc 00") + b"SP8096 TEST\n "
edid[90:108] = bytes.fromhex("00 00 00 10 00 00 00 00 00 00 00 00 00 00 00 00 00 00")
edid[108:126] = bytes.fromhex("00 00 00 10 00 00 00 00 00 00 00 00 00 00 00 00 00 00")
edid[126] = 0
edid[127] = (-sum(edid[:127])) & 0xff
if len(sys.argv) != 2:
    raise SystemExit("usage: make-test-edid.py OUTPUT")
Path(sys.argv[1]).write_bytes(edid)
