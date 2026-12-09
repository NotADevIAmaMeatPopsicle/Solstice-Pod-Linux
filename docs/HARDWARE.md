# SP8096 Hardware Notes (Inforce MER-6641)

Bench hardware notes for the **Mersive Solstice Pod Gen3 (`SP8096`)**. Everything below separates what was directly read on the board or measured with meters/Linux sysfs from factory device-tree settings and unverified leads.

---

## Board Identity & Related Platforms

- **Board & SoC:** Inside the matte-black plastic SP8096 enclosure (`ASSY_003304_REVP2` PCB) is an **Inforce `MER-6641`** single-board design built around Qualcomm **`APQ8096`** (`MSM8996`), paired with **4 GB RAM** (`3,615-3,636 MiB` usable under Linux), **16 GB eMMC** (`DG4016`, `14.7 GiB` HS200), dual rear USB 3.0 Type-A ports via Microchip `USB5742` / `USB2742`, front USB-C OTG (`7600000.usb`), `QCA6174A` Wi-Fi / BT 4.2 on `PCIe0`, Atheros `AR8151` Gigabit Ethernet on `PCIe2`, Toshiba `TC358840XBG` (`U3`) on front HDMI-IN, and `ADV7533` on secondary HDMI out.
- **Not the earlier Razer Forge TV Pod:** Earlier Solstice Pod generations built on the Razer Forge TV (`RZ16-0128`) use a Snapdragon 805 (`APQ8084`) with 2 GB RAM. Never transfer firmware images, device trees, or PCB pad assumptions between them.
- **Related `APQ8096` boards (reference leads only):** The Inforce `IFC6640` and Qualcomm `DragonBoard 820c` share the `APQ8096` family and reference-design conventions, but they are different boards. Pin headers, test points, and unpopulated footprints do not transfer without direct board measurement.

---

## Headers, Test Points & Unpowered Continuity

### Front Headers (`P9`, `P11-P16`, `P10`, `P2-P6`)

- **`P9` (3-hole UART header, silkscreened `RX`, `TX`, `GND`):** Console TX output capture works on `P9` (`TX` and `GND`). `RX` logic level has not yet been measured with a DMM; measure voltage levels before driving `RX` from a UART adapter.
- **`P11-P16` (6-hole row silkscreened `WD, WD, FUB, FUB, MUX, MUX`) & `SW1` (rear unpopulated 4-switch footprint silkscreened `MUX, FUB, BC3, BC1`):**
  Unpowered low-ohm continuity survey (`200 Ω` range, meter leads shorted baseline `0.6-0.7 Ω`, using temporary photo-orientation labels `L1-L4` and `R1-R4` for the two rows of `SW1`):

  | Measurement Pair | Reading (`200 Ω` range) | Notes |
  | :--- | :--- | :--- |
  | Meter leads shorted (baseline) | `0.6-0.7 Ω` | Reference lead resistance |
  | `P13` (`FUB`) to `SW1 L2` | `1.1 Ω` | Direct low-ohm path |
  | `P14` (`FUB`) to `SW1 R2` | `1.1 Ω` | Direct low-ohm path |
  | `P15` (`MUX`) to `SW1 L1` | `1.2 Ω` | Direct low-ohm path |
  | `P16` (`MUX`) to `SW1 R1` | `1.1 Ω` | Direct low-ohm path |
  | `P2-P6`, `P10` (`2x5`) vs. `SW1 L3/L4/R3/R4` | `OL` | Over-range on `200 Ω` (does not rule out higher-resistance or active paths) |

- **Unverified footprints (physical observation only):**
  - `P10` (`2x5` through-hole header near the buttons) and `P2-P6` (5-hole row near the volume buttons): functions unverified.
  - `U44` (unpopulated rear BGA footprint near `U39`), `U45` (unpopulated 8-lead IC footprint), `S7` (unpopulated switch-style footprint), `J13` (unpopulated 2-large-pad footprint with `+` markings), and rear test-point groups (`TP18-TP21`, `TP23-TP30`, `TP31-TP36`, `TP41-TP42`, `TP44-TP53`, `TP73-TP77`, `TP85-TP93`): electrical nets and voltage domains are unverified. **Do not bridge, short, or apply power to `J13` or unverified test points.**

