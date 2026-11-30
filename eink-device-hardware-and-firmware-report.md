# E-paper calendar hardware and firmware report

The hardware findings below come from six photos of the enclosure, board, charger, wiring, and display. The live BLE results are in the [investigation notes](investigation.md).

| Component | Observation |
|---|---|
| Mainboard | AESL/Hema electronic shelf-label board marked `EL022H2WRL/CAL_VER06`. InkTag documents this family and revision under its `nrf52811_aesl` target. |
| SoC | Nordic nRF52811-QFAA, Arm Cortex-M4, 192 KiB internal flash, 24 KiB RAM. |
| Clock and status | 32 MHz and 32.768 kHz crystal arrangement, RGB status LED. |
| External memory | A small eight-pin package near the MCU is consistent with SPI flash. InkTag documents 512 KiB for the board family. The chip identity and contents remain unverified. |
| Display | Approximately 82 × 62 mm visible through the bezel. Black and red appear on a light background. The installed panel part number and controller are unverified. |
| Display wiring | A white AWM 20624 flat-flex extension connects to the display. Its printed code describes the cable construction. Bias components are visible near the display connector. |
| USB-C and battery | The USB-C connector is on a separate single-cell charger/protection board. Red and black wires run to the mainboard. The photos show no USB data path to the nRF52811. |
| Debug pads | Nine exposed pads appear near the MCU and crystal. The board guide is the reference for finding SWDIO, SWCLK, ground, and target reference. Confirm the individual pads before connecting a probe. |

[InkTag board and panel notes](https://github.com/solar2ain/ink-tag-nrf52811/blob/main/docs/hardware.en.md) · [Board SWD reference](https://github.com/solar2ain/ink-tag-nrf52811/blob/main/firmware/ports/nordic/nrf52811/FLASHING.en.md) · [Nordic nRF52811 specifications](https://www.nordicsemi.com/Products/nRF52811)

## Panel and firmware correlation

The visible opening is consistent with a 4.2-inch 400 × 300 panel, for which a reference active area is 84.8 × 63.6 mm. The ruler is horizontal and the bezel masks part of the panel. The photograph does not establish the pixel count or exclude an additional pigment. The stock 2.13-inch Hema display is much smaller. The working screen showed a Chinese lunar calendar, a battery reading, and an `NRF_EPD_<suffix>` name that matched the device's live advertisement. [Reference dimensions](https://files.waveshare.com/upload/6/6a/4.2inch-e-paper-specification.pdf) · [EPD-nRF5 naming and advertising](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/main.c)

A BLE notification confirmed the saved SSD1619 400 × 300 black/white/red profile. A photographed test image also confirmed that the installed firmware renders both color planes in the expected orientation. The physical panel's part number still requires its own flex or rear marking. [Live image test and recovery](ble-image-workflow.md) · [Preservation walkthrough](firmware-backup-walkthrough.md)
