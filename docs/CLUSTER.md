# Multi-Pod Clustering (Docker Swarm, OpenMPI & `llama.cpp` RPC on SP8096 Linux 6.12)

Multiple reclaimed **Mersive Solstice Pod Gen3 (`SP8096`)** units running Mainline Linux `6.12.22` LTS can be combined over PoE+ (802.3at) Gigabit Ethernet into a native bare-metal ARM64 compute and container cluster.

| 5-Pod Bench Hardware (`#1`–`#5`) | Cluster Architecture |
| :---: | :---: |
| ![Five reclaimed Mersive Solstice Pod Gen3 units on the ESD test bench](images/cluster-bench-5pods.jpg) | ![SP8096 5-Pod cluster architecture across PoE+ Gigabit Ethernet](images/cluster-architecture.png) |

| Live Sanitized Cluster Readout | Verified Scaling, RAM Split & Thermal Benchmarks |
| :---: | :---: |
| ![Live sanitized terminal readout of 5-node Docker Swarm, Portainer CE, llama.cpp RPC devices, storage, and temps](images/cluster-live-terminal.png) | ![Four-panel chart of OpenMPI scaling, Qwen2.5-7B RAM sharding, worker eMMC unlock, and Swarm ingress round-robin](images/cluster-benchmarks.png) |

## Hardware & Capacity Baseline (Verified on 5 Pods)

Each Pod contributes **4× Kryo ARM64 cores** (currently capped at `729.6 MHz` in DTB until upstream `qcom,cpr3-msm8996-hmss-regulator` lands), **~3.6 GiB usable RAM**, **1 Gbps Ethernet (`atl1c`)**, **14.7 GiB internal eMMC**, and **2× rear USB 3.0 Type-A host ports** (`USB5742`/`USB2742`).

| Cluster Size | Cores | Usable RAM | Typical Power (Published 6–10 W/unit) | Verified Idle/Load Temp Range |
|---|---:|---:|---|---|
| 1 Pod | 4 | ~3.6 GiB | 6–10 W | 43–54 °C |
| 4 Pods | 16 | ~14.4 GiB | 24–40 W | 43–52 °C |
| 5 Pods | 20 | ~18.0 GiB | 30–50 W | 41–54 °C |

> **Thermal note:** Mersive's deployment guidance states never to stack Pods directly on top of one another (ambient 0–50 °C, mounting surface ≤ 30 °C). Provide physical separation and airflow between units.

---

## Native eMMC vs. USB 3.0 Rootfs Tradeoffs

All cluster nodes boot **100% natively into Mainline Linux `6.12.22`** directly from Qualcomm's LK bootloader (no Android runtime, no hypervisor overhead). The only choice is where `/` and data live:

| Storage Layout | Pros | Cons |
|---|---|---|
| **Internal eMMC `system` (`mmcblk0p16`, `3 GiB`)** | Zero external hardware; clean cabling; instant cold boot; leaves `userdata` (`7 GiB`) and factory partitions (`persist`, `modem`, `bt_firmware`) untouched so Android rollback remains easy. | Only ~1.7–1.9 GiB free after Debian 12 Server + Docker CE + OpenMPI. |
| **Internal eMMC `system` + mount `userdata` (`7 GiB`) / `sti` (`4 GiB`)** | Adds up to `11 GiB` of fast internal storage per Pod for `/var/lib/docker` or `/data` with zero external drives and no partition table edits (factory partitions stay untouched). | Overwrites previous Android `userdata` / Mersive `sti` contents. |
| **Rear USB 3.0 rootfs (`LABEL=SP8096_ROOT`)** | 64–256+ GiB per Pod (ideal for the manager/head node running Desktop, Portainer, Home Assistant, build tools, or large models); leaves internal eMMC `system` untouched. | Adds a USB stick/SSD per Pod and draws extra power from PoE+. |

> **Important:** The initramfs searches rear USB 3.0 for `LABEL=SP8096_ROOT` *before* mounting eMMC `system`. Give extra USB data drives a different label (for example `POD_DATA`).

