#!/usr/bin/env bash
set -euo pipefail
# Creates a sparse ext4 filesystem image on the host. Never writes a physical disk.
base="${WORK_DIR:-$PWD/ubuntu26-plasma-work}"
root="$base/rootfs"
root_label="${ROOT_LABEL:-POD_UBU26}"
image_size="${IMAGE_SIZE:-12G}"
image="$base/pod-ubuntu26-plasma.ext4"

test -f "$base/desktop-password"
test -f "$root/usr/share/xsessions/plasmax11.desktop"
test ! -e "$root/usr/sbin/policy-rc.d"
test ! -e "$image" || { echo "Image already exists: $image; refusing to overwrite" >&2; exit 1; }

truncate -s "$image_size" "$image"
mke2fs -q -F -t ext4 -L "$root_label" -d "$root" "$image"
e2fsck -fn "$image"
sha256sum "$image" > "$image.sha256"
echo "Created $image (sparse $image_size, LABEL=$root_label; no physical disk written)."
