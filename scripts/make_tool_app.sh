#!/bin/bash
# make_tool_app.sh <output .app> <version>
# Builds the native Generals ZeroHour Tool (SwiftUI) and wraps it in an app bundle
# with the bundled map and save packs.
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$1"; VERSION="${2:-1.0}"

(cd "$HERE/app" && swift build -c release >/dev/null)
BIN="$(cd "$HERE/app" && swift build -c release --show-bin-path)/GZHTool"

rm -rf "$OUT"
mkdir -p "$OUT/Contents/MacOS" "$OUT/Contents/Resources/assets"
cp "$BIN" "$OUT/Contents/MacOS/GZHTool"
cp "$HERE/build/icons/tool.icns" "$OUT/Contents/Resources/AppIcon.icns"
ditto "$HERE/tool/assets/maps" "$OUT/Contents/Resources/assets/maps"
ditto "$HERE/tool/assets/saves" "$OUT/Contents/Resources/assets/saves"
cat > "$OUT/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Generals ZeroHour Tool</string>
  <key>CFBundleDisplayName</key><string>Generals ZeroHour Tool</string>
  <key>CFBundleIdentifier</key><string>local.generals.zerohour.tool</string>
  <key>CFBundleExecutable</key><string>GZHTool</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
xattr -cr "$OUT"
codesign --force --deep --sign - "$OUT" >/dev/null 2>&1 || true
echo "built $OUT"
