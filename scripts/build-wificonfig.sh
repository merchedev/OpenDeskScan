#!/bin/sh
# Compila hp-wificonfig (CLI de configuración WiFi por USB) para macOS.
#
# Uso:
#   sh scripts/build-wificonfig.sh [carpeta-de-trabajo]
#
# Descarga HPLIP 3.26.6 y libusb 1.0.30, y genera build/hp-wificonfig.
# No modifica el sistema.
set -e

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${1:-$ROOT/build/wificonfig-build}"
HPLIP=hplip-3.26.6
LIBUSB=libusb-1.0.30
OUT="$ROOT/build/hp-wificonfig"

mkdir -p "$WORK" "$ROOT/build"
cd "$WORK"

# --- Fuentes ---------------------------------------------------------
if [ ! -f "$HPLIP.tar.gz" ]; then
    curl -sL -o "$HPLIP.tar.gz" \
        "https://downloads.sourceforge.net/project/hplip/hplip/3.26.6/$HPLIP.tar.gz"
fi
[ -d "$HPLIP" ] || tar xzf "$HPLIP.tar.gz"

if [ ! -f "$LIBUSB.tar.bz2" ]; then
    curl -sL -o "$LIBUSB.tar.bz2" \
        "https://github.com/libusb/libusb/releases/download/v1.0.30/$LIBUSB.tar.bz2"
fi
[ -d "$LIBUSB" ] || tar xjf "$LIBUSB.tar.bz2"

# --- libusb estática universal --------------------------------------
if [ ! -f "$LIBUSB/libusb/.libs/libusb-1.0.a" ]; then
    ( cd "$LIBUSB" && \
      ./configure --disable-shared --enable-static --disable-udev \
        CFLAGS="-O2 -arch arm64 -arch x86_64" >/dev/null && \
      make -j8 >/dev/null )
fi

# --- hpmud -----------------------------------------------------------
cd "$HPLIP"
mkdir -p shim
printf '#pragma once\n#include <stdlib.h>\n' > shim/malloc.h

HPMUD_SRC="io/hpmud/mlc.c io/hpmud/model.c io/hpmud/pml.c io/hpmud/dot4.c io/hpmud/jd.c io/hpmud/pp.c io/hpmud/musb.c common/utils.c"

for ARCH in arm64 x86_64; do
    OBJ="$WORK/obj-wifi-$ARCH"
    mkdir -p "$OBJ"

    cc_one() {
        clang -arch "$ARCH" -O2 -fPIC -mmacosx-version-min=13.0 -fstack-protector-strong -D_FORTIFY_SOURCE=2 \
            -DVERSION='"3.26.6"' -DCONFDIR='"/etc/hp"' \
            -include unistd.h -include stdlib.h \
            -I. -Icommon -Iio/hpmud -Iprotocol -Ishim \
            -I"$WORK/$LIBUSB/libusb" "$@"
    }

    for f in $HPMUD_SRC; do
        cc_one -c "$f" -o "$OBJ/$(echo "$f" | tr '/.' '__').o"
    done
    cc_one -Dsysdump=hpmud_sysdump -c io/hpmud/hpmud.c -o "$OBJ/hpmud.o"
    cc_one -c "$ROOT/wifi/hp-wificonfig.c" -o "$OBJ/hp-wificonfig.o"

    clang -arch "$ARCH" -mmacosx-version-min=13.0 -o "$OBJ/hp-wificonfig" "$OBJ"/*.o \
        "$WORK/$LIBUSB/libusb/.libs/libusb-1.0.a" \
        -lcups -lpthread -ldl -lz \
        -framework IOKit -framework CoreFoundation -framework Security
    echo "built: $ARCH"
done

# --- Universal + firma ----------------------------------------------
lipo -create \
    "$WORK/obj-wifi-arm64/hp-wificonfig" \
    "$WORK/obj-wifi-x86_64/hp-wificonfig" \
    -output "$OUT"
chmod 755 "$OUT"
codesign -s - -f "$OUT" 2>/dev/null || true

echo ""
echo "Listo: $OUT"
lipo -info "$OUT"
