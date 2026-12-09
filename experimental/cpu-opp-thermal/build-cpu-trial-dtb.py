#!/usr/bin/env python3
"""Prepare the experimental SP8096 nominal OPP and CPU thermal test DTB.

Use the original capped Pod DTB as input. This creates a RAM-boot test
artifact. Verify the boot image and cooling behavior on a single Pod.
"""
import argparse
import re
import shutil
import subprocess

parser = argparse.ArgumentParser()
parser.add_argument("input_dtb")
parser.add_argument("output_dtb")
args = parser.parse_args()
shutil.copyfile(args.input_dtb, args.output_dtb)

opps = {
    "cluster0": [
        (844800000, 537600), (960000000, 672000),
        (1036800000, 672000), (1113600000, 825600),
        (1190400000, 825600), (1228800000, 902400),
    ],
    "cluster1": [
        (806400000, 384000), (883200000, 460800),
        (940800000, 537600), (1036800000, 595200),
        (1113600000, 672000), (1190400000, 672000),
        (1248000000, 748800),
    ],
}

def fdtput(*arguments):
    subprocess.run(["fdtput", *map(str, arguments)], check=True)

for cluster, entries in opps.items():
    for frequency, peak in entries:
        node = f"/opp-table-{cluster}/opp-{frequency}"
        fdtput("-c", args.output_dtb, node)
        for name, values in (
            ("opp-hz", (0, frequency)),
            ("opp-supported-hw", (15,)),
            ("clock-latency-ns", (200000,)),
            ("opp-peak-kBps", (peak,)),
        ):
            fdtput("-t", "u", args.output_dtb, node, name, *values)

# Allocate unused phandles based on the actual input, rather than relying on
# numbers from the Pod used for the original trial.
output = subprocess.check_output(
    ["dtc", "-I", "dtb", "-O", "dts", args.input_dtb],
    text=True, stderr=subprocess.DEVNULL,
)
used = {int(value, 16) for value in re.findall(r"phandle = <0x([0-9a-fA-F]+)>", output)}
next_phandle = max(used, default=0) + 1
for index, cpu_path in enumerate(("/cpus/cpu@0", "/cpus/cpu@0", "/cpus/cpu@100", "/cpus/cpu@100")):
    cpu = int(subprocess.check_output(
        ["fdtget", "-t", "u", args.output_dtb, cpu_path, "phandle"], text=True
    ))
    zone = f"/thermal-zones/cpu{index}-thermal"
    trip = f"{zone}/trips/trip-point0"
    maps = f"{zone}/cooling-maps"
    mapping = f"{maps}/map0"
    fdtput("-t", "u", args.output_dtb, trip, "temperature", 65000)
    fdtput("-t", "u", args.output_dtb, trip, "phandle", next_phandle)
    fdtput("-c", args.output_dtb, maps)
    fdtput("-c", args.output_dtb, mapping)
    fdtput("-t", "u", args.output_dtb, mapping, "trip", next_phandle)
    fdtput("-t", "u", args.output_dtb, mapping, "cooling-device", cpu, 0, 4294967295)
    next_phandle += 1
