#!/bin/bash
# Comprueba que los binarios vendor son universales, de HPLIP 3.26.6,
# no dependen de Homebrew y no contienen rutas personales.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

fail() { echo "ERROR: $*" >&2; exit 1; }

for f in vendor/hp-scan vendor/hp-wificonfig vendor/hpcups; do
    [ -x "$f" ] || fail "Falta $f"
    lipo -info "$f" | grep -q 'x86_64' || fail "$f no tiene slice x86_64"
    lipo -info "$f" | grep -q 'arm64' || fail "$f no tiene slice arm64"
    codesign --verify --strict "$f" >/dev/null 2>&1 || fail "Firma inválida en $f"
    strings "$f" | grep -E '/Users/|Desktop/HP' >/dev/null && fail "$f contiene rutas personales"
    otool -L "$f" | grep -E '/usr/local|/opt/homebrew|/Users/' >/dev/null && fail "$f enlaza una librería externa"
done

grep -q 'FileVersion: "3.26.6"' vendor/ppd/hp-deskjet_f4500_series.ppd || fail "PPD F4500 no es de HPLIP 3.26.6"
grep -q 'FileVersion: "3.26.6"' vendor/ppd/hp-deskjet_f4580_compat.ppd || fail "PPD compatible no es de HPLIP 3.26.6"
grep -q '^\[deskjet_f4500_series\]' vendor/models.dat || fail "models.dat no contiene la F4500"

if [ -f vendor/SHA256SUMS.txt ]; then
    shasum -a 256 -c vendor/SHA256SUMS.txt >/dev/null || fail "Checksums de vendor incorrectos"
fi

echo "Vendor OK: HPLIP 3.26.6, universal, sin dependencias externas"
