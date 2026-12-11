# Install and uninstall

![Main window](../assets/main-en.png)

## Requirements

- macOS 13 Ventura or later.
- Intel or Apple Silicon Mac.
- HP Deskjet F4580 turned on.
- USB cable or the same Wi-Fi network as the Mac.
- Administrator password to install.

Homebrew, HP Smart, and HP drivers are not required.

## Install

1. Download `OpenDeskScan v2.5.0.pkg` from the releases page.
2. Double-click the `.pkg`.
3. If macOS blocks it because it is from an unidentified developer:
   - Right-click the `.pkg`.
   - Choose **Open** and confirm **Open**.
4. Enter your administrator password.
5. Open **OpenDeskScan** from Applications.

The app is not notarized by Apple. Gatekeeper may show a warning. This is normal for an open-source project without an Apple Developer account.

If the app is still blocked:

1. Open **System Settings > Privacy & Security**.
2. Find the OpenDeskScan warning.
3. Click **Open Anyway**.

## First launch

On first launch, OpenDeskScan:

- Creates `~/Library/Application Support/OpenDeskScan`.
- Copies profiles and drafts from the previous version if they exist.
- Creates the scans folder `~/Pictures/OpenDeskScan`.
- May offer to use or copy old scans from `~/Pictures/Escaneos`.

Nothing from the previous version is deleted. The old folder is kept as a backup.

## Where data is stored

| Content | Path |
|---|---|
| Final scans | `~/Pictures/OpenDeskScan` (configurable) |
| Profiles | `~/Library/Application Support/OpenDeskScan/profiles.json` |
| Drafts | `~/Library/Application Support/OpenDeskScan/Drafts` |
| Old scans | `~/Pictures/Escaneos` |
| Old app data | `~/Library/Application Support/Escanear HP F4580` |

Change the scans folder from the app menu: **Change scans folder…**.

## Uninstall

The installer ZIP includes:

- `Desinstalar OpenDeskScan.command` (Spanish).
- `Uninstall OpenDeskScan.command` (English).

Double-click one and enter your administrator password. The uninstaller:

- Removes the app, HPLIP binaries, and `/usr/local/bin` links.
- Asks whether to remove the print queue created by the app.
- **Does not delete** scans, profiles, or drafts.

To delete your personal data too, remove:

- `~/Pictures/OpenDeskScan`
- `~/Library/Application Support/OpenDeskScan`

And, if migrated from the previous version:

- `~/Pictures/Escaneos`
- `~/Library/Application Support/Escanear HP F4580`
