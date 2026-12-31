#!/bin/bash
# Shared staging for the private verification kit and the public release ZIP.
# Source from the repository root with set -euo pipefail.

build_for_packaging() {
    local output="${1:-.build/release}" bundle_version
    Scripts/build-app.sh release "$output"
    binary=".build/release/swift-mcp-matter"
    version="$("$binary" --version)"
    app="$output/Matter Desk.app"
    bundle_version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
    if [[ -z "$version" || "$version" != "$bundle_version" ]]; then
        echo "Version mismatch: CLI $version, app $bundle_version" >&2
        exit 1
    fi
    architectures="$(lipo -archs "$binary" | tr ' ' '-')"
    if [[ -z "$architectures" || "$architectures" != "$(lipo -archs "$app/Contents/MacOS/MatterDesk" | tr ' ' '-')" ]]; then
        echo "CLI and app architectures must match." >&2
        exit 1
    fi
}

stage_package() {
    local folder="$1" item executable repo dependency dir file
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
    install -m 755 Scripts/refresh-trust.py "$folder/Scripts/"
    cp LICENSE "$folder/"
    for repo in .build/checkouts/*; do
        dependency="$(basename "$repo")"
        dir="$folder/Licenses/$dependency"
        mkdir -p "$dir"
        for file in "$repo/LICENSE" "$repo/LICENSE.txt" "$repo/NOTICE" "$repo/NOTICE.txt"; do
            if [[ -f "$file" ]]; then cp "$file" "$dir/"; fi
        done
        test -f "$dir/LICENSE" || test -f "$dir/LICENSE.txt"
    done
}
