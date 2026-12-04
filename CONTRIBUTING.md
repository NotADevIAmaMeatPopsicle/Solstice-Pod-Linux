# Contributing

Contributions to **Solstice-Pod-Linux** are welcome. Please keep the following guidelines in mind when opening a pull request:

1. **Developer Certificate of Origin (DCO):** Every commit must include a `Signed-off-by:` trailer certifying that you have the right to submit the contribution under this repository's license (`git commit -s`). See [developercertificate.org](https://developercertificate.org/).
2. **Kernel testing & layout checks:** Test custom kernels and DTBs with `fastboot boot` (RAM boot) before flashing eMMC, and keep the uncompressed ARM64 kernel `text_offset + image_size` below the stock LK bootloader's `0x2000000` (32 MiB) limit.
3. **No proprietary blobs or private data:** Do not commit raw partition dumps, firmware blobs (`NON-HLOS.bin`, `adsp.mbn`, `venus.mbn`, QCA6174 blobs), device serial numbers, factory MAC addresses, personal LAN IPs, Wi-Fi credentials, or private keys.
4. **Hardware verification:** Only mark a subsystem "Working" after verifying it on physical `SP8096` hardware (including cold eMMC boot for persistent changes).
5. **Line endings:** Use LF (`\n`) for Linux scripts, patches, DTS/DTSI, C/Python sources, YAML, and Markdown.
