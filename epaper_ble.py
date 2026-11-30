#!/usr/bin/env python3
"""Send 400x300 BWR images to an EPD-nRF5 calendar over BLE/BlueZ."""

from __future__ import annotations

import argparse
import asyncio
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from bleak import BleakClient, BleakScanner
from PIL import Image

EPD_SERVICE = "62750001-d828-918d-fb46-b6c11c675aec"
EPD_COMMAND = "62750002-d828-918d-fb46-b6c11c675aec"
APP_VERSION = "62750003-d828-918d-fb46-b6c11c675aec"
WIDTH = 400
HEIGHT = 300
ROW_BYTES = WIDTH // 8
PLANE_BYTES = ROW_BYTES * HEIGHT
DEVICE_PREFIX = "NRF_EPD_"


def encode_image(path: Path) -> tuple[bytes, bytes, dict[str, int]]:
    """Validate a strict white/black/red PNG and pack the two 1-bit planes."""
    with Image.open(path) as source:
        if source.size != (WIDTH, HEIGHT):
            raise ValueError(f"Image must be exactly {WIDTH} x {HEIGHT} pixels.")
        image = source.convert("RGBA")

    black = bytearray(PLANE_BYTES)
    red = bytearray(PLANE_BYTES)
    counts = {"white": 0, "black": 0, "red": 0}

    for y in range(HEIGHT):
        for x in range(WIDTH):
            r, g, b, alpha = image.getpixel((x, y))
            if alpha != 255:
                raise ValueError(f"Pixel at {x},{y} is not opaque.")
            if (r, g, b) == (255, 255, 255):
                counts["white"] += 1
            elif (r, g, b) == (0, 0, 0):
                counts["black"] += 1
            elif (r, g, b) == (255, 0, 0):
                counts["red"] += 1
            else:
                raise ValueError(f"Pixel at {x},{y} is not pure white, black, or red.")

            index = y * ROW_BYTES + x // 8
            bit = 0x80 >> (x % 8)
            if (r, g, b) != (0, 0, 0):
                black[index] |= bit
            if (r, g, b) != (255, 0, 0):
                red[index] |= bit

    if len(black) != PLANE_BYTES or len(red) != PLANE_BYTES:
        raise AssertionError("Unexpected packed plane length.")
    return bytes(black), bytes(red), counts


async def discover_calendar(timeout: float, exact_name: str | None = None):
    discovered = await BleakScanner.discover(timeout=timeout, return_adv=True)
    matches = []
    for device, advertisement in discovered.values():
        name = advertisement.local_name or device.name or ""
        if (name == exact_name) if exact_name else name.upper().startswith(DEVICE_PREFIX):
            matches.append((device, advertisement))

    # The same device can appear in more than one advertisement result.
    unique = {device.address: (device, advertisement) for device, advertisement in matches}
    matches = list(unique.values())
    if not matches:
        raise RuntimeError("No matching NRF_EPD calendar was found. Keep it awake and nearby, then retry.")
    if len(matches) != 1:
        raise RuntimeError("More than one matching calendar was found; specify its exact local name with --name.")

    device, advertisement = matches[0]
    print(f"calendar_found=true rssi_dbm={advertisement.rssi}")
    return device


async def get_client(args: argparse.Namespace) -> BleakClient:
    last_error: Exception | None = None
    for attempt in range(1, 4):
        scan_seconds = args.scan_seconds if attempt == 1 else min(args.scan_seconds, 20)
        client: BleakClient | None = None
        try:
            device = await discover_calendar(scan_seconds, args.name)
            client = BleakClient(
                device,
                timeout=args.connect_timeout,
                pair=False,
                services=[EPD_SERVICE],
            )
            print(f"gatt_connect_attempt={attempt}/3")
            await client.connect()
            if not client.is_connected:
                raise RuntimeError("BlueZ did not establish a GATT connection.")
            print("gatt_connected=true pairing=false")
            return client
        except Exception as error:
            last_error = error
            if client is not None and client.is_connected:
                try:
                    await client.disconnect()
                except Exception:
                    pass
            print(f"gatt_connect_retry={attempt}/3 error={error}")
            if attempt < 3:
                await asyncio.sleep(attempt * 2)

    raise RuntimeError(f"Could not connect to the calendar after three attempts: {last_error}")


