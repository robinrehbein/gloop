#!/usr/bin/env python3
"""Rebuilds src/visual/stage_stock.tres: what each phase loads while it is being built.

    python3 tools/stage_stock/collect.py [path of godot]
"""
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GODOT = sys.argv[1] if len(sys.argv) > 1 else "godot"
STAGES = ["ui/main_menu", "editor/unified_editor"] + [
    f"stages/{s}/{s}_stage" for s in ("cell", "creature", "tribal", "civ", "space", "raid")]
KINDS = {"glb", "png", "jpg", "webp", "svg", "ttf", "otf", "res", "tres", "tscn", "gdshader", "ogg", "wav", "mp3"}


def loads(stage: str) -> tuple[str, list[str]]:
    script = f"res://src/{stage}.gd"
    run = subprocess.run(
        [GODOT, "--verbose", "--headless", "--path", str(ROOT), "-s", "res://tools/stage_stock/start.gd", "--", script],
        capture_output=True, text=True, timeout=110)
    _, begun, rest = run.stdout.partition("@@BEGIN")
    if not begun:
        sys.exit(f"{stage}: phase did not start\n{run.stderr[-2000:]}")
    found = []
    for path in re.findall(r"^Loading resource: (res://\S+)", rest, re.M):
        # Imported files come along with their original, generated parts have no file of their own.
        if path.rsplit(".", 1)[-1] in KINDS and "/.godot/" not in path and path not in found:
            found.append(path)
    return script, found


def main() -> None:
    with ThreadPoolExecutor(2) as pool:
        needs = dict(pool.map(loads, STAGES))
    lines = ['[gd_resource type="Resource" script_class="StageStock" format=3]', "",
             '[ext_resource type="Script" path="res://src/visual/stage_stock.gd" id="1"]', "",
             "[resource]", 'script = ExtResource("1")', "needs = {"]
    lines.append(",\n".join(
        f'"{script}": PackedStringArray({", ".join(chr(34) + p + chr(34) for p in sorted(paths))})'
        for script, paths in needs.items()))
    lines += ["}", ""]
    (ROOT / "src/visual/stage_stock.tres").write_text("\n".join(lines))
    for script, paths in needs.items():
        print(f"{len(paths):4d}  {script}")


if __name__ == "__main__":
    main()
