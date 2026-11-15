#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
app=build/Clipnoir.app/Contents/MacOS/Clipnoir
if [ ! -x "$app" ]; then
    echo 'capture_test=invalid'
    exit 1
fi
tmp=$(mktemp -d build/capture-test.XXXXXX)
pid=
cleanup() {
    if [ -n "$pid" ]; then kill "$pid" 2>/dev/null || :; wait "$pid" 2>/dev/null || :; fi
    rm -rf "$tmp"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
control=0
protected=1
for mode in readonly none; do
    : >"$tmp/frame"
    "$app" --capture-fixture "$mode" >"$tmp/frame" 2>"$tmp/error" &
    pid=$!
    n=0
    while [ ! -s "$tmp/frame" ] && [ "$n" -lt 40 ]; do
        sleep 0.05
        n=$((n + 1))
    done
    frame=$(sed -n 's/^frame=//p' "$tmp/frame")
    ratio=error
    if echo "$frame" | /usr/bin/grep -Eq '^-?[0-9]+,-?[0-9]+,[0-9]+,[0-9]+$'; then
        sleep 1
        if screencapture -x -R"$frame" "$tmp/$mode.png" 2>"$tmp/error"; then
            ratio=$(python3 -I scripts/png-magenta.py "$tmp/$mode.png") || ratio=error
        fi
    fi
    wait "$pid" || :
    pid=
    echo "mode=$mode magenta_ratio=$ratio"
    if [ "$mode" = readonly ]; then control=$ratio; else protected=$ratio; fi
done
python3 -I - "$control" "$protected" <<'PY'
import sys
try:
    control, protected = map(float, sys.argv[1:])
    result = 'invalid' if control < 0.5 else ('pass' if protected <= 0.001 else 'fail')
except ValueError:
    result = 'invalid'
print('capture_test=' + result)
sys.exit(0 if result == 'pass' else 1)
PY