async def inspect_device(client: BleakClient):
    services = client.services
    service = services.get_service(EPD_SERVICE)
    if service is None:
        raise RuntimeError("The expected EPD GATT service was not discovered.")

    command = service.get_characteristic(EPD_COMMAND)
    version = service.get_characteristic(APP_VERSION)
    if command is None or version is None:
        raise RuntimeError("The expected EPD command or version characteristic is missing.")
    if "write" not in command.properties:
        raise RuntimeError("The EPD command characteristic does not support writes with response.")
    if "read" not in version.properties:
        raise RuntimeError("The App Version characteristic is not readable.")

    print(f"epd_service={service.uuid}")
    print(f"command_properties={','.join(command.properties)}")
    print(f"version_properties={','.join(version.properties)}")
    version_value = bytes(await client.read_gatt_char(version))
    if len(version_value) != 1 or version_value[0] != 0x19:
        raise RuntimeError(f"Expected EPD App Version 0x19, got {version_value.hex() or 'empty'}.")
    print("app_version=0x19")
    return command


async def write_command(client: BleakClient, command: Any, data: bytes, label: str) -> None:
    await client.write_gatt_char(command, data, response=True)
    print(f"write_ack={label}")


async def check_profile(client: BleakClient, command: Any) -> None:
    updates: asyncio.Queue[bytes] = asyncio.Queue()

    def on_notification(_characteristic: Any, data: bytearray) -> None:
        updates.put_nowait(bytes(data))

    if "notify" not in command.properties:
        raise RuntimeError("The EPD command characteristic does not support profile notifications.")
    await client.start_notify(command, on_notification)
    try:
        profile = await asyncio.wait_for(updates.get(), timeout=8)
    finally:
        await client.stop_notify(command)

    if len(profile) != 13 or profile[7] != 0x02:
        raise RuntimeError("Image send requires saved profile 0x02 (400 x 300 SSD1619 BWR).")
    print("saved_profile=0x02")


async def write_plane(
    client: BleakClient,
    command: Any,
    plane: bytes,
    flag: int,
    name: str,
    payload_bytes: int,
) -> None:
    total = (len(plane) + payload_bytes - 1) // payload_bytes
    for packet_number, offset in enumerate(range(0, len(plane), payload_bytes), start=1):
        data = plane[offset : offset + payload_bytes]
        continuation = flag | (0x00 if offset == 0 else 0xF0)
        packet = bytes((0x30, continuation)) + data
        await client.write_gatt_char(command, packet, response=True)
        if packet_number % 200 == 0 or packet_number == total:
            print(f"{name}_plane_progress={packet_number}/{total}")


