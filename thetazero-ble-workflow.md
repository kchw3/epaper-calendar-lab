# Thetazero BLE sender

`epaper_ble.py` sends the same 400 × 300 black/white/red PNG used by the Windows sender. On Linux, Bleak talks to BlueZ over D-Bus. The script uses the host adapter without changing Home Assistant configuration or pairing the calendar.

The encoder has been checked against the Windows output, but a full image transfer from Thetazero is not yet verified. In the first live attempt, BlueZ found the calendar at weak signal levels, then disconnected during GATT service discovery before the script read the version/profile or sent any display commands.

## Set up an isolated environment

Run these commands on Thetazero from a checkout of this repository:

```sh
python3 -m venv .venv
. .venv/bin/activate
python -m pip install -r requirements-thetazero.txt
```

If the base operating system does not include `venv` or `pip`, install the distribution packages that provide them before creating the environment. Do not install Python packages into Home Assistant's environment.

## Prepare and transfer an image

Render the PNG on the Windows PC with `New-CalendarDashboard.ps1`, then copy the PNG to the Thetazero checkout using a secure file transfer. The image must be exactly 400 × 300 pixels and contain only opaque pure white, black, and red pixels.

Validate it on Thetazero without Bluetooth activity:

```sh
python epaper_ble.py validate ./out/calendar-dashboard.png
```

Scan for a nearby calendar without connecting:

```sh
python epaper_ble.py scan --scan-seconds 30
```

Inspect its GATT services and read the documented application version:

```sh
python epaper_ble.py inspect
```

## Send and restore

The sender verifies application version `0x19` and profile `0x02`, sends the black and red planes using write-with-response GATT operations, and requests a full refresh. It leaves the dashboard visible for 30 seconds, then sends the calendar time-sync command and waits for the redraw:

```sh
python epaper_ble.py send ./out/calendar-dashboard.png
```

Choose a different display interval with `--view-seconds`. Set it to `0` to leave the dashboard on screen. Restore calendar mode separately with:

```sh
python epaper_ble.py restore
```

The Linux BlueZ backend reports the minimum ATT MTU through Bleak, so the sender uses a conservative 18-byte image payload per GATT write. This produces many acknowledged writes and can take longer than the Windows sender. The script matches the `NRF_EPD_` name prefix by default and does not print the Bluetooth address. Use `--name` only when multiple matching calendars are nearby.

## Recovery behavior

If image transfer fails after profile initialization while the BLE connection remains open, the sender attempts the calendar time-sync restore. If the connection drops, reconnect and run `restore`. No firmware, bootloader, or Nordic DFU characteristic is written by this workflow.
