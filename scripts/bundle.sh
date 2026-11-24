#!/bin/sh
set -eu
: "${BUNDLE_ID:?BUNDLE_ID must be supplied by Makefile}"
final=build/Clipnoir.app
mkdir -p build
# Unique sibling staging prevents concurrent builds from sharing writable binaries.
work=$(mktemp -d build/.clipnoir-bundle.XXXXXX)
app="$work/Clipnoir.app"
cleanup() {
    # An interrupted install must not discard the previous bundle.
    if [ ! -e "$final" ] && [ -e "$work/previous.app" ]; then
        mv "$work/previous.app" "$final" || return
    fi
    rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$1" "$app/Contents/MacOS/Clipnoir"
# Put translations in the main bundle for macOS per-app language selection.
cp -R "$2/en.lproj" "$2/th.lproj" "$app/Contents/Resources/"
cp design/logo/kit/menubar/clipnoir-menubar-18.png "$app/Contents/Resources/"
cp design/logo/kit/menubar/clipnoir-menubar-18@2x.png "$app/Contents/Resources/"
cp design/logo/kit/appicon/Clipnoir.icns "$app/Contents/Resources/"
# Use plutil for escaping/validation rather than interpolating into XML.
cp Resources/Info.plist.template "$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string "$BUNDLE_ID" "$app/Contents/Info.plist"
timestamp=
if [ "${BUILD_NUMBER+x}" ]; then
    plutil -replace CFBundleVersion -string "$BUILD_NUMBER" "$app/Contents/Info.plist"
    timestamp=--timestamp=none
fi
identity=${SIGN_IDENTITY:-}
if [ -z "$identity" ]; then
    if security find-identity -p codesigning | grep -F '"Clipnoir Self-Signed"' >/dev/null; then
        identity='Clipnoir Self-Signed'
    else
        identity='-'
    fi
fi
echo "sign_identity=$identity"
if [ "$identity" = '-' ]; then
    echo 'Warning: ad-hoc signing; TCC permissions will not persist across rebuilds.' >&2
fi
codesign --force --sign "$identity" --options runtime ${timestamp:+"$timestamp"} "$app"

# Rename the old bundle without rewriting its executing inode. Restore on failure.
if [ -e "$final" ]; then
    mv "$final" "$work/previous.app"
fi
if ! mv "$app" "$final"; then
    if [ -e "$work/previous.app" ]; then mv "$work/previous.app" "$final"; fi
    exit 1
fi
# The running process retains its original executable's inode after unlinking.
