# Front HDMI Capture (`TC358840` + `qcom-camss` + `QUAT_MI2S_TX`) on Linux 6.12

**Status:** Verified on cold-booted `SP8096` hardware running Mainline Linux `6.12.22` LTS. Simultaneous **1920×1080p60 UYVY** video (**59.98 fps**, exact `4,147,200` bytes/frame, zero overflows, zero SMMU faults) and **48 kHz 16-bit stereo L/R audio** (`QUAT_MI2S_TX`, `hw:0,2`) run natively from eMMC boot with no initramfs module overlays.

## Hardware & Protocol Findings

| Parameter | Verified SP8096 Value | Notes |
| --- | --- | --- |
| **Bridge IC** | Toshiba `TC358840` | Chip ID `0x0047` on Qualcomm CCI master 0 (`i2c-4`), 7-bit address `0x0f` |
| **Reset & Reference Clock** | GPIO 30 (active-low), `48 MHz` refclk | Active-low reset pulse via GPIO descriptor API; `SYS_FREQ` and NCO registers match `48 MHz` |
| **CCI Transfer Limits** | Max `11`-byte write / `12`-byte read | MSM8996 CCI limit; EDID RAM (`256` bytes) and EDID length registers must be written as individual single-byte transactions |
| **CSI-2 TX → CAMSS Path** | `TX0` (4 data lanes `0x3210`, clock lane 7) → `CSIPHY0 → CSID0 → ISPIF0 → VFE0 RDI0` | Stock `LaneAssign=0x4320` maps through CSID v3.5 `{0, 4, 1, 2, 3}` to mainline data lanes `0, 1, 2, 3` |
| **CSI-2 DDR Link Rate** | `360 MHz` DDR (`pll_fbd = <59>`, `720 Mbps/lane`, `2.88 Gbps` total) | Stock firmware's `606 MHz` DDR (`pll_fbd = <100>`, `4.85 Gbps` burst) overflows `VFE0 RDI0` against the `200 MHz` `camss_csi0_clk` drain path; `360 MHz` DDR eliminates all overflows |
| **HDMI-In Audio I2S Bus** | `QUAT_MI2S` (`gpio57` MCLK, `gpio58` BCLK, `gpio59` WS, `gpio60` SD0) | `TC358840` acts as I2S master; APQ8096 `QUATERNARY_MI2S_TX` (`dai@23`) runs as slave (`SND_SOC_DAIFMT_BC_FC \| SND_SOC_DAIFMT_I2S`, `Q6AFE_LPASS_CLK_ID_QUAD_MI2S_EBIT`) |

## Files in This Directory

