#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"

swift build -c release

app="dist/Haftalık Plan.app"
contents="$app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
install -m 644 Resources/AppIcon.icns "$contents/Resources/AppIcon.icns"
install -m 755 .build/release/HaftalikPlan "$contents/MacOS/HaftalikPlan"

cat > "$contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>tr</string>
    <key>CFBundleExecutable</key>
    <string>HaftalikPlan</string>
    <key>CFBundleIdentifier</key>
    <string>com.nuvedigital.haftalikplan</string>
    <key>CFBundleName</key>
    <string>Haftalık Plan</string>
    <key>CFBundleDisplayName</key>
    <string>Haftalık Plan</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon.icns</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>Haftalık Plan, takvimindeki etkinlikleri haftalık tabloda göstermek için takvimini okur; hiçbir şey yazmaz.</string>
    <key>NSCalendarsUsageDescription</key>
    <string>Haftalık Plan, takvimindeki etkinlikleri haftalık tabloda göstermek için takvimini okur; hiçbir şey yazmaz.</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

codesign --force --deep -s - "$app"
mkdir -p "$HOME/Applications"
ditto "$app" "$HOME/Applications/Haftalık Plan.app"
