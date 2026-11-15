#!/bin/sh
set -eu
: "${BUNDLE_ID:?BUNDLE_ID must be supplied by Makefile}"
app=build/Clipnoir.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$1" "$app/Contents/MacOS/Clipnoir"
# Use plutil for escaping/validation rather than interpolating into XML.
cp Resources/Info.plist.template "$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string "$BUNDLE_ID" "$app/Contents/Info.plist"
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
codesign --force --sign "$identity" --options runtime "$app"
