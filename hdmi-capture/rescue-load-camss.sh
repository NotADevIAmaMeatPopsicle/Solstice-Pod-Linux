#!/bin/sh
# Diagnostic-only module binding and bridge load; no root-disk writes.
# Run after rescue-readonly-stage.sh, with the backup complete and verified.
set -eu
release=$(uname -r)
[ "$release" = '6.12.22-dirty' ] || { echo 'Unexpected kernel release' >&2; exit 1; }
grep -q ' /mnt ext4 ro,' /proc/mounts || { echo 'Root disk is not read-only at /mnt' >&2; exit 1; }
staged="/tmp/sp8096-rescue-modules/lib/modules/$release"
target="/lib/modules/$release"
[ -f "$staged/modules.dep" ] || { echo 'Matching module metadata missing' >&2; exit 1; }
[ -f /sp8096-diagnostic/tc358840.ko ] || { echo 'Bridge module missing' >&2; exit 1; }
printf '%s  %s\n' 1c8afff2d5486b4d6a9cf934950d15d76806009e805ec06dcdd0c84f8dd166db "$staged/kernel/drivers/media/platform/qcom/camss/qcom-camss.ko" | sha256sum -c -
printf '%s  %s\n' 0c1b07117b147df9fe5b9927cb957bf544cfa04f7addff0ff6dfc5be79818d7e /sp8096-diagnostic/tc358840.ko | sha256sum -c -
[ -d "$target" ] || mkdir -p "$target"
grep -q " $target " /proc/mounts && { echo 'Module directory is already mounted' >&2; exit 1; }
mount -o bind "$staged" "$target"
modprobe i2c-qcom-cci
modprobe qcom-camss
modprobe v4l2-dv-timings
insmod /sp8096-diagnostic/tc358840.ko
[ -e /dev/media0 ] || { echo 'Media device did not register' >&2; exit 1; }
echo 'Diagnostic bridge and CAMSS loaded. Confirm the graph before testing.'
