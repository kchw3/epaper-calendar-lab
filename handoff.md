# Investigation handoff

Preserve the working nRF52811 e-paper calendar while documenting its BLE protocol and display hardware. The board is marked `EL022H2WRL/CAL_VER06`. Successful live discovery and the App Version byte `0x19` are documented in the [investigation notes](investigation.md).

1. Reproduce discovery with [the Windows PowerShell scanner](Scan-Calendar.ps1) as needed. Select the target by its locally observed address or exact name before GATT discovery. Read documented values and keep identifying captures local.
2. The saved 400 × 300 SSD1619 profile and a black/white/red full-frame test are confirmed. Render the dashboard on the host, convert it into the two color planes, and use the [verified BLE workflow](ble-image-workflow.md). The same workflow has a verified return to the original calendar view.
3. Confirm the calendar's actual MCU I/O rail and SWD pad wiring before attempting a backup. The Radxa's OpenOCD driver is ready, and the measured pad voltages rule out direct wiring at the observed power level. Follow the [readback walkthrough](firmware-backup-walkthrough.md) once electrical compatibility is established.
4. Compare a verified dump with the upstream v1.9 application, Nordic S112, and the saved panel record before considering replacement firmware. Track external SPI flash as a separate backup. If readback is protected, preserve the installed firmware and record the result.

[Hardware report](eink-device-hardware-and-firmware-report.md) · [EPD-nRF5 v1.9](https://github.com/tsl0922/EPD-nRF5/tree/v1.9)
