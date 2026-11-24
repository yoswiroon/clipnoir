#!/bin/sh
set -eu
export LC_ALL=C

identity='Clipnoir Self-Signed'
# A different certificate breaks the in-app update for every installed copy.
requirement='identifier "io.github.yoswiroon.clipnoir" and certificate leaf = H"6fc4d018a8e75037c7c82b199437112ea7ca4583"'

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

run() {
    error=$1
    shift
    "$@" >/dev/null 2>&1 || fail "$error"
}

valid_version() {
    # ReleaseVersion parses each component as a 64-bit Swift Int.
    perl -e '
        exit 1 unless $ARGV[0] =~ /\A(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\z/;
        for ($1, $2, $3) {
            exit 1 if length > 19 || (length == 19 && $_ gt "9223372036854775807");
        }
    ' "$1"
}

plist_string() {
    # Keep trailing newlines in the value when the caller uses command substitution.
    plutil -extract "$1" raw -expect string -n "$2" 2>/dev/null && printf '/'
}

work=
mount=
pending=
publishing=no

is_mounted() {
    [ -n "$mount" ] && [ -d "$mount" ] || return 1
    mounted_device=$(stat -f %d "$mount" 2>/dev/null) || return 1
    [ "$mounted_device" != "$work_device" ]
}

cleanup() {
    result=$?
    trap '' HUP INT TERM
    if is_mounted; then
        if ! hdiutil detach "$mount" >/dev/null 2>&1 &&
            ! hdiutil detach "$mount" -force >/dev/null 2>&1 && is_mounted; then
            printf 'Could not detach the image at %s.\n' "$mount" >&2
            result=1
        fi
    fi
    if [ "$publishing" = yes ]; then
        # A missing source identifies an artifact this run already renamed.
        for artifact in "$filename" "$filename.sha256"; do
            if [ ! -e "$pending/$artifact" ]; then
                rm -f "dist/$artifact"
            fi
        done
    fi
    if [ -n "$pending" ]; then rm -rf "$pending"; fi
    if [ -n "$work" ] && ! is_mounted; then rm -rf -x "$work"; fi
    exit "$result"
}

trap cleanup EXIT
trap 'fail "Release script interrupted."' HUP INT TERM

create_work() {
    temp_root=${TMPDIR:-/tmp}
    work=$(mktemp -d "${temp_root%/}/clipnoir-release.XXXXXX" 2>/dev/null) ||
        fail 'Could not create a private temporary directory.'
    work_device=$(stat -f %d "$work" 2>/dev/null) ||
        fail 'Could not inspect the temporary directory.'
}

attach_image() {
    mount=$work/$1
    shift
    run 'Could not create the private mount point.' mkdir "$mount"
    run 'Could not attach the disk image.' hdiutil attach -noautoopen -mountpoint "$mount" "$@"
    is_mounted || fail 'The disk image did not mount at the private mount point.'
}

detach_image() {
    run 'Could not detach the disk image.' hdiutil detach "$mount"
    mount=
}

check_signature() {
    signed_app=$1
    shift
    run 'Clipnoir.app failed strict signature verification against the release certificate.' \
        codesign --verify --strict "$@" -R "=$requirement" "$signed_app"
    actual=$(codesign -d -r- "$signed_app" 2>/dev/null) ||
        fail 'Could not read the designated requirement of Clipnoir.app.'
    [ "$actual" = "designated => $requirement" ] ||
        fail 'Clipnoir.app has an unexpected designated requirement.'
}

check_version() {
    bundle_version=$(plist_string CFBundleShortVersionString "$1/Contents/Info.plist") ||
        fail 'Could not read CFBundleShortVersionString from Clipnoir.app.'
    [ "$bundle_version" = "$version/" ] ||
        fail "Clipnoir.app does not have version $version."
}

verify_image() {
    [ -f "$1" ] || fail 'The disk image file does not exist.'
    run 'Disk image checksum verification failed.' hdiutil verify "$1"
    if codesign -dv "$1" >/dev/null 2>&1; then
        fail 'The disk image has a code signature. Release images must be unsigned.'
    fi
    attach_image verified -nobrowse -readonly "$1"
    candidate=$mount/Clipnoir.app
    [ ! -L "$candidate" ] && [ -d "$candidate" ] ||
        fail 'The disk image root is missing Clipnoir.app.'
    check_signature "$candidate"
    check_version "$candidate"
    [ -L "$mount/Applications" ] && [ "$(readlink "$mount/Applications")" = /Applications ] ||
        fail 'The disk image is missing the symlink to /Applications.'
    [ ! -L "$mount/.background" ] && [ ! -L "$mount/.background/background.tiff" ] &&
        [ -f "$mount/.background/background.tiff" ] ||
        fail 'The disk image is missing .background/background.tiff.'
    [ ! -L "$mount/.DS_Store" ] && [ -f "$mount/.DS_Store" ] ||
        fail 'The disk image is missing .DS_Store.'
    for entry in "$mount"/*; do
        case ${entry##*/} in
            Clipnoir.app|Applications) ;;
            *) fail 'The disk image root contains an unexpected visible item.' ;;
        esac
    done
    attributes=$(xattr -rs "$mount" 2>/dev/null) ||
        fail 'Could not check the disk image for quarantine attributes.'
    if printf '%s\n' "$attributes" | grep -Eq '(^|: )com\.apple\.quarantine$'; then
        fail 'The disk image contains a quarantined item.'
    fi
    detach_image
}

