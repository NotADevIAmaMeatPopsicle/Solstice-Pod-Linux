#!/bin/sh
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

mount -t proc proc /proc
mount -t sysfs sysfs /sys
mount -t devtmpfs devtmpfs /dev
mkdir -p /dev/pts /dev/shm /run /tmp /newroot
mount -t devpts devpts /dev/pts 2>/dev/null || true

# Try to find persistent Debian 12 rootfs (LABEL=SP8096_ROOT) on USB 3.0 first, then eMMC
find_root() {
    for dev in /dev/sd[a-z][0-9]* /dev/sd[a-z] /dev/mmcblk0p*; do
        [ -b "$dev" ] || continue
        if blkid "$dev" 2>/dev/null | grep -q 'LABEL="SP8096_ROOT"'; then
            echo "$dev"
            return 0
        fi
    done
    return 1
}

ROOTDEV=""
for i in 1 2 3 4 5 6; do
    ROOTDEV="$(find_root)"
    [ -n "$ROOTDEV" ] && break
    sleep 1
done

if [ -n "$ROOTDEV" ]; then
    echo "sp8096-init: Mounting persistent rootfs $ROOTDEV (LABEL=SP8096_ROOT)..."
    if mount -t ext4 -o rw,noatime "$ROOTDEV" /newroot && { [ -x /newroot/lib/systemd/systemd ] || [ -x /newroot/sbin/init ]; }; then
        if [ -f /mods.tar.gz ] && [ -f /mods.sha256 ]; then
            WANT="$(cat /mods.sha256)"
            HAVE="$(cat /newroot/lib/modules/6.12.22-dirty/.mods.sha256 2>/dev/null || true)"
            if [ "$WANT" != "$HAVE" ]; then
                echo "sp8096-init: Syncing kernel modules ($WANT)..."
                rm -rf /newroot/lib/modules/6.12.22-dirty
                mkdir -p /newroot/lib/modules
                tar -xzf /mods.tar.gz -C /newroot/lib/modules
                echo "$WANT" > /newroot/lib/modules/6.12.22-dirty/.mods.sha256
                sync
            fi
        fi
        mount --move /dev /newroot/dev 2>/dev/null || true
        mount --move /proc /newroot/proc 2>/dev/null || true
        mount --move /sys /newroot/sys 2>/dev/null || true
        if [ -x /newroot/lib/systemd/systemd ]; then
            exec switch_root /newroot /lib/systemd/systemd
        else
            exec switch_root /newroot /sbin/init
        fi
    fi
    echo "sp8096-init: Failed to mount/switch_root $ROOTDEV, falling back to rescue shell."
fi

# Rescue / RAM-boot fallback shell
modprobe msm 2>/dev/null || true
modprobe ath10k_pci 2>/dev/null || true
ip link set eth0 up 2>/dev/null || true
ip link set wlan0 up 2>/dev/null || true

(
    while true; do
        if [ -c /dev/ttyGS0 ]; then
            /bin/sh </dev/ttyGS0 >/dev/ttyGS0 2>&1
        fi
        sleep 1
    done
) &

for i in 1 2 3 4 5; do
    [ -c /dev/fb0 ] && break
    sleep 1
done
exec </dev/tty0 >/dev/tty0 2>&1
printf '\033[2J\033[H\033[1;32m'
echo "=========================================================="
echo "  MERSIVE SOLSTICE POD GEN3 (SP8096)"
echo "  MAINLINE LINUX $(uname -r) LTS (NATIVE DRM_MSM 1080p60)"
echo "=========================================================="
printf '\033[0m'
echo "CPUs: $(nproc)x Kryo | RAM: $(awk '/MemTotal/{printf "%.1f GB", $2/1048576}' /proc/meminfo) | eMMC: mmcblk0"
echo "Net:  $(ls /sys/class/net)"
echo "Note: No LABEL=SP8096_ROOT rootfs found; running rescue shell."
echo ""

while true; do
    /bin/sh
    sleep 2
done
