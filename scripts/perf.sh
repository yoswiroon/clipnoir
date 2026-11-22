#!/bin/sh
# See docs/SPEC.md §13 for the performance runbook and metric definitions.
set -eu
export LC_ALL=C

usage() {
    printf '%s\n' 'Usage: scripts/perf.sh [--launches N] [--warm-opens N] [--idle-opens N]' \
        '                       [--idle-seconds S] [--paste] [--reference-bare]' \
        'Defaults: 10 launches, 50 warm opens, 3 idle opens, 90 seconds between idle opens.' \
        'The idle verdict requires at least 90 seconds of idle time.' \
        'With --paste, focus a disposable TextEdit document when prompted. Clipnoir needs Accessibility access.'
}

launches=10
warm_opens=50
idle_opens=3
idle_seconds=90
reference_bare=0
paste=0
while [ "$#" -gt 0 ]; do
    case "$1" in
        --help|-h) usage; exit 0 ;;
        --reference-bare) reference_bare=1 ;;
        --paste) paste=1 ;;
        --launches|--warm-opens|--idle-opens|--idle-seconds)
            option=$1
            value=${2-}
            case "$value" in
                ''|*[!0-9]*) usage >&2; exit 2 ;;
            esac
            value=$(printf '%s\n' "$value" | sed 's/^0*//')
            if ! [ "${value:-0}" -ge 1 ] 2>/dev/null || ! [ "$value" -le 1000 ] 2>/dev/null; then
                usage >&2; exit 2
            fi
            case "$option" in
                --launches) launches=$value ;;
                --warm-opens) warm_opens=$value ;;
                --idle-opens) idle_opens=$value ;;
                --idle-seconds) idle_seconds=$value ;;
            esac
            shift ;;
        *) usage >&2; exit 2 ;;
    esac
    shift
done
if [ "$warm_opens" -lt 2 ] || [ "$idle_seconds" -gt 600 ]; then
    usage >&2; exit 2
fi

repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
binary="$repo/build/Clipnoir.app/Contents/MacOS/Clipnoir"
if [ ! -x "$binary" ]; then
    echo 'Run make app first. The release bundle is missing.' >&2
    exit 2
fi
if ! frontmost=$(/usr/bin/lsappinfo front 2>/dev/null) || [ -z "$frontmost" ]; then
    echo 'Run in an unlocked macOS GUI session.' >&2
    exit 2
fi

