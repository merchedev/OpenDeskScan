#!/bin/bash
# Build reproducible de OpenDeskScan
# Requiere macOS + Xcode Command Line Tools. No usa Homebrew.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION")"
BUILD="$ROOT/build"
DIST="$ROOT/dist"
SDK="$(xcrun --show-sdk-path)"
APP_NAME="OpenDeskScan"
PKG_ID="io.github.merchedev.opendeckscan"

echo "==> Versión $VERSION"
"$ROOT/scripts/verify-vendor.sh"
rm -rf "$BUILD"
mkdir -p "$BUILD" "$DIST"

build_tool() {
    local name="$1"
    local source="$2"
    local frameworks="$3"
    echo "==> Compilando $name (x86_64)..."
    swiftc -O -swift-version 5 -sdk "$SDK" -target x86_64-apple-macos11.0 $frameworks -o "$BUILD/${name}-x86_64" "$source"
    echo "==> Compilando $name (arm64)..."
    swiftc -O -swift-version 5 -sdk "$SDK" -target arm64-apple-macos11.0 $frameworks -o "$BUILD/${name}-arm64" "$source"
    lipo -create "$BUILD/${name}-x86_64" "$BUILD/${name}-arm64" -output "$BUILD/$name"
    codesign -s - -f "$BUILD/$name" 2>/dev/null || true
    lipo -info "$BUILD/$name"
}

build_tool "hp-ocr" "$ROOT/ocr/hp-ocr.swift" "-framework Vision -framework AppKit -framework CoreGraphics"
build_tool "hp-crop" "$ROOT/crop/hp-crop.swift" "-framework AppKit -framework CoreImage -framework Vision"
build_tool "hp-merge" "$ROOT/merge/hp-merge.swift" "-framework PDFKit -framework AppKit"

