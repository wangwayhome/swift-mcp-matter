#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source Scripts/package-common.sh
build_for_packaging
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
stage_package "$folder"
codesign --force --sign - "$folder/swift-mcp-matter"
codesign --force --sign - "$folder/Matter Desk.app"
install -m 755 Scripts/verify.py Scripts/stability_report.py Scripts/capture_trace.py "$folder/Scripts/"
install -m 644 Scripts/stability-report.html "$folder/Scripts/"
cp docs/quick-start.md "$folder/README.md"
cp docs/lab.md docs/replay.md docs/archives.md "$folder/"
codesign --verify --strict "$folder/Matter Desk.app"
codesign --verify --strict "$folder/swift-mcp-matter"
python3 "$folder/Scripts/verify.py"
ditto -c -k --norsrc --keepParent "$folder" "$tmp/$name.zip"
unzip -tq "$tmp/$name.zip"
mv "$folder" "$tmp/$name.zip" "$destination/"
(cd "$destination"; shasum -a 256 "$name.zip" > "$name.zip.sha256")
printf 'App    %s\nZIP    %s\n' "$destination/$name/Matter Desk.app" "$destination/$name.zip"
