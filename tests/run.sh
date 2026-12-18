#!/bin/bash
# Usage: run.sh <factorio dir> [more mod zips or folders...]
# Plays the test scenario headless with this mod and any others given.
set -eu
F=$(realpath "$1"); shift; T=$(realpath "$(dirname "$0")")
W=$(mktemp -d "${TMPDIR:-/tmp}/dronetest.XXXX"); [ -n "${KEEP:-}" ] && echo "work folder $W" || trap 'rm -rf "$W"' EXIT
mkdir "$W/mods"
cp -r "$T/.." "$W/mods/Companion_Drones"; rm -rf "$W/mods/Companion_Drones/.git" "$W/mods/Companion_Drones/tests"
for m in "$@"; do
  if [ -d "$m" ]; then
    n=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]+"/info.json"))["name"])' "$m")
    cp -r "$m" "$W/mods/$n"; rm -rf "$W/mods/$n/.git"
  else cp "$m" "$W/mods/"; fi
done
ln -s "$T/drone-tests" "$W/mods/drone-tests"
printf '[path]\nread-data=%s/data\nwrite-data=%s\n' "$F" "$W" > "$W/config.ini"
set +e
nice "$F/bin/x64/factorio" -c "$W/config.ini" --mod-directory "$W/mods" --test-scenario drone-tests/play --test-ticks "${TICKS:-7000}" > "$W/out" 2>&1
rc=$?
grep -E 'drone-test|Error|rror while|^\s+__|stack traceback|attempt to|doesn.t|Unknown|nil value' "$W/out" | cut -c1-400 | head -${LINES_MAX:-80}
echo "exit=$rc"; exit $rc