---

## Mandatory Per-Node Provisioning (Avoiding MAC & DHCP Collisions)

### 1. Blank `AR8151` Ethernet EEPROM MAC Collision
On SP8096 boards, the onboard Atheros `AR8151` (`atl1c`, `enP2p1s0`) does not carry a permanent MAC in its EEPROM. Under mainline Linux 6.12, multiple Pods can boot with the **exact same default/PRNG MAC address** (and if flashed from the same `rootfs.simg`, the **same `/etc/machine-id`**), causing NetworkManager to request the same DHCP lease on every Pod simultaneously.

On every newly flashed worker node (via front USB-C `g_serial` `/dev/ttyGS0` or initial SSH), assign a unique hostname, regenerate `/etc/machine-id` and SSH host keys, expand `/` to the full 3 GiB `system` partition, and pin a unique locally-administered MAC (`02:80:96:00:00:0X`):

```bash
NODE=pod-node-02
MAC=02:80:96:00:00:02

sudo hostnamectl set-hostname "$NODE"
sudo sed -i "s/sp8096-server/$NODE/g" /etc/hosts
sudo rm -f /etc/machine-id /var/lib/dbus/machine-id
sudo systemd-machine-id-setup
sudo rm -f /etc/ssh/ssh_host_*
sudo DEBIAN_FRONTEND=noninteractive dpkg-reconfigure openssh-server
sudo resize2fs /dev/mmcblk0p16

# Persist unique Ethernet MAC across cold reboots
sudo mkdir -p /etc/systemd/network
sudo tee /etc/systemd/network/10-enP2p1s0.link >/dev/null <<EOF
[Match]
OriginalName=eth0

[Link]
MACAddress=$MAC
EOF

CON=$(nmcli -t -f NAME,DEVICE con show --active | awk -F: '$2=="enP2p1s0"{print $1; exit}')
sudo nmcli con mod "$CON" ethernet.cloned-mac-address "$MAC" ipv4.dhcp-client-id mac
sudo nmcli dev disconnect enP2p1s0
sudo ip link set enP2p1s0 down
sudo ip link set enP2p1s0 address "$MAC"
sudo ip link set enP2p1s0 up
sudo nmcli dev connect enP2p1s0
```

> **Warm-reboot note:** Some units may occasionally stall on the first post-flash warm `fastboot reboot` right after `g_serial` enumeration; a brief power cycle (PoE or 12 V barrel) brings them up cleanly.

---

## Docker Swarm Setup

`config/sp8096_mainline_defconfig` enables `OVERLAY_FS`, `VETH`, `VXLAN`, `BRIDGE_NETFILTER`, `IP_VS` (`PROTO_TCP`, `PROTO_UDP`, `NFCT`, `RR`/`WRR`/`SH`), `IP_NF_RAW`/`IP6_NF_RAW`, `NETFILTER_XT_TARGET_REDIRECT`, and cgroups v2, with Debian 12 switched to `iptables-legacy` / `ip6tables-legacy` and official **Docker CE + Compose v2**.

On the manager node (advertise on wired Gigabit Ethernet `enP2p1s0`):

```bash
sudo docker swarm init --advertise-addr <MANAGER_ETH_IP>
sudo docker swarm join-token worker
```

On each worker node:

```bash
sudo docker swarm join --token <WORKER_TOKEN> <MANAGER_ETH_IP>:2377
```

### Verified Swarm Ingress & Portainer CE Stack
- **Swarm `mode=ingress` routing mesh:** With `xt_REDIRECT` and `ip_vs` (`IP_VS_NFCT=y`, `IP_VS_PROTO_TCP=y`, `IP_VS_PROTO_UDP=y`) loaded, default `-p` published ports route cleanly across all 5 Pods over VXLAN + IPVS (verified exact `3/3/3/3/3` round-robin across 15 requests to a single node IP).
- **Portainer CE + Global Swarm Agent:** Verified `portainer/agent:latest` (`5/5` global) + `portainer/portainer-ce:latest` (`1/1` on manager, `:9000`/`:9443`) reachable with `HTTP 200` from both manager and worker IPs through the Swarm ingress mesh.

