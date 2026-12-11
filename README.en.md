# OpenDeskScan

[![Release](https://img.shields.io/github/v/release/merchedev/OpenDeskScan?label=release)](https://github.com/merchedev/OpenDeskScan/releases/latest)
[![macOS](https://img.shields.io/badge/macOS-13%2B-blue)](https://github.com/merchedev/OpenDeskScan)
[![Universal](https://img.shields.io/badge/arch-x86__64%20%7C%20arm64-lightgrey)](https://github.com/merchedev/OpenDeskScan)
[![License](https://img.shields.io/github/license/merchedev/OpenDeskScan)](LICENSE)
[![Build](https://github.com/merchedev/OpenDeskScan/actions/workflows/build.yml/badge.svg)](https://github.com/merchedev/OpenDeskScan/actions/workflows/build.yml)

**OpenDeskScan** is a native macOS app for scanning and setting up HP printers over Wi-Fi when the official driver is no longer available, starting with the **HP Deskjet F4580**.

Scan over USB or Wi-Fi, save searchable PDFs with OCR, organize profiles, and fix pages before saving. You can also scan several receipts or pages in one pass and split them into documents, and create an IP print queue with the bundled driver.

> This project is not affiliated with HP or Apple. HP and Deskjet are trademarks of HP.

![OpenDeskScan main window](docs/assets/main-en.png)

## Download and install

Download the latest version from **[Releases](https://github.com/merchedev/OpenDeskScan/releases/latest)**:

- `OpenDeskScan.v2.6.0.pkg` — installer.
- `OpenDeskScan.v2.6.0.zip` — installer + README + uninstaller.

1. Open the `.pkg`.
2. If macOS blocks it because it is not notarized: right-click the `.pkg` > **Open** > **Open**.
3. Enter your administrator password.
4. Open **OpenDeskScan** from Applications.

If macOS still blocks the app: **System Settings > Privacy & Security > Open Anyway**.

**Requirements:** macOS 13 or later, Intel or Apple Silicon Mac, printer turned on, USB cable or the same Wi-Fi network.

## First scan

1. Connect the printer via USB and turn it on.
2. Open OpenDeskScan and choose a profile (or create one).
3. Press **Scan**.
4. Review the page, crop or rotate it if needed.
5. Press **Save document**.

Scans are saved to `~/Pictures/OpenDeskScan` by default. You can change the folder from the app menu.

## Scan over Wi-Fi

The printer must already be connected to the same network as the Mac.

1. Menu **Scanner > Scanner connection…**.
2. Choose **Wi-Fi**, enter the printer IP (for example `192.168.1.100`), and press **Test scan**.
3. Close the window and scan as usual.

The F4580 only supports **2.4 GHz**. If the network isolates clients or the printer is on another Wi-Fi network, use the USB cable.

## Print over Wi-Fi

1. Menu **Printer > Add printer by IP…**.
2. Enter the printer IP and press **Test connection**.
3. Choose the queue name and press **Add printer to Mac**.
4. Print a test page.

The app installs the `hpcups` filter and a compatible PPD. HP Smart and AirPrint are not required.

## Privacy

- **No telemetry, no accounts, no cloud.**
- Scans, profiles, and drafts stay on your Mac.
- The Wi-Fi password is sent to the printer over USB and is **not stored** in the app.
- The app only talks to the printer on the local network.

See [Privacy](docs/en/PRIVACY.md) for details.

## Documentation

- [Install and uninstall](docs/en/INSTALL.md)
- [Usage: profiles, scanning, OCR, and drafts](docs/en/USAGE.md)
- [Wi-Fi: printer setup, scanning, and printing](docs/en/WIFI.md)
- [Troubleshooting](docs/en/TROUBLESHOOTING.md)
- [Privacy](docs/en/PRIVACY.md)
- [Development and build](docs/en/DEVELOPMENT.md)
- [Publishing a release](docs/en/RELEASES.md)

Documentación en español: [README.md](README.md) · [docs/es/](docs/es/).

## Build from source

Requirements: macOS 13+, Xcode Command Line Tools, and, only to rebuild `hpcups`, `brew install cups cmake`.

```bash
./scripts/build-all.sh
```

The installer is generated in `dist/`. HPLIP, net-snmp, and libjpeg-turbo binaries are already included; the scripts to rebuild them are in `scripts/`.

## Credits and license

- **HPLIP**, by HP: open-source scanner and print driver.
- **hp-deskjet-2320-macos-driver**, by squatchus: base for the macOS HPLIP port.
- **net-snmp**: SNMP discovery and queries for network scanning.
- **libjpeg-turbo**: JPEG encoding for the print filter.
- **Apple Vision, AppKit, PDFKit, and Core Image**: OCR, UI, and editing.

License: **GPL-2.0-or-later**. See [LICENSE](LICENSE) and [NOTICE.md](NOTICE.md).

Not affiliated with HP or Apple.
