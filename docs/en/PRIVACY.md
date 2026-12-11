# Privacy

## Summary

OpenDeskScan runs on your Mac and your local network. There are no accounts, no cloud, no analytics, and no telemetry.

- No data is sent to OpenDeskScan servers.
- No data is sold or shared with third parties.
- Documents are processed on the Mac.
- The app only talks to the printer and to CUPS on the Mac.

## What is stored on the Mac

| Data | Where | Why |
|---|---|---|
| Final scans | `~/Pictures/OpenDeskScan` | Your documents |
| Profiles | `~/Library/Application Support/OpenDeskScan/profiles.json` | Scan settings |
| Drafts | `~/Library/Application Support/OpenDeskScan/Drafts` | Recover unsaved documents |
| Settings | macOS preferences | Printer IP, scanner connection, paper size |

Wi-Fi passwords are not stored in the app.

## Wi-Fi password

The Wi-Fi password is entered in **Set up Wi-Fi printer**.

- It is sent to the printer over the USB cable.
- It is not stored in the app.
- It is not written to logs.
- The printer stores it to join the network.

## Network

- The app talks to the printer on the local network for scanning and printing.
- Wi-Fi scanning uses HPLIP and SNMP.
- Printing uses `socket://IP:9100` and CUPS.
- There are no connections to external services.
- **Scan and split** detects areas locally on the Mac with Vision; the image is not sent to any service.

## Scans and drafts

Scans and drafts are stored unencrypted in the folders above. The app creates its folders with private permissions (`700`) and new files with user-only permissions (`600`).

To protect documents at rest, use **FileVault** and lock the Mac when not in use.

## Printer sharing

The queue is created **without network sharing** by default. If you share it manually from CUPS, other devices on the network may be able to print to it.

## Reporting a problem

When opening an issue, do not include:

- Real IP addresses.
- MAC addresses.
- Serial numbers.
- Wi-Fi network names.
- Scanned documents.

Use examples such as `192.168.1.100`, `AA:BB:CC:DD:EE:FF`, or `MyWiFiNetwork`.

## Changes to this policy

If a future feature uses the network differently, it will be documented here and in the release notes.
