# Changelog

All notable changes to **Solstice-Pod-Linux** are recorded in this file.

## [Unreleased] - 2026-12-09

### Changed
- **Documentation & cross-links refresh (`README.md`, `hdmi-capture/README.md`, `docs/CLUSTER.md`, `docs/index.html`):** Added link to **[Solstice Pod Hub](https://notadeviamameatpopsicle.github.io/Solstice-Pod-Hub/)**, updated `OpenPod` cross-links to `v1.0.0` (Android TV APK), scoped HDMI-IN capture notes to Mainline Linux V4L2/ALSA, and scrubbed remaining em dashes.

## [2026-12-08]

### Added
- **Experimental nominal CPU OPP & thermal DTB builder** ([`experimental/cpu-opp-thermal/`](experimental/cpu-opp-thermal/README.md)):
  - `build-cpu-trial-dtb.py`: patches a capped SP8096 DTB (`729.6 MHz`) to add nominal Kryo frequencies up to **`1,228.8 MHz` (`cluster0`)** and **`1,248.0 MHz` (`cluster1`)** with upstream `msm8996` `opp-peak-kBps` interconnect votes, plus `65 °C` (`149 °F`) `cpufreq` passive cooling maps on `cpu0-thermal` through `cpu3-thermal`. Adreno 530 GPU stays at `214 MHz` and `VDD_APCC`/`VDD_GFX` remain at `980 mV`.
- **Experimental Ubuntu 26.04 KDE Plasma host scripts** ([`experimental/ubuntu26-plasma/`](experimental/ubuntu26-plasma/README.md)):
  - Portable host build, firmware-uncompress, configuration, sparse ext4 image, and signed RAM-boot packaging scripts (`WORK_DIR`, `ROOT_LABEL`, `POD_HOSTNAME`, `BASE_BOOT_IMG`, `PACK_BOOT_SCRIPT`, `VERITY_KEY` overridable via environment variables), plus `rescue-reboot-bootloader.S`.
  - Includes `pipewire` / `pipewire-bin` (fixing missing `client.conf` Plasma errors) and ordered `sp8096-ssh-hostkeys.service` with `ssh.socket` disabled.
- **Hardware reference guide** ([`docs/HARDWARE.md`](docs/HARDWARE.md)):
  - Documents `Inforce MER-6641` board identity, unpowered `P11-P16` to `SW1` resistance readings, internal eMMC vs. rear USB 3.0 storage performance and factory DT notes, and mainline `pm8994` / `980 mV` power rail findings.

### Changed
- **CI hygiene & syntax checks** ([`.github/workflows/ci.yml`](.github/workflows/ci.yml), [`.gitattributes`](.gitattributes)):
  - Expanded Python syntax verification (`experimental/cpu-opp-thermal/*.py`), Bash syntax checks (`experimental/ubuntu26-plasma/*.sh`), and LF enforcement for assembly (`*.S`) sources.
- **`README.md`:** Documented `docs/HARDWARE.md`, `experimental/`, and `CHANGELOG.md`, clearly separating the verified Debian 12 + `729.6 MHz` CPU / `214 MHz` GPU baseline from experimental trials.

---

## [2026-12-03]

### Added
- **5-Pod SP8096 bare-metal cluster guide & showcase** (`docs/CLUSTER.md`, `docs/index.html`):
  - Blank `AR8151` EEPROM MAC collision fix (`/etc/systemd/network/10-enP2p1s0.link` + NetworkManager cloned MAC), internal eMMC `userdata`/`sti` unlock vs. rear USB 3.0 storage tradeoffs, Docker Swarm `mode=ingress` routing mesh (`xt_REDIRECT` + IPVS conntrack), Portainer CE stack, OpenMPI scaling benchmarks (`4.02x` across 4 Pods, `3.86x` across 5 Pods), and distributed `llama.cpp` `GGML_RPC` inference benchmarks.
- **Project documentation & repo hygiene:** GPL-2.0 `LICENSE`, `CONTRIBUTING.md`, `NOTICE.md`, `.gitattributes`, DCO + hygiene CI workflow, rewritten `hdmi-capture/README.md`, and cross-link to **OpenPod**.

### Changed
- **Kernel defconfig (`config/sp8096_mainline_defconfig`):** Enabled Docker Swarm `mode=ingress` netfilter options (`CONFIG_IP_VS_NFCT`, `CONFIG_IP_VS_PROTO_TCP`, `CONFIG_IP_VS_PROTO_UDP`, `CONFIG_NETFILTER_XT_TARGET_REDIRECT`).

---

## [2026-12-02]

### Added
- Initial Mainline Linux `6.12.22` LTS port for the Mersive Solstice Pod Gen3 (`SP8096`):
  - Custom `apq8096-mersive-sp8096.dts` (`mdp_smmu` `qcom,skip-init`, `qcom,pshold` clean reboot, TLMM GPIO 127 edge HDMI enable, eMMC HS200, dual rear USB 3.0, front USB-C `g_serial`, `QCA6174A` Wi-Fi / BT 4.2, `AR8151` GbE).
  - Dual HDMI output (`HDMI-A-1` native + `ADV7533` `HDMI-A-2`) with stereo audio out (`0005-asoc-qcom-apq8096-mi2s-bclk.patch`) and Adreno 530 `Mesa freedreno` (`FD530`) 3D acceleration.
  - Verified live front-panel `TC358840` 1080p60 UYVY video (`360 MHz` CSI-2 DDR, zero overflows / SMMU faults) + `QUATERNARY_MI2S_TX` 48 kHz stereo HDMI-IN audio capture and native eMMC cold boot.
