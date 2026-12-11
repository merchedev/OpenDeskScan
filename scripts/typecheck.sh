#!/bin/bash
# Comprobación rápida de compilación de todas las fuentes Swift.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SDK="$(xcrun --show-sdk-path)"

cd "$ROOT"
swiftc -typecheck -swift-version 5 -sdk "$SDK" -target arm64-apple-macos13.0 \
    -framework SwiftUI -framework AppKit -framework PDFKit \
    -framework UniformTypeIdentifiers -framework Vision \
    app/*.swift

echo "Typecheck OK"
