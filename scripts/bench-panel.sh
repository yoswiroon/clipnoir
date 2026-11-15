#!/bin/sh
# External focus check; intentionally does not build or activate the app.
set -eu

if [ "$#" -gt 1 ]; then
    echo 'Usage: scripts/bench-panel.sh [N] (positive integer, default 50)' >&2
    exit 1
fi
iterations=${1-50}
case "$iterations" in
    ''|*[!0-9]*) echo 'Error: N must be a positive integer.' >&2; exit 1 ;;
esac
if ! [ "$iterations" -gt 0 ] 2>/dev/null; then
    echo 'Error: N must be a positive integer.' >&2
    exit 1
fi

# Match Swift's decimal iteration count in the completion field.
iterations=$(printf '%s\n' "$iterations" | sed 's/^0*//')

repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
binary="$repo/build/Clipnoir.app/Contents/MacOS/Clipnoir"
if [ ! -x "$binary" ]; then
    echo 'Error: build/Clipnoir.app is missing or not executable. Run make app first.' >&2
    exit 1
fi

frontmost_name() {
    asn=$(/usr/bin/lsappinfo front 2>/dev/null) || return 1
    [ -n "$asn" ] || return 1
    info=$(/usr/bin/lsappinfo info -only name "$asn" 2>/dev/null) || return 1
    # lsappinfo emits a quoted LSDisplayName; keep names inside the script
    # except for the explicit baseline line below.
    name=$(printf '%s\n' "$info" | sed -n 's/^[[:space:]]*"LSDisplayName"[[:space:]]*=[[:space:]]*"\(.*\)"[[:space:]]*$/\1/p')
    [ -n "$name" ] || return 1
    printf '%s\n' "$name"
}

if ! before=$(frontmost_name); then
    echo 'Error: cannot read the frontmost app using lsappinfo; run in a logged-in GUI session.' >&2
    exit 1
fi
printf 'before=%s\n' "$before"

workdir=$(mktemp -d "$repo/build/bench-panel.XXXXXX")
bench_pid=
cleanup() {
    if [ -n "$bench_pid" ]; then
        kill "$bench_pid" 2>/dev/null || :
        wait "$bench_pid" 2>/dev/null || :
    fi
    rm -rf "$workdir"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

# Counts include the baseline, samples during the run, and the final sample.
frontmost_samples=0
frontmost_changed=0
clipnoir_frontmost=0
record_sample() {
    frontmost_samples=$((frontmost_samples + 1))
    if [ "$1" != "$before" ]; then
        frontmost_changed=$((frontmost_changed + 1))
    fi
    if [ "$1" = 'Clipnoir' ]; then
        clipnoir_frontmost=$((clipnoir_frontmost + 1))
    fi
}
record_sample "$before"

"$binary" --bench-panel "$iterations" >"$workdir/bench.out" 2>"$workdir/bench.err" &
bench_pid=$!
sampling_failed=0
while kill -0 "$bench_pid" 2>/dev/null; do
    if ! current=$(frontmost_name); then
        sampling_failed=1
        break
    fi
    record_sample "$current"
    sleep 0.05
done
bench_status=0
wait "$bench_pid" || bench_status=$?
bench_pid=
if after=$(frontmost_name); then
    record_sample "$after"
else
    sampling_failed=1
fi

# Require a complete run as well as a successful process exit: the executable
# can terminate normally after an incomplete benchmark or a hide timeout.
bench_line=$(sed -n '/^first_shown_ms=/p' "$workdir/bench.out")
if [ -n "$bench_line" ]; then
    printf '%s\n' "$bench_line"
fi
printf 'frontmost_samples=%s frontmost_changed=%s clipnoir_frontmost=%s\n' \
    "$frontmost_samples" "$frontmost_changed" "$clipnoir_frontmost"

if [ "$bench_status" -ne 0 ]; then
    echo "Error: panel benchmark exited with status $bench_status." >&2
    cat "$workdir/bench.err" >&2
    exit 1
fi
if ! printf '%s\n' "$bench_line" | grep -Eq "(^| )completed=$iterations/$iterations( |$)"; then
    echo 'Error: panel benchmark did not report all requested openings.' >&2
    exit 1
fi
if [ "$sampling_failed" -ne 0 ]; then
    echo 'Error: frontmost sampling failed; the focus check is incomplete.' >&2
    exit 1
fi
if [ "$clipnoir_frontmost" -ne 0 ]; then
    echo 'Error: Clipnoir became frontmost during the benchmark.' >&2
    exit 1
fi