require_clean_tree() {
    changes=$(git status --porcelain=v1 --untracked-files=all --ignore-submodules=none 2>/dev/null) ||
        fail 'Could not check the Git work tree.'
    [ -z "$changes" ] || fail 'The Git work tree has staged, unstaged, or untracked changes.'
}

require_unused_output() {
    for output in "dist/$filename" "dist/$filename.sha256"; do
        if [ -e "$output" ] || [ -L "$output" ]; then
            fail "Release output already exists at $output."
        fi
    done
}

require_available_volume_name() {
    mounted=$(osascript -e 'return "Clipnoir" is in (list disks)' 2>/dev/null) ||
        fail 'Could not check for a mounted Clipnoir volume.'
    [ "$mounted" = false ] || fail 'A volume named Clipnoir is already mounted.'
}

layout_finder() {
    if finder_output=$(perl -e 'alarm 60; exec @ARGV' osascript 2>&1 <<'APPLESCRIPT'
tell application "/System/Library/CoreServices/Finder.app"
  tell disk "Clipnoir"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 800, 548}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 112
    set text size of viewOptions to 13
    set background picture of viewOptions to file ".background:background.tiff"
    set position of item "Clipnoir.app" of container window to {150, 200}
    set position of item "Applications" of container window to {450, 200}
    close
    open
    update without registering applications
    delay 2
    close
  end tell
end tell
APPLESCRIPT
    ); then
        return
    else
        finder_status=$?
    fi
    case $finder_output in
        *-1743*) fail 'Allow your terminal to control Finder in System Settings › Privacy & Security › Automation, then rerun the release.' ;;
    esac
    if [ "$finder_status" -eq 142 ]; then
        fail 'Finder did not finish laying out the disk image within 60 seconds.'
    fi
    fail 'Finder could not lay out the disk image.'
}

if [ "${1:-}" = verify ] && [ "$#" -eq 2 ]; then
    case $2 in
        /*) image=$2 ;;
        *) image=$PWD/$2 ;;
    esac
    filename=${image##*/}
    case $filename in
        Clipnoir-*.dmg) version=${filename#Clipnoir-}; version=${version%.dmg} ;;
        *) fail 'Expected a disk image named Clipnoir-x.y.z.dmg.' ;;
    esac
    valid_version "$version" || fail 'Expected a disk image named Clipnoir-x.y.z.dmg.'
    create_work
    verify_image "$image"
    printf 'Verified %s\n' "$image"
    exit 0
fi
[ "$#" -eq 0 ] || fail 'Usage: scripts/release.sh [verify <Clipnoir-x.y.z.dmg>]'

cd "$(dirname "$0")/.." 2>/dev/null || fail 'Could not enter the repository.'
require_clean_tree
version=$(plist_string CFBundleShortVersionString Resources/Info.plist.template) ||
    fail 'Could not read CFBundleShortVersionString from Resources/Info.plist.template.'
version=${version%/}
valid_version "$version" || fail 'CFBundleShortVersionString must be a plain x.y.z version.'
filename=Clipnoir-$version.dmg
require_unused_output
require_available_volume_name
identities=$(security find-identity -v -p codesigning 2>/dev/null) ||
    fail 'Could not list valid code-signing identities.'
printf '%s\n' "$identities" | grep -F "\"$identity\"" >/dev/null ||
    fail "A valid code-signing identity named $identity is required."
