#!/usr/bin/env python3
"""Read fixed TC358840 registers after the diagnostic driver has released reset.

Run as root with the verified CCI bus path. The register-address phase is an I2C
write; this script sends no register data and does not configure the bridge.
"""
import argparse
import ctypes
import fcntl
import os

I2C_RDWR = 0x0707
I2C_M_RD = 0x0001


class Message(ctypes.Structure):
    _fields_ = [("addr", ctypes.c_uint16), ("flags", ctypes.c_uint16),
                ("length", ctypes.c_uint16), ("buffer", ctypes.POINTER(ctypes.c_uint8))]


class Transfer(ctypes.Structure):
    _fields_ = [("messages", ctypes.POINTER(Message)), ("count", ctypes.c_uint32)]


def read_register(fd, reg, length):
    address = (ctypes.c_uint8 * 2)(reg >> 8, reg & 0xff)
    value = (ctypes.c_uint8 * length)()
    messages = (Message * 2)(Message(0x0f, 0, 2, address),
                             Message(0x0f, I2C_M_RD, length, value))
    transfer = Transfer(messages, 2)
    result = fcntl.ioctl(fd, I2C_RDWR, transfer)
    if result != 2:
        raise OSError(f"I2C transfer returned {result}, expected 2 messages")
    return bytes(value)


def write_register(fd, reg, value):
    if not value or len(value) > 9:
        raise ValueError("CCI write must contain 1 to 9 data bytes")
    data = (ctypes.c_uint8 * (2 + len(value)))(reg >> 8, reg & 0xff, *value)
    messages = (Message * 1)(Message(0x0f, 0, len(data), data))
    result = fcntl.ioctl(fd, I2C_RDWR, Transfer(messages, 1))
    if result != 1:
        raise OSError(f"I2C transfer returned {result}, expected 1 message")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("bus", help="verified device path, e.g. /dev/i2c-4")
    parser.add_argument("--edid-only", action="store_true", help="read only the EDID header")
    args = parser.parse_args()
    regs = (("CHIPID", 0x0000, 2), ("SYSCTL", 0x0002, 2),
            ("PLLCONF", 0x02ac, 4), ("SYS_STATUS", 0x8520, 1),
            ("CLK_STATUS", 0x8526, 1), ("SYS_FREQ", 0x8540, 2),
            ("DDC_CTL", 0x8543, 1), ("HPD_CTL", 0x8544, 1),
            ("EDID_MODE", 0x85e0, 1), ("EDID_HEADER", 0x8c00, 8))
    if args.edid_only:
        regs = (regs[-1],)
    fd = os.open(args.bus, os.O_RDWR | os.O_CLOEXEC)
    try:
        for name, reg, length in regs:
            print(f"{name:12} 0x{reg:04x}: {read_register(fd, reg, length).hex(' ')}")
    finally:
        os.close(fd)


if __name__ == "__main__":
    main()
