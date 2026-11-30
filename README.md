# E-paper Calendar Lab

Investigating a repurposed nRF52811 e-paper calendar and preserving its working firmware before making changes. The project documents the hardware, records the BLE interface, and provides a Windows PowerShell scanner for advertisement capture and documented version reads.

## Findings

- The mainboard is an AESL/Hema `EL022H2WRL/CAL_VER06` with a Nordic nRF52811-QFAA and a separate USB-C charging board.
- Live BLE GATT discovery returned the EPD service and application version byte `0x19`. The service, characteristic properties, and version byte match EPD-nRF5 v1.9.
- The device reported saved profile `0x02`, which maps to a 4.2-inch-class, 400 × 300 black/white/red SSD1619 profile. The physical panel part number remains unknown.
- A custom image was transferred over BLE and visually verified. A BLE time-sync command restored the original calendar view, also visually verified.
- Full-frame dashboard images are feasible on the installed firmware. An experimental limited scan visibly refreshed the full horizontal band containing a 56-row widget; a repeat left nearby red text clear. This is not a rectangular partial refresh, and repeated updates and ghosting remain unverified. A firmware backup remains open because the SWD logic voltage is unconfirmed.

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

## Render and display a dashboard

Generate a 400 × 300 PNG with the local date and a configurable title and status. The lower-right **104 × 56** area stays white for a future minute widget. The renderer runs entirely on the PC.

```powershell
powershell.exe -NoProfile -File .\New-CalendarDashboard.ps1 -Title 'Desk dashboard' -Status 'Ready'
powershell.exe -NoProfile -MTA -File .\Scan-Calendar.ps1 -ImagePath .\out\calendar-dashboard.png -ValidateImage
```

The default image is `out/calendar-dashboard.png`. A custom image can use the same sender if it is 400 × 300 and uses only opaque white, black and red. Validation packs both color planes without opening Bluetooth.

When ready to show the image, use the address from a recent local scan. The sender verifies App Version `0x19` and saved SSD1619 profile `0x02`, using one BLE notification subscription to read the profile. It sends the image and requests one full refresh, leaving the device in picture mode. The restore command sets the clock from Windows and returns the display to calendar mode. Clock offsets must be whole hours for the tested time-sync format.

```powershell
powershell.exe -NoProfile -MTA -File .\Scan-Calendar.ps1 -Address '<BLE_ADDRESS>' -ImagePath .\out\calendar-dashboard.png
powershell.exe -NoProfile -MTA -File .\Scan-Calendar.ps1 -Address '<BLE_ADDRESS>' -RestoreCalendar
```

These commands transfer one image at a time. The reserved area is a layout convention. Fast partial refresh is outside the verified workflow.

## Thetazero BLE sender

`epaper_ble.py` is a Python/Bleak sender for Linux systems that use BlueZ. It selects a nearby calendar by its `NRF_EPD_` advertisement name, checks the EPD application version and saved panel profile, and sends the two image planes with acknowledged GATT writes. It does not pair. The default send shows the dashboard for 30 seconds and then requests the calendar time-sync restore.

See [Thetazero BLE sender setup](thetazero-ble-workflow.md) for virtual-environment setup and transfer commands. The conservative BlueZ chunk size can make a full image slower than the Windows sender.

## Project notes

- [Hardware report](eink-device-hardware-and-firmware-report.md)
- [Investigation and GATT map](investigation.md)
- [Verified BLE image and calendar restore workflow](ble-image-workflow.md)
- [Firmware backup and analysis walkthrough](firmware-backup-walkthrough.md)
- [SWD probe options and Radxa Armbian preflight](swd-probe-options.md)
- [Investigation handoff](handoff.md)

[Upstream EPD-nRF5](https://github.com/tsl0922/EPD-nRF5) · [Upstream v1.9](https://github.com/tsl0922/EPD-nRF5/tree/v1.9)
