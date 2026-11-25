#!/bin/sh
set -eu
export LC_ALL=C

usage='Usage: scripts/uninstall.sh [--dry-run] [--yes] [-h|--help]'

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

warn() {
    printf 'Warning: %s\n' "$1" >&2
    failed=1
}

dry_run=no
assume_yes=no
help=no
for argument do
    case $argument in
        --dry-run) dry_run=yes ;;
        --yes) assume_yes=yes ;;
        -h|--help) help=yes ;;
        *) fail "$usage" ;;
    esac
done
if [ "$help" = yes ]; then
    printf '%s\n' "$usage"
    exit 0
fi

install_dir=${INSTALL_DIR-/Applications}
bundle_id=${BUNDLE_ID-io.github.yoswiroon.clipnoir}
data_dir=${CLIPNOIR_DATA_DIR-${HOME:-}/Library/Application Support/Clipnoir}
service=${CLIPNOIR_KEYCHAIN_SERVICE-io.github.yoswiroon.clipnoir.datakey}

case $bundle_id in
    ''|-*|*[!a-zA-Z0-9.-]*) fail 'BUNDLE_ID must be a valid bundle identifier.' ;;
esac
[ -n "$install_dir" ] || fail 'INSTALL_DIR must not be empty.'
[ -n "$service" ] || fail 'CLIPNOIR_KEYCHAIN_SERVICE must not be empty.'
[ -n "${HOME:-}" ] || fail 'Set HOME before running uninstall.'
[ -n "$data_dir" ] || fail 'CLIPNOIR_DATA_DIR must not be empty.'

