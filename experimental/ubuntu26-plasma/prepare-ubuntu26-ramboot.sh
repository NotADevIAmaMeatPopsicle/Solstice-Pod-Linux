#!/usr/bin/env bash
set -euo pipefail

# Host-only preparation: extract Image.gz, board.dtb, and initramfs from an
# existing signed SP8096 Linux 6.12 boot image, rewrite the root label, and
# pack/sign a new RAM-boot image without overwriting any Pod partition.
#
# Required environment variables:
#   BASE_BOOT_IMG     Path to an existing signed SP8096 Linux 6.12 boot image
#   PACK_BOOT_SCRIPT  Path to pack-pod-boot.py (from Solstice-Pod-Android)
#   VERITY_KEY        Path to an AOSP verity signing key (.pem)
#
# Optional environment variables:
#   WORK_DIR          Staging directory (default: $PWD/ubuntu26-plasma-work)
#   ROOT_LABEL        Root filesystem label written into /init (default: POD_UBU26)
#   TEMPLATE_BOOT_IMG Template boot image for header/cmdline (default: $BASE_BOOT_IMG)
#   OVERRIDE_DTB      Optional replacement DTB (e.g. from build-cpu-trial-dtb.py)

: "${BASE_BOOT_IMG:?Set BASE_BOOT_IMG to an existing signed SP8096 Linux 6.12 boot image}"
: "${PACK_BOOT_SCRIPT:?Set PACK_BOOT_SCRIPT to pack-pod-boot.py}"
: "${VERITY_KEY:?Set VERITY_KEY to an AOSP verity .pem key}"

work="${WORK_DIR:-$PWD/ubuntu26-plasma-work}"
out="$work/ramboot"
root_label="${ROOT_LABEL:-POD_UBU26}"
template_boot="${TEMPLATE_BOOT_IMG:-$BASE_BOOT_IMG}"
override_dtb="${OVERRIDE_DTB:-}"

test -f "$BASE_BOOT_IMG"
test -f "$template_boot"
test -f "$PACK_BOOT_SCRIPT"
test -f "$VERITY_KEY"

mkdir -p "$out/root"
test -z "$(ls -A "$out/root")" || { echo "Ramdisk staging is not empty: $out/root" >&2; exit 1; }

python3 - "$BASE_BOOT_IMG" "$out" <<'PY'
import pathlib, struct, sys, zlib
src = pathlib.Path(sys.argv[1]).read_bytes()
out = pathlib.Path(sys.argv[2])
assert src[:8] == b'ANDROID!'
k, _, r, _, _, _, _, page, _, _ = struct.unpack_from('<10I', src, 8)
blob = src[page:page+k]
z = zlib.decompressobj(31)
z.decompress(blob)
assert z.eof and z.unused_data[:4] == bytes.fromhex('d00dfeed')
(out / 'Image.gz').write_bytes(blob[:-len(z.unused_data)])
(out / 'board.dtb').write_bytes(z.unused_data)
start = page + ((k + page - 1) // page) * page
(out / 'original-ramdisk.gz').write_bytes(src[start:start+r])
PY

if [ -n "$override_dtb" ]; then
    test -f "$override_dtb"
    cp "$override_dtb" "$out/board.dtb"
fi

(cd "$out/root" && gzip -dc "$out/original-ramdisk.gz" | cpio -idmu --quiet)
python3 - "$out/root/init" "$root_label" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
label = sys.argv[2]
s = p.read_text()
assert 'SP8096_ROOT' in s
p.write_text(s.replace('SP8096_ROOT', label))
PY

rm -f "$out/root/mods.tar.gz" "$out/root/mods.sha256"
(cd "$out/root" && find . -print | cpio -H newc -o --quiet | gzip -9 > "$out/ramdisk.gz")

VERITY_KEY="$VERITY_KEY" python3 -I "$PACK_BOOT_SCRIPT" \
    "$out/Image.gz" "$out/board.dtb" "$template_boot" "$out/ramdisk.gz" \
    "$out/ubuntu26-boot-unsigned.img" "$out/ubuntu26-boot-signed.img"
sha256sum "$out/board.dtb" "$out/ubuntu26-boot-signed.img"
