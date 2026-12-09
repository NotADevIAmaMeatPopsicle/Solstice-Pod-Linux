# Experimental Nominal CPU OPPs & Passive Thermal Cooling Map

`build-cpu-trial-dtb.py` patches an existing capped SP8096 DTB (`729.6 MHz` CPU cap) into a test DTB that exposes nominal Kryo frequencies up to **`1,228.8 MHz` (`cluster0` / Silver)** and **`1,248.0 MHz` (`cluster1` / Gold)**, along with active `cpufreq` passive cooling maps at **`65 °C` (`149 °F`, `65000 m°C`)**.

## What It Modifies

- **`/opp-table-cluster0` (CPUs 0–1):** Adds OPPs from `844.8 MHz` through `1,228.8 MHz` with upstream `msm8996` `opp-peak-kBps` interconnect votes (`537600` to `902400`).
- **`/opp-table-cluster1` (CPUs 2–3):** Adds OPPs from `806.4 MHz` through `1,248.0 MHz` with upstream `msm8996` `opp-peak-kBps` interconnect votes (`384000` to `748800`).
- **`/thermal-zones/cpu0-thermal` .. `cpu3-thermal`:** Sets `trips/trip-point0` `temperature` to `65000` (`65 °C` / `149 °F`) and attaches `cooling-maps/map0` targeting `cpufreq` cooling devices (`/cpus/cpu@0` for zones `0`–`1`, `/cpus/cpu@100` for zones `2`–`3`).
- **Unchanged:** Adreno 530 GPU stays capped at **`214 MHz`**, and `VDD_APCC` / `VDD_GFX` regulators remain fixed at **`980 mV`**.

## Prerequisites & Usage

Requires `python3` and `device-tree-compiler` (`dtc`, `fdtget`, `fdtput`):

```bash
python3 build-cpu-trial-dtb.py <input-capped.dtb> <output-trial.dtb>
```

Always pack the resulting DTB into a boot image and **test via `fastboot boot` (RAM-boot) first** on a single Pod with the stock heatsink and thermal pad installed before considering any persistent flash.

## Observed Test Results & Remaining Boundaries

- **Observed on SP8096 hardware:**
  - RAM-boot diagnostic runs and cold-boot Ubuntu eMMC trials exposed `1,228.8 MHz` (`policy0`) and `1,248.0 MHz` (`policy1`), passed concurrent `64–128 MiB` zero-stream SHA-256 checks matched against host reference digests, and passed 4×`128 MiB` deterministic xorshift RAM fill/verify checks.
  - Passive cooling actively throttled clocks under CPU load (peaking at `71.6 °C` / `160.9 °F` in RAM-only stress while throttling to `480.0 / 883.2 MHz`, and `70.7 °C` / `159.3 °F` on internal eMMC Ubuntu), then recovered back to `1,228.8 / 1,248.0 MHz` once idle.
- **Not yet verified (do not assume stable for all workloads):**
  - Downstream Qualcomm `VDD_APCC` APM (`apc_apm`) and memory-accelerator (`mem-acc`) control are not implemented in mainline 6.12; sustained full-load thermals and physical-HDMI desktop responsiveness under this DTB have not been measured.
  - Higher Kryo turbo clocks (`1.59 / 2.15 GHz`) and GPU OPPs above `214 MHz` are **not** included here; separate `315 MHz` GPU RAM-boot attempts did not complete a verified workload.
