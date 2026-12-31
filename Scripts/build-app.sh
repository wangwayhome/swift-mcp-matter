#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
config="${1:-release}"
case "$config" in debug|release) ;; *) echo "Usage: $0 [debug|release] [output-dir]" >&2; exit 2 ;; esac
swift build -c "$config" --disable-automatic-resolution
binary="$(swift build -c "$config" --show-bin-path)/swift-mcp-matter"
output="${2:-.build/$config}"
app="$output/Matter Desk.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Sources/swift-mcp-matter/Info.plist "$app/Contents/Info.plist"
plutil -replace CFBundleName -string 'Matter Desk' "$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string 'dev.swift-mcp-matter.desktop' "$app/Contents/Info.plist"
plutil -replace CFBundleExecutable -string 'MatterDesk' "$app/Contents/Info.plist"
plutil -replace CFBundlePackageType -string APPL "$app/Contents/Info.plist"
plutil -insert LSMinimumSystemVersion -string '15.4' "$app/Contents/Info.plist"
plutil -insert CFBundleIconFile -string AppIcon "$app/Contents/Info.plist"
plutil -lint "$app/Contents/Info.plist"
# macOS chooses the language of permission prompts independently of the app UI.
for lang in en zh-Hans ja; do
    strings="Resources/$lang.lproj/InfoPlist.strings"
    plutil -lint "$strings"
    mkdir -p "$app/Contents/Resources/$lang.lproj"
    install -m 644 "$strings" "$app/Contents/Resources/$lang.lproj/"
done
iconset="$output/MatterDesk.iconset"
swift Scripts/AppIcon.swift "$iconset"
iconutil -c icns "$iconset" -o "$app/Contents/Resources/AppIcon.icns"
install -m 755 "$binary" "$app/Contents/MacOS/MatterDesk"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$(cd "$output" && pwd)/Matter Desk.app"
