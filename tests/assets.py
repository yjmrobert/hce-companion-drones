#!/usr/bin/env python3
"""Usage: assets.py <factorio dir> <mod zip>

A headless server never opens images or sounds, so a wrong size or a missing
file only fails in a player's game. This dumps the prototypes with and without
the mod and checks every image and sound:
  - files in the mod must exist, and images must be large enough
  - files of the game must be ones the game uses itself, with the same or a
    smaller area (the headless download has no images to measure)
"""
import json, math, os, re, struct, subprocess, sys, tempfile, zipfile

GAME = ("base", "elevated-rails", "quality", "recycler", "space-age")
PATH = re.compile(r"^__([^/]+)__/(.+\.(?:png|jpg|ogg|wav|bnvib))$")
factorio, mod_zip = os.path.realpath(sys.argv[1]), os.path.realpath(sys.argv[2])
zf = zipfile.ZipFile(mod_zip)
root = zf.namelist()[0].split("/")[0]
mod = json.loads(zf.read(root + "/info.json"))["name"]


def dump(with_mod):
    with tempfile.TemporaryDirectory() as w:
        os.mkdir(w + "/mods")
        names = list(GAME) + ([mod] if with_mod else [])
        if with_mod:
            os.symlink(mod_zip, f"{w}/mods/{os.path.basename(mod_zip)}")
        json.dump({"mods": [{"name": n, "enabled": True} for n in names]}, open(w + "/mods/mod-list.json", "w"))
        open(w + "/config.ini", "w").write(f"[path]\nread-data={factorio}/data\nwrite-data={w}\n")
        r = subprocess.run([factorio + "/bin/x64/factorio", "-c", w + "/config.ini", "--mod-directory", w + "/mods", "--dump-data"], capture_output=True, text=True)
        out = w + "/script-output/data-raw-dump.json"
        if not os.path.exists(out):
            sys.exit("data dump failed:\n" + r.stdout[-3000:])
        return json.load(open(out))


def num(t, *keys, default=1):
    for k in keys:
        if isinstance(t.get(k), (int, float)):
            return t[k]
    return default


def uses(t, where, ctx):
    """Yields (file, needed width, needed height, where) for everything below t."""
    if isinstance(t, list):
        for i, v in enumerate(t):
            yield from uses(v, f"{where}[{i}]", ctx)
        return
    if not isinstance(t, dict):
        return
    # Counts may sit on the parent of a list of layers.
    ctx = {**ctx, **{k: t[k] for k in ("frame_count", "direction_count", "variation_count", "line_length") if isinstance(t.get(k), (int, float))}}
    size = t.get("size")
    sw, sh = (size if isinstance(size, list) else (size, size)) if size else (None, None)
    w, h = t.get("width", sw), t.get("height", sh)
    files = t.get("filenames") or ([t["filename"]] if isinstance(t.get("filename"), str) else [])
    if isinstance(files, list):
        files = [f for f in files if isinstance(f, str)]
        pos = t.get("position") or [t.get("x", 0), t.get("y", 0)]
        if files and all(isinstance(v, (int, float)) for v in (w, h)):
            own = {**t}
            frames = num(own, "frame_count") * num(own, "direction_count") * num(own, "variation_count")
            line = num(own, "line_length", default=0) or frames
            if len(files) > 1 and "lines_per_file" in t:
                lines = t["lines_per_file"]
                if frames > line * lines * len(files):
                    yield files[0], math.inf, math.inf, f"{where}: {frames} frames do not fit in {len(files)} files"
                for i, f in enumerate(files):
                    left = frames - i * line * lines
                    if left > 0:
                        yield f, pos[0] + w * min(line, left), pos[1] + h * min(lines, math.ceil(left / line)), where
                files = []
            for f in files:
                n = 1 if len(files) > 1 else frames
                yield f, pos[0] + w * min(line, n), pos[1] + h * math.ceil(n / line), where
        else:
            for f in files:
                yield f, 0, 0, where
    for k, v in t.items():
        if k in ("filename", "filenames"):
            continue
        if isinstance(v, str) and (PATH.match(v) or k.endswith("icon") and v.startswith("__")):
            side = t.get(k + "_size", 64) if k.endswith("icon") else 0
            yield v, side, side, f"{where}.{k}"
        else:
            yield from uses(v, f"{where}.{k}", ctx)


vanilla = {}
for f, w, h, _ in uses(dump(False), "", {}):
    if w != math.inf:
        a = vanilla.get(f, (0, 0))
        vanilla[f] = (max(a[0], w), max(a[1], h))

found = list(uses(dump(True), "", {}))
for n in zf.namelist():
    if n.endswith(".lua"):
        for i, line in enumerate(zf.read(n).decode("utf-8", "replace").splitlines(), 1):
            for s in re.findall(r"""["'](__[^"']+\.(?:png|jpg|ogg|wav))["']""", line.split("--")[0]):
                found.append((s, 0, 0, f"{n[len(root)+1:]}:{i}"))

problems, checked = {}, set()
for f, w, h, where in found:
    m = PATH.match(f)
    if not m:
        problems.setdefault((f, "is not a valid path"), where); continue
    checked.add(f)
    if m[1] == mod:
        try:
            head = zf.read(f"{root}/{m[2]}")[:24]
        except KeyError:
            problems.setdefault((f, "is missing from the mod"), where); continue
        have = struct.unpack(">II", head[16:24]) if f.endswith(".png") else (math.inf, math.inf)
    elif f in vanilla:
        have = vanilla[f]
    else:
        problems.setdefault((f, "is not a file the game uses"), where); continue
    if w > have[0] or h > have[1]:
        problems.setdefault((f, f"needs {w}x{h}, has {have[0]}x{have[1]}"), where)

print(f"{len(checked)} images and sounds checked, {len(problems)} problems")
for (f, why), where in sorted(problems.items()):
    print(f"::error::{f} {why} (at {where.lstrip('.')})")
sys.exit(bool(problems))
