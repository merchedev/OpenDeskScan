#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$ROOT/build"
RESOURCES="$ROOT/app/Resources"
ICONSET="$BUILD/AppIcon.iconset"

mkdir -p "$BUILD" "$RESOURCES"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"

swift "$ROOT/scripts/make-icon.swift" "$BUILD/icon-1024.png"

for size in 16 32 128 256 512; do
  sips -z "$size" "$size" "$BUILD/icon-1024.png" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z "$double" "$double" "$BUILD/icon-1024.png" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done

sips -z 1024 1024 "$BUILD/icon-1024.png" --out "$ICONSET/icon_512x512@2x.png" >/dev/null
iconutil -c icns "$ICONSET" -o "$RESOURCES/AppIcon.icns"
echo "Icono: $RESOURCES/AppIcon.icns"
