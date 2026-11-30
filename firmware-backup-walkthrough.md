# Firmware backup and offline analysis

This walkthrough applies to the AESL/Hema EL022H2 board marked `EL022H2WRL/CAL_VER06` with an nRF52811-QFAA. Preserve the installed firmware and settings before attempting an update. [Hardware report](eink-device-hardware-and-firmware-report.md)

## 1. Confirm the debug probe

Use a supported SEGGER J-Link or a Nordic nRF52840 DK with onboard J-Link and Debug Out. Plug the probe alone into the Windows PC with a USB data cable. Verify that Windows sees it and identify the exact target connector and pinout for the probe model. Install the compatible J-Link software and Nordic nRF Util device command if needed. Gather four short leads, a breakout or fixture for the probe, and a multimeter. [Nordic DK Debug Out](https://docs.nordicsemi.com/r/bundle/ug_nrf52840_dk/page/ug/dk/hw_debug_out_segger53.html)

## 2. Locate the SWD pads, measure VCC, and wire the probe

### Locate VCC and GND

Orient the board component-side up with the **white display ribbon connector on the right**. Find the silver **32.000** crystal and the cluster of nine small gold pads just below it. **VCC is the isolated square at the upper right of the cluster. GND is directly below it, at the right end of the four-pad bottom row.** [Labeled board photo](https://github.com/solar2ain/ink-tag-nrf52811/blob/main/docs/images/el022h2-swd.jpg)

~~~text
            32.000 crystal

    [ ] [ ]       [VCC]       White display
      [ ] [ ]                 ribbon connector →
    [ ] [ ] [ ]   [GND]
~~~

### Measure before wiring

1. Keep the probe or Radxa disconnected from the calendar. Power the calendar from its normal battery supply.
2. Set the multimeter to **DC volts**. Touch the **black probe to GND** and the **red probe to VCC**. Keep the tips clear of adjacent pads.
3. Record the reading and compare it with the voltage across the calendar's power input. On the tested rechargeable unit, the pad labeled VCC and the mainboard's charger-output feed both measured about **3.99 V**. That suggests the pad may carry battery voltage. The MCU's VDD remained unverified. A verified logic rail is required before using VTref or connecting SWD signals. Nordic specifies **1.7–3.6 V** for normal nRF52811 VDD operation. [Nordic recommended operating conditions](https://docs.nordicsemi.com/r/bundle/ps_nrf52811/page/recommended_op_conditions.html) · [SWD probe voltage requirements](swd-probe-options.md)

### Verify SWDIO and SWCLK, then wire

Remove charger and battery power before checking continuity or attaching leads. On the rechargeable unit, the battery is soldered to the charger's `B+` and `B−` and the mainboard is fed by `OUT+` and `OUT−`. Unplugging USB-C leaves the mainboard powered through the battery. Isolate the mainboard from the charger output and confirm approximately 0 V across the mainboard power pads before switching the meter to continuity. Confirm orientation and continuity where accessible. Nordic QFN48 pin 25 is SWDCLK and pin 26 is SWDIO. These numbers refer to the chip package. [Nordic chip pin assignments](https://docs.nordicsemi.com/r/bundle/ps_nrf52811/page/pin.html)

| Verified board signal | Probe connection |
|---|---|
| GND | GND |
| DIO | SWDIO |
| CLK | SWCLK |
| Verified MCU I/O supply rail | VTref |

Keep the leads stable and clear of neighboring pads. Restore normal battery power after wiring. VTref is the dedicated probe's voltage sense input. Keep external 5 V and the probe's target-power output disconnected from the calendar. For direct Radxa GPIO wiring, leave VCC unconnected and share GND between the boards. [Board wiring guide](https://github.com/solar2ain/ink-tag-nrf52811/blob/main/firmware/ports/nordic/nrf52811/FLASHING.en.md) · [SEGGER VTref](https://kb.segger.com/VTref)

## 3. Check readback protection

In normal Windows PowerShell, list probes and substitute the matching probe serial below. Verify the target and confirm that readback is enabled before proceeding. If the tool detects the wrong target, cannot connect, or reports APPROTECT, stop and record the result. Recovery on this chip erases internal flash and UICR. [Nordic readback check](https://docs.nordicsemi.com/r/bundle/nrfutil/page/nrfutil-device/nrfutil-device-protection-get.html) · [nRF52811 access protection](https://docs.nordicsemi.com/r/bundle/ps_nrf52811/page/dif.html)

~~~powershell
nrfutil device list
$probeSerial = 'REPLACE_WITH_PROBE_SERIAL'
nrfutil device protection-get --serial-number $probeSerial
nrfutil device device-info --serial-number $probeSerial
~~~

## 4. Read, verify, and store the backup

Run these commands from an ignored private working directory. Run the second command only after the first exits successfully and produces a valid dump.

~~~powershell
nrfutil device dump-to-file --code --uicr --ficr --serial-number $probeSerial installed-read1.hex
nrfutil device dump-to-file --code --uicr --ficr --serial-number $probeSerial installed-read2.hex
Get-FileHash -Algorithm SHA256 -Path .\installed-read1.hex, .\installed-read2.hex
~~~

Verify Intel HEX record checksums and populated internal flash ranges. Confirm both reads contain the expected regions and compare hashes and decoded bytes. Archive internal flash and UICR for preservation and keep FICR for reference. Capture external SPI flash separately for a complete backup, after identifying the chip, checking its voltage, and confirming bus isolation. After the reads finish, remove power before detaching the leads. [nRF Util dump examples](https://docs.nordicsemi.com/r/bundle/nrfutil/page/nrfutil-device/nrfutil-device-dump-to-file.html/examples?contentId=XtTuoUpZML1b8Lc35c~nGQ) · [Board backup scope](https://github.com/solar2ain/ink-tag-nrf52811/blob/main/firmware/ports/nordic/nrf52811/FLASHING.en.md)

## 5. Analyze a copy

Import a copy into Ghidra as little-endian Arm Cortex-M Thumb code and preserve the original addresses. Map the application, SoftDevice and any bootloader. Compare with the tagged EPD-nRF5 v1.9 C source. If the deployed build uses the upstream Flash Data Storage layout, inspect the active record for saved GPIO settings and panel model. That configuration can guide reuse through the existing BLE interface. Keep the verified originals private. [Application source](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/main.c) · [Configuration storage](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/EPD/EPD_config.c)
