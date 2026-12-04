# Solstice-Pod-Linux (Mainline Linux 6.12 for Mersive Solstice Pod Gen3 / SP8096)

Mainline Linux `6.12.22` LTS port for the **Mersive Solstice Pod Gen3** (`SP8096` / Qualcomm `APQ8096` / `MSM8996`), supporting Debian 12 desktop/server operation and live front-panel **1080p60 HDMI video + 48 kHz stereo audio capture** via the onboard Toshiba `TC358840` HDMI-to-CSI2 bridge.

For the Android 15 (LineageOS 22.2) port, see **[Solstice-Pod-Android](https://github.com/NotADevIAmaMeatPopsicle/Solstice-Pod-Android)**.  
For the open-source collaboration, HDMI-IN, digital signage, BYOM & fleet app suite, see **[OpenPod](https://github.com/NotADevIAmaMeatPopsicle/OpenPod)**.  
For the cross-platform Rust flashing/backup utility, see **[Pod-Patcher](https://github.com/NotADevIAmaMeatPopsicle/Pod-Patcher)**.

## Hardware Status (Verified on SP8096 Hardware)

| Subsystem | Status | Notes |
| :--- | :--- | :--- |
| **SoC / Boot** | Working | Mainline Linux `6.12.22` LTS on Qualcomm APQ8096 (`apq8096-mersive-sp8096.dts`), signed Android v0 boot image, external USB rootfs (`SP8096_ROOT`) |
| **GPU / Display** | Working | Adreno 530 (`Mesa freedreno FD530`), Dual HDMI (`HDMI-A-1` native + `HDMI-A-2` via `ADV7533`) |
| **HDMI Audio Out** | Working | Native HDMI1 + `SEC_MI2S_RX` -> `ADV7533` HDMI2 (`0005-asoc-qcom-apq8096-mi2s-bclk.patch`) |
| **Front HDMI Video In** | Working | Toshiba `TC358840` on CCI0 (`0x0f`, 48 MHz refclk, GPIO 30 active-low reset) -> `qcom-camss` (`CSIPHY0 -> CSID0 -> ISPIF0 -> VFE0 RDI0`). Sustained **1920x1080 UYVY @ 59.98 fps** at `360 MHz` CSI-2 DDR (`pll_fbd = <59>`), zero overflows, zero SMMU faults |
| **Front HDMI Audio In** | Working | `TC358840` I2S master physically wired to **`QUAT_MI2S` (`gpio57` MCLK, `gpio58` BCLK, `gpio59` WS, `gpio60` SD0)** -> APQ8096 `QUATERNARY_MI2S_TX` slave (`SND_SOC_DAIFMT_BC_FC`, `Q6AFE_LPASS_CLK_ID_QUAD_MI2S_EBIT`) -> `MultiMedia3 Mixer QUAT_MI2S_TX` (`hw:0,2`). Verified live 48 kHz stereo L/R capture (`440.0 Hz` L / `660.0 Hz` R) simultaneously with 1080p60 video |
| **Networking / Storage** | Working | Gigabit Ethernet, Wi-Fi (`ath10k_pci`), Bluetooth 4.2, USB 3.0 host |

## Repository Layout

- `dts/` — Mainline board DTS (`apq8096-mersive-sp8096.dts`) and HDMI capture overlay (`bridge-diagnostic.dtsi`)
- `config/` — Mainline Linux 6.12 kernel defconfig (`sp8096_mainline_defconfig`)
- `initramfs/` — Initramfs init script (`initramfs-init.sh`)
- `patches/` — Baseline SP8096 mainline 6.12 kernel patches (`0001`–`0005`)
- `hdmi-capture/` — `TC358840` Linux 6.12 RFC port patch, `qcom-camss` power-domain/entity/cleanup fixes, `apq8096` `QUATERNARY_MI2S_TX` slave audio patch, capture helper scripts, and technical guide (`hdmi-capture/README.md`)
- `hdmi-id-probe/` — Read-only CCI0 ID probe and EDID fixture generator (`make-audio-test-edid.py`, `edid-decode` conformant)
- `docs/CLUSTER.md` & `docs/index.html` — 5-Pod bare-metal cluster guide & showcase (blank `AR8151` EEPROM MAC fix, native eMMC unlock vs. USB 3.0 storage tradeoffs, Docker Swarm `mode=ingress` + Portainer CE, OpenMPI 4.02×/3.86× scaling, and `llama.cpp` `GGML_RPC` benchmarks)

## Live HDMI A/V Capture Pipeline (Linux 6.12)

1. Load a 2-block audio-capable EDID on the `tc358840` V4L2 subdevice:
   ```bash
   sudo v4l2-ctl -d /dev/v4l-subdev17 --set-edid=file=/path/to/sp8096-audio-test-edid.bin,format=raw
   ```
2. Configure the `qcom-camss` media pipeline for 1920x1080 UYVY:
   ```bash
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
   ```
3. Route `QUAT_MI2S_TX` to `MultiMedia3` and capture video + audio simultaneously:
   ```bash
   amixer -c 0 sset 'MultiMedia3 Mixer QUAT_MI2S_TX' on
   v4l2-ctl -d /dev/video0 --stream-mmap=4 --stream-count=240 --stream-to=/dev/null &
   arecord -D hw:0,2 -f S16_LE -r 48000 -c 2 -d 5 /tmp/hdmi_in.wav
   ```

## License

Kernel patches and device tree sources follow the Linux kernel's GPL-2.0-only licensing. The `TC358840` capture patch adapts the 2016 GPLv2 RFC v2 by Armin Weiss and Hans Verkuil and preserves upstream notices.
