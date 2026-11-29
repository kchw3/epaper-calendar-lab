# Investigation handoff

Preserve the working nRF52811 e-paper calendar while documenting its BLE protocol and display hardware. The board is marked `EL022H2WRL/CAL_VER06`. Successful live discovery and the App Version byte `0x19` are documented in the [investigation notes](investigation.md).

1. Reproduce discovery with [the Windows PowerShell scanner](Scan-Calendar.ps1) as needed. Select the target by its locally observed address or exact name before GATT discovery. Read documented values and keep identifying captures local.
2. Confirm the panel from its own flex or rear label, or identify the active profile from saved configuration. The 4.2-inch 400 × 300 SSD1619 profile is a candidate. The earlier scan performed no panel initialization or configuration writes.
3. When a supported probe is available, follow the [readback walkthrough](firmware-backup-walkthrough.md). Confirm readback status before taking two internal dumps. Track external SPI flash as a separate backup. If readback is protected, preserve the working installation and record the result.
4. Compare a verified dump with the upstream v1.9 application, Nordic S112, and the saved panel record. Evaluate the existing image-transfer interface with the confirmed panel profile before deciding whether new firmware is needed.

[Hardware report](eink-device-hardware-and-firmware-report.md) · [EPD-nRF5 v1.9](https://github.com/tsl0922/EPD-nRF5/tree/v1.9)
