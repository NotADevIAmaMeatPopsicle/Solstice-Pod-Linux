#!/bin/sh
# Optional temporary Wi-Fi and SSH for the read-only SP8096 rescue environment.
# Run as root after rescue-readonly-stage.sh. No root-disk writes are intended.
set -eu
conf=${1:?usage: rescue-network.sh /mnt/etc/NetworkManager/system-connections/NAME.nmconnection}
case "$conf" in /mnt/etc/NetworkManager/system-connections/*.nmconnection) ;; *) echo 'Unexpected connection path' >&2; exit 2;; esac
[ -f "$conf" ] || { echo 'Connection file not found' >&2; exit 1; }
grep -q ' /mnt ext4 ro,' /proc/mounts || { echo 'Root is not mounted read-only at /mnt' >&2; exit 1; }
[ "$(grep -c '^ssid=' "$conf")" -eq 1 ] && [ "$(grep -c '^psk=' "$conf")" -eq 1 ] || { echo 'Expected one SSID and PSK' >&2; exit 1; }
grep -q ' /mnt/run ' /proc/mounts && { echo 'Temporary run directory already mounted' >&2; exit 1; }
pidof wpa_supplicant >/dev/null && { echo 'wpa_supplicant already running' >&2; exit 1; }
umask 077
ssid=$(sed -n 's/^ssid=//p' "$conf")
pass=$(sed -n 's/^psk=//p' "$conf")
trap 'unset ssid pass' EXIT
trap 'unset ssid pass; exit 1' HUP INT TERM
/mnt/lib/ld-linux-aarch64.so.1 --library-path /mnt/lib/aarch64-linux-gnu:/mnt/usr/lib/aarch64-linux-gnu /mnt/usr/bin/wpa_passphrase "$ssid" "$pass" > /tmp/sp8096-rescue-wpa.conf
unset ssid pass
ip link set wlan0 up
/mnt/lib/ld-linux-aarch64.so.1 --library-path /mnt/lib/aarch64-linux-gnu:/mnt/usr/lib/aarch64-linux-gnu /mnt/sbin/wpa_supplicant -B -i wlan0 -c /tmp/sp8096-rescue-wpa.conf -D nl80211 > /tmp/sp8096-wpa.log 2>&1
udhcpc -i wlan0 -n -q -t 4
mount -t tmpfs -o mode=755 tmpfs /mnt/run
mkdir -p /mnt/run/sshd
mount -o bind /dev /mnt/dev
mount -o bind /proc /mnt/proc
mount -o bind /sys /mnt/sys
printf 'Port 2222\nListenAddress 0.0.0.0\nHostKey /etc/ssh/ssh_host_ed25519_key\nPidFile /run/rescue-sshd.pid\nUsePAM no\nPasswordAuthentication yes\nPermitRootLogin no\nAllowUsers pod\n' > /mnt/run/rescue-sshd.conf
chroot /mnt /usr/sbin/sshd -f /run/rescue-sshd.conf -E /run/rescue-sshd.log
echo 'Temporary SSH is listening on port 2222; root disk remains read-only.'
echo 'After testing, stop the temporary server and remove /tmp/sp8096-rescue-wpa.conf.'
