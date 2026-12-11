OpenDeskScan — macOS installer (v2.6.0)
=======================================

Contents
--------
- OpenDeskScan v2.6.0.pkg ............... App and driver installer
- README - OpenDeskScan.txt ............. This file
- LEEME - OpenDeskScan.txt .............. Spanish instructions
- Uninstall OpenDeskScan.command ........ English uninstaller
- Desinstalar OpenDeskScan.command ...... Spanish uninstaller

Requirements
------------
- macOS 13 Ventura or later.
- Intel or Apple Silicon Mac.
- HP Deskjet F4580 turned on.
- USB cable or the same Wi-Fi network as the Mac.
- Administrator password to install.

Install
-------
1. Double-click "OpenDeskScan v2.6.0.pkg".
2. If macOS blocks the installer because it is not notarized:
   right-click > Open > Open.
3. Enter your administrator password.
4. Open OpenDeskScan from Applications.
5. If the app is still blocked:
   System Settings > Privacy & Security > Open Anyway.

First scan
----------
1. Connect the printer via USB and turn it on.
2. Open OpenDeskScan, choose a profile, and press Scan.
3. Review, crop, or rotate the page.
4. Press Save document.

Scans are saved to ~/Pictures/OpenDeskScan by default.
You can change the folder from the app menu.

Scan over Wi-Fi
---------------
The printer must already be on the same network as the Mac.
1. Menu Scanner > Scanner connection…
2. Choose Wi-Fi, enter the IP, and press Test scan.
3. Close the window and scan as usual.
The F4580 only supports 2.4 GHz. If the network isolates clients,
use the USB cable.

Set up the printer Wi-Fi
------------------------
1. Connect the printer via USB.
2. Menu Printer > Set up Wi-Fi printer…
3. Choose a 2.4 GHz network and enter the password.
4. Connect the printer, wait for the IP, and disconnect USB.
The password is not stored in the app.

Print over Wi-Fi
----------------
1. Menu Printer > Add printer by IP…
2. Enter the IP and press Test connection.
3. Choose the queue name and press Add printer to Mac.
4. Print a test page.

The app uses the bundled hpcups filter and a compatible PPD.
The queue is created without network sharing by default.

Data and privacy
----------------
- No telemetry, no accounts, no cloud.
- Scans: ~/Pictures/OpenDeskScan (or the folder you choose).
- Profiles and drafts: ~/Library/Application Support/OpenDeskScan.
- The Wi-Fi password is not stored in the app.
- The app only talks to the printer on the local network.

Upgrading from the previous version
-----------------------------------
OpenDeskScan copies profiles and drafts from
~/Library/Application Support/Escanear HP F4580.
On first launch it offers to use or copy scans from
~/Pictures/Escaneos. Nothing is deleted.

Uninstall
---------
Use "Uninstall OpenDeskScan.command" or "Desinstalar OpenDeskScan.command".
The uninstaller removes the app and HPLIP binaries, asks whether to
remove the print queue, and does NOT delete your scans, profiles, or drafts.

Credits and license
-------------------
HPLIP (HP), hp-deskjet-2320-macos-driver macOS port, net-snmp, and
libjpeg-turbo. License GPL-2.0-or-later.
See LICENSE and NOTICE.md in the repository.
Not affiliated with HP or Apple.
