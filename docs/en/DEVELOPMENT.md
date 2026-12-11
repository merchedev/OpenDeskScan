# Development and build

## Structure

```text
app/                 SwiftUI + PDFKit app
app/Resources/       Info.plist, icon, and es/en translations
ocr/                 hp-ocr (Vision)
crop/                hp-crop (Vision + Core Image)
merge/               hp-merge (PDFKit)
wifi/                hp-wificonfig (HPLIP hpmud + libusb)
installer/           Installer resources, postinstall, uninstallers
vendor/              HPLIP, net-snmp, libjpeg-turbo, PPD, and models.dat
scripts/             Build and packaging
tests/               Core tests
docs/                Spanish/English documentation
```

## Requirements

- macOS 13 or later.
- Xcode Command Line Tools (`xcode-select --install`).
- To rebuild `hpcups`: `brew install cups cmake`.
- Full Xcode is not required.

## Build the app and installer

```bash
./scripts/build-all.sh
```

Output in `dist/`:

- `OpenDeskScan v2.5.0.pkg`
- `OpenDeskScan v2.5.0.zip`

The script builds `hp-ocr`, `hp-crop`, `hp-merge`, and the universal app (x86_64 + arm64, macOS 13+). It uses the prebuilt binaries in `vendor/` for HPLIP, net-snmp, and libjpeg-turbo.

## Rebuild HPLIP binaries

```bash
./scripts/build-scanner-net.sh   # hp-scan with USB + Wi-Fi scanning
./scripts/build-wificonfig.sh    # hp-wificonfig
./scripts/build-hpcups.sh        # hpcups + PPD + models.dat
```

Then copy the results to `vendor/`:

```bash
cp build/hp-scan-net vendor/hp-scan
cp build/hp-wificonfig vendor/hp-wificonfig
cp build/hpcups vendor/hpcups
cp build/models.dat vendor/models.dat
cp build/ppd/*.ppd vendor/ppd/
```

- `hp-scan` statically links HPLIP 3.26.6, libusb 1.0.30, and net-snmp 5.9.5.2.
- `hpcups` statically links libjpeg-turbo 3.1.2.
- The result does not depend on Homebrew.

## Architecture

- `AppModel`: app state, profiles, drafts, and alerts.
- `DocumentSession`: open document, pages, undo/redo, and saving.
- `ScannerService`: runs `hp-scan` over USB or Wi-Fi.
- `ScannerSettings`: USB/Wi-Fi connection and scanner IP.
- `PrintService`: creates CUPS queues with `lpadmin`, tests port 9100, and prints a test page.
- `PrinterService`: runs `hp-wificonfig` and talks to the printer over USB.
- `DraftStore`: draft manifests and files.
- `AppPaths`: paths, migration, and configurable scans folder.

## Tests

- `swiftc -typecheck ... app/*.swift` to check compilation.
- `tests/SelfTest.swift` for core tests with a simulated scanner.
- Manual tests: USB, Wi-Fi, printing, OCR, profiles, drafts, migration, and uninstall.

## Security

- `ESCANEAR_TOOLS_DIR` and `ESCANEAR_TEST_ROOT` are compiled only with `-D ESCANEAR_TESTING`.
- The app verifies that the PPD and `hpcups` are root-owned and not writable by others.
- The queue is created with `printer-is-shared=false`.
- Draft paths are validated against the document folder.
- The scanner IP is validated before building the HPLIP URI.

## HPLIP

The app uses HPLIP 3.26.6. Before each release, check for known CVEs and update if needed. Do not publish binaries with known critical vulnerabilities.
