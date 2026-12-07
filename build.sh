#!/usr/bin/env bash
# build.sh — compile NotchPlay en Release et packe un NotchPlay.app prêt à glisser dans /Applications
set -euo pipefail

cd "$(dirname "$0")"

echo "==> swift build -c release"
swift build -c release

BIN=".build/release/NotchPlay"
APP="NotchPlay.app"

echo "==> packaging $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
mkdir -p "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/NotchPlay"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>NotchPlay</string>
  <key>CFBundleDisplayName</key><string>NotchPlay</string>
  <key>CFBundleIdentifier</key><string>com.local.notchplay</string>
  <key>CFBundleExecutable</key><string>NotchPlay</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAppleEventsUsageDescription</key>
  <string>NotchPlay utilise AppleScript pour contrôler le volume système et envoyer Cmd+S à Spotify (Liker une piste).</string>
</dict></plist>
PLIST

echo "==> signature ad-hoc"
codesign --force --deep --sign - "$APP"

echo ""
echo "✅ $APP construit."
echo "   Lance : open $APP"
echo "   Ou glisse $APP dans /Applications."
