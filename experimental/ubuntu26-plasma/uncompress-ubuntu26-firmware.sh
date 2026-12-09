#!/usr/bin/env bash
set -euo pipefail
# The current SP8096 kernel has CONFIG_FW_LOADER_COMPRESS disabled.
base="${WORK_DIR:-$PWD/ubuntu26-plasma-work}"
root="$base/rootfs/usr/lib/firmware"
test -d "$root"
while IFS= read -r -d '' file; do
    test -e "${file%.zst}" || zstd -q -d -k "$file" -o "${file%.zst}"
done < <(find "$root" -type f -name '*.zst' -print0)
while IFS= read -r -d '' link; do
    target=$(readlink "$link")
    case "$target" in
        *.zst) test -e "${link%.zst}" || ln -s "${target%.zst}" "${link%.zst}" ;;
    esac
done < <(find "$root" -type l -name '*.zst' -print0)
echo "Uncompressed firmware copies prepared in $root."
