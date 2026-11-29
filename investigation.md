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

A photographed bezel opening of about 82 × 62 mm, visible red and black pigment, and the upstream nRF52811 fallback prioritize **SSD1619, 400 × 300, black/white/red**, model ID `0x02`. Upstream loads this fallback only when the saved configuration is empty. v1.9 also lists 400 × 300 UC8176 and JD79668 options. A physical panel marking or the installed configuration would resolve the model uncertainty. [v1.9 fallback](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/EPD/EPD_service.c) · [v1.9 model table](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/html/index.html)

v1.9 reports its config in a notification when a client writes the subscription descriptor. Its web interface also sends a panel initialization command during connect. This investigation used discovery and the App Version read. It did not subscribe, write commands, pair, enter DFU, or flash the device. [v1.9 notification handler](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/EPD/EPD_service.c) · [v1.9 web client](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/html/js/main.js)

## Preservation and reuse

No compatible SWD probe was detected during the investigation. The installed flash, UICR, FICR, and external SPI flash remain unread. A verified internal dump can be inspected offline as Arm Cortex-M Thumb code and compared with v1.9. Upstream uses C and stores the panel configuration in Nordic Flash Data Storage, file ID `0x0000`, record key `0x0001`, with the model ID at byte offset 7. This gives the dump a second use beyond backup. [Configuration storage](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/EPD/EPD_config.c) · [Configuration layout](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/EPD/EPD_config.h)

The existing BLE image interface is the first reuse route to evaluate. Confirm the installed panel profile before sending a test image. See the [backup walkthrough](firmware-backup-walkthrough.md) for the SWD workflow.
