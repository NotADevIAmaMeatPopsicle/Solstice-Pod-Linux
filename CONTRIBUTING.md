# Contributing & Safety Contract

Contributions to **Solstice-Pod-Linux** are welcome. Before opening a pull request or testing changes on a Mersive Solstice Pod Gen3 (`SP8096`), follow these rules:

1. **Developer Certificate of Origin (DCO):** Every commit must include a `Signed-off-by:` trailer certifying that you have the right to submit the contribution under this repository's license (`git commit -s`). See [developercertificate.org](https://developercertificate.org/).
2. **RAM-boot first, always:** Never `fastboot flash boot` an untested kernel or DTB. Verify boot and recovery via `fastboot boot` first.
3. **Enforce the bootloader image ceiling:** The uncompressed ARM64 kernel `text_offset + image_size` must remain `< 0x2000000` (32 MiB) for the stock LK bootloader.
4. **Never commit private or proprietary data:** Keep raw partition dumps, firmware blobs (`NON-HLOS.bin`, `adsp.mbn`, `venus.mbn`, QCA6174 blobs), device serial numbers, factory MAC addresses, personal LAN IPs, Wi-Fi credentials, and private keys out of git.
5. **Document real hardware tests:** Only mark a subsystem "Working" after verified live hardware testing (including cold eMMC boot for persistent changes).
6. **Line endings:** Use LF (`\n`) for Linux scripts, patches, DTS/DTSI, C/Python sources, YAML, and Markdown.
