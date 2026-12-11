#!/bin/sh
# Compila hp-scan universal (x86_64 + arm64) con soporte de escaneo por red.
# Enlaza HPLIP 3.26.6, libusb y net-snmp de forma estática: el binario no
# depende de Homebrew ni de bibliotecas instaladas aparte.
set -e

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${1:-$ROOT/build/scanner-net-build}"
OUT="$ROOT/build/hp-scan-net"
HPLIP=hplip-3.26.6
LIBUSB=libusb-1.0.30
NETSNMP=net-snmp-5.9.5.2
NETSNMP_TMP="${NETSNMP_TMP:-$(mktemp -d "${TMPDIR:-/tmp}/escanear-netsnmp.XXXXXX")}"

mkdir -p "$WORK" "$ROOT/build"
cd "$WORK"

fetch() {
    url="$1"
    dest="$2"
    if [ ! -f "$dest" ]; then
        echo "==> Descargando $(basename "$dest")…"
        curl -sL --fail -o "$dest" "$url"
    fi
}

fetch "https://downloads.sourceforge.net/project/hplip/hplip/3.26.6/$HPLIP.tar.gz" "$HPLIP.tar.gz"
fetch "https://github.com/libusb/libusb/releases/download/v1.0.30/$LIBUSB.tar.bz2" "$LIBUSB.tar.bz2"
fetch "https://downloads.sourceforge.net/project/net-snmp/net-snmp/5.9.5.2/$NETSNMP.tar.gz" "$NETSNMP.tar.gz"

# 1. net-snmp estático para ambas arquitecturas. Se compila en una ruta sin
#    espacios porque el libtool de net-snmp no soporta rutas con espacios.
build_netsnmp() {
    arch="$1"
    if [ -f "$NETSNMP_TMP/libnetsnmp-$arch.a" ] && [ -d "$NETSNMP_TMP/src-$arch/include" ]; then
        return
    fi
    src="$NETSNMP_TMP/src-$arch"
    rm -rf "$src"
    mkdir -p "$src"
    tar xzf "$WORK/$NETSNMP.tar.gz" -C "$src" --strip-components=1
    cd "$src"

    hostflag=""
    [ "$arch" = "arm64" ] && hostflag="--host=arm-apple-darwin"

    echo "==> Configurando net-snmp ($arch)…"
    ./configure $hostflag CC=clang \
        --disable-shared --enable-static --disable-agent \
        --without-openssl --without-perl --without-python \
        --disable-manuals --with-defaults \
        --prefix="$NETSNMP_TMP/install-$arch" \
        CFLAGS="-O2 -arch $arch -mmacosx-version-min=13.0" \
        LDFLAGS="-arch $arch -mmacosx-version-min=13.0" \
        > "$NETSNMP_TMP/configure-$arch.log" 2>&1 || {
            tail -60 "$NETSNMP_TMP/configure-$arch.log"
            exit 1
        }

    # net-snmp añade -Werror=declaration-after-statement, que clang moderno
    # convierte en error. Se rebaja a aviso en los Makefiles generados.
    find . -name Makefile -type f -exec \
        env LC_ALL=C sed -i '' \
        's/-Werror=declaration-after-statement/-Wno-error=declaration-after-statement/g' {} +

    echo "==> Compilando libnetsnmp ($arch)…"
    make -C snmplib -j8 > "$NETSNMP_TMP/make-$arch.log" 2>&1 || {
        tail -60 "$NETSNMP_TMP/make-$arch.log"
        exit 1
    }
    cp snmplib/.libs/libnetsnmp.a "$NETSNMP_TMP/libnetsnmp-$arch.a"
}

build_netsnmp x86_64
build_netsnmp arm64
lipo -create \
    "$NETSNMP_TMP/libnetsnmp-x86_64.a" \
    "$NETSNMP_TMP/libnetsnmp-arm64.a" \
    -output "$NETSNMP_TMP/libnetsnmp-universal.a"
lipo -info "$NETSNMP_TMP/libnetsnmp-universal.a"

