#!/usr/bin/env bash
set -euo pipefail
# Run only after build-ubuntu26-plasma.sh and uncompress-ubuntu26-firmware.sh complete.
# Expects $WORK_DIR/live-modules.tar.gz containing /lib/modules/<kernel-release>/...
base="${WORK_DIR:-$PWD/ubuntu26-plasma-work}"
root="$base/rootfs"
root_label="${ROOT_LABEL:-POD_UBU26}"
pod_hostname="${POD_HOSTNAME:-sp8096-ubuntu}"

test -f "$root/usr/bin/plasmashell"
test -f "$root/usr/share/xsessions/plasmax11.desktop"
test -f "$base/live-modules.tar.gz"
test ! -e "$base/desktop-password" || { echo 'Already configured; refusing to reset password' >&2; exit 1; }
gzip -t "$base/live-modules.tar.gz"

mkdir -p "$root/lib/modules"
tar -xzf "$base/live-modules.tar.gz" -C "$root/lib/modules"
printf '%s\n' "$pod_hostname" > "$root/etc/hostname"
printf '127.0.0.1 localhost\n127.0.1.1 %s\n::1 localhost ip6-localhost ip6-loopback\n' "$pod_hostname" > "$root/etc/hosts"
printf 'LABEL=%s / ext4 defaults,noatime 0 1\n' "$root_label" > "$root/etc/fstab"
rm -f "$root/etc/resolv.conf"
ln -s /run/NetworkManager/resolv.conf "$root/etc/resolv.conf"
mkdir -p "$root/etc/sddm.conf.d"
printf '[Autologin]\nUser=pod\nSession=plasmax11.desktop\n' > "$root/etc/sddm.conf.d/10-pod-autologin.conf"

cat > "$root/etc/systemd/system/sp8096-ssh-hostkeys.service" <<'EOF'
[Unit]
Description=Generate missing SSH host keys for this installation
Before=ssh.service
[Service]
Type=oneshot
ExecStart=/usr/bin/ssh-keygen -A
[Install]
WantedBy=multi-user.target
EOF
mkdir -p "$root/etc/systemd/system/ssh.service.d"
printf '[Unit]\nRequires=sp8096-ssh-hostkeys.service\nAfter=sp8096-ssh-hostkeys.service\n' > "$root/etc/systemd/system/ssh.service.d/hostkeys.conf"

umask 077
openssl rand -base64 24 > "$base/desktop-password"
chroot "$root" useradd -m -s /bin/bash -G sudo pod
{ printf 'pod:'; cat "$base/desktop-password"; } | chroot "$root" chpasswd
systemctl --root="$root" enable NetworkManager sddm ssh sp8096-ssh-hostkeys.service serial-getty@ttyGS0.service
systemctl --root="$root" disable ssh.socket

rm -f "$root/usr/sbin/policy-rc.d" "$root/usr/bin/qemu-aarch64-static"
rm -f "$root"/etc/ssh/ssh_host_*_key "$root"/etc/ssh/ssh_host_*_key.pub
truncate -s 0 "$root/etc/machine-id"
rm -f "$root/var/lib/dbus/machine-id"
ln -s /etc/machine-id "$root/var/lib/dbus/machine-id"
echo "Ubuntu staging configured (hostname=$pod_hostname, root_label=$root_label). Generated account password saved at $base/desktop-password."