async def restore_calendar(client: BleakClient, command: Any, wait_seconds: int) -> None:
    now = datetime.now().astimezone()
    offset = now.utcoffset()
    if offset is None or offset.total_seconds() % 3600 != 0:
        raise RuntimeError("The installed calendar protocol requires a whole-hour UTC offset.")
    epoch = int(now.astimezone(timezone.utc).timestamp())
    if not 0 <= epoch <= 0xFFFFFFFF:
        raise RuntimeError("The timestamp is outside the firmware's 32-bit range.")
    offset_hours = int(offset.total_seconds() // 3600)
    packet = bytes((0x20,)) + epoch.to_bytes(4, "big") + bytes((offset_hours & 0xFF,))
    await write_command(client, command, packet, "calendar_time_sync")
    if wait_seconds:
        print(f"calendar_redraw_wait_seconds={wait_seconds}")
        await asyncio.sleep(wait_seconds)


async def scan(args: argparse.Namespace) -> None:
    discovered = await BleakScanner.discover(timeout=args.scan_seconds, return_adv=True)
    matches = []
    for device, advertisement in discovered.values():
        name = advertisement.local_name or device.name or ""
        if (name == args.name) if args.name else name.upper().startswith(DEVICE_PREFIX):
            matches.append((device.address, advertisement))
    unique = {address: advertisement for address, advertisement in matches}
    print(f"devices_seen={len(discovered)} matching_calendars={len(unique)}")
    for advertisement in unique.values():
        print(
            "calendar_advertisement=true "
            f"rssi_dbm={advertisement.rssi} "
            f"services={','.join(advertisement.service_uuids)}"
        )


async def validate(args: argparse.Namespace) -> None:
    validate_image(args.image)


async def inspect(args: argparse.Namespace) -> None:
    client = await get_client(args)
    try:
        await inspect_device(client)
    finally:
        if client.is_connected:
            await client.disconnect()
            print("gatt_disconnected=true")


async def send(args: argparse.Namespace) -> None:
    black, red, counts = encode_image(args.image)
    print(
        f"image_validated={WIDTH}x{HEIGHT} white={counts['white']} "
        f"black={counts['black']} red={counts['red']} bytes_per_plane={PLANE_BYTES}"
    )

    client = await get_client(args)
    initialized = False
    try:
        command = await inspect_device(client)
        await check_profile(client, command)

        # BlueZ reports the minimum MTU through Bleak. Keeping this payload
        # conservative makes every acknowledged write valid at that MTU.
        payload_bytes = min(242, max(1, client.mtu_size - 5))
        print(f"image_chunk_payload_bytes={payload_bytes}")

        await write_command(client, command, b"\x01", "initialize_saved_profile")
        initialized = True
        await write_plane(client, command, black, 0x0F, "black", payload_bytes)
        await write_plane(client, command, red, 0x00, "red", payload_bytes)
        await write_command(client, command, b"\x05", "full_display_refresh")

        if args.view_seconds:
            print(f"dashboard_view_seconds={args.view_seconds}")
            await asyncio.sleep(args.view_seconds)
            await restore_calendar(client, command, args.calendar_wait)
        else:
            print("dashboard_left_on_screen=true")
    except Exception:
        if initialized and client.is_connected:
            try:
                print("attempting_calendar_recovery=true")
                await restore_calendar(client, command, args.calendar_wait)
            except Exception as recovery_error:
                print(f"calendar_recovery_error={recovery_error}")
        raise
    finally:
        if client.is_connected:
            await client.disconnect()
            print("gatt_disconnected=true")


async def restore(args: argparse.Namespace) -> None:
    client = await get_client(args)
    try:
        command = await inspect_device(client)
        await restore_calendar(client, command, args.calendar_wait)
    finally:
        if client.is_connected:
            await client.disconnect()
            print("gatt_disconnected=true")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    subparsers = parser.add_subparsers(dest="operation", required=True)

    scan_parser = subparsers.add_parser("scan", help="scan without connecting")
    scan_parser.add_argument("--scan-seconds", type=float, default=30)
    scan_parser.add_argument("--name", help="exact local name, if multiple calendars are nearby")
    scan_parser.set_defaults(handler=scan)

    validate_parser = subparsers.add_parser("validate", help="validate and encode an image without Bluetooth")
    validate_parser.add_argument("image", type=Path)
    validate_parser.set_defaults(handler=validate)

    for operation in ("inspect", "restore"):
        child = subparsers.add_parser(operation, help=f"connect and {operation} the calendar")
        child.add_argument("--scan-seconds", type=float, default=30)
        child.add_argument("--connect-timeout", type=float, default=20)
        child.add_argument("--name", help="exact local name, if multiple calendars are nearby")
        child.add_argument("--calendar-wait", type=int, default=30)
        child.set_defaults(handler=inspect if operation == "inspect" else restore)

    send_parser = subparsers.add_parser("send", help="send an image, then restore the calendar")
    send_parser.add_argument("image", type=Path)
    send_parser.add_argument("--scan-seconds", type=float, default=30)
    send_parser.add_argument("--connect-timeout", type=float, default=20)
    send_parser.add_argument("--name", help="exact local name, if multiple calendars are nearby")
    send_parser.add_argument("--view-seconds", type=int, default=30, help="seconds to show the dashboard; 0 leaves it displayed")
    send_parser.add_argument("--calendar-wait", type=int, default=30)
    send_parser.set_defaults(handler=send)
    return parser


def validate_image(path: Path) -> None:
    black, red, counts = encode_image(path)
    print(
        f"image_validated={WIDTH}x{HEIGHT} white={counts['white']} "
        f"black={counts['black']} red={counts['red']} "
        f"bytes_per_plane={len(black)} red_plane_bytes={len(red)}"
    )


def main() -> None:
    args = build_parser().parse_args()
    try:
        asyncio.run(args.handler(args))
    except KeyboardInterrupt:
        raise SystemExit("Interrupted by user.")
    except Exception as error:
        raise SystemExit(f"error: {error}") from error


if __name__ == "__main__":
    main()
