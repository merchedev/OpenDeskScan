#!/bin/bash
# Build local de release + checksums. No publica en GitHub.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

VERSION="$(tr -d '[:space:]' < VERSION)"
echo "==> OpenDeskScan v$VERSION"

./scripts/verify-no-personal-data.sh
./scripts/verify-vendor.sh
./scripts/typecheck.sh
./scripts/build-all.sh

cd dist
shasum -a 256 "OpenDeskScan v$VERSION.pkg" "OpenDeskScan v$VERSION.zip" > SHA256SUMS.txt
echo ""
echo "Artefactos:"
ls -lh "OpenDeskScan v$VERSION.pkg" "OpenDeskScan v$VERSION.zip" SHA256SUMS.txt
echo ""
echo "Siguiente paso:"
echo "  git tag v$VERSION"
echo "  git push origin v$VERSION"