---

## Unlocking Extra Worker eMMC Storage (`userdata` + `sti`)

Each SP8096's 14.7 GiB internal eMMC has two large unused partitions alongside `system` (`mmcblk0p16`, `3 GiB`): `PARTLABEL=userdata` (`mmcblk0p46`, `7 GiB`) and `PARTLABEL=sti` (`mmcblk0p47`, `4 GiB`). On dedicated Linux cluster workers, formatting and mounting them (`LABEL=POD_DOCKER` → `/var/lib/docker`, `LABEL=POD_DATA` → `/data` in `/etc/fstab` with `nofail`) unlocks **`~10.1 GiB`** of extra free internal storage per worker without editing the partition table or touching factory partitions (`persist`, `modem`, `bt_firmware`).

---

## Distributed LLM Inference (`llama.cpp` `GGML_RPC`)

Cross-compiling `llama.cpp` as static **ARMv8.0-A** binaries (`-DGGML_RPC=ON -DBUILD_SHARED_LIBS=OFF -DGGML_NATIVE=OFF -DCMAKE_C_FLAGS="-O3 -march=armv8-a" -DCMAKE_CXX_FLAGS="-O3 -march=armv8-a"`) allows pooling RAM across all 5 Pods (`~18.2 GiB` combined) using `ggml-rpc-server -H 0.0.0.0 -p 50052 -t 4 -c` (with `XDG_CACHE_HOME=/data/llama-cache`) on workers `#2`–`#5`:

- **`Qwen2.5-0.5B-Instruct` (`Q4_K_M`, `469 MiB`):** Verified coherent English output across all 5 Pods via `--rpc` (`RPC0`–`RPC3`) at **`6.61 tok/s` prompt / `4.47 tok/s` generation** (local 1-Pod baseline: `10.07 / 6.79 tok/s`).
- **`Qwen2.5-7B-Instruct` (`Q4_K_M`, `4.47 GiB` — exceeds any single Pod's `3.6 GiB` RAM):** Verified `29/29` layers (`4,460 MiB`) distributed cleanly across all 5 Pods (`292 / 1,086 / 910 / 910 / 1,262 MiB`, `45–53 °C`, `0.46 tok/s` prompt / `0.35 tok/s` generation, zero OOM). Note: offloading untied `output.weight` to `RPC3` (`-ngl 29`) produced garbled tokens on `7B`; testing `-ngl 28` (keeping `output.weight` on local CPU) is the next debug step.

---

## Combined Parallel Compute (OpenMPI)

With passwordless SSH keys from the manager (`pod-node-01`) to all workers and consistent `/etc/hosts` entries across all nodes:

```bash
# On manager
sudo apt-get install -y openmpi-bin libopenmpi-dev gcc
# On workers
sudo apt-get install -y openmpi-bin
```

Bind OpenMPI explicitly to the wired Gigabit interface (`enP2p1s0`):

```bash
mpirun --mca btl_tcp_if_include enP2p1s0 --mca oob_tcp_if_include enP2p1s0 \
       --hostfile hosts5 -np 20 ./mpi_bench 50000000
```

### Verified Live Scaling Benchmarks (Deterministic Prime Count)

| Workload | Configuration | Active Ranks | Wall Time | Speedup |
|---|---|---:|---:|---:|
| Primes to `25,000,000` (`1,565,927`) | 1 Pod | 4 | `4.549 s` | `1.00×` |
| Primes to `25,000,000` (`1,565,927`) | 2 Pods | 8 | `2.235 s` | `2.04×` |
| Primes to `25,000,000` (`1,565,927`) | 4 Pods | 16 | `1.132 s` | `4.02×` |
| Primes to `50,000,000` (`3,001,134`) | 1 Pod | 4 | `12.064 s` | `1.00×` |
| Primes to `50,000,000` (`3,001,134`) | 5 Pods *(manager also running XFCE + OpenPod)* | 20 | `3.125 s` | `3.86×` |
