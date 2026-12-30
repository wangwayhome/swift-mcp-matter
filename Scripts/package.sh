#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
Scripts/build-app.sh release
binary=".build/release/swift-mcp-matter"
version="$("$binary" --version)"
app=".build/release/Matter Desk.app"
bundle_version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
test "$version" = "$bundle_version"
architectures="$(lipo -archs "$binary" | tr ' ' '-')"
name="Matter-Desk-$version-macOS-$architectures"
destination="$PWD/dist"
if [[ $# -gt 0 ]]; then destination="$1"; fi
mkdir -p "$destination"
destination="$(cd "$destination" && pwd)"
if [[ -e "$destination/$name" || -e "$destination/$name.zip" || -e "$destination/$name.zip.sha256" ]]; then
    echo "Already packaged $name. Choose a new output directory as the first argument." >&2
    exit 1
fi
tmp="$(mktemp -d "$PWD/.build/package.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
folder="$tmp/$name"
mkdir -p "$folder/Scripts" "$folder/Licenses"
ditto --norsrc "$app" "$folder/Matter Desk.app"
install -m 755 "$binary" "$folder/swift-mcp-matter"
# Mach-O debug maps retain the builder's absolute checkout paths. Remove
# those entries from distribution copies only, then sign the modified files.
for item in "$folder/swift-mcp-matter" "$folder/Matter Desk.app"; do
    if codesign -d "$item" 2>/dev/null; then codesign --remove-signature "$item"; fi
done
for executable in "$folder/swift-mcp-matter" "$folder/Matter Desk.app/Contents/MacOS/MatterDesk"; do
    xcrun strip -S "$executable"
    if LC_ALL=C grep -aFq -- "$PWD/" "$executable"; then
        echo "Build path remains in the packaged executable." >&2
        exit 1
    fi
done
codesign --force --sign - "$folder/swift-mcp-matter"
codesign --force --sign - "$folder/Matter Desk.app"
install -m 755 Scripts/refresh-trust.py Scripts/verify.py Scripts/stability_report.py Scripts/capture_trace.py "$folder/Scripts/"
install -m 644 Scripts/stability-report.html "$folder/Scripts/"
cp LICENSE "$folder/"
cp docs/quick-start.md "$folder/README.md"
cp docs/lab.md docs/replay.md docs/archives.md "$folder/"
for repo in .build/checkouts/*; do
    dependency="$(basename "$repo")"
    dir="$folder/Licenses/$dependency"
    mkdir -p "$dir"
    for file in "$repo/LICENSE" "$repo/LICENSE.txt" "$repo/NOTICE" "$repo/NOTICE.txt"; do
        if [[ -f "$file" ]]; then cp "$file" "$dir/"; fi
    done
    test -f "$dir/LICENSE" || test -f "$dir/LICENSE.txt"
done
codesign --verify --strict "$folder/Matter Desk.app"
codesign --verify --strict "$folder/swift-mcp-matter"
python3 "$folder/Scripts/verify.py"
ditto -c -k --norsrc --keepParent "$folder" "$tmp/$name.zip"
unzip -tq "$tmp/$name.zip"
mv "$folder" "$tmp/$name.zip" "$destination/"
(cd "$destination"; shasum -a 256 "$name.zip" > "$name.zip.sha256")
printf 'App    %s\nZIP    %s\n' "$destination/$name/Matter Desk.app" "$destination/$name.zip"
