# Solstice-Pod-Linux (Mainline Linux 6.12 for Mersive Solstice Pod Gen3 / SP8096)

Mainline Linux `6.12.22` LTS port for the **Mersive Solstice Pod Gen3** (`SP8096` / Qualcomm `APQ8096` / `MSM8996`), supporting Debian 12 desktop/server operation and live front-panel **1080p60 HDMI video + 48 kHz stereo audio capture** via the onboard Toshiba `TC358840` HDMI-to-CSI2 bridge.

For the full cross-project guide and hardware overview, see **[Solstice Pod Hub](https://notadeviamameatpopsicle.github.io/Solstice-Pod-Hub/)**.  
For the Android 15 (LineageOS 22.2) port, see **[Solstice-Pod-Android](https://github.com/NotADevIAmaMeatPopsicle/Solstice-Pod-Android)**.  
For the standalone Android TV wireless collaboration app (`io.openpod.tv`, `v1.0.0`), see **[OpenPod](https://github.com/NotADevIAmaMeatPopsicle/OpenPod)**.  
For the cross-platform Rust flashing/backup utility, see **[Pod-Patcher](https://github.com/NotADevIAmaMeatPopsicle/Pod-Patcher)**.

## Hardware Status (Verified Stable Baseline on SP8096 Hardware)

| Subsystem | Status | Notes |
| :--- | :--- | :--- |
| **SoC / Boot** | Working | Mainline Linux `6.12.22` LTS on Qualcomm APQ8096 (`apq8096-mersive-sp8096.dts`), signed Android v0 boot image, external USB rootfs (`SP8096_ROOT`) or eMMC `system` (`729.6 MHz` baseline CPU cap) |
| **GPU / Display** | Working | Adreno 530 (`Mesa freedreno FD530`, `214 MHz` baseline cap), Dual HDMI (`HDMI-A-1` native + `HDMI-A-2` via `ADV7533`) |
| **HDMI Audio Out** | Working | Native HDMI1 + `SEC_MI2S_RX` -> `ADV7533` HDMI2 (`0005-asoc-qcom-apq8096-mi2s-bclk.patch`) |
| **Front HDMI Video In** | Working | Toshiba `TC358840` on CCI0 (`0x0f`, 48 MHz refclk, GPIO 30 active-low reset) -> `qcom-camss` (`CSIPHY0 -> CSID0 -> ISPIF0 -> VFE0 RDI0`). Sustained **1920x1080 UYVY @ 59.98 fps** at `360 MHz` CSI-2 DDR (`pll_fbd = <59>`), zero overflows, zero SMMU faults |
| **Front HDMI Audio In** | Working | `TC358840` I2S master physically wired to **`QUAT_MI2S` (`gpio57` MCLK, `gpio58` BCLK, `gpio59` WS, `gpio60` SD0)** -> APQ8096 `QUATERNARY_MI2S_TX` slave (`SND_SOC_DAIFMT_BC_FC`, `Q6AFE_LPASS_CLK_ID_QUAD_MI2S_EBIT`) -> `MultiMedia3 Mixer QUAT_MI2S_TX` (`hw:0,2`). Verified live 48 kHz stereo L/R capture (`440.0 Hz` L / `660.0 Hz` R) simultaneously with 1080p60 video |
| **Networking / Storage** | Working | Gigabit Ethernet (`AR8151`), Wi-Fi (`ath10k_pci`), Bluetooth 4.2, rear USB 3.0 host |

## Experimental Work (RAM-Boot First)

Debian 12 with the `729.6 MHz` CPU cap and `214 MHz` GPU cap remains the verified stable baseline (and the layout expected by **Pod-Patcher**). Two experimental tracks live under `experimental/` for single-Pod testing via `fastboot boot`:

- **Nominal CPU OPPs & `65 °C` (`149 °F`) passive cooling map ([`experimental/cpu-opp-thermal/`](experimental/cpu-opp-thermal/README.md)):** Unlocks **`1,228.8 MHz` (`cluster0`) / `1,248.0 MHz` (`cluster1`)** with `cpufreq` passive throttling at `65 °C` (`149 °F`) while leaving the GPU at `214 MHz` and `VDD_APCC`/`VDD_GFX` at `980 mV`. Tested with RAM-boot SHA-256 and xorshift checks plus cold-boot thermal throttling/recovery, but downstream `VDD_APCC` APM/memory-accelerator controls and sustained physical-HDMI workloads are not yet verified. Higher GPU clocks (`315 MHz`) are also still unverified.
- **Ubuntu 26.04 KDE Plasma Desktop ([`experimental/ubuntu26-plasma/`](experimental/ubuntu26-plasma/README.md)):** Host build and RAM-boot scripts for Ubuntu 26.04 ARM64 + Plasma X11 (USB `POD_UBU26` or resized onto `7 GiB` eMMC `userdata`). Booted SDDM/Plasma with `FD530` (`214 MHz`) and PipeWire; sustained physical-HDMI workloads remain unverified.

## Repository Layout

- `dts/`: Mainline board DTS (`apq8096-mersive-sp8096.dts`) and HDMI capture overlay (`bridge-diagnostic.dtsi`)
- `config/`: Mainline Linux 6.12 kernel defconfig (`sp8096_mainline_defconfig`)
- `initramfs/`: Initramfs init script (`initramfs-init.sh`)
- `patches/`: Baseline SP8096 mainline 6.12 kernel patches (`0001`-`0005`)
- `hdmi-capture/`: `TC358840` Linux 6.12 RFC port patch, `qcom-camss` power-domain/entity/cleanup fixes, `apq8096` `QUATERNARY_MI2S_TX` slave audio patch, capture helper scripts, and technical guide (`hdmi-capture/README.md`)
- `hdmi-id-probe/`: Read-only CCI0 ID probe and EDID fixture generator (`make-audio-test-edid.py`, `edid-decode` conformant)
- `experimental/`: Experimental single-Pod test tools (`cpu-opp-thermal/` and `ubuntu26-plasma/`)
- `docs/HARDWARE.md`: Board identification (`Inforce MER-6641`), unpowered `P11-P16` / `SW1` continuity readings, eMMC vs. USB 3.0 storage notes, and power rail reference
- `docs/CLUSTER.md` & `docs/index.html`: 5-Pod bare-metal cluster guide & showcase (blank `AR8151` EEPROM MAC fix, native eMMC unlock vs. USB 3.0 storage tradeoffs, Docker Swarm `mode=ingress` + Portainer CE, OpenMPI `4.02x`/`3.86x` scaling, and `llama.cpp` `GGML_RPC` benchmarks)
- `CHANGELOG.md`: Chronological record of kernel, capture, cluster, and experimental milestones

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
