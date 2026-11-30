# BLE and firmware investigation

## Windows BLE discovery

Windows PowerShell 5.1 used an Intel Wireless Bluetooth adapter, the Microsoft Bluetooth LE Enumerator and Windows WinRT. The native scanner captured connectable undirected advertisements with flags `0x05` and a complete local name in the `NRF_EPD_<suffix>` format. Windows reported a random BLE address. The name suffix matched the low two bytes of that address. The separate scan response contained `62750001-d828-918d-fb46-b6c11c675aec` as a complete 128-bit service UUID. Observed RSSI ranged from −78 to −71 dBm.

A first complete scan counted 319 reports across 17 addresses and one matching device. Some subsequent WinRT attempts returned a null device in a restricted execution context. An attempt in an authorized Windows context opened a device object and returned `Unreachable` during GATT discovery. Starting discovery promptly after a connectable advertisement succeeded. This timing is an observation from the successful run.

## Live GATT map

Bluetooth-standard short UUIDs below expand with the Bluetooth base UUID. Handles describe the unit tested.

| Service | Characteristic UUID | Handle | Properties |
|---|---|---|---|
| Generic Access `1800` | Device Name `2A00` | `0x0002` | Read, Write |
| Generic Access `1800` | Appearance `2A01` | `0x0004` | Read |
| Generic Access `1800` | Peripheral Preferred Connection Parameters `2A04` | `0x0006` | Read |
| Generic Access `1800` | Central Address Resolution `2AA6` | `0x0008` | Read |
| Generic Attribute `1801` | No characteristics returned by Windows | | |
| EPD `62750001-d828-918d-fb46-b6c11c675aec` | Command `62750002-d828-918d-fb46-b6c11c675aec` | `0x000C` | Write Without Response, Write, Notify |
| EPD `62750001-d828-918d-fb46-b6c11c675aec` | App Version `62750003-d828-918d-fb46-b6c11c675aec` | `0x000F` | Read |
| Nordic Secure DFU `FE59` | Buttonless DFU `8ec90003-f315-4f60-9fb8-838830daea50` | `0x0012` | Write, Indicate |

An uncached read of App Version returned one byte, `0x19`. The naming format, EPD service and properties, and version byte match upstream v1.9. The buttonless DFU service is also consistent with its S112 code path. The exact binary, SoftDevice revision, and compiler remain unverified. [v1.9 application](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/main.c) · [v1.9 EPD service](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/EPD/EPD_service.c) · [v1.9 version constant](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/EPD/EPD_service.h)

## Panel configuration

The device returned `14 13 06 05 04 03 02 02 FF 12 07 01 00` as a 13-byte configuration notification. This matches the upstream structure and confirms the saved **SSD1619, 400 × 300, black/white/red** profile, model ID `0x02`. The physical panel part number remains unknown. [v1.9 configuration layout](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/EPD/EPD_config.h) · [v1.9 model table](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/html/index.html)

| Field | Reported value |
|---|---|
| MOSI, SCLK, CS, DC | P0.20, P0.19, P0.06, P0.05 |
| RESET, BUSY, BS | P0.04, P0.03, P0.02 |
| Wakeup, LED, panel enable | `0xFF` (unset), P0.18, P0.07 |
| Saved display mode | `0x01`, calendar |
| Week start | `0x00`, Sunday |

The initial discovery phase used App Version reads alone. A later authorized descriptor subscription obtained the configuration without an EPD application write. Separately authorized time-sync and image writes verified custom image rendering and return to the original calendar view. See the [verified BLE workflow](ble-image-workflow.md) for packet format, results, and recovery.

## Preservation and reuse

A user-local OpenOCD build on a Radxa ZERO 3W was verified to list `linuxgpiod` with SWD support. Both candidate Radxa GPIO lines were available as inputs. The calendar stayed electrically disconnected from the Radxa. Its VCC pad and mainboard power input both measured 3.987 V. The two candidate SWD pads measured 3.981 V on the left and 0 V on the right, consistent with SWDIO's pull-up and SWDCLK's pull-down. Those assignments are provisional. The high signal exceeds the Radxa's 3.63 V GPIO maximum. Verify actual MCU VDD and logic levels before connecting a probe. [Nordic SWD specification](https://docs.nordicsemi.com/r/bundle/ps_nrf52811/page/dif.html) · [Radxa GPIO limits](https://docs.radxa.com/en/zero/zero3/hardware-design/hardware-interface)

No pairing, OTA, erase, or flashing was performed. Internal flash, UICR, FICR, and the external SPI flash remain unread. A verified internal dump can be inspected offline as Arm Cortex-M Thumb code and compared with v1.9. Upstream uses C and stores the panel configuration in Nordic Flash Data Storage, file ID `0x0000`, record key `0x0001`. [Configuration storage](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/EPD/EPD_config.c) · [SWD backup walkthrough](firmware-backup-walkthrough.md)
