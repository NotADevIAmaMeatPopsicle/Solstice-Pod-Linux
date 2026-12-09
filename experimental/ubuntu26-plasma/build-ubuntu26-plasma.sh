#!/usr/bin/env bash
set -euo pipefail

if [ "${SP8096_MOUNT_NAMESPACE:-}" != 1 ]; then
    export SP8096_MOUNT_NAMESPACE=1
    exec unshare --mount --propagation private -- bash "$0" "$@"
fi

# Host-only staging. This script never chooses or writes a physical disk.
work="${WORK_DIR:-$PWD/ubuntu26-plasma-work}"
root="$work/rootfs"
release=https://cdimage.ubuntu.com/ubuntu-base/releases/26.04/release
archive=ubuntu-base-26.04.1-base-arm64.tar.gz

mkdir -p "$work"
if [ -e "$root" ]; then
    echo "Staging root already exists: $root" >&2
    exit 1
fi
cd "$work"
curl -fL --retry 2 -o SHA256SUMS "$release/SHA256SUMS"
curl -fL --retry 2 -o SHA256SUMS.gpg "$release/SHA256SUMS.gpg"
gpgv --keyring /usr/share/keyrings/ubuntu-archive-keyring.gpg SHA256SUMS.gpg SHA256SUMS
curl -fL --retry 2 -o "$archive" "$release/$archive"
grep -F " *$archive" SHA256SUMS | sha256sum -c -
mkdir -p "$root"
tar -xpf "$archive" -C "$root"

if [ ! -e /proc/sys/fs/binfmt_misc/qemu-aarch64 ]; then
    printf '%s\n' ':qemu-aarch64:M::\x7fELF\x02\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\xb7\x00:\xff\xff\xff\xff\xff\xff\xff\x00\xff\xff\xff\xff\xff\xff\xff\xff\xfe\xff\xff\xff:/usr/bin/qemu-aarch64-static:OCF' > /proc/sys/fs/binfmt_misc/register
fi
cp /usr/bin/qemu-aarch64-static "$root/usr/bin/"
cp -L /etc/resolv.conf "$root/etc/resolv.conf"
cat > "$root/etc/apt/sources.list" <<'EOF'
deb http://archive.ubuntu.com/ubuntu resolute main restricted universe multiverse
deb http://archive.ubuntu.com/ubuntu resolute-updates main restricted universe multiverse
deb http://security.ubuntu.com/ubuntu resolute-security main restricted universe multiverse
EOF
# Ubuntu Base ships a deb822 source file as well; keep one source definition.
rm -f "$root/etc/apt/sources.list.d/ubuntu.sources"
printf '#!/bin/sh\nexit 101\n' > "$root/usr/sbin/policy-rc.d"
chmod 755 "$root/usr/sbin/policy-rc.d"
mount -t proc proc "$root/proc"
mount -t sysfs sysfs "$root/sys"
mount --bind /dev "$root/dev"
chroot "$root" /bin/bash -e <<'CHROOT'
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends systemd-sysv systemd-timesyncd sudo openssh-server network-manager wpasupplicant iw wireless-regdb linux-firmware-qualcomm-graphics linux-firmware-qualcomm-misc linux-firmware-qualcomm-wireless bluez rfkill alsa-utils pipewire pipewire-bin ca-certificates curl nano htop iproute2 iputils-ping avahi-daemon locales kmod udev dbus e2fsprogs
apt-get install -y --no-install-recommends kde-plasma-desktop plasma-session-x11 kwin-x11 sddm xserver-xorg-core xserver-xorg-input-libinput xserver-xorg-video-fbdev libgl1-mesa-dri mesa-utils dolphin konsole network-manager-gnome fonts-dejavu-core
apt-get clean
rm -rf /var/lib/apt/lists/*
CHROOT
echo "Package installation finished in $root; run uncompress-ubuntu26-firmware.sh and configure-ubuntu26-plasma.sh next."
