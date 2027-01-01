#!/bin/bash
# Measures commits on every attached phone at once: phone.sh <quick|full|cold|still|ride|parts> <sha>...
# Each commit is built from `git archive` with the stand of the current tree on top, under the
# package com.superyarik.bukhankalab.perf, installed, run and removed again. CSV and logs go to
# ../gfx-runs/ beside the repository. PHONE=<model> picks one phone; PERF_VIEWS=A,F the views;
# PERF_LIMITS=60,30,60 makes a quick run measure every view at each of these frame limits;
# PERF_SETTLE and PERF_SPAN are the seconds before and of a quick measurement (0 and 3).
# PERF_PARTS=all,no_shadow,all is the list of `parts` (words of _leave_out in graphics_stand.gd, a+b for two at once).
# PERF_PROFILE=balanced changes the graphics of the running game first. `ride` drives the bus route PERF_ROUTE (1)
# for PERF_MINUTES (15), a row for every PERF_SPAN seconds (60), PERF_CAP sets a frame limit for it.
# A phone that is off or locked ends the run with code 2: the script never unlocks it.
set -u
ADB="${ADB:-$HOME/Library/Android/sdk/platform-tools/adb}"
TOOLS="${BUILD_TOOLS:-$HOME/Library/Android/sdk/build-tools/36.1.0}"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
PKG=com.superyarik.bukhankalab.perf
WARM_LIMIT=360 # tenths of a degree: a run starts at or below this battery temperature
WARM_WAIT=${WARM_WAIT:-300} # seconds to wait for it, then the run starts anyway

die() { echo "phone.sh: $*" >&2; exit "${CODE:-1}"; }
[ $# -ge 2 ] || die "usage: phone.sh <quick|full|cold|still|ride|parts> <sha>..."
MODE=$1; shift
case "$MODE" in quick|full|cold|still|ride|parts) ;; *) die "unknown mode $MODE";; esac
REPO=$(cd "$(dirname "$0")/../.." && pwd)
WORK=$(dirname "$REPO")
BUILD_HOME="${BUILD_HOME:-$WORK/build-home}"
RUNS="$WORK/gfx-runs"
mkdir -p "$RUNS"
TMP=$(mktemp -d)

# From the host's list: PHONE must not send a single command to the other phones.
model() { "$ADB" devices -l | awk -v serial="$1" '$1==serial { for (i=2;i<=NF;i++) if (sub(/^model:/,"",$i)) print $i }'; }
temperature() { "$ADB" -s "$1" shell dumpsys battery | awk '/^  temperature:/{print $2+0; exit}'; }
system_server() { "$ADB" -s "$1" shell pidof system_server 2>/dev/null | tr -d '\r'; }
# restarted <serial> <model> <pid before>: true when the phone must be left alone: a new system_server means
# that Android restarted on it, no answer at all that it cannot be reached. The Android export stops the adb
# server and the phone may stay offline after that, so a silent phone gets one reconnect and some seconds.
restarted() {
    local now waited=0
    now=$(system_server "$1")
    if [ -z "$now" ]; then
        "$ADB" reconnect offline >/dev/null 2>&1
        while [ -z "$now" ] && [ $waited -lt ${RECONNECT_WAIT:-20} ]; do
            sleep 1; waited=$((waited+1)); now=$(system_server "$1")
        done
    fi
    [ "$now" = "$3" ] && return 1
    if [ -z "$now" ]; then echo "$2: not reachable" >&2; else echo "$2: Android restarted" >&2; fi
}
celsius() { awk -v t="$1" 'BEGIN{printf "%.1f", t/10}'; }
remove() { "$ADB" -s "$1" shell pm uninstall --user 0 $PKG >/dev/null 2>&1; }

SERIALS=""
for serial in $("$ADB" devices | awk 'NR>1 && $2=="device"{print $1}'); do
    name=$(model "$serial")
    [ -n "$name" ] || die "a phone does not answer to adb"
    [ -n "${PHONE:-}" ] && [ "$name" != "$PHONE" ] && continue
    "$ADB" -s "$serial" shell dumpsys power | grep -q 'mWakefulness=Awake' || CODE=2 die "$name: the screen is off; wake the phone and run again"
    "$ADB" -s "$serial" shell dumpsys window | grep -Eq 'mDreamingLockscreen=true|isKeyguardShowing=true' && CODE=2 die "$name: the screen is locked; unlock the phone and run again"
    SERIALS="$SERIALS $serial"
