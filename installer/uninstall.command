#!/bin/bash
set -e

echo "OpenDeskScan — desinstalador"
echo "Se pedirá la contraseña de administrador."
echo

REMOVE_QUEUE=0
read -r -p "¿Eliminar también la cola de impresión HP_DeskJet_F4580_WiFi? [s/N] " answer || true
case "$answer" in
    s|S|si|sí|y|Y) REMOVE_QUEUE=1 ;;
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
echo "Desinstalado. No se han tocado tus escaneos, perfiles ni borradores:"
echo "  - ~/Pictures/OpenDeskScan (o la carpeta que hayas elegido)"
echo "  - ~/Pictures/Escaneos (versiones anteriores)"
echo "  - ~/Library/Application Support/OpenDeskScan"
echo "  - ~/Library/Application Support/Escanear HP F4580"
echo
read -n 1 -s -r -p "Pulsa una tecla para cerrar..."
echo
