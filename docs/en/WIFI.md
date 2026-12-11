# Wi-Fi: setup, scanning, and printing

![Scanner connection](../assets/scanner-en.png)

The F4580 only supports **2.4 GHz** networks. It cannot connect to 5 GHz or use AirPrint.

## Set up the printer over USB

![Set up Wi-Fi printer](../assets/wifi-en.png)

Wi-Fi setup is done once, with the printer connected via USB.

1. Connect the printer to the Mac via USB and turn it on.
2. Menu **Printer > Set up Wi-Fi printer…**.
3. Press **Search Wi-Fi networks** or enter the SSID manually.
4. Choose a 2.4 GHz network.
5. Enter the password and press **Connect printer**.
6. When it gets an IP, disconnect USB.

The password is sent to the printer over USB and is **not stored** in the app.

The window shows the **Wi-Fi MAC**. To keep the same IP, create a **DHCP reservation** in your router for that MAC.

## Scan over Wi-Fi

The printer and the Mac must be on the same network.

1. Menu **Scanner > Scanner connection…**.
2. Choose **Wi-Fi** and enter the printer IP.
3. Press **Test scan**. The app scans a small grayscale page at 75 dpi and discards it.
4. Close the window. The start screen shows **Scanner: Wi-Fi · IP**.
5. Scan as usual.

If the test fails:

- Check the IP address.
- Check that the Mac and printer are on the same network.
- Use a 2.4 GHz network.
- Disable client isolation on the router.
- Wi-Fi scanning uses SNMP (161/udp) and the HPLIP scan channel; it does not use port 9100.
- If it still fails, switch back to **USB** in the same window.

## Print by IP

![Add printer by IP](../assets/print-en.png)

1. Menu **Printer > Add printer by IP…**.
2. Enter the printer IP and press **Test connection**.
3. Choose the queue name. CUPS does not allow spaces; the app turns `HP DeskJet F4580 WiFi` into `HP_DeskJet_F4580_WiFi`.
4. Press **Add printer to Mac**.
5. Print a test page.

The app uses `socket://IP:9100`, the `hpcups` filter, and the bundled compatible PPD. The queue is created **without network sharing** by default.

If the printer IP changes, run this window again or create a DHCP reservation.

## Find the printer IP

If you do not know the IP:

- On the printer, hold the **Scan** button for a few seconds to print the network report.
- Or check the router's device list.

The app also shows the IP and MAC in **Set up Wi-Fi printer…** when the printer is connected via USB.
