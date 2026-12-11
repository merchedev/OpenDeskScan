# Troubleshooting

## macOS will not open the installer or app

The app is not notarized by Apple.

1. Right-click the `.pkg` or the app.
2. Choose **Open**.
3. Confirm **Open**.

If it is still blocked: **System Settings > Privacy & Security > Open Anyway**.

## Image Capture or Preview do not see the scanner

This is expected. Apple does not provide an ICA driver for the F4580. Use OpenDeskScan.

## The printer is not found over USB

- Check the cable and that the printer is on.
- Try another USB port.
- Close and reopen the setup window.
- USB is only needed for Wi-Fi setup; scanning over Wi-Fi does not require it.

## Wi-Fi scanning fails

- Check that the Mac and printer are on the same network.
- Use a **2.4 GHz** network.
- Check the IP in the printer's network report.
- Disable client isolation or guest-network isolation on the router.
- Wi-Fi scanning uses SNMP and the HPLIP scan channel; it does not use port 9100.
- If it still fails, use USB.

## Printing is blank or does not print

- Do not use the generic “HP DeskJet Series” macOS driver. Use **Printer > Add printer by IP…**.
- Check that the queue uses the compatible OpenDeskScan PPD.
- Print a test page from the app.
- Check that the printer has ink and paper.
- If an old queue fails, remove it in **System Settings > Printers & Scanners** and create it again with the app.

## OCR is slow

OCR runs when saving and processes one page at a time. 300 dpi is fast; 600 or 1200 dpi takes longer. 300 dpi is usually enough for documents.

## OCR does not recognize text well

- Use 300 dpi or higher.
- Make sure the page is straight and well cropped.
- OCR works better with printed text than handwriting.

## I lost a document

- Open **Unfinished drafts** on the start screen.
- Drafts are saved automatically until you save or discard them.
- Saved scans are in `~/Pictures/OpenDeskScan` or the folder you chose.

## Change the scans folder

App menu > **Change scans folder…**. Existing files are not moved; only the folder for new scans changes.

## Uninstall

Use `Desinstalar OpenDeskScan.command` or `Uninstall OpenDeskScan.command` from the ZIP. It does not delete scans, profiles, or drafts.

## Getting help

Open a GitHub issue with:

- OpenDeskScan version.
- macOS version.
- Intel or Apple Silicon.
- USB or Wi-Fi connection.
- Steps to reproduce.

**Do not post real IPs, MACs, serial numbers, or Wi-Fi network names.** Replace them with examples.
