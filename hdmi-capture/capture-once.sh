#!/bin/sh
# One frame only. Requires the verified diagnostic graph, locked 1080p source,
# and a temporary output path. This is not a production capture tool.
set -eu
: "${MEDIA_CTL:=media-ctl}" "${V4L2_CTL:=v4l2-ctl}"
out=${1:?usage: capture-once.sh /tmp/frame.raw}
case "$out" in /tmp/*) ;; *) echo 'Output must be in /tmp' >&2; exit 2;; esac
[ ! -e "$out" ] || { echo 'Output already exists' >&2; exit 1; }
cleanup() {
  "$MEDIA_CTL" -d /dev/media0 -l '"msm_ispif0":1 -> "msm_vfe0_rdi0":0 [0]' || true
  "$MEDIA_CTL" -d /dev/media0 -l '"msm_csid0":1 -> "msm_ispif0":0 [0]' || true
  "$MEDIA_CTL" -d /dev/media0 -l '"msm_csiphy0":1 -> "msm_csid0":0 [0]' || true
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
video=$("$MEDIA_CTL" -d /dev/media0 -e 'msm_vfe0_video0')
case "$video" in /dev/video[0-9]*) ;; *) echo 'Unexpected capture node' >&2; exit 1;; esac
"$MEDIA_CTL" -d /dev/media0 -l '"msm_csiphy0":1 -> "msm_csid0":0 [1]'
"$MEDIA_CTL" -d /dev/media0 -l '"msm_csid0":1 -> "msm_ispif0":0 [1]'
"$MEDIA_CTL" -d /dev/media0 -l '"msm_ispif0":1 -> "msm_vfe0_rdi0":0 [1]'
timeout 15 "$V4L2_CTL" -d "$video" --stream-mmap=3 --stream-count=1 --stream-to="$out"
bytes=$(wc -c < "$out")
[ "$bytes" -eq 4147200 ] || { echo "Unexpected capture length: $bytes" >&2; exit 1; }
sha256sum "$out"