---

## Storage Interfaces & Expansion Guidance

| Interface | Status on SP8096 | Practical Notes |
| :--- | :--- | :--- |
| **Internal eMMC (`mmcblk0`, `14.7 GiB` HS200)** | **Verified working** | `system` (`mmcblk0p16`, `3072 MiB`), `userdata` (`mmcblk0p46`, `7 GiB`), `sti` (`mmcblk0p47`, `4 GiB`). Measured `~136 MB/s` buffered `128 MiB` sequential read. Never overwrite `persist`, `modem`, or `bt_firmware`. |
| **Rear USB 3.0 Type-A (`6a00000.usb` / `USB5742` 5 Gbps)** | **Verified working** | Best practical external storage path using a verified SuperSpeed USB 3.0 SSD or enclosure. Legacy USB 2.0 flash drives/readers negotiate `480 Mb/s` on `USB2742` (measured `~24 MB/s` buffered sequential read with heavy `jbd2` write stalls). |
| **Factory DT `sdhci@74a4900` (`SDC2`), `pcie@00608000` (`PCIe1`), `ufshc@624000` (`UFS`)** | **Unverified / disabled in mainline** | Factory DT lists 4-bit `SDC2` (`GPIO38` CD, `pm8994_l21`/`l13`) and `PCIe1` (`PERST GPIO39`), and disables `UFS`. Mainline DTS keeps all three disabled because no physical SD slot, PCIe lane routing, or pad pinout is established on `MER-6641`. |

---

## CPU & GPU Power Rails / Clock Scaling

- External buck controller nodes (`hl7509@68`, `ncp6335d@68`, `max20010@38`) are unpopulated (`disabled` on SP8096).
- Mainline inherits the `pm8994` SPMI regulators (`VDD_APCC` and `VDD_GFX`, both initialized at **`980 mV`**). Qualcomm's downstream `qcom,cpr3-msm8996-hmss-regulator` (`cpr3-ctrl@99e8000`), `apc_apm` (`850 mV` threshold), and `mem-acc` drivers are not upstreamed in Linux `6.12`.
- **Verified stable baseline:** Kryo CPUs capped at **`729.6 MHz`** and Adreno 530 GPU capped at **`214 MHz`**.
- **Experimental nominal CPU trial:** [`experimental/cpu-opp-thermal/`](../experimental/cpu-opp-thermal/) adds nominal OPPs up to **`1,228.8 / 1,248.0 MHz`** (with `65 °C` / `149 °F` passive cooling maps) while keeping `VDD_APCC`/`VDD_GFX` at `980 mV` and GPU at `214 MHz`. Full turbo (`1.59 / 2.15 GHz`, `1,140 mV` in Qualcomm's Android tables) and higher GPU clocks (`315-624 MHz`) remain unverified on mainline.

---

## Reference Documentation

- Mersive Solstice Pod Gen3 specs & lifecycle notice (`Inforce MER-6641`, `MSM8996`, `16 GB` eMMC, dual USB 3.0): [Mersive Transition](https://infocomm.mersive.com/products/transition), [Gen3 Pod Specs](https://infocomm.mersive.com/docs/solstice/deploy-solstice/solstice-setup/gen3-solstice-pod-specs)
- FCC filing index (`2ADCSSP8096`): [FCC ID SP8096 Internal Photos Index](https://fccid.io/2ADCSSP8096/Internal-Photos/Internal-Photos-4204625)
- Related `APQ8096` platform references (do not assume identical PCB layout): [Inforce 6640 Datasheet](https://static6.arrow.com/aropdfconversion/d4ec75d8385d5ed8f32ef09266067b100fad60d9/inforce_6640_datasheet_002948_rev20b.pdf), [DragonBoard 820c Schematics](https://www.96boards.org/documentation/consumer/dragonboard/dragonboard820c/hardware-docs/files/db820c-schematics.pdf)