case $install_dir in
    /*) ;;
    *) install_dir=$PWD/$install_dir ;;
esac
case $data_dir in
    /*) ;;
    *) data_dir=$PWD/$data_dir ;;
esac
while [ "$data_dir" != / ] && [ "${data_dir%/}" != "$data_dir" ]; do
    data_dir=${data_dir%/}
done
app=${install_dir%/}/Clipnoir.app

exists() {
    [ -e "$1" ] || [ -L "$1" ]
}

require_stopped() {
    running=$(lsappinfo find "bundleid=$bundle_id" 2>/dev/null) ||
        fail 'Could not check whether Clipnoir is running.'
    [ -z "$running" ] || fail 'Quit Clipnoir from its menu, then run again.'

    # An inaccessible Launch Services session can return a successful empty result.
    applications=$(lsappinfo list 2>/dev/null) && [ -n "$applications" ] ||
        fail 'Could not check whether Clipnoir is running. Run uninstall in your Mac login session.'
}

validate_data_dir() {
    if [ "$data_dir" -ef / ] || [ "$data_dir" -ef "$HOME" ]; then
        fail "Refusing to remove the data path $data_dir because it points to the root or home directory."
    fi
    if exists "$data_dir" && { [ -L "$data_dir" ] || [ ! -d "$data_dir" ]; }; then
        fail "Refusing to remove the data path $data_dir because it must be a directory, with no symbolic link at that path."
    fi
}

check_bundle_id() {
    bundle_problem=
    # Preserve any trailing newlines in the plist string for the exact comparison.
    if [ -L "$app" ] || [ ! -d "$app" ] ||
        ! identifier=$(plutil -extract CFBundleIdentifier raw -expect string -n "$app/Contents/Info.plist" 2>/dev/null && printf '/'); then
        bundle_problem="Could not verify the bundle identifier of $app (expected $bundle_id)."
    elif [ "${identifier%/}" != "$bundle_id" ]; then
        actual=$(printf '%s' "${identifier%/}" | tr -c '[:print:]' '?')
        bundle_problem="Bundle identifier mismatch for $app (expected $bundle_id, found $actual)."
    fi
    [ -z "$bundle_problem" ]
}

keychain_item_missing() {
    case $1 in
        *'The specified item could not be found in the keychain.'*) return 0 ;;
    esac
    return 1
}

preferences_missing() {
    case $1 in
        *"Domain $bundle_id does not exist"*|*"Domain ($bundle_id) not found"*) return 0 ;;
    esac
    return 1
}

confirm_on_terminal() {
    printf "%s " "Remove Clipnoir and all its history, including pins? This can't be undone. [y/N]" >&3 || return 1
    IFS= read -r answer <&3 || answer=
}

require_stopped
validate_data_dir

found=no
app_present=no
bundle_problem=
if exists "$app"; then
    app_present=yes
    found=yes
    if check_bundle_id; then
        printf 'Login item for %s (if registered)\n' "$bundle_id"
    else
        printf 'Login item will be skipped because the app bundle could not be verified.\n'
    fi
else
    printf 'Login item will be skipped because the app bundle is missing.\n'
fi

for account in v1 v1-fallback; do
    if result=$(security find-generic-password -s "$service" -a "$account" 2>&1 >/dev/null); then
        printf 'Keychain item %s (%s)\n' "$account" "$service"
        found=yes
    elif ! keychain_item_missing "$result"; then
        fail "Could not check for Keychain item $account ($service)."
    fi
done

if exists "$data_dir"; then
    size_and_path=$(du -sh "$data_dir" 2>/dev/null) || fail "Could not measure the data folder at $data_dir."
    printf 'Data folder %s\n' "$size_and_path"
    found=yes
fi

if result=$(defaults read "$bundle_id" 2>&1 >/dev/null); then
    printf 'Preferences domain %s\n' "$bundle_id"
    found=yes
elif ! preferences_missing "$result"; then
    fail "Could not check for preferences domain $bundle_id."
fi

if [ "$found" = no ]; then
    printf 'Nothing to remove. No Clipnoir app, data folder, preferences, or Keychain items found.\n'
    exit 0
fi
printf 'Accessibility entry for %s (if present)\n' "$bundle_id"
if [ "$app_present" = yes ]; then
    if [ -z "$bundle_problem" ]; then
        printf 'App bundle %s\n' "$app"
    else
        printf 'App bundle will be skipped. %s\n' "$bundle_problem"
    fi
fi
[ "$dry_run" = no ] || exit 0

if [ "$assume_yes" = no ]; then
    { confirm_on_terminal 3<>/dev/tty; } 2>/dev/null ||
        fail 'A terminal is required to confirm uninstall. Use --yes to skip confirmation.'
    case $answer in
        [yY]|[yY][eE][sS]) ;;
        *) fail 'Uninstall cancelled.' ;;
    esac
fi

# The app or data path may have changed while the user reviewed the list.
require_stopped
validate_data_dir
failed=0

if ! exists "$app"; then
    printf 'Skipped the login item because the app bundle is missing.\n'
elif check_bundle_id; then
    result=$(DEVCMD_APP="$app" "$(dirname "$0")/devcmd.sh" --login-item unregister 2>/dev/null) || :
    case ${result%% *} in
        login_item=notRegistered|login_item=notFound) printf 'Login item is unregistered.\n' ;;
        *) warn 'Could not unregister the login item. Check System Settings › General › Login Items & Extensions.' ;;
    esac
else
    printf 'Skipped the login item because the app bundle could not be verified.\n'
fi

for account in v1 v1-fallback; do
    if result=$(security delete-generic-password -s "$service" -a "$account" 2>&1 >/dev/null); then
        printf 'Removed Keychain item %s.\n' "$account"
    elif keychain_item_missing "$result"; then
        printf 'Keychain item %s is already absent.\n' "$account"
    else
        warn "Could not remove Keychain item $account."
    fi
done

validate_data_dir
if ! exists "$data_dir"; then
    printf 'Data folder is already absent.\n'
elif rm -rf "$data_dir" 2>/dev/null; then
    printf 'Removed data folder %s.\n' "$data_dir"
else
    warn "Could not remove data folder $data_dir."
fi

if result=$(defaults delete "$bundle_id" 2>&1 >/dev/null); then
    printf 'Removed preferences domain %s.\n' "$bundle_id"
elif preferences_missing "$result"; then
    printf 'Preferences domain %s is already absent.\n' "$bundle_id"
else
    warn "Could not remove preferences domain $bundle_id."
fi

if tccutil reset Accessibility "$bundle_id" >/dev/null 2>&1; then
    printf 'Reset Accessibility for %s.\n' "$bundle_id"
else
    warn "Could not reset Accessibility for $bundle_id."
fi

if ! exists "$app"; then
    printf 'App bundle is already absent.\n'
elif ! check_bundle_id; then
    warn "$bundle_problem"
elif rm -rf "$app" 2>/dev/null; then
    printf 'Removed app bundle %s.\n' "$app"
else
    warn "Could not remove $app. Check permissions on the bundle and its parent folder."
fi

if [ "$failed" -ne 0 ]; then
    fail 'Uninstall finished with warnings.'
fi
printf 'Clipnoir uninstall complete.\n'
