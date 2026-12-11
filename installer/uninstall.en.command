#!/bin/bash
set -e

echo "OpenDeskScan — uninstaller"
echo "You will be asked for your administrator password."
echo

REMOVE_QUEUE=0
read -r -p "Also remove the HP_DeskJet_F4580_WiFi print queue? [y/N] " answer || true
case "$answer" in
    y|Y|yes|YES) REMOVE_QUEUE=1 ;;
esac

sudo /bin/sh -c '
  rm -rf "/Applications/OpenDeskScan.app"
  rm -rf "/Applications/Escanear HP F4580.app"

  rm -f /usr/local/bin/hp-scan
  rm -f /usr/local/bin/hp-wificonfig
  rm -f /usr/local/bin/hp-ocr
  rm -f /usr/local/bin/hp-crop
  rm -f /usr/local/bin/hp-merge

  rm -f /Library/Printers/hplip/hp-scan
  rm -f /Library/Printers/hplip/hp-wificonfig
  rm -f /Library/Printers/hplip/hpcups
  rm -f /Library/Printers/hplip/hpcups-3266
  rm -f /Library/Printers/hplip/ppd/hp-deskjet_f4500_series.ppd
  rm -f /Library/Printers/hplip/ppd/hp-deskjet_f4580_compat.ppd
  rm -f "/Library/Printers/PPDs/Contents/Resources/HP Deskjet f4500 Series hpcups.ppd"
  rm -f "/Library/Printers/PPDs/Contents/Resources/HP Deskjet f4580 Series hpcups.ppd"
  rm -f /Library/Printers/hplip/hp-ocr
  rm -f /Library/Printers/hplip/hp-crop
  rm -f /Library/Printers/hplip/hp-merge
  rm -f /Library/Printers/hplip/share/hplip/data/models/models.dat

  if [ -f /etc/hp/hplip.conf ] && grep -q "^home=/Library/Printers/hplip/share/hplip" /etc/hp/hplip.conf; then
      latest=$(ls -t /etc/hp/hplip.conf.bak.* 2>/dev/null | head -1)
      if [ -n "$latest" ]; then
          mv "$latest" /etc/hp/hplip.conf
      else
          rm -f /etc/hp/hplip.conf
      fi
  fi

  pkgutil --forget io.github.merchedev.opendeckscan >/dev/null 2>&1 || true
  pkgutil --forget com.merchedev.escanearhpf4580 >/dev/null 2>&1 || true
'

if [ "$REMOVE_QUEUE" = "1" ]; then
    sudo /usr/sbin/lpadmin -x HP_DeskJet_F4580_WiFi >/dev/null 2>&1 || true
fi

echo
echo "Uninstalled. Your scans, profiles, and drafts were not touched:"
echo "  - ~/Pictures/OpenDeskScan (or the folder you chose)"
echo "  - ~/Pictures/Escaneos (previous versions)"
echo "  - ~/Library/Application Support/OpenDeskScan"
echo "  - ~/Library/Application Support/Escanear HP F4580"
echo
read -n 1 -s -r -p "Press any key to close..."
echo
