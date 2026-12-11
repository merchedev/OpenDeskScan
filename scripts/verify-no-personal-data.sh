#!/bin/bash
# Busca datos personales o de ejemplo reales antes de publicar.
# No modifica archivos. Sale con error si encuentra algo sospechoso.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

fail=0
report() {
    echo "AVISO: $*" >&2
    echo "::error title=Personal data::$*" >&2
    fail=1
}

# 1. Rutas de usuario en archivos de texto.
if grep -RInI --exclude-dir=.git --exclude-dir=build --exclude-dir=dist --exclude-dir="backup-*" \
    --exclude='verify-no-personal-data.sh' --exclude='*.pkg' --exclude='*.zip' \
    --exclude='*.icns' --exclude='*.strings' --exclude='*.png' \
    --exclude='hp-scan' --exclude='hp-wificonfig' --exclude='hpcups' \
    -E '/Users/[A-Za-z0-9._-]+' . >/tmp/opendeckscan-personal.txt 2>/dev/null; then
    report "Rutas /Users/... encontradas:"
    sed -n '1,20p' /tmp/opendeckscan-personal.txt >&2
fi

# 2. Direcciones IPv4 fuera de los rangos de documentación/ejemplo.
if grep -RhoEI --exclude-dir=.git --exclude-dir=build --exclude-dir=dist --exclude-dir="backup-*" \
    --exclude='verify-no-personal-data.sh' --exclude='*.pkg' --exclude='*.zip' \
    --exclude='*.icns' --exclude='*.strings' --exclude='*.png' \
    --exclude='hp-scan' --exclude='hp-wificonfig' --exclude='hpcups' \
    '([0-9]{1,3}\.){3}[0-9]{1,3}' . 2>/dev/null \
    | sort -u >/tmp/opendeckscan-ips.txt; then
    while IFS= read -r ip; do
        case "$ip" in
            127.0.0.1|0.0.0.0|192.0.2.*|198.51.100.*|203.0.113.*|192.168.1.100|5.9.5.2) ;;
            *) report "IP no permitida: $ip" ;;
        esac
    done </tmp/opendeckscan-ips.txt
fi

# 3. Direcciones MAC que no sean el ejemplo AA:BB:CC:DD:EE:FF.
if grep -RhoEI --exclude-dir=.git --exclude-dir=build --exclude-dir=dist --exclude-dir="backup-*" \
    --exclude='verify-no-personal-data.sh' --exclude='*.pkg' --exclude='*.zip' \
    --exclude='*.icns' --exclude='*.strings' --exclude='*.png' \
    --exclude='hp-scan' --exclude='hp-wificonfig' --exclude='hpcups' \
    '([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}' . 2>/dev/null \
    | sort -u >/tmp/opendeckscan-macs.txt; then
    while IFS= read -r mac; do
        [ "$mac" = "AA:BB:CC:DD:EE:FF" ] || report "MAC no permitida: $mac"
    done </tmp/opendeckscan-macs.txt
fi

# 4. Números de serie con forma HP.
if grep -RInI --exclude-dir=.git --exclude-dir=build --exclude-dir=dist --exclude-dir="backup-*" \
    --exclude='verify-no-personal-data.sh' --exclude='*.pkg' --exclude='*.zip' \
    --exclude='*.icns' --exclude='*.strings' --exclude='*.png' \
    --exclude='hp-scan' --exclude='hp-wificonfig' --exclude='hpcups' \
    -E 'CN[0-9A-Z]{10,}' . >/tmp/opendeckscan-serials.txt 2>/dev/null; then
    report "Posibles números de serie:"
    sed -n '1,20p' /tmp/opendeckscan-serials.txt >&2
fi

# 5. SSID personal conocido.
if grep -RInI --exclude-dir=.git --exclude-dir=build --exclude-dir=dist --exclude-dir="backup-*" \
    --exclude='verify-no-personal-data.sh' --exclude='*.pkg' --exclude='*.zip' \
    --exclude='*.icns' --exclude='*.strings' --exclude='*.png' \
    --exclude='hp-scan' --exclude='hp-wificonfig' --exclude='hpcups' \
    -i 'buddyland' . >/tmp/opendeckscan-ssid.txt 2>/dev/null; then
    report "SSID personal encontrado:"
    sed -n '1,20p' /tmp/opendeckscan-ssid.txt >&2
fi

# 6. Rutas personales dentro de los binarios vendor.
for f in vendor/hp-scan vendor/hp-wificonfig vendor/hpcups; do
    if strings "$f" 2>/dev/null | grep -E '/Users/|Desktop/HP' >/dev/null; then
        report "$f contiene rutas personales"
    fi
done

rm -f /tmp/opendeckscan-personal.txt /tmp/opendeckscan-ips.txt \
      /tmp/opendeckscan-macs.txt /tmp/opendeckscan-serials.txt /tmp/opendeckscan-ssid.txt

if [ "$fail" -ne 0 ]; then
    echo "Revisa los avisos antes de publicar." >&2
    exit 1
fi

echo "Sin datos personales detectados"
