#!/bin/bash
# Measures commits on every attached phone at once: phone.sh <quick|full|cold|still> <sha>...
# Each commit is built from `git archive` with the stand of the current tree on top, under the
# package com.superyarik.bukhankalab.perf, installed, run and removed again. CSV and logs go to
# ../gfx-runs/ beside the repository. PHONE=<model> picks one phone; PERF_VIEWS=A,F the views.
# A phone that is off or locked ends the run with code 2: the script never unlocks it.
set -u
ADB="${ADB:-$HOME/Library/Android/sdk/platform-tools/adb}"
TOOLS="${BUILD_TOOLS:-$HOME/Library/Android/sdk/build-tools/36.1.0}"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
PKG=com.superyarik.bukhankalab.perf
WARM_LIMIT=360 # tenths of a degree: a run starts at or below this battery temperature
WARM_WAIT=300  # seconds to wait for it, then the run starts anyway

die() { echo "phone.sh: $*" >&2; exit "${CODE:-1}"; }
[ $# -ge 2 ] || die "usage: phone.sh <quick|full|cold|still> <sha>..."
MODE=$1; shift
case "$MODE" in quick|full|cold|still) ;; *) die "unknown mode $MODE";; esac
REPO=$(cd "$(dirname "$0")/../.." && pwd)
WORK=$(dirname "$REPO")
BUILD_HOME="${BUILD_HOME:-$WORK/build-home}"
RUNS="$WORK/gfx-runs"
mkdir -p "$RUNS"
TMP=$(mktemp -d)

# From the host's list: PHONE must not send a single command to the other phones.
model() { "$ADB" devices -l | awk -v serial="$1" '$1==serial { for (i=2;i<=NF;i++) if (sub(/^model:/,"",$i)) print $i }'; }
temperature() { "$ADB" -s "$1" shell dumpsys battery | awk '/^  temperature:/{print $2+0; exit}'; }
system_server() { "$ADB" -s "$1" shell pidof system_server | tr -d '\r'; }
# restarted <serial> <model> <pid before>: a new system_server means that Android restarted on the phone
restarted() {
    [ "$(system_server "$1")" = "$3" ] && return 1
    echo "$2: Android restarted" >&2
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

cleanup() {
    for serial in $SERIALS; do remove "$serial"; done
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
    printf '{"mode":"%s","sha":"%s","views":"%s"}\n' "$MODE" "$sha" "${PERF_VIEWS:-all}" > "$copy/tools/perf/graphics_options.json"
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

# launch <serial> <log> <csv> <tag>: one start of the installed build, rows appended to the CSV
launch() {
    local serial=$1 log=$2 csv=$3 tag=$4 seen=0 count row temp waited=0 limit=2700 reader status=1
    "$ADB" -s "$serial" shell am force-stop $PKG
    "$ADB" -s "$serial" logcat -c
    "$ADB" -s "$serial" logcat -v raw -s "godot:*" > "$log" &
    reader=$!
    "$ADB" -s "$serial" shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
    while [ $waited -lt $limit ]; do
        sleep 5; waited=$((waited+5))
        # The temperature of a row is the one read when the row arrives.
        count=$(grep -c '^GFX_ROW,' "$log")
        if [ "$count" -gt "$seen" ]; then
            temp=$(celsius "$(temperature "$serial")")
            grep '^GFX_ROW,' "$log" | tail -n +$((seen+1)) | tr -d '\r' | while IFS= read -r row; do
                row=${row#GFX_ROW,}
                # battery_c is the last column and still empty; a cold run is tagged in the notes.
                echo "$row$temp" | awk -F, -v OFS=, -v tag="$tag" 'tag!=""{$20=($20=="" ? tag : $20";"tag)} {print}' >> "$csv"
            done
            seen=$count
        fi
        grep -q '^GFX_DONE' "$log" && { status=0; break; }
        grep -Eq '^GFX_ERROR|SCRIPT ERROR|SHADER ERROR' "$log" && break
        [ $waited -ge 30 ] && ! "$ADB" -s "$serial" shell pidof $PKG >/dev/null && break
    done
    kill $reader 2>/dev/null; wait $reader 2>/dev/null
    "$ADB" -s "$serial" shell am force-stop $PKG
    return $status
}

# measure <serial> <sha>: install, wait for the battery, run, remove
measure() {
    local serial=$1 sha=$2 name base waited=0 temp status=0 system
    name=$(model "$serial")
    [ -n "$name" ] || { echo "a phone does not answer to adb" >&2; return 1; }
    base="$RUNS/$(date +%m%d-%H%M%S)-${sha:0:7}-$MODE-$name"
    system=$(system_server "$serial")
    [ -n "$system" ] || { echo "$name: no system_server" >&2; return 3; }
    remove "$serial"
    "$ADB" -s "$serial" install --no-incremental --user 0 "$TMP/$sha.apk" > "$base.install.log" 2>&1 || status=1
    restarted "$serial" "$name" "$system" && return 3
    [ $status -eq 0 ] || { echo "$name: install failed, the phone is left alone for the rest of the run" >&2; cat "$base.install.log" >&2; return 3; }
    temp=$(temperature "$serial")
    while [ "$temp" -gt $WARM_LIMIT ] && [ $waited -lt $WARM_WAIT ]; do
        sleep 15; waited=$((waited+15)); temp=$(temperature "$serial")
    done
    echo "$name: $MODE ${sha:0:7}, battery $(celsius "$temp") C after $waited s of waiting"
    echo "version,sha,device,os,renderer,resolution,profile,scene,run,frames,p50_ms,p95_ms,p99_ms,over_33_pct,over_50_pct,draw_calls_p95,primitives_p95,memory_mb,first_drive_ms,notes,max_ms,build_world_ms,battery_c" > "$base.csv"
    if [ "$MODE" = cold ]; then
        "$ADB" -s "$serial" shell pm clear --user 0 $PKG >/dev/null
        launch "$serial" "$base.cold.log" "$base.csv" cold || status=1
        launch "$serial" "$base.warm.log" "$base.csv" warm || status=1
    else
        launch "$serial" "$base.log" "$base.csv" "" || status=1
    fi
    restarted "$serial" "$name" "$system" && return 3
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
    jobs_list=""
    for serial in $SERIALS; do
        measure "$serial" "$sha" &
        jobs_list="$jobs_list $!=$serial"
    done
    SERIALS="" # a phone whose install failed gets no further command, the cleanup included
    for job in $jobs_list; do
        wait "${job%%=*}"; status=$?
        [ $status -eq 0 ] || failed=1
        [ $status -eq 3 ] || SERIALS="$SERIALS ${job#*=}"
    done
    [ -n "$SERIALS" ] || break
done
exit $failed
