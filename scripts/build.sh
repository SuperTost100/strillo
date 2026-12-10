#!/bin/sh
# Builds build/Strillo.app. Needs Xcode and XcodeGen (brew install xcodegen).
set -e
cd "$(dirname "$0")/.."
xcodegen generate --quiet
xcodebuild -project Strillo.xcodeproj -scheme Strillo -configuration "${1:-Release}" -destination 'generic/platform=macOS' \
  -derivedDataPath build/derived CONFIGURATION_BUILD_DIR="$PWD/build" \
  STRILLO_COMMIT="$(git rev-parse --short HEAD)$(git diff --quiet HEAD || echo +)" -quiet build
echo "Built build/Strillo.app"