### Kernel Patches & Device Tree
- `tc358840-rfc-linux612-wip.patch` — Ports the 14 November 2016 GPLv2 [TC358840 RFC v2 by Armin Weiss and Hans Verkuil](https://lwn.net/Articles/706370/) (`tc358840.c`, `tc358840.h`, with upstream `tc358840_regs.h` beside them) to Linux 6.12 V4L2 APIs. Includes bounded CCI transfers, single-byte EDID RAM writes, active-low GPIO reset, `MEDIA_ENT_F_VID_IF_BRIDGE` entity type, optional `pll_fbd_override`/`pll_frs_override` module parameters, and audio control refresh in `log_status`. Upstream copyright and GPLv2 notices are preserved.
- `camss-vfe-domain-refcount.patch` — Serializes and reference-counts shared `vfe_pm_domain` device links between VFE power-up and ISPIF reset, preventing a NULL pointer dereference in `device_link_del()` on stream close.
- `camss-csiphy-domain-wip.patch` — Holds the `VFE0` power domain across `CSIPHY` power-up on MSM8996 so `camss_top_ahb_clk` enables cleanly.
- `camss-bridge-and-cleanup-wip.patch` — Allows `camss_find_sensor()` to match `MEDIA_ENT_F_VID_IF_BRIDGE` (in addition to `MEDIA_ENT_F_CAM_SENSOR`) so CAMSS can query `TC358840`'s CSI-2 link frequency, and guards `camss_genpd_cleanup()` against detaching an unset `camss->genpd` on MSM8996.
- `camss-null-domain-wip.patch` — Standalone MSM8996 `camss_genpd_cleanup()` NULL guard (also folded into `camss-bridge-and-cleanup-wip.patch`).
- `apq8096-quat-mi2s-tx-wip.patch` — Adds the `HDMI-IN` (`QUATERNARY_MI2S_TX`) slave capture backend and `HDMI In` DAPM route to `sound/soc/qcom/apq8096.c`.
- `bridge-diagnostic.dtsi` — Device tree fragment wiring `TC358840` (`0x0f`, `pll_fbd = <59>`), `qcom-camss` (`CSIPHY0`), `vfe_smmu`, and `QUATERNARY_MI2S_TX` (`gpio57`–`gpio60`).
- `camss-diagnostic.dtsi` / `camss-initramfs-wip.patch` — Standalone CAMSS bring-up DTSI (used for CSID0 test-pattern generator testing) and temporary tmpfs module-overlay initramfs patch for RAM-boot testing.

### Capture & Diagnostic Helper Scripts
- `capture-once.sh` — Configures the `TC358840 → CSIPHY0 → CSID0 → ISPIF0 → VFE0 RDI0` pipeline, captures one `1920×1080` UYVY frame, verifies the exact `4,147,200`-byte length, hashes the output, and clears links.
- `rescue-readonly-stage.sh`, `rescue-load-camss.sh`, `rescue-network.sh` — Initramfs diagnostic helpers used during early RAM-boot testing without modifying persistent root storage.

## EDID Fixture & Live Capture Usage

Generate a conformant 2-block 1080p60 + 48 kHz stereo LPCM test EDID (`edid-decode` verified) with `../hdmi-id-probe/make-audio-test-edid.py`, then load it and run simultaneous video + audio capture:

```bash
# 1. Load 2-block audio EDID on the TC358840 subdevice
sudo v4l2-ctl -d /dev/v4l-subdev17 --set-edid=file=/usr/local/share/sp8096-audio-test-edid.bin,format=raw

# 2. Configure the qcom-camss media graph (1920x1080 UYVY)
media-ctl -d /dev/media0 -r
media-ctl -d /dev/media0 -l '"tc358840 4-000f":0->"msm_csiphy0":0[1]'
media-ctl -d /dev/media0 -l '"msm_csiphy0":1->"msm_csid0":0[1]'
media-ctl -d /dev/media0 -l '"msm_csid0":1->"msm_ispif0":0[1]'
media-ctl -d /dev/media0 -l '"msm_ispif0":1->"msm_vfe0_rdi0":0[1]'
media-ctl -d /dev/media0 -V '"tc358840 4-000f":0[fmt:UYVY8_1X16/1920x1080 field:none]'
media-ctl -d /dev/media0 -V '"msm_csiphy0":0[fmt:UYVY8_1X16/1920x1080 field:none]'
media-ctl -d /dev/media0 -V '"msm_csid0":0[fmt:UYVY8_1X16/1920x1080 field:none]'
media-ctl -d /dev/media0 -V '"msm_ispif0":0[fmt:UYVY8_1X16/1920x1080 field:none]'
media-ctl -d /dev/media0 -V '"msm_vfe0_rdi0":0[fmt:UYVY8_1X16/1920x1080 field:none]'
v4l2-ctl -d /dev/video0 --set-fmt-video=width=1920,height=1080,pixelformat=UYVY

# 3. Route QUAT_MI2S_TX and capture 1080p60 video + 48 kHz stereo audio simultaneously
amixer -c 0 sset 'MultiMedia3 Mixer QUAT_MI2S_TX' on
v4l2-ctl -d /dev/video0 --stream-mmap=4 --stream-count=240 --stream-to=/dev/null &
arecord -D hw:0,2 -f S16_LE -r 48000 -c 2 -d 3 /tmp/hdmi_in.wav
```

## Hardware Verification Summary

- **Video:** Sustained 240-frame `1920×1080` UYVY streaming at **59.98 fps** (`4,147,200` bytes/frame), visually verified full-color output with zero tearing, stride errors, overflows, or SMMU faults.
- **Audio:** Simultaneous 3.0 s stereo capture (`144,000` frames @ `48 kHz`, `S16_LE`) verified against a `440 Hz` (L) / `660 Hz` (R) source tone (Left `440.0 Hz`, peak `16000`, RMS `11313.3`; Right `660.0 Hz`, peak `16000`, RMS `11313.3`).
- **Known limits:** Unencrypted HDMI sources only (no HDCP decryption). Dynamic runtime integration with live browser MJPEG streaming and EDID switching (`1080p60-audio`, `720p60-audio`, `vga-640x480`) is implemented in [OpenPod](https://github.com/NotADevIAmaMeatPopsicle/OpenPod).
