#!/bin/sh
# Temporary initramfs diagnostics for an unclean SP8096_ROOT filesystem.
# Run as root in a matching CAMSS diagnostic RAM boot, after backups finish.
# It never mounts the root filesystem read-write or repairs it.
set -eu
rootdev=${1:?usage: rescue-readonly-stage.sh /dev/sdXN}
case "$rootdev" in /dev/sd[a-z][0-9]*) ;; *) echo 'Unexpected root device' >&2; exit 2;; esac
[ -b "$rootdev" ] || { echo 'Root block device missing' >&2; exit 1; }
blkid "$rootdev" | grep -q 'LABEL="SP8096_ROOT"' || { echo 'Unexpected root label' >&2; exit 1; }
[ -f /camss-modules.tar.gz ] || { echo 'Matching diagnostic modules missing' >&2; exit 1; }
mkdir -p /mnt /tmp/sp8096-rescue-modules/lib/modules
mount -t ext4 -o ro,noload "$rootdev" /mnt
[ -x /mnt/lib/systemd/systemd ] || { echo 'Unexpected root content' >&2; exit 1; }
tar -xzf /camss-modules.tar.gz -C /tmp/sp8096-rescue-modules/lib/modules
# Retain the root mount and matching modules in RAM; networking and loading
# individual modules are separate steps after verifying their dependencies.
echo 'Root is read-only; diagnostic module tree staged in /tmp/sp8096-rescue-modules.'
echo 'Do not start this stage while the source backup is running.'
