# SWD probe options for the e-paper calendar

A readable nRF52811 can be backed up over SWD with one compatible setup. The Radxa ZERO 3W is a candidate if it is already available. The GPIO route has yet to be tested on this calendar.

| Option | When it fits | Requirements |
|---|---|---|
| Radxa ZERO 3W running Armbian | Check this first if the board is already on hand. OpenOCD can implement SWD by toggling Linux GPIO lines. | OpenOCD built with the `linuxgpiod` adapter, two free GPIO lines and ground. Radxa GPIO runs at 3.3 V. Direct wiring requires compatible target I/O levels in both directions. |
| Nordic nRF52840 DK (order code `NRF52840-DK`, board `PCA10056`) | Useful if the target voltage matches the DK and a development board would also help. Works with the Windows nRF Util workflow. | Use the onboard J-Link via USB connector J2 and connector P19 Debug Out. Nordic specifies 3.0 V for the USB-powered DK's debug interface and matching external target voltage. Match the P19 pinout to the DK revision. A 2×5, 1.27 mm breakout and leads or spring probes are needed for the calendar's bare pads. |
| SEGGER J-Link BASE Compact (order code `8.19.00`) | A dedicated probe for a wider range of target voltages. Works with nRF Util and senses the target logic voltage through VTref. | 1.2–5 V target I/O support and a 20-pin, 2.54 mm SWD breakout or adapter. Connect VTref to the target reference and leave the probe's target supply output disconnected. |

[Radxa GPIO specification](https://docs.radxa.com/en/zero/zero3/hardware-design/hardware-interface) · [OpenOCD adapter drivers](https://openocd.org/doc/html/Debug-Adapter-Configuration.html) · [Nordic DK Debug Out](https://docs.nordicsemi.com/r/bundle/ug_nrf52840_dk/page/ug/dk/hw_debug_out_segger53.html) · [Nordic DK voltage guidance](https://devzone.nordicsemi.com/f/nordic-q-a/129400/nrf52840-dk-v3-0-3-debug-out-p19-custom-board-via-tag-connect-tc2030-ctx-nl-voltage-mismatch-3-0-v-vs-3-3-v-and-no-nreset/572247) · [SEGGER BASE Compact specifications](https://kb.segger.com/J-Link_BASE_Compact_V13)

## Armbian preflight over SSH

Keep the calendar disconnected. A regular SSH account is enough for these checks. They report the OS, kernel, GPIO device files and installed tools. OpenOCD lists its compiled drivers and exits without opening a debug session.

~~~bash
cat /etc/os-release
uname -r
ls -l /dev/gpiochip*
command -v gpioinfo
command -v openocd
openocd --version
openocd -c 'adapter list' -c shutdown
~~~

If `gpioinfo` is installed, run it to check the chip labels, line offsets and whether candidate lines are already in use. Map the physical header pins using the Radxa pinout and the running system's chip and offset information. Raspberry Pi BCM pin numbers do not apply to the Radxa. If binaries are missing, a host administrator can install the distro's `openocd` and `gpiod` packages once, then repeat the driver check. If GPIO access is denied, inspect the device ownership and permissions before choosing a narrowly scoped access change. Access to a normal `/dev/gpiochipN` node can expose the entire controller. The initial checks require no sudoers changes. [Linux GPIO device access](https://docs.kernel.org/admin-guide/gpio/gpio-aggregator.html)

## Before connecting the calendar

On the tested Debian 13 Armbian image, the stock OpenOCD package omitted the `linuxgpiod` driver. A user-local upstream OpenOCD build at `dc016527` was built against libgpiod 2 and verified to list SWD support. Header pins 32 and 33 mapped to `gpiochip3` offsets 18 and 19 and were unclaimed inputs. A temporary ACL on that controller enabled unprivileged inspection. The calendar stayed disconnected. [Debian OpenOCD patch](https://sources.debian.org/patches/openocd/0.12.0-3/) · [Upstream OpenOCD source](https://github.com/openocd-org/openocd/tree/dc01652778db960b079c131c091ce9d4c98ce9ef)

1. Identify SWDIO, SWCLK, and GND. Locate and verify the MCU I/O supply before using a point as VTref. The [walkthrough](firmware-backup-walkthrough.md#2-locate-the-swd-pads-measure-vcc-and-wire-the-probe) documents a rechargeable unit whose VCC test pad measured about 3.99 V, the same as its power input.
2. Check that the chosen probe and target can exchange SWD signals at compatible voltages. For the Radxa route, use correctly rated SWD level translation if needed, with bidirectional handling for SWDIO. Keep the calendar powered from its own supply and share ground.
3. Select and verify the nRF52811 before any memory read. If debug access is protected, stop. A recover operation erases the installed flash and UICR.
4. Take two independent internal readbacks, include UICR and retain FICR for reference, and verify the results. The external SPI flash is a separate backup. OpenOCD can dump memory to binary files, so retain the start address and size for each region. The Windows J-Link workflow is in the [backup walkthrough](firmware-backup-walkthrough.md).

[Board SWD pad guide](https://github.com/solar2ain/ink-tag-nrf52811/blob/main/firmware/ports/nordic/nrf52811/FLASHING.en.md) · [OpenOCD memory dump](https://openocd.org/doc/html/General-Commands.html) · [Nordic readback protection](https://docs.nordicsemi.com/r/bundle/ps_nrf52811/page/dif.html)