# 2. libusb estático para ambas arquitecturas.
build_libusb() {
    arch="$1"
    src="$WORK/$LIBUSB-$arch"
    if [ -f "$src/libusb/.libs/libusb-1.0.a" ]; then
        return
    fi
    rm -rf "$src"
    mkdir -p "$src"
    tar xjf "$WORK/$LIBUSB.tar.bz2" -C "$src" --strip-components=1
    echo "==> Compilando libusb ($arch)…"
    hostflag=""
    [ "$arch" = "arm64" ] && hostflag="--host=arm-apple-darwin"
    ( cd "$src" && \
      ./configure $hostflag --disable-shared --enable-static --disable-udev \
        CC=clang CFLAGS="-O2 -arch $arch -mmacosx-version-min=13.0" \
        LDFLAGS="-arch $arch -mmacosx-version-min=13.0" >/dev/null && \
      make -j8 >/dev/null )
}

build_libusb x86_64
build_libusb arm64

# 3. Fuentes de HPLIP y adaptadores del port de macOS.
[ -d "$WORK/$HPLIP" ] || tar xzf "$WORK/$HPLIP.tar.gz" -C "$WORK"
cd "$WORK/$HPLIP"

mkdir -p shim
printf '#pragma once\n#include <stdlib.h>\n' > shim/malloc.h
sed -i.bak 's|#include "orblitei.h"|#include "orblite.h"|' scan/sane/hpaio.c scan/sane/hpaio.h

cat > shim/orblite_min.h <<'EOF'
#ifndef ORBLITE_MIN_H
#define ORBLITE_MIN_H
#include "sane.h"
typedef enum {
    optCount = 0,
    optTLX, optTLY, optBRX, optBRY,
    optResolution, optMode, optSource, optPaperSize, optMultipick,
    optLast,
    optGammaTableRed, optGammaTableGreen, optGammaTableBlue,
} EOptionIndex;
struct t_SANE {
    char *tag;
    SANE_Option_Descriptor* Options;
};
#endif
EOF

cat > shim/orblite_stub.c <<'EOF'
#include "sane.h"
SANE_Status orblite_init (SANE_Int *v, SANE_Auth_Callback a){ return SANE_STATUS_GOOD; }
SANE_Status orblite_get_devices (const SANE_Device ***l, SANE_Bool lo){ return SANE_STATUS_GOOD; }
void orblite_exit (void){}
SANE_Status orblite_open (SANE_String_Const d, SANE_Handle *h){ return SANE_STATUS_UNSUPPORTED; }
void orblite_close (SANE_Handle h){}
const SANE_Option_Descriptor * orblite_get_option_descriptor (SANE_Handle h, SANE_Int o){ return 0; }
SANE_Status orblite_control_option (SANE_Handle h, SANE_Int o, SANE_Action a, void *v, SANE_Int *i){ return SANE_STATUS_UNSUPPORTED; }
SANE_Status orblite_get_parameters (SANE_Handle h, SANE_Parameters *p){ return SANE_STATUS_UNSUPPORTED; }
SANE_Status orblite_start (SANE_Handle h){ return SANE_STATUS_UNSUPPORTED; }
SANE_Status orblite_read (SANE_Handle h, SANE_Byte *d, SANE_Int m, SANE_Int *l){ return SANE_STATUS_UNSUPPORTED; }
void orblite_cancel (SANE_Handle h){}
EOF

if [ -f "$ROOT/scanner/src/hp-scan.c" ]; then
    cp "$ROOT/scanner/src/hp-scan.c" shim/hp-scan.c
elif [ -f "$WORK/hp-scan.c" ]; then
    cp "$WORK/hp-scan.c" shim/hp-scan.c
else
    echo "==> Descargando hp-scan.c…"
    curl -sL --fail -o "$WORK/hp-scan.c" \
        'https://raw.githubusercontent.com/squatchus/hp-deskjet-2320-macos-driver/main/scanner/src/hp-scan.c'
    cp "$WORK/hp-scan.c" shim/hp-scan.c
