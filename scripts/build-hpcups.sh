#!/bin/bash
# Compila el filtro CUPS hpcups de HPLIP para macOS (universal).
#
# Requiere Xcode Command Line Tools, CMake y, solo para compilar, las
# cabeceras de CUPS de Homebrew:
#   brew install cups cmake
#
# libjpeg-turbo se compila desde fuente como librería estática universal,
# sin SIMD, para que el binario final no dependa de Homebrew.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HPLIP_VERSION="${HPLIP_VERSION:-3.26.6}"
LIBJPEG_VERSION="${LIBJPEG_VERSION:-3.1.2}"
HPLIP_URL="https://downloads.sourceforge.net/project/hplip/hplip/${HPLIP_VERSION}/hplip-${HPLIP_VERSION}.tar.gz"
LIBJPEG_URL="https://github.com/libjpeg-turbo/libjpeg-turbo/releases/download/${LIBJPEG_VERSION}/libjpeg-turbo-${LIBJPEG_VERSION}.tar.gz"
WORK="${1:-$ROOT/build/hpcups-build}"
OUT="$ROOT/build/hpcups"

mkdir -p "$WORK" "$ROOT/build/ppd"
cd "$WORK"

if [ ! -f "hplip-${HPLIP_VERSION}.tar.gz" ]; then
    echo "==> Descargando HPLIP ${HPLIP_VERSION}…"
    curl -sL --fail -o "hplip-${HPLIP_VERSION}.tar.gz" "$HPLIP_URL"
fi
[ -d "hplip-${HPLIP_VERSION}" ] || tar xzf "hplip-${HPLIP_VERSION}.tar.gz"

# --- libjpeg-turbo universal estático (sin SIMD) --------------------
LIBJPEG_SRC="$WORK/libjpeg-turbo-${LIBJPEG_VERSION}"
if [ ! -d "$LIBJPEG_SRC" ]; then
    if [ ! -f "libjpeg-turbo-${LIBJPEG_VERSION}.tar.gz" ]; then
        echo "==> Descargando libjpeg-turbo ${LIBJPEG_VERSION}…"
        curl -sL --fail -o "libjpeg-turbo-${LIBJPEG_VERSION}.tar.gz" "$LIBJPEG_URL"
    fi
    tar xzf "libjpeg-turbo-${LIBJPEG_VERSION}.tar.gz"
fi

build_libjpeg() {
    arch="$1"
    prefix="$2"
    builddir="$3"
    if [ ! -f "$prefix/lib/libjpeg.a" ]; then
        echo "==> Compilando libjpeg-turbo ($arch)…"
        cmake -S "$LIBJPEG_SRC" -B "$builddir" \
            -DCMAKE_OSX_ARCHITECTURES="$arch" \
            -DCMAKE_OSX_DEPLOYMENT_TARGET=13.0 \
            -DENABLE_SHARED=OFF -DENABLE_STATIC=ON \
            -DWITH_SIMD=OFF -DWITH_TURBOJPEG=OFF \
            -DCMAKE_INSTALL_PREFIX="$prefix" >/dev/null
        cmake --build "$builddir" -j8 >/dev/null
        cmake --install "$builddir" >/dev/null
    fi
}
build_libjpeg arm64 "$WORK/jpeg-arm64" "$WORK/jpeg-build-arm64"
build_libjpeg x86_64 "$WORK/jpeg-x86_64" "$WORK/jpeg-build-x86_64"
JPEG_PREFIX_ARM="$WORK/jpeg-arm64"
JPEG_PREFIX_X86="$WORK/jpeg-x86_64"
JPEG_LIB_ARM="$(find "$JPEG_PREFIX_ARM" -name 'libjpeg.a' -print -quit)"
JPEG_LIB_X86="$(find "$JPEG_PREFIX_X86" -name 'libjpeg.a' -print -quit)"
[ -n "$JPEG_LIB_ARM" ] && [ -n "$JPEG_LIB_X86" ] || { echo "No se generó libjpeg.a" >&2; exit 1; }
lipo -info "$JPEG_LIB_ARM"
lipo -info "$JPEG_LIB_X86"

CUPS_PREFIX="$(brew --prefix cups)"
[ -f "$CUPS_PREFIX/include/cups/raster.h" ] || {
    echo "Faltan las cabeceras de CUPS: brew install cups" >&2
    exit 1
}

