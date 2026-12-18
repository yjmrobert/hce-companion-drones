#!/bin/bash
# Usage: run.sh <factorio dir> [more mod zips or folders...]
# Builds the mod and plays the test scenario headless with it and any other mods given.
set -eu
F=$(realpath "$1"); shift; T=$(realpath "$(dirname "$0")")
W=$(mktemp -d "${TMPDIR:-/tmp}/modtest.XXXX"); [ -n "${KEEP:-}" ] && echo "work folder $W" || trap 'rm -rf "$W"' EXIT
mkdir "$W/mods"
"$T/../build.sh" > /dev/null
NV=$(python3 -c 'import json,sys;j=json.load(open(sys.argv[1]));print(j["name"]+"_"+j["version"])' "$T/../info.json")
cp "$T/../dist/$NV.zip" "$W/mods/"
for m in "$@"; do
  if [ -d "$m" ]; then
    n=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]+"/info.json"))["name"])' "$m")
    cp -r "$m" "$W/mods/$n"; rm -rf "$W/mods/$n/.git" "$W/mods/$n/dist" "$W/mods/$n/tests"
  else cp "$m" "$W/mods/"; fi
done
ln -s "$T/drone-tests" "$W/mods/drone-tests"
printf '[path]\nread-data=%s/data\nwrite-data=%s\n' "$F" "$W" > "$W/config.ini"
set +e
nice "$F/bin/x64/factorio" -c "$W/config.ini" --mod-directory "$W/mods" --test-scenario drone-tests/play --test-ticks "${TICKS:-7000}" > "$W/out" 2>&1
rc=$?
grep -E '\[test\]|Error|rror while|^\s+__|stack traceback|attempt to|nil value' "$W/out" | cut -c1-400 | head -80
echo "$(grep -c '\[test\] PASS' "$W/out") passed, $(grep -c '\[test\] FAIL' "$W/out") failed, exit=$rc"; exit $rc
