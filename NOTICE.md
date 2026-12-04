# Legal & Licensing Notice

This repository contains **only original device tree sources, kernel defconfig, kernel patches, initramfs scripts, helper tools, and documentation** for running Mainline Linux 6.12 LTS on the Mersive Solstice Pod Gen3 (`SP8096`).

## What Is NOT Included
- **No proprietary Qualcomm, Mersive, or Atheros firmware blobs** (users supply `firmware-qcom-soc` / `firmware-atheros` / `linux-firmware` on target Debian 12 systems).
- **No device-specific backups, factory MAC addresses, serial numbers, calibration data (`persist`), or personal credentials.**

## Component Licenses
- Linux kernel patches (`patches/`, `hdmi-capture/*.patch`), Device Tree Sources (`dts/`, `hdmi-capture/*.dtsi`, `hdmi-id-probe/`), and kernel defconfig (`config/`): **GNU General Public License v2.0 only (`GPL-2.0-only`)** (see `LICENSE`), matching the upstream Linux 6.12 kernel tree.
- The `TC358840` capture patch adapts the 2016 GPLv2 RFC v2 by Armin Weiss and Hans Verkuil and preserves upstream copyright notices.

## Trademarks
- Mersive and Solstice are trademarks of Mersive Technologies. This is an independent community project and is not affiliated with or endorsed by Mersive Technologies.