fi

HPMUD_SRC="io/hpmud/mlc.c io/hpmud/model.c io/hpmud/pml.c io/hpmud/dot4.c io/hpmud/jd.c io/hpmud/pp.c io/hpmud/musb.c common/utils.c"
IP_SRC="ip/xconvolve.c ip/xfax.c ip/xgrayout.c ip/xjpg_dct.c ip/xjpg_fix.c ip/xpad.c ip/xrotate.c ip/xskel.c ip/xtiff.c ip/ipmain.c ip/xchgbpp.c ip/xcrop.c ip/xgamma.c ip/xjpg_dec.c ip/xjpg_huf.c ip/xpcx.c ip/xsaturation.c ip/xtable.c ip/xtonemap.c ip/xbi2gray.c ip/xcolrspc.c ip/xfakemono.c ip/xgray2bi.c ip/xinvert.c ip/xjpg_enc.c ip/xmatrix.c ip/xpnm.c ip/xscale.c ip/xthumb.c ip/xyxtract.c"
SCAN_SRC="scan/sane/mfpdtf.c scan/sane/pml.c scan/sane/scl.c scan/sane/io.c scan/sane/common.c scan/sane/sanei_init_debug.c scan/sane/marvell.c scan/sane/soapht.c scan/sane/soap.c scan/sane/xml.c scan/sane/ledm.c scan/sane/bb_ledm.c scan/sane/http.c scan/sane/escl.c"

# 4. Compilación y enlace por arquitectura.
build_hp_scan() {
    arch="$1"
    outdir="$WORK/obj-net-$arch"
    rm -rf "$outdir"
    mkdir -p "$outdir"

    cc_one() {
        clang -arch "$arch" -O2 -w -fPIC -mmacosx-version-min=13.0 -fstack-protector-strong -D_FORTIFY_SOURCE=2 \
          -DVERSION='"3.26.6"' -DCONFDIR='"/etc/hp"' \
          -DHAVE_LIBNETSNMP \
          -include unistd.h -include stdlib.h \
          -I. -Icommon -Iip -Iio/hpmud -Iprotocol -Iscan/sane -Ishim \
          -I"$WORK/$LIBUSB-$arch/libusb" \
          -I"$NETSNMP_TMP/src-$arch/include" \
          "$@"
    }

    echo "==> Compilando hp-scan ($arch)…"
    for f in $HPMUD_SRC $IP_SRC $SCAN_SRC; do
        cc_one -c "$f" -o "$outdir/$(echo "$f" | tr '/.' '__').o"
    done
    cc_one -Dsysdump=hpmud_sysdump -c io/hpmud/hpmud.c -o "$outdir/hpmud.o"
    cc_one -include shim/orblite_min.h -c scan/sane/hpaio.c -o "$outdir/hpaio.o"
    cc_one -include sys/time.h -c scan/sane/sclpml.c -o "$outdir/sclpml.o"
    cc_one -c shim/orblite_stub.c -o "$outdir/orblite_stub.o"
    cc_one -c shim/hp-scan.c -o "$outdir/hp-scan.o"

    clang -arch "$arch" -mmacosx-version-min=13.0 -o "$WORK/hp-scan-$arch" "$outdir"/*.o \
      "$WORK/$LIBUSB-$arch/libusb/.libs/libusb-1.0.a" \
      "$NETSNMP_TMP/libnetsnmp-universal.a" \
      -lcups -lpthread -ldl -lz \
      -framework IOKit -framework CoreFoundation -framework Security \
      -framework CoreServices -framework DiskArbitration
}

build_hp_scan x86_64
build_hp_scan arm64

lipo -create "$WORK/hp-scan-x86_64" "$WORK/hp-scan-arm64" -output "$OUT"
chmod 755 "$OUT"
codesign -s - -f "$OUT" 2>/dev/null || true
lipo -info "$OUT"
otool -L "$OUT"
echo "Listo: $OUT"
