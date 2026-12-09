# Experimental Ubuntu 26.04 KDE Plasma Desktop Scripts

Reproducible host-side build scripts for running **Ubuntu 26.04 (Resolute) ARM64 + KDE Plasma X11** on the SP8096 under the mainline Linux `6.12.22` kernel.

> **Status: Experimental.** Debian 12 XFCE/Server remains the stable baseline supported by **Pod-Patcher** (`3072 MiB` eMMC `system` layout). Ubuntu 26.04 Plasma images exceed `system` capacity (`~4 GiB` installed) and were tested via `fastboot boot` to USB (`LABEL=POD_UBU26`) or resized onto internal eMMC `userdata` (`mmcblk0p46`, `7 GiB`, `LABEL=POD_UBU_EMMC`).

## Host Prerequisites

Run on an Ubuntu/Debian x86_64 host (or WSL2) with:

- `curl`, `gpgv`, `ubuntu-archive-keyring`, `qemu-user-static`, `binfmt-support`
- `zstd`, `e2fsprogs`, `cpio`, `gzip`, `openssl`, `python3`
- An existing signed SP8096 Linux `6.12.22` boot image (`BASE_BOOT_IMG`) and matching kernel modules archive (`$WORK_DIR/live-modules.tar.gz`)
- `pack-pod-boot.py` (from **[Solstice-Pod-Android](https://github.com/NotADevIAmaMeatPopsicle/Solstice-Pod-Android)** `kernel/scripts/pack-pod-boot.py`) and an AOSP `verity.pem` key (`VERITY_KEY`)

## Build & Stage Workflow

```bash
export WORK_DIR="$PWD/ubuntu26-plasma-work"
export ROOT_LABEL="POD_UBU26"        # or POD_UBU_EMMC when targeting userdata (mmcblk0p46)
export POD_HOSTNAME="sp8096-ubuntu"

# 1. Fetch verified Ubuntu 26.04.1 Base ARM64 tarball and install Plasma X11 packages
sudo WORK_DIR="$WORK_DIR" ./build-ubuntu26-plasma.sh

# 2. Decompress .zst firmware files (kernel lacks CONFIG_FW_LOADER_COMPRESS)
sudo WORK_DIR="$WORK_DIR" ./uncompress-ubuntu26-firmware.sh

# 3. Copy $WORK_DIR/live-modules.tar.gz into place, then configure account/services
sudo WORK_DIR="$WORK_DIR" ROOT_LABEL="$ROOT_LABEL" POD_HOSTNAME="$POD_HOSTNAME" \
  ./configure-ubuntu26-plasma.sh

# 4. Pack sparse ext4 filesystem image (default 12G; adjust IMAGE_SIZE if fitting 7 GiB eMMC)
sudo WORK_DIR="$WORK_DIR" ROOT_LABEL="$ROOT_LABEL" IMAGE_SIZE="12G" \
  ./image-ubuntu26-plasma.sh

# 5. Build a RAM-bootable signed boot image (optionally pass OVERRIDE_DTB=... from cpu-opp-thermal)
BASE_BOOT_IMG=/path/to/pod-linux612-boot-signed.img \
PACK_BOOT_SCRIPT=/path/to/pack-pod-boot.py \
VERITY_KEY=/path/to/verity.pem \
WORK_DIR="$WORK_DIR" ROOT_LABEL="$ROOT_LABEL" \
  ./prepare-ubuntu26-ramboot.sh
```

Test non-destructively first:

```bash
fastboot boot "$WORK_DIR/ramboot/ubuntu26-boot-signed.img"
```

### Optional Rescue Helper (`rescue-reboot-bootloader.S`)

If only the initramfs rescue shell is reachable and no writable filesystems need a graceful shutdown, `rescue-reboot-bootloader.S` builds a tiny static ARM64 binary calling `sync()` + `reboot(LINUX_REBOOT_CMD_RESTART2, "bootloader")`:

```bash
aarch64-linux-gnu-as -o rescue-reboot-bootloader.o rescue-reboot-bootloader.S
aarch64-linux-gnu-ld -s -o rescue-reboot-bootloader rescue-reboot-bootloader.o
```

## Observed Behavior & Caveats (SP8096 Hardware)

- **Confirmed running:** Both USB RAM-boot (`POD_UBU26`) and cold-boot from internal eMMC `userdata` (`mmcblk0p46`, `6.8 GiB` usable / `2.7 GiB` free after online resize) booted SDDM + KDE Plasma X11 with hardware-accelerated Mesa `freedreno` (`FD530` at `214 MHz`), NetworkManager, PipeWire, and OpenSSH active (`~2.8 GiB` RAM available, `systemd-analyze` `10.005 s` total / `graphical.target` `8.037 s`).
- **Storage speed matters:** USB 2.0 flash drives (`480 Mb/s`, `~24 MB/s` buffered sequential read) experience heavy `jbd2` I/O wait stalls (`15–20 s` pauses during package writes). Internal eMMC (`~136 MB/s` buffered sequential read) or a verified SuperSpeed USB 3.0 SSD is strongly preferred.
- **PipeWire & SSH fixes included:** The scripts include `pipewire pipewire-bin` (eliminating missing `client.conf` Plasma log floods) and serialize `sp8096-ssh-hostkeys.service` with `ssh.socket` disabled (avoiding a systemd socket ordering cycle).
- **Still unverified:** Sustained physical-HDMI desktop workloads and GPU scaling above `214 MHz` remain unverified.
