#!/usr/bin/env python3
"""Temporarily offer a verified EDID and observe HDMI input lock.

This changes volatile receiver registers and HPD. It restores the values it
captured on exit. Run only on the identified SP8096 diagnostic bus with the
ID-only driver bound and an unprotected source attached.
"""
import argparse
import os
import signal
import time
from pathlib import Path

from read_registers import read_register, write_register


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("bus")
    parser.add_argument("edid")
    args = parser.parse_args()
    edid = Path(args.edid).read_bytes()
    if (len(edid) != 128 or edid[:8] != bytes.fromhex("00 ff ff ff ff ff ff 00")
            or sum(edid) % 256 or edid[126] != 0):
        raise ValueError("a valid single-block test EDID is required")

    def interrupted(signum, _frame):
        raise InterruptedError(f"signal {signum}")

    for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(sig, interrupted)

    fd = os.open(args.bus, os.O_RDWR | os.O_CLOEXEC)
    undo = []
    edid_original = None
    owned = False
    try:
        if read_register(fd, 0, 2) != b"\x00\x47":
            raise RuntimeError("unexpected bridge ID")
        hpd = read_register(fd, 0x8544, 1)[0]
        if hpd & 1:
            raise RuntimeError("HPD is already high")
        owned = True

        def set_byte(reg, value):
            old = read_register(fd, reg, 1)
            undo.append((reg, old))
            write_register(fd, reg, bytes([value]))
            if read_register(fd, reg, 1) != bytes([value]):
                raise RuntimeError(f"register 0x{reg:04x} did not retain requested value")

        # Wake the bridge, select EDID RAM and save its previous contents.
        sysctl = read_register(fd, 0x0002, 2)
        undo.append((0x0002, sysctl))
        write_register(fd, 0x0002, bytes([sysctl[0] & ~1, sysctl[1]]))
        time.sleep(0.05)
        mode = read_register(fd, 0x85e0, 1)[0]
        set_byte(0x85e0, (mode & ~3) | 1)
        set_byte(0x85e3, 128)
        set_byte(0x85e4, 0)
        edid_original = bytes(read_register(fd, 0x8c00 + i, 1)[0] for i in range(128))
        for i, value in enumerate(edid):
            write_register(fd, 0x8c00 + i, bytes([value]))
        actual = bytes(read_register(fd, 0x8c00 + i, 1)[0] for i in range(128))
        if actual != edid:
            raise RuntimeError("EDID readback did not match; HPD remains low")

        # 48 MHz is supported by the independently inspected stock values.
        set_byte(0x8540, 0xc0)
        set_byte(0x8541, 0x12)
        phy_reset = read_register(fd, 0x8414, 1)[0]
        set_byte(0x8414, phy_reset & ~1)
        set_byte(0x8414, phy_reset | 1)
        phy_enable = read_register(fd, 0x8413, 1)[0]
        set_byte(0x8413, phy_enable & ~1)
        set_byte(0x8413, phy_enable | 1)
        set_byte(0x84f4, read_register(fd, 0x84f4, 1)[0] | 1)
        status = read_register(fd, 0x8520, 1)[0]
        if not status & 1:
            raise RuntimeError(f"source 5 V absent (SYS_STATUS=0x{status:02x})")

        # Use the receiver's manual HPD control, then watch for TMDS and sync.
        set_byte(0x8544, hpd & ~0x10)
        time.sleep(0.1)
        set_byte(0x8544, (hpd & ~0x10) | 1)
        for _ in range(15):
            status = read_register(fd, 0x8520, 1)[0]
            print(f"SYS_STATUS=0x{status:02x}", flush=True)
            if status & 0x82 == 0x82:
                print("TMDS and sync detected", flush=True)
                time.sleep(1)
                def byte(reg):
                    return read_register(fd, reg, 1)[0]

                width = byte(0x8582) | ((byte(0x8583) & 0x1f) << 8)
                height = byte(0x858c) | ((byte(0x858d) & 0x1f) << 8)
                frame_width = byte(0x858e) | ((byte(0x858f) & 0x1f) << 8)
                frame_height = (byte(0x8590) | ((byte(0x8591) & 0x3f) << 8)) // 2
                interval = byte(0x85c1) | ((byte(0x85c2) & 3) << 8)
                interlaced = bool(byte(0x8522) & 1)
                fps = 10000 / interval if interval else 0
                print(f"active={width}x{height} totals={frame_width}x{frame_height} "
                      f"interval={interval} (~{fps:.2f} Hz) interlaced={interlaced}", flush=True)
                break
            time.sleep(1)
        else:
            print("TMDS and sync not both detected within 15 seconds", flush=True)
    finally:
        errors = []
        # HPD must be low before touching the EDID contents.
        if owned:
            try:
                current_hpd = read_register(fd, 0x8544, 1)[0]
                write_register(fd, 0x8544, bytes([current_hpd & ~1]))
            except Exception as exc:
                errors.append(f"deassert HPD: {exc}")
        if edid_original is not None:
            try:
                for i, value in enumerate(edid_original):
                    write_register(fd, 0x8c00 + i, bytes([value]))
                restored = bytes(read_register(fd, 0x8c00 + i, 1)[0] for i in range(128))
                if restored != edid_original:
                    raise RuntimeError("EDID restoration readback mismatch")
            except Exception as exc:
                errors.append(f"restore EDID: {exc}")
        for reg, old in reversed(undo):
            try:
                write_register(fd, reg, old)
                if read_register(fd, reg, len(old)) != old:
                    raise RuntimeError("readback mismatch")
            except Exception as exc:
                errors.append(f"restore 0x{reg:04x}: {exc}")
        os.close(fd)
        if errors:
            raise RuntimeError("; ".join(errors))
        if owned:
            print("Original receiver register values and EDID restored", flush=True)


if __name__ == "__main__":
    main()
