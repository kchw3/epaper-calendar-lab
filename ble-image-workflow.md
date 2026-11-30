# Display an image and restore the calendar over BLE

The installed EPD-nRF5-compatible firmware successfully rendered a custom black/white/red bitmap, then restored its original calendar view. This workflow uses the existing firmware and the confirmed saved profile. It does not perform a firmware backup or install other firmware.

## Verify the target and saved profile

Use the EPD service and App Version characteristic described in the [GATT map](investigation.md#live-gatt-map). App Version returned `0x19`. An explicit notification subscription on the EPD command characteristic returned a 13-byte configuration record. Validate the returned profile before sending an image. The tested unit reported model `0x02`, the **400 × 300 SSD1619 black/white/red** profile in EPD-nRF5 v1.9. [Configuration layout](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/EPD/EPD_config.h) · [Model-to-driver table](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/html/index.html)

The subscription writes the client characteristic configuration descriptor. The one-shot Windows capture used that descriptor alone and disconnected after the first notification. The upstream web client also sends an application initialization command during connection. [Firmware notification handler](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/EPD/EPD_service.c) · [Web client](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/html/js/main.js)

## Full-frame workflow verified on this unit

Write to the EPD Command characteristic `62750002-d828-918d-fb46-b6c11c675aec`. The tested Windows client used Write With Response for every packet.

| Step | Command bytes or data |
|---|---|
| Initialize the saved profile | `01` alone. Omitting a model argument uses the already configured profile. |
| Transfer the black plane | Command `30`, flag `0F` for the first packet and `FF` for continuations, followed by packed bytes. |
| Transfer the red plane | Command `30`, flag `00` for the first packet and `F0` for continuations, followed by packed bytes. |
| Refresh once | `05` only after both planes have arrived. This command can persist picture mode. |
| Restore calendar mode | Send `20`, a four-byte big-endian Unix timestamp in seconds, and a signed one-byte UTC offset in hours. The tested payload omitted the optional mode byte, which selects calendar mode in upstream v1.9. The command schedules a full calendar redraw using the saved profile. |

Each plane has 300 rows of 50 bytes, for **15,000 bytes per plane**. The highest bit represents the leftmost pixel in each byte. In the upstream SSD1619-compatible client format, a cleared bit selects the corresponding pigment and a set bit leaves that plane white at that pixel. The test used disjoint black and red pixels on a white background. At ATT MTU 247, each write carried up to 242 image bytes plus the two command bytes, so each plane took 62 writes. Derive the packet size from the negotiated link and the target's capability. [v1.9 command handling](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/EPD/EPD_service.c) · [v1.9 client framing](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/html/js/main.js) · [Upstream color packing](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/html/js/dithering.js)

## Results and recovery

- The first transfer used 120 image bytes per packet. The link dropped during the red plane, before refresh. The retry restarted both planes and used 242 bytes per packet. Both planes completed and one image refresh was acknowledged.
- The owner saw a black square, a red square, and an upright L. A photographed repeat with a ruler showed a visible opening of roughly 83 × 62 mm and about 29 mm across for each 140-pixel square. The L was intentionally inset at x=24, y=20. The test verifies color, orientation, and approximate scale. Exact edge coverage, physical panel part number, and refresh time remain unmeasured.
- The client restored calendar mode using the time-sync command. On the photographed repeat, the idle BLE link closed before the scheduled restore, so a separate connection sent the time sync successfully. The owner verified that the current calendar returned.
- An earlier failed discovery attempt coincided with the display showing `SYNC TIME!`. The capture stopped before any subscription or application write, and the cause of the prompt remains unknown. A separate time sync restored the current date. [Upstream startup clock](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/main.c) · [Upstream sync prompt](https://github.com/tsl0922/EPD-nRF5/blob/v1.9/GUI/GUI.c)

A dashboard can be rendered on a host, quantized to white, black, and red, and transferred through this workflow. The verified workflow uses full refresh. A faster regional update has yet to be verified. Raw captures and the original test photograph are kept privately.

## Dashboard implementation

The [Windows dashboard renderer and sender](README.md#render-and-display-a-dashboard) implement the full-frame workflow. By default the renderer shows the local date and a configurable status. It reserves x=272–375 and y=224–279, inclusive, as a blank future widget. Its x coordinate and width are byte-aligned for subsequent research on regional RAM writes. Rendering or validating the image runs offline. Transmission and calendar restoration are separate explicit operations.
