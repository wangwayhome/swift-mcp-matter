#!/bin/bash
# Build a local GitHub Release candidate. No Git or GitHub operations.
# SIGN_IDENTITY selects a Developer ID Application identity from the keychain.
# Also setting NOTARY_PROFILE submits the ZIP to Apple using that keychain profile.
set -euo pipefail
cd "$(dirname "$0")/.."
source Scripts/package-common.sh

identity="${SIGN_IDENTITY:--}"
profile="${NOTARY_PROFILE:-}"
if [[ -n "$profile" && "$identity" == - ]]; then
    echo "NOTARY_PROFILE requires a Developer ID Application SIGN_IDENTITY." >&2
    exit 2
fi

mkdir -p .build
tmp="$(mktemp -d "$PWD/.build/package-release.XXXXXX")"
trap 'rm -r "$tmp"' EXIT
# Build a fresh app so old bundle contents and private dist/ files cannot leak in.
build_for_packaging "$tmp/build"
minimum="$(plutil -extract LSMinimumSystemVersion raw "$app/Contents/Info.plist")"
name="Matter-Desk-v$version-macos-$architectures"
folder="$tmp/$name"
zip="$name.zip"
stage_package "$folder"
release_app="$folder/Matter Desk.app"
cli="$folder/swift-mcp-matter"

# SwiftPM emits swift-crypto's privacy manifest as a separate resource bundle.
crypto=swift-crypto_Crypto.bundle
ditto --norsrc ".build/release/$crypto" "$release_app/Contents/Resources/$crypto"

if [[ "$identity" == - ]]; then
    codesign --force --sign - "$cli"
    codesign --force --deep --sign - "$release_app"
    signing="ad-hoc"
else
    for item in "$cli" "$release_app"; do
        codesign --force --options runtime --timestamp --sign "$identity" "$item"
    done
    signing="Developer ID"
fi

if [[ -n "$profile" ]]; then
    ditto -c -k --keepParent "$folder" "$tmp/submit.zip"
    xcrun notarytool submit "$tmp/submit.zip" --keychain-profile "$profile" \
        --wait --output-format plist > "$tmp/notary.plist"
    if [[ "$(plutil -extract status raw "$tmp/notary.plist")" != Accepted ]]; then
        plutil -p "$tmp/notary.plist" >&2
        exit 1
    fi
    # Staple the ticket to the app before creating the final ZIP.
    xcrun stapler staple "$release_app"
fi

ditto -c -k --keepParent "$folder" "$tmp/$zip"
(cd "$tmp" && shasum -a 256 "$zip" > "$zip.sha256" && shasum -a 256 -c "$zip.sha256")
unzip -tq "$tmp/$zip"
ditto -x -k "$tmp/$zip" "$tmp/check"
unpacked="$tmp/check/$name"
diff -qr "$folder" "$unpacked"
checked_app="$unpacked/Matter Desk.app"
checked_cli="$unpacked/swift-mcp-matter"
resources="$checked_app/Contents/Resources"
codesign --verify --deep --strict --verbose=2 "$checked_app"
codesign --verify --strict --verbose=2 "$checked_cli"
if [[ -n "$profile" ]]; then xcrun stapler validate "$checked_app"; fi

plutil -lint "$checked_app/Contents/Info.plist" "$resources/$crypto/Contents/Resources/PrivacyInfo.xcprivacy"
test "$(plutil -extract CFBundleExecutable raw "$checked_app/Contents/Info.plist")" = MatterDesk
test -s "$resources/AppIcon.icns"
for lang in en zh-Hans ja; do
    cmp "Resources/$lang.lproj/InfoPlist.strings" "$resources/$lang.lproj/InfoPlist.strings"
done
for executable in "$checked_app/Contents/MacOS/MatterDesk" "$checked_cli"; do
    test -x "$executable"
    test "$(lipo -archs "$executable" | tr ' ' '-')" = "$architectures"
    # This project only links system frameworks and dylibs. Fail on unbundled paths.
    otool -L "$executable" | awk '
        /^[[:space:]]/ && $1 !~ /^\/(System\/Library|usr\/lib)\// {
            print "Unexpected runtime dependency: " $1 > "/dev/stderr"; exit 1
        }'
    test "$("$executable" --version)" = "$version"
done
python3 Scripts/verify.py --binary "$checked_cli"

# Only render the exception instructions for an unnotarized build.
if [[ -n "$profile" ]]; then
    omit='/^<!-- unnotarized -->/,/^<!-- end -->/d'
else
    omit='/^<!-- notarized -->/,/^<!-- end -->/d'
fi
digest="$(cut -d ' ' -f 1 "$tmp/$zip.sha256")"
sed -e "$omit" -e '/^<!--/d' -e "s/@VERSION@/$version/g" -e "s/@ZIP@/$zip/g" \
    -e "s/@ARCH@/$architectures/g" -e "s/@MINIMUM@/$minimum/g" \
    -e "s/@SIGNING@/$signing/g" -e "s/@SHA256@/$digest/g" \
    Scripts/release-notes.md.in > "$tmp/RELEASE_NOTES.md"

destination="$PWD/.build/release-dist"
mkdir -p "$destination"
mv "$tmp/$zip" "$tmp/$zip.sha256" "$tmp/RELEASE_NOTES.md" "$destination/"
printf 'ZIP     %s (%s bytes)\nSHA256  %s\nNotes   %s\n' \
    "$destination/$zip" "$(stat -f %z "$destination/$zip")" "$digest" "$destination/RELEASE_NOTES.md"
