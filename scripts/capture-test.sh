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
control=error
target=unknown
icc=none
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
            if [ "$mode" = readonly ]; then
                # Calibrate in the display colour space stored by screencapture.
                if dominant=$(python3 -I scripts/png-magenta.py dominant "$tmp/$mode.png"); then
                    target=$(printf '%s\n' "$dominant" | sed -n 's/^target=\(#[0-9A-F]*\) share=.*$/\1/p')
                    ratio=$(printf '%s\n' "$dominant" | sed -n 's/^target=[^ ]* share=\([^ ]*\) icc=.*$/\1/p')
                    icc=$(printf '%s\n' "$dominant" | sed -n 's/^target=[^ ]* share=[^ ]* icc=//p')
                fi
            else
                ratio=$(python3 -I scripts/png-magenta.py ratio "$tmp/$mode.png" "$target") || ratio=error
            fi
        fi
    fi
    wait "$pid" || :
    pid=
    if [ "$mode" = readonly ]; then
        control=$ratio
        echo "mode=readonly target=$target icc=$icc magenta_ratio=$ratio"
    else
        protected=$ratio
        echo "mode=none magenta_ratio=$ratio"
    fi
done
python3 -I - "$control" "$protected" "$target" <<'PY'
import sys
try:
    control, protected = map(float, sys.argv[1:3])
    target = sys.argv[3]
    if len(target) != 7 or not target.startswith('#'):
        raise ValueError('invalid target')
    red, green, blue = (int(target[i:i + 2], 16) for i in (1, 3, 5))
    if red < 200 or green > 100 or blue < 200:
        raise ValueError('control is not magenta-like')
    result = 'invalid' if control < 0.5 else ('pass' if protected <= 0.001 else 'fail')
except ValueError:
    result = 'invalid'
print('capture_test=' + result)
sys.exit(0 if result == 'pass' else 1)
PY