done
[ -n "$SERIALS" ] || CODE=2 die "no phone${PHONE:+ $PHONE} in adb devices"
PHONES=$SERIALS # for the cleanup; SERIALS loses the phones that the next commit must not use
JOBS=""         # <pid>=<serial> of the measurements that run now

# A phone on which an install failed, Android restarted or that is gone: no further command, the cleanup included.
drop() { : > "$TMP/dropped.$1"; }

cleanup() {
    local job pid serial
    trap '' INT TERM
    # An interrupted run: the jobs would go on talking to the phones. Each one is stopped, then ended with its
    # children (the logcat reader, an install), so that it cannot start another command in between.
    for job in $JOBS; do
        pid=${job%%=*}
        kill -STOP "$pid" && pkill -TERM -P "$pid"
        kill -TERM "$pid"; kill -CONT "$pid"
        wait "$pid"
    done 2>/dev/null
    for serial in $PHONES; do
        [ -e "$TMP/dropped.$serial" ] && continue
        [ -s "$TMP/system.$serial" ] && restarted "$serial" "$(model "$serial")" "$(cat "$TMP/system.$serial")" && continue
        remove "$serial"
    done
    rm -rf "$TMP"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# build <sha> -> $TMP/<sha>.apk
build() {
    local sha=$1 copy="$TMP/copy"
    rm -rf "$copy"; mkdir -p "$copy"
    git -C "$REPO" archive "$sha" | tar -x -C "$copy" || return 1
    mkdir -p "$copy/tools/perf"
    cp "$REPO"/tools/perf/graphics_* "$copy/tools/perf/"
    # The revision of the stand, the same hash as graphics_route.gd makes; it shows an uncommitted stand too.
    local stand
    stand=$(cd "$copy/tools/perf" && cat graphics_route.gd graphics_stand.gd graphics_stand.tscn graphics_views.json | shasum -a 256 | cut -c1-8)
    echo "stand $stand"
    printf '{"mode":"%s","sha":"%s","stand":"%s","views":"%s","limits":"%s","settle":"%s","span":"%s","profile":"%s","route":"%s","minutes":"%s","cap":"%s","parts":"%s"}\n' "$MODE" "$sha" "$stand" "${PERF_VIEWS:-all}" "${PERF_LIMITS:-}" "${PERF_SETTLE:-}" "${PERF_SPAN:-}" "${PERF_PROFILE:-}" "${PERF_ROUTE:-1}" "${PERF_MINUTES:-}" "${PERF_CAP:-0}" "${PERF_PARTS:-}" > "$copy/tools/perf/graphics_options.json"
    python3 - "$copy" "$PKG" <<'PY' || return 1
import pathlib, re, sys
root, package = pathlib.Path(sys.argv[1]), sys.argv[2]
def swap(text, pattern, line):
    text, count = re.subn(pattern, lambda _: line, text, count=1, flags=re.M)
    if count != 1: sys.exit("phone.sh: not found in the copy: " + pattern)
    return text
project = root / "project.godot"
project.write_text(swap(project.read_text(), r'^run/main_scene=.*$', 'run/main_scene="res://tools/perf/graphics_stand.tscn"'))
presets = root / "export_presets.cfg"
head, mark, tail = presets.read_text().partition("[preset.1]") # the Android preset is the first one
head = swap(head, r'^exclude_filter=.*$', 'exclude_filter="tests/*,docs/*,launchers/*,README.md,tools/android/*,tools/desktop/*"')
head = swap(head, r'^include_filter=.*$', 'include_filter="tools/perf/*.json"')
head = swap(head, r'^package/unique_name=.*$', 'package/unique_name="%s"' % package)
head = swap(head, r'^package/name=.*$', 'package/name="Буханка замер"')
head = swap(head, r'^package/signed=.*$', 'package/signed=false')
presets.write_text(head + mark + tail)
PY
    HOME="$BUILD_HOME" "$GODOT" --headless --path "$copy" --import > "$TMP/import.log" 2>&1 || { tail -20 "$TMP/import.log"; return 1; }
    HOME="$BUILD_HOME" "$GODOT" --headless --path "$copy" --install-android-build-template --export-release "Android" "$TMP/raw.apk" > "$TMP/export.log" 2>&1
    [ -s "$TMP/raw.apk" ] || { tail -30 "$TMP/export.log"; return 1; }
    "$TOOLS/zipalign" -f -P 16 4 "$TMP/raw.apk" "$TMP/$sha.apk" || return 1
    # No .idsig and no incremental install: that kind restarted Android on the S21 FE twice and feeds blocks over USB while the game runs.
    "$TOOLS/apksigner" sign --v4-signing-enabled false --ks "$HOME/.android/debug.keystore" --ks-pass pass:android --ks-key-alias androiddebugkey "$TMP/$sha.apk" || return 1
    rm -rf "$copy" "$TMP/raw.apk"
}

# frames_script: runs on the phone once a second until the game is gone. The layer gets a new number every start.
frames_script() {
    cat <<SH
layer=; i=0
while [ \$i -lt 2700 ]; do
    [ -n "\$layer" ] || layer=\$(dumpsys SurfaceFlinger --list | grep -F 'SurfaceView[$PKG/' | grep -F '(BLAST)' | head -n 1 | sed 's/^RequestedLayerState{//; s/ parentId=.*//')
    [ -n "\$layer" ] && { echo DUMP; dumpsys SurfaceFlinger --latency "\$layer"; }
    i=\$((i+1)); sleep 1
    [ \$i -lt 30 ] || pidof $PKG >/dev/null || break
done
SH
}

# launch <serial> <log> <csv> <tag>: one start of the installed build, rows appended to the CSV
launch() {
    local serial=$1 log=$2 csv=$3 tag=$4 seen=0 count row temp waited=0 limit=2700 reader status=1
    local lines snapshot announced gone="" frames="${log%.log}.frames.txt" marks="${log%.log}.marks.txt" marker poller
    "$ADB" -s "$serial" shell am force-stop $PKG
    "$ADB" -s "$serial" shell logcat -c # unlike `adb logcat`, a shell command never waits for a gone phone
    "$ADB" -s "$serial" logcat -v raw -s "godot:*" > "$log" &
    reader=$!
    "$ADB" -s "$serial" logcat -v monotonic -s "godot:*" > "$marks" 2>/dev/null & # it warns that dmesg is closed
    marker=$!
    "$ADB" -s "$serial" shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
    # The frames the screen has shown: SurfaceFlinger keeps the last 127 (1.4 s at 90 FPS), read only.
    "$ADB" -s "$serial" shell "$(frames_script)" > "$frames" 2>/dev/null &
    poller=$!
    while [ $waited -lt $limit ]; do
        sleep 5; waited=$((waited+5))
        # One snapshot of the complete lines: rows and GFX_DONE come from the same reading, while the log grows.
        lines=$(wc -l < "$log")
        snapshot=$(awk -v n="$lines" 'NR<=n' "$log" | tr -d '\r')
        count=$(printf '%s\n' "$snapshot" | grep -c '^GFX_ROW,')
        if [ "$count" -gt "$seen" ]; then
            # The temperature of a row is the one read when the row arrives.
            temp=$(celsius "$(temperature "$serial")")
            printf '%s\n' "$snapshot" | grep '^GFX_ROW,' | tail -n +$((seen+1)) | while IFS= read -r row; do
                row=${row#GFX_ROW,}
                # battery_c (column 23) is still empty; a cold run is tagged in the notes.
                echo "$row" | awk -F, -v OFS=, -v tag="$tag" -v temp="$temp" 'tag!=""{$20=($20=="" ? tag : $20";"tag)} {$23=temp; print}' >> "$csv"
            done
            seen=$count
        fi
        announced=$(printf '%s\n' "$snapshot" | sed -n 's/^GFX_DONE,rows=\([0-9]*\).*/\1/p')
        if [ -n "$announced" ]; then
            if [ "$announced" -eq "$seen" ]; then
                status=0
            else
                echo "$serial: $announced rows announced, $seen in $csv" >&2
            fi
            break
        fi
        printf '%s\n' "$snapshot" | grep -Eq '^GFX_ERROR|SCRIPT ERROR|SHADER ERROR' && break
        # The app has gone: read the log once more, its last lines may still be on the way.
        [ -n "$gone" ] && break
        [ $waited -ge 30 ] && ! "$ADB" -s "$serial" shell pidof $PKG >/dev/null && gone=1
    done
    kill $reader $marker $poller 2>/dev/null; wait $reader $marker $poller 2>/dev/null
    "$ADB" -s "$serial" shell am force-stop $PKG
    python3 -I "$REPO/tools/perf/shown.py" "$marks" "$frames" "$csv" "${log%.log}.shown.csv" ||
        echo "$serial: no shown intervals, see $frames" >&2
    return $status
}

# measure <serial> <sha>: install, wait for the battery, run, remove
measure() {
    local serial=$1 sha=$2 name base waited=0 temp status=0 system
    name=$(model "$serial")
    [ -n "$name" ] || { echo "a phone does not answer to adb" >&2; return 1; }
    base="$RUNS/$(date +%m%d-%H%M%S)-${sha:0:7}-$MODE-$name"
    system=$(system_server "$serial")
    [ -n "$system" ] || { echo "$name: no system_server" >&2; drop "$serial"; return 3; }
    echo "$system" > "$TMP/system.$serial"
    remove "$serial"
    "$ADB" -s "$serial" install --no-incremental --user 0 "$TMP/$sha.apk" > "$base.install.log" 2>&1 || status=1
    restarted "$serial" "$name" "$system" && { drop "$serial"; return 3; }
    [ $status -eq 0 ] || { echo "$name: install failed, the phone is left alone for the rest of the run" >&2; cat "$base.install.log" >&2; drop "$serial"; return 3; }
    temp=$(temperature "$serial")
    while [ -n "$temp" ] && [ "$temp" -gt $WARM_LIMIT ] && [ $waited -lt $WARM_WAIT ]; do
        sleep 15; waited=$((waited+15)); temp=$(temperature "$serial")
    done
    [ -n "$temp" ] || { echo "$name: not reachable" >&2; drop "$serial"; return 3; }
    echo "$name: $MODE ${sha:0:7}, battery $(celsius "$temp") C after $waited s of waiting"
    echo "version,sha,device,os,renderer,resolution,profile,scene,run,frames,p50_ms,p95_ms,p99_ms,over_33_pct,over_50_pct,draw_calls_p95,primitives_p95,memory_mb,first_drive_ms,notes,max_ms,build_world_ms,battery_c,mean_ms" > "$base.csv"
    if [ "$MODE" = cold ]; then
        "$ADB" -s "$serial" shell pm clear --user 0 $PKG >/dev/null
        launch "$serial" "$base.cold.log" "$base.csv" cold || status=1
        restarted "$serial" "$name" "$system" && { drop "$serial"; return 3; }
        launch "$serial" "$base.warm.log" "$base.csv" warm || status=1
    else
        launch "$serial" "$base.log" "$base.csv" "" || status=1
    fi
    restarted "$serial" "$name" "$system" && { drop "$serial"; return 3; }
    remove "$serial"
    if [ $status -ne 0 ]; then
        echo "$name: FAILED, see $base*.log" >&2
    else
        echo "$name: $(($(wc -l < "$base.csv")-1)) rows, $(grep -c 'INVALID' "$base.csv") invalid -> $base.csv"
    fi
    return $status
}

failed=0
for wanted in "$@"; do
    sha=$(git -C "$REPO" rev-parse --verify "$wanted^{commit}") || die "no commit $wanted"
    sha=${sha:0:7}
    echo "building $sha for $MODE"
    build "$sha" || die "build of $sha failed"
    "$ADB" start-server >/dev/null 2>&1 # the Android export stops the adb server when it ends
    for serial in $SERIALS; do
        measure "$serial" "$sha" &
        JOBS="$JOBS $!=$serial"
    done
    SERIALS="" # a dropped phone gets no next commit
    for job in $JOBS; do
        wait "${job%%=*}"; status=$?
        [ $status -eq 0 ] || failed=1
        [ $status -eq 3 ] || SERIALS="$SERIALS ${job#*=}"
    done
    JOBS=""
    [ -n "$SERIALS" ] || break
done
exit $failed
