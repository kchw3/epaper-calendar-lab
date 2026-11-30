# E-paper Calendar Lab

Investigating a repurposed nRF52811 e-paper calendar and preserving its working firmware before making changes. The project documents the hardware, records the BLE interface, and provides a Windows PowerShell scanner for advertisement capture and documented version reads.

## Findings

- The mainboard is an AESL/Hema `EL022H2WRL/CAL_VER06` with a Nordic nRF52811-QFAA and a separate USB-C charging board.
- Live BLE GATT discovery returned the EPD service and application version byte `0x19`. The service, characteristic properties, and version byte match EPD-nRF5 v1.9.
- The device reported saved profile `0x02`, which maps to a 4.2-inch-class, 400 × 300 black/white/red SSD1619 profile. The physical panel part number remains unknown.
- A custom image was transferred over BLE and visually verified. A BLE time-sync command restored the original calendar view, also visually verified.
- Full-frame dashboard images are feasible on the installed firmware. Partial refresh has yet to be verified. A firmware backup remains open because the SWD logic voltage is unconfirmed.

## Windows BLE scanner

Use Windows PowerShell 5.1 on a Windows PC with Bluetooth LE, the Windows SDK metadata, and the .NET Framework compiler installed. Scan for local names beginning with `NRF_EPD_`.

```powershell
powershell.exe -NoProfile -MTA -File .\Scan-Calendar.ps1
```

To check your own calendar, replace the example address with the address from your local scan. This discovers advertised and GATT services and reads the documented App Version characteristic.

```powershell
powershell.exe -NoProfile -MTA -File .\Scan-Calendar.ps1 -Address '<BLE_ADDRESS>' -Gatt
```

Scanner output can contain a unique address, a device-specific local name, timestamps, and those same identifiers encoded in raw advertising bytes. Keep raw captures and device backups in `local-private/`. Use redacted summaries when reporting results.

## Project notes

- [Hardware report](eink-device-hardware-and-firmware-report.md)
- [Investigation and GATT map](investigation.md)
- [Verified BLE image and calendar restore workflow](ble-image-workflow.md)
- [Firmware backup and analysis walkthrough](firmware-backup-walkthrough.md)
- [SWD probe options and Radxa Armbian preflight](swd-probe-options.md)
- [Investigation handoff](handoff.md)

[Upstream EPD-nRF5](https://github.com/tsl0922/EPD-nRF5) · [Upstream v1.9](https://github.com/tsl0922/EPD-nRF5/tree/v1.9)
