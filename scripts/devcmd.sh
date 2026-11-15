#!/bin/sh
# Launch through LaunchServices so TCC attributes checks to Clipnoir itself.
set -eu
cd "$(dirname "$0")/.."
app=${DEVCMD_APP:-build/Clipnoir.app}
timeout=${DEVCMD_TIMEOUT:-10}
if [ "$#" -eq 0 ]; then
    echo 'Usage: scripts/devcmd.sh <developer-command args…>' >&2
    exit 1
fi
# Poll every 100 ms; accept positive seconds, including fractional values.
if ! ticks=$(awk -v seconds="$timeout" 'BEGIN {
    if (seconds !~ /^[0-9]+([.][0-9]+)?$/ || seconds + 0 <= 0) exit 1
    n = seconds * 10
    print int(n) + (n > int(n))
}'); then
    echo 'DEVCMD_TIMEOUT must be a positive number of seconds.' >&2
    exit 1
fi
if [ ! -d "$app" ]; then
    echo "App bundle missing: $app" >&2
    exit 1
fi
mkdir -p build
tmp=$(mktemp -d build/devcmd.XXXXXX)
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
# open does not reliably support -W for commands that exit immediately.
# Absolute output paths also work when LaunchServices changes the app's cwd.
tmp="$PWD/$tmp"
# LaunchServices fails with -10810 if --stdout/--stderr targets already exist.
# Leave both absent; capture open's own diagnostics in a separate file.
relay_errors() {
    [ ! -f "$tmp/stderr" ] || cat "$tmp/stderr" >&2
    cat "$tmp/open.err" >&2
}
if ! open -n --stdout "$tmp/stdout" --stderr "$tmp/stderr" "$app" --args "$@" 2>"$tmp/open.err"; then
    [ ! -f "$tmp/stdout" ] || cat "$tmp/stdout"
    relay_errors
    exit 1
fi
count=0
while [ ! -f "$tmp/stdout" ] || ! grep -Eq '^[[:alnum:]_]+=' "$tmp/stdout"; do
    if [ "$count" -ge "$ticks" ]; then
        [ ! -f "$tmp/stdout" ] || cat "$tmp/stdout"
        relay_errors
        echo "No developer result within ${timeout}s." >&2
        exit 1
    fi
    sleep 0.1
    count=$((count + 1))
done
# Snapshot the one result line before examining it, then relay both streams.
cp "$tmp/stdout" "$tmp/result"
cat "$tmp/result"
relay_errors
awk '
/^[[:alnum:]_]+=/ {
    found = 1
    for (i = 1; i <= NF; i++) {
        if ($i == "posted=false") failed = 1
        if ($i ~ /^status=/ && $i !~ /^status=[+-]?0+$/) failed = 1
        if ($i ~ /^error=/ && $i != "error=none") failed = 1
    }
}
END { exit (!found || failed) ? 1 : 0 }
' "$tmp/result"