commit=$(git rev-parse --verify HEAD 2>/dev/null) || fail 'Could not read the release commit.'
build_number=$(git rev-list --count "$commit" 2>/dev/null) || fail 'Could not count the release commits.'

make app UNIVERSAL=1 SIGN_IDENTITY="$identity" BUILD_NUMBER="$build_number" ||
    fail 'Could not build the signed universal app.'
create_work
stage=$work/stage
app=$stage/Clipnoir.app
run 'Could not create the disk image stage.' mkdir -p "$stage/.background"
# Verify the staged copy so a concurrent dev build cannot replace the app we package.
run 'Could not copy Clipnoir.app into the stage.' ditto --noqtn build/Clipnoir.app "$app"
check_signature "$app" --deep
archs=$(lipo -archs "$app/Contents/MacOS/Clipnoir" 2>/dev/null) ||
    fail 'Could not read the architectures of the Clipnoir executable.'
for arch in arm64 x86_64; do
    case " $archs " in
        *" $arch "*) ;;
        *) fail "The Clipnoir executable is missing the $arch architecture." ;;
    esac
    signature=$(codesign -d --verbose=2 -r- --arch "$arch" "$app" 2>&1) ||
        fail "Could not inspect the $arch code signature."
    printf '%s\n' "$signature" | grep -Fx "designated => $requirement" >/dev/null ||
        fail "The $arch code signature has an unexpected designated requirement."
    printf '%s\n' "$signature" | grep -Eq ' flags=0x[[:xdigit:]]+\(([^)]*,)?runtime(,|\))' ||
        fail "The $arch code signature is missing the hardened runtime flag."
done
check_version "$app"
bundle_build=$(plist_string CFBundleVersion "$app/Contents/Info.plist") ||
    fail 'Could not read CFBundleVersion from Clipnoir.app.'
[ "$bundle_build" = "$build_number/" ] ||
    fail "Clipnoir.app does not have build number $build_number."

run 'Could not create the Applications symlink.' ln -s /Applications "$stage/Applications"
run 'Could not assemble the disk image background TIFF.' \
    tiffutil -cathidpicheck design/dmg/background.png design/dmg/background@2x.png -out "$stage/.background/background.tiff"
rw_image=$work/layout.dmg
run 'Could not create the read-write disk image.' \
    hdiutil create -srcfolder "$stage" -volname Clipnoir -fs HFS+ -format UDRW "$rw_image"
require_available_volume_name
attach_image Clipnoir -readwrite -noverify "$rw_image"
layout_finder

seconds=0
while [ ! -f "$mount/.DS_Store" ]; do
    [ "$seconds" -lt 15 ] || fail 'Finder did not write .DS_Store within 15 seconds.'
    sleep 1
    seconds=$((seconds + 1))
done
run 'Could not sync the disk image.' sync
run 'Could not remove macOS housekeeping folders from the disk image.' \
    rm -rf "$mount/.fseventsd" "$mount/.Trashes"
run 'Could not remove group and other write permissions from the disk image contents.' \
    chmod -R -P go-w "$mount"
detach_image

run 'Could not create the dist directory.' mkdir -p dist
pending=$(mktemp -d dist/.clipnoir-release.XXXXXX 2>/dev/null) ||
    fail 'Could not create temporary release output.'
image=$PWD/$pending/$filename
run 'Could not compress the disk image.' \
    hdiutil convert "$rw_image" -format UDZO -imagekey zlib-level=9 -o "$image"
verify_image "$image"
checksum=$(cd "$pending" && shasum -a 256 "$filename") ||
    fail 'Could not calculate the disk image SHA-256.'
printf '%s\n' "$checksum" >"$pending/$filename.sha256" ||
    fail 'Could not write the disk image SHA-256.'
size=$(stat -f %z "$image" 2>/dev/null) || fail 'Could not read the disk image size.'

require_clean_tree
current_commit=$(git rev-parse --verify HEAD 2>/dev/null) || fail 'Could not recheck the release commit.'
[ "$current_commit" = "$commit" ] || fail 'HEAD changed during the release build.'
require_unused_output
publishing=yes
for artifact in "$filename" "$filename.sha256"; do
    run "Could not move $artifact into dist." mv -n "$pending/$artifact" dist/
    [ ! -e "$pending/$artifact" ] || fail "Release output already exists at dist/$artifact."
done
publishing=no
printf 'Path: dist/%s\nSize: %s bytes\nSHA-256: %s\nCommit: %s\n' \
    "$filename" "$size" "${checksum%% *}" "$commit"