echo "==> Compilando la app nativa (macOS 13+)..."
APP="$BUILD/$APP_NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
for lproj in "$ROOT"/app/Resources/*.lproj; do
    [ -d "$lproj" ] && cp -R "$lproj" "$APP/Contents/Resources/"
done
APP_SOURCES=("$ROOT"/app/*.swift)
for arch in x86_64 arm64; do
    echo "==> Compilando la app ($arch)..."
    swiftc -O -swift-version 5 -sdk "$SDK" -target "$arch-apple-macos13.0" \
        -framework SwiftUI -framework AppKit -framework PDFKit -framework UniformTypeIdentifiers \
        -framework Vision \
        -o "$BUILD/OpenDeskScan-$arch" "${APP_SOURCES[@]}"
done
lipo -create "$BUILD/OpenDeskScan-x86_64" "$BUILD/OpenDeskScan-arm64" -output "$APP/Contents/MacOS/$APP_NAME"
chmod 755 "$APP/Contents/MacOS/$APP_NAME"

if [ ! -f "$ROOT/app/Resources/AppIcon.icns" ]; then
    "$ROOT/scripts/make-icon.sh"
fi
cp "$ROOT/app/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
sed "s/__VERSION__/$VERSION/g" "$ROOT/app/Resources/Info.plist" > "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
codesign -s - -f "$APP" 2>/dev/null || true
lipo -info "$APP/Contents/MacOS/$APP_NAME"

echo "==> Montando payload del instalador..."
PKG_ROOT="$BUILD/pkgroot"
rm -rf "$PKG_ROOT"
mkdir -p "$PKG_ROOT/Library/Printers/hplip/share/hplip/data/models" \
         "$PKG_ROOT/Library/Printers/hplip/ppd" \
         "$PKG_ROOT/Library/Printers/PPDs/Contents/Resources" \
         "$PKG_ROOT/Applications"
cp "$ROOT/vendor/hp-scan" "$PKG_ROOT/Library/Printers/hplip/hp-scan"
cp "$ROOT/vendor/hp-wificonfig" "$PKG_ROOT/Library/Printers/hplip/hp-wificonfig"
cp "$ROOT/vendor/hpcups" "$PKG_ROOT/Library/Printers/hplip/hpcups"
cp "$ROOT/vendor/ppd/hp-deskjet_f4500_series.ppd" "$PKG_ROOT/Library/Printers/hplip/ppd/hp-deskjet_f4500_series.ppd"
cp "$ROOT/vendor/ppd/hp-deskjet_f4580_compat.ppd" "$PKG_ROOT/Library/Printers/hplip/ppd/hp-deskjet_f4580_compat.ppd"
cp "$ROOT/vendor/ppd/hp-deskjet_f4500_series.ppd" "$PKG_ROOT/Library/Printers/PPDs/Contents/Resources/HP Deskjet f4500 Series hpcups.ppd"
cp "$ROOT/vendor/ppd/hp-deskjet_f4580_compat.ppd" "$PKG_ROOT/Library/Printers/PPDs/Contents/Resources/HP Deskjet f4580 Series hpcups.ppd"
cp "$ROOT/vendor/models.dat" "$PKG_ROOT/Library/Printers/hplip/share/hplip/data/models/models.dat"
cp "$BUILD/hp-ocr" "$PKG_ROOT/Library/Printers/hplip/hp-ocr"
cp "$BUILD/hp-crop" "$PKG_ROOT/Library/Printers/hplip/hp-crop"
cp "$BUILD/hp-merge" "$PKG_ROOT/Library/Printers/hplip/hp-merge"
ditto "$APP" "$PKG_ROOT/Applications/$APP_NAME.app"
chmod 755 "$PKG_ROOT/Library/Printers/hplip/hp-scan"
chmod 755 "$PKG_ROOT/Library/Printers/hplip/hp-wificonfig"
chmod 755 "$PKG_ROOT/Library/Printers/hplip/hpcups"
chmod 644 "$PKG_ROOT/Library/Printers/hplip/ppd/hp-deskjet_f4500_series.ppd"
chmod 644 "$PKG_ROOT/Library/Printers/hplip/ppd/hp-deskjet_f4580_compat.ppd"
chmod 644 "$PKG_ROOT/Library/Printers/PPDs/Contents/Resources/HP Deskjet f4500 Series hpcups.ppd"
chmod 644 "$PKG_ROOT/Library/Printers/PPDs/Contents/Resources/HP Deskjet f4580 Series hpcups.ppd"
chmod 755 "$PKG_ROOT/Library/Printers/hplip/hp-ocr"
chmod 755 "$PKG_ROOT/Library/Printers/hplip/hp-crop"
chmod 755 "$PKG_ROOT/Library/Printers/hplip/hp-merge"
chmod 644 "$PKG_ROOT/Library/Printers/hplip/share/hplip/data/models/models.dat"

echo "==> Desactivando la relocación del bundle..."
COMPONENT_PLIST="$BUILD/component.plist"
pkgbuild --analyze --root "$PKG_ROOT" "$COMPONENT_PLIST" >/dev/null
/usr/libexec/PlistBuddy -c "Set :0:BundleIsRelocatable false" "$COMPONENT_PLIST"

DIST_XML="$BUILD/distribution.xml"
sed "s/__VERSION__/$VERSION/g" "$ROOT/installer/distribution.xml" > "$DIST_XML"

echo "==> Generando paquete..."
pkgbuild \
    --root "$PKG_ROOT" \
    --component-plist "$COMPONENT_PLIST" \
    --scripts "$ROOT/installer/scripts" \
    --identifier "$PKG_ID" \
    --version "$VERSION" \
    --install-location "/" \
    --ownership recommended \
    "$BUILD/OpenDeskScan-component.pkg"

productbuild \
    --distribution "$DIST_XML" \
    --package-path "$BUILD" \
    --resources "$ROOT/installer/resources" \
    "$DIST/OpenDeskScan v$VERSION.pkg"

cp "$ROOT/installer/LEEME.txt" "$DIST/LEEME - OpenDeskScan.txt"
cp "$ROOT/installer/README.en.txt" "$DIST/README - OpenDeskScan.txt"
cp "$ROOT/installer/uninstall.command" "$DIST/Desinstalar OpenDeskScan.command"
cp "$ROOT/installer/uninstall.en.command" "$DIST/Uninstall OpenDeskScan.command"
chmod +x "$DIST/Desinstalar OpenDeskScan.command" "$DIST/Uninstall OpenDeskScan.command"

echo "==> Generando ZIP..."
ZIP_STAGE="$BUILD/zip/OpenDeskScan v$VERSION"
rm -rf "$BUILD/zip"
mkdir -p "$ZIP_STAGE"
cp "$DIST/OpenDeskScan v$VERSION.pkg" "$ZIP_STAGE/"
cp "$DIST/LEEME - OpenDeskScan.txt" "$ZIP_STAGE/"
cp "$DIST/README - OpenDeskScan.txt" "$ZIP_STAGE/"
cp "$DIST/Desinstalar OpenDeskScan.command" "$ZIP_STAGE/"
cp "$DIST/Uninstall OpenDeskScan.command" "$ZIP_STAGE/"
ditto -c -k --norsrc --keepParent "$ZIP_STAGE" "$DIST/OpenDeskScan v$VERSION.zip"

echo "==> Limpiando copias del bundle fuera de /Applications..."
rm -rf "$APP" "$PKG_ROOT"

echo ""
echo "Listo:"
ls -lh "$DIST/OpenDeskScan v$VERSION.pkg" "$DIST/OpenDeskScan v$VERSION.zip"
