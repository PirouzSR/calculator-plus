#!/bin/bash
# Regenerates all AppIcon sizes from the CoreGraphics drawing script.
# Run from the repository root: ./scripts/make_icons.sh
set -euo pipefail

cd "$(dirname "$0")/.."
ICONSET="Sources/CalculatorPlus/Assets.xcassets/AppIcon.appiconset"

swift scripts/generate_icon.swift

for size in 16 32 64 128 256 512; do
  sips -z "$size" "$size" "$ICONSET/icon_1024.png" --out "$ICONSET/icon_$size.png" >/dev/null
done

echo "AppIcon sizes regenerated in $ICONSET"