SRC="$WORK/hplip-${HPLIP_VERSION}"
cd "$SRC"

# Adaptaciones del port de macOS (mismas que el port de squatchus).
mkdir -p shim
printf '#pragma once\n#include <stdlib.h>\n' > shim/malloc.h
cp "$LIBJPEG_SRC/src/jpegint.h" shim/jpegint.h

# Lista de fuentes del filtro, tomada del Makefile de HPLIP.
sed -n '/^hpcups_SOURCES/,/^hpcups_LDADD/p' Makefile.am | tr ' \t\\' '\n' \
    | grep -E '\.(c|cpp)$' | sort -u > srcs.txt
COUNT="$(wc -l < srcs.txt | tr -d ' ')"
[ "$COUNT" -gt 0 ] || { echo "No se encontraron fuentes de hpcups en Makefile.am" >&2; exit 1; }
echo "==> ${COUNT} fuentes de hpcups"

CXXFLAGS="-O2 -std=c++11 -w -DAPDK_LITTLE_ENDIAN -DDISABLE_IMAGEPROCESSOR \
  -DVERSION=\"${HPLIP_VERSION}\" -include common/utils.h \
  -mmacosx-version-min=13.0 -fstack-protector-strong -D_FORTIFY_SOURCE=2 \
  -I. -Ishim -Iprnt/hpcups -Icommon -Iio/hpmud \
  -I$CUPS_PREFIX/include"
CFLAGS="-O2 -w -DAPDK_LITTLE_ENDIAN -DVERSION=\"${HPLIP_VERSION}\" -DCONFDIR=\"/etc/hp\" \
  -mmacosx-version-min=13.0 -fstack-protector-strong -D_FORTIFY_SOURCE=2 \
  -I. -Ishim -Icommon -Iprnt/hpcups"

build_slice() {
    arch="$1"
    obj="$2"
    jpeg_prefix="$3"
    jpeg_lib="$4"
    mkdir -p "$obj"
    while IFS= read -r f; do
        o="$obj/$(echo "$f" | tr '/.' '__').o"
        case "$f" in
            *.cpp) clang++ -arch "$arch" $CXXFLAGS -I"$jpeg_prefix/include" -c "$f" -o "$o" ;;
            *.c)   clang   -arch "$arch" $CFLAGS   -I"$jpeg_prefix/include" -c "$f" -o "$o" ;;
        esac
    done < srcs.txt
    clang++ -arch "$arch" -mmacosx-version-min=13.0 -o "$obj/hpcups" "$obj"/*.o \
        "$jpeg_lib" -lcups -lcupsimage -lz
}

echo "==> Compilando hpcups (arm64)…"
build_slice arm64 build_arm64 "$JPEG_PREFIX_ARM" "$JPEG_LIB_ARM"
echo "==> Compilando hpcups (x86_64)…"
build_slice x86_64 build_x86_64 "$JPEG_PREFIX_X86" "$JPEG_LIB_X86"

lipo -create build_arm64/hpcups build_x86_64/hpcups -output "$OUT"
chmod 755 "$OUT"
codesign -s - -f "$OUT" 2>/dev/null || true

# PPDs y base de modelos de la misma versión.
echo "==> Extrayendo PPDs y models.dat…"
gunzip -c "ppd/hpcups/hp-deskjet_f4500_series.ppd.gz" \
    | sed 's|\*cupsFilter: "application/vnd.cups-raster 0 hpcups"|*cupsFilter: "application/vnd.cups-raster 0 /Library/Printers/hplip/hpcups"|' \
    > "$ROOT/build/ppd/hp-deskjet_f4500_series.ppd"
gunzip -c "ppd/hpcups/hp-deskjet_2300_series.ppd.gz" \
    | sed 's|\*cupsFilter: "application/vnd.cups-raster 0 hpcups"|*cupsFilter: "application/vnd.cups-raster 0 /Library/Printers/hplip/hpcups"|' \
    > "$ROOT/build/ppd/hp-deskjet_f4580_compat.ppd"
cp "data/models/models.dat" "$ROOT/build/models.dat"

echo ""
echo "Listo:"
lipo -info "$OUT"
grep -m1 -E '^\*FileVersion|^\*NickName' "$ROOT/build/ppd/hp-deskjet_f4500_series.ppd" || true
grep -m1 -E '^\*FileVersion|^\*NickName' "$ROOT/build/ppd/hp-deskjet_f4580_compat.ppd" || true
