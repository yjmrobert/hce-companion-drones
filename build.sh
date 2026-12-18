#!/bin/bash
# Packs the mod into dist/<name>_<version>.zip. The mod's files sit at the top of this repository.
set -eu
cd "$(dirname "$0")"
NV=$(python3 -c 'import json;j=json.load(open("info.json"));print(j["name"]+"_"+j["version"])')
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p dist "$T/$NV"
tar -c --exclude=./.git --exclude=./.gitignore --exclude=./.github --exclude=./dist --exclude=./tests --exclude=./scripts --exclude=./build.sh --exclude=./portal-description.md . | tar -x -C "$T/$NV"
rm -f "dist/$NV.zip"; (cd "$T" && python3 -m zipfile -c "$NV.zip" "$NV"); mv "$T/$NV.zip" dist/; ls -l "dist/$NV.zip"