workdir=$(mktemp -d "$repo/build/perf.XXXXXX")
fixture="$workdir/history"
pid=
stop_fixture() {
    if [ -n "$pid" ]; then
        kill -KILL "$pid" 2>/dev/null || :
        wait "$pid" 2>/dev/null || :
        pid=
    fi
}
cleanup() {
    stop_fixture
    rm -rf -- "$workdir"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

start_fixture() {
    output=$1
    shift
    "$binary" "$@" >"$output" &
    pid=$!
}
wait_for_line() {
    attempts=$2
    while [ "$attempts" -gt 0 ]; do
        if [ -s "$output" ]; then
            matched_line=$(sed -n "/^$1/p" "$output")
            if [ -n "$matched_line" ]; then return 0; fi
        fi
        if ! kill -0 "$pid" 2>/dev/null; then break; fi
        attempts=$((attempts - 1))
        sleep "$3"
    done
    matched_line=$(sed -n "/^$1/p" "$output")
    [ -n "$matched_line" ]
}
finish_fixture() {
    status=0
    wait "$pid" || status=$?
    pid=
    [ "$status" -eq 0 ]
}
field() {
    awk -v key="$1" '{ for (i = 1; i <= NF; i++) if (index($i, key "=") == 1) print substr($i, length(key) + 2) }'
}
is_number() {
    awk -v n="$1" 'BEGIN { exit !(n ~ /^[0-9]+([.][0-9]+)?$/) }'
}

if ! "$binary" --seed-synthetic "$fixture" --count 500; then
    echo 'Could not seed the encrypted synthetic fixture.' >&2
    exit 2
fi
if [ "$paste" -eq 1 ]; then
    echo 'Focus an editable, disposable TextEdit document in the next 5 seconds and leave it in front for the run.' >&2
    sleep 5
fi

echo 'Discarding the first GUI launch of the bundle from the cold-launch sample.' >&2
start_fixture "$workdir/discarded" --bench-launch --data-dir "$fixture"
if ! wait_for_line 'launch_callback_ms=' 300 0.1 || ! finish_fixture; then
    echo 'The first fixture launch failed. Check that the bundle can launch in this GUI session.' >&2
    exit 2
fi

echo "Measuring $launches fresh fixture processes." >&2
callback_file="$workdir/callback"
history_file="$workdir/history-ready"
: >"$callback_file"
: >"$history_file"
capture_poll=
i=1
while [ "$i" -le "$launches" ]; do
    start_fixture "$workdir/launch" --bench-launch --data-dir "$fixture"
    if wait_for_line 'launch_callback_ms=' 300 0.1 && finish_fixture; then
        launch_line=$matched_line
        callback=$(printf '%s\n' "$launch_line" | field launch_callback_ms)
        history=$(printf '%s\n' "$launch_line" | field history_ready_ms)
        if [ "$(printf '%s\n' "$launch_line" | field items)" = 500 ] &&
            is_number "$callback" && is_number "$history"; then
            printf '%s\n' "$callback" >>"$callback_file"
            printf '%s\n' "$history" >>"$history_file"
            capture_poll=$(printf '%s\n' "$launch_line" | field capture_poll_ms)
        fi
    fi
    stop_fixture
    i=$((i + 1))
done

echo 'Measuring physical footprint 10 seconds after history is ready.' >&2
footprint_bytes=
footprint_source=
start_fixture "$workdir/footprint" --bench-launch --data-dir "$fixture" --sample-footprint
if wait_for_line 'launch_callback_ms=' 300 0.1 &&
    [ "$(printf '%s\n' "$matched_line" | field items)" = 500 ]; then
    sleep 10
    if wait_for_line 'physical_footprint_bytes=' 150 0.1; then
        self_bytes=$(printf '%s\n' "$matched_line" | field physical_footprint_bytes)
        footprint_bytes=$(/usr/bin/footprint --noCategories -f bytes -p "$pid" 2>/dev/null | awk '
            /^[[:space:]]*(Summary Footprint|Footprint|Physical footprint):/ {
                sub(/^[^:]*:[[:space:]]*/, ""); gsub(/,/, "")
                if (match($0, /^[0-9]+([[:space:]]*(bytes|B))?([[:space:]]|$)/)) {
                    printf "%.0f\n", $1; exit
                }
            }')
        if is_number "$footprint_bytes" && [ "$footprint_bytes" -gt 0 ]; then
            footprint_source=footprint
        elif is_number "$self_bytes" && [ "$self_bytes" -gt 0 ]; then
            footprint_bytes=$self_bytes
            footprint_source=process-ledger
        fi
        if ! finish_fixture; then footprint_source=; fi
    fi
fi
stop_fixture

run_panel() {
    file=$1
    count=$2
    seconds=$3
    bench_panel=$4
    set -- --bench-panel "$count"
    if [ "$bench_panel" = bare ]; then set -- "$@" --reference-bare
    else set -- "$@" --data-dir "$fixture"; fi
    if [ "$seconds" -gt 0 ]; then set -- "$@" --idle-seconds "$seconds"; fi
    start_fixture "$workdir/panel-run" "$@"
    run_ok=0
    if wait_for_line 'first_shown_ms=' "$((30 + count * (seconds + 2)))" 1 && finish_fixture; then
        run_ok=1
    fi
    stop_fixture
    awk -v warm="$((seconds == 0))" -v total="$count" -v ok="$run_ok" '
        /^sample=/ && (!warm || $1 != "sample=1") { print }
        /^first_shown_ms=/ { print "bench_ok=" ok, $0; report = 1 }
        END { if (!report) print "bench_ok=0 completed=0/" total }
    ' "$workdir/panel-run" >>"$file"
}

panels=clipnoir
if [ "$reference_bare" -eq 1 ]; then panels='clipnoir bare'; fi
for bench_panel in $panels; do
    echo "Measuring $warm_opens warm opens with $bench_panel." >&2
    run_panel "$workdir/$bench_panel.warm" "$warm_opens" 0 "$bench_panel"
done
round=1
while [ "$round" -le "$idle_opens" ]; do
    for bench_panel in $panels; do
        echo "Measuring $bench_panel after $idle_seconds seconds hidden ($round/$idle_opens)." >&2
        run_panel "$workdir/$bench_panel.idle" 1 "$idle_seconds" "$bench_panel"
    done
    round=$((round + 1))
done

paste_ms=
paste_detail=
if [ "$paste" -eq 1 ]; then
    start_fixture "$workdir/paste" --paste-test --data-dir "$fixture"
    if wait_for_line 'enter_to_post_ms=' 30 1 && finish_fixture; then
        paste_detail=$matched_line
        paste_ms=$(printf '%s\n' "$paste_detail" | field enter_to_post_ms)
    else
        stop_fixture
        echo 'Paste timing unavailable. Check Accessibility for the built bundle and focus an editable TextEdit document.' >&2
    fi
fi

failed=0
if [ -z "$footprint_source" ]; then
    footprint_value=
else
    footprint_value=$(awk -v bytes="$footprint_bytes" 'BEGIN { printf "%.9f", bytes / 1000000 }')
fi

row() {
    result=UNAVAILABLE
    if is_number "$3"; then
        if awk -v measured="$3" -v target="$4" -v comparison="$5" '
            BEGIN { exit !(comparison == "=" ? measured == target : measured < target) }'; then
            result=PASS
        else
            result=FAIL
        fi
    fi
    printf '%-43s %-38s %s\n' "$1" "$2" "$result"
    if [ "$result" != PASS ]; then failed=1; fi
}
launch_row() {
    if [ "$(wc -l <"$2" | tr -d '[:space:]')" = "$launches" ]; then
        stats=$(sort -n "$2" | awk -v total="$launches" '
            NR == int((total + 1) / 2) { p50 = $1 } END { printf "p50 %.3f / max %.3f ms", p50, $1 }')
        row "$1" "$stats" "$(sort -n "$2" | tail -n 1)" 500 '<'
    else
        row "$1" 'incomplete launch samples' '' 500 '<'
    fi
}
sample_stat() {
    sed -n '/^sample=/p' "$1" | field "$2" |
        awk '/^[0-9]+([.][0-9]+)?$/' | sort -n |
        awk -v percent="$3" '{
            values[NR] = $1
        } END {
            if (!NR) { print "-"; exit }
            rank = int((NR * percent + 99) / 100)
            print values[rank]
        }'
}
panel_row() {
    stats_file="$workdir/$1.$2"
    expected=$3
    shown=$(sample_stat "$stats_file" shown_ms 50)
    order=$(sample_stat "$stats_file" order_ms 50)
    gap=$(sample_stat "$stats_file" order_to_visible_ms 50)
    frame_p50=$(sample_stat "$stats_file" first_frame_ms 50)
    frame_p95=$(sample_stat "$stats_file" first_frame_ms 95)
    frame_max=$(sample_stat "$stats_file" first_frame_ms 100)
    visible_p50=$(sample_stat "$stats_file" visible_ms 50)
    visible_p95=$(sample_stat "$stats_file" visible_ms 95)
    visible_max=$(sample_stat "$stats_file" visible_ms 100)
    cpu=$(sample_stat "$stats_file" idle_cpu_ms 50)
    irq=$(sample_stat "$stats_file" idle_interrupt_wakeups 50)
    pkg=$(sample_stat "$stats_file" idle_package_wakeups 50)
    result=
    if [ "$1" = clipnoir ]; then
        if [ "$2" = idle ]; then
            metric='Hotkey → panel first frame, after ≥ 90 s idle: max < 200 ms'
            measured=$frame_max
            limit=200
            min_idle_ms=90000
        else
            metric='Hotkey → panel first frame, repeated opens: p50 < 50 ms'
            measured=$frame_p50
            limit=50
            min_idle_ms=0
        fi
        result=$(awk -v expected="$expected" -v measured="$measured" -v limit="$limit" \
            -v min_idle_ms="$min_idle_ms" -v requested_idle_ms="$((idle_seconds * 1000))" '
            {
                for (i = 1; i <= NF; i++) {
                    split($i, kv, "=")
                    fields[kv[1]] = kv[2]
                }
            }
            /^sample=/ {
                if (fields["first_frame_ms"] ~ /^[0-9]+([.][0-9]+)?$/ &&
                    (!min_idle_ms || fields["idle_ms"] + 0 >= min_idle_ms)) frames++
            }
            /^bench_ok=/ {
                if (!fields["bench_ok"] || fields["items"] != 500 || fields["focus_changes"]) invalid++
            }
            {
            for (key in fields) delete fields[key]
            }
            END {
                if (invalid || requested_idle_ms < min_idle_ms || frames != expected || measured == "-") print "UNAVAILABLE"
                else print (measured < limit ? "PASS" : "FAIL")
            }
        ' "$stats_file")
        if [ "$result" != PASS ]; then failed=1; fi
    elif [ "$2" = idle ]; then
        metric='macOS baseline (bare), idle'
    else
        metric='macOS baseline (bare), repeated opens'
    fi
    printf '%-63s %23s %27s %8s %8s %11s %10s %11s  %s\n' \
        "$metric" "$frame_p50/$frame_p95/$frame_max" "$visible_p50/$visible_p95/$visible_max" \
        "$shown" "$order" "$gap" "$cpu" "$irq/$pkg" "$result"
}

printf '\n%-43s %-38s %s\n' 'SPEC §13 metric / threshold' 'Observed' 'Result'
if [ -n "$footprint_value" ]; then
    footprint_display=$(awk -v mb="$footprint_value" 'BEGIN { printf "%.2f MB", mb }')
    row 'Idle physical footprint <40 MB' "$footprint_display ($footprint_source)" "$footprint_value" 40 '<'
else
    row 'Idle physical footprint <40 MB' 'unavailable' '' 40 '<'
fi
launch_row 'Cold launch → AppKit callback max <500 ms' "$callback_file"
launch_row 'Cold launch → history ready max <500 ms' "$history_file"
paste_display=${paste_ms:+"$paste_ms ms (post proxy)"}
if [ "$paste" -eq 0 ]; then paste_display='unavailable (use --paste)'; fi
row 'Return → ⌘V posted <100 ms' "${paste_display:-unavailable}" "$paste_ms" 100 '<'
row 'Capture poll configured at 500 ms' "${capture_poll:-unavailable} ms" "$capture_poll" 500 '='

printf '\nPanel timings (ms, except wakeup counts)\n'
printf '%-63s %23s %27s %8s %8s %11s %10s %11s  %s\n' \
    'Metric / threshold' 'First frame p50/p95/max' 'Visible p50/p95/max (info)' \
    'Shown' 'Order' 'Order→vis' 'Idle CPU' 'IRQ/PKG' 'Result'
for bench_panel in $panels; do
    panel_row "$bench_panel" warm "$((warm_opens - 1))"
    panel_row "$bench_panel" idle "$idle_opens"
done
if [ -n "$paste_detail" ]; then printf '\n%s\n' "$paste_detail"; fi
for bench_panel in $panels; do
    warm_file="$workdir/$bench_panel.warm"
    printf 'panel=%s mode=warm' "$bench_panel"
    for metric in pre_present_ms layout_ms results_ms placement_ms focus_ms dismiss_ms dismiss_call_ms full_reloads height_queries row_views; do
        printf ' %s_p50=%s' "$metric" "$(sample_stat "$warm_file" "$metric" 50)"
    done
    printf '\n'
    for mode in warm idle; do
        awk -v mode="$mode" -v panel="$bench_panel" '
            /^bench_ok=/ || (mode == "idle" && /^sample=/) { print "panel=" panel, "mode=" mode, $0 }
        ' "$workdir/$bench_panel.$mode"
    done
done
exit "$failed"
