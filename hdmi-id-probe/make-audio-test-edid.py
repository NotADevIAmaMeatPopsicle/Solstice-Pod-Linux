#!/usr/bin/env python3
"""Create an anonymous 1080p60 HDMI test EDID with stereo LPCM audio.

Host-side diagnostic fixture only. Validate the output with edid-decode before
using it, and use only with a known unprotected HDMI test source.
"""
from pathlib import Path
import subprocess
import sys
import tempfile

if len(sys.argv) != 2:
    raise SystemExit('usage: make-audio-test-edid.py OUTPUT')
with tempfile.TemporaryDirectory() as tmp:
    base_path = Path(tmp) / 'base.bin'
    subprocess.run([sys.executable, str(Path(__file__).with_name('make-test-edid.py')),
                    str(base_path)], check=True)
    base = bytearray(base_path.read_bytes())
if len(base) != 128:
    raise SystemExit('unexpected base EDID length')
base[19] = 3  # HDMI VSDB interoperability with EDID 1.3
base[90:108] = bytes.fromhex('00 00 00 fd 00 32 4b 1e 55 11 00 0a 20 20 20 20 20 20')
base[126] = 1
base[127] = (-sum(base[:127])) & 0xff
# CTA-861 extension: VIC 16, native 1080p60 timing, stereo LPCM at 32/44.1/48 kHz with
# 16/20/24-bit sample sizes, front L/R speakers, HDMI VSDB physical address 1.0.0.0.
blocks = bytes.fromhex('42 10 01 23 09 07 07 83 01 00 00 65 03 0c 00 10 00 e2 00 4a')
cta = bytearray(128)
cta[:4] = bytes([0x02, 0x03, 4 + len(blocks), 0xc1])
cta[4:4 + len(blocks)] = blocks
cta[4 + len(blocks):4 + len(blocks) + 18] = base[54:72]
cta[127] = (-sum(cta[:127])) & 0xff
Path(sys.argv[1]).write_bytes(base + cta)
