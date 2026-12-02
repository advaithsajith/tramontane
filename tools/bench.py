"""Benchmark the game across graphics presets, GI modes and times of day.

    python tools/bench.py [--seconds 12] [--pos x,y,z] [--yaw deg] [--pitch deg]
                          [--presets low,medium,high] [--gi sdfgi,voxel,none] [--hours 13,22]

Each run opens the game borderless at 1920x1080 for a few seconds. Results go
to docs/bench/<name>.json and a Markdown table is printed.
"""
import argparse
import json
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = os.path.join(ROOT, "tools", "godot", "Godot_v4.7.2-stable_win64_console.exe")
TARGET_AVG, TARGET_LOW, TARGET_VRAM = 60.0, 45.0, 3200.0


def run_one(preset, gi, hour, seconds, pos, yaw, pitch, view, out_dir):
    name = "%s_%s_%s" % (preset, gi, str(hour).replace(".", "p"))
    out = os.path.join(out_dir, name + ".json").replace("\\", "/")
    if os.path.exists(out):
        os.remove(out)
    args = [GODOT, "--path", os.path.join(ROOT, "game"), "--",
            "--res=1920x1080", "--preset=" + preset, "--gi=" + gi, "--hour=%s" % hour,
            "--view=" + view, "--frames=240", "--bench=%s" % seconds, "--out=" + out]
    if pos:
        args.append("--pos=" + pos)
    if yaw is not None:
        args.append("--yaw=%s" % yaw)
    if pitch is not None:
        args.append("--pitch=%s" % pitch)
    proc = subprocess.run(args, capture_output=True, text=True, timeout=seconds + 180)
    if not os.path.exists(out):
        return {"preset": preset, "gi": gi, "hour": hour, "error": "no result (exit %d)" % proc.returncode}
    with open(out, encoding="utf-8") as f:
        r = json.load(f)
    r["exit"] = proc.returncode
    return r


def verdict(r):
    if "error" in r:
        return r["error"]
    if "NVIDIA" not in r.get("adapter", ""):
        return "INVALID (wrong GPU)"
    if r.get("window") != "(1920.0, 1080.0)":
        return "INVALID (not 1080p: %s)" % r.get("window")
    ok = r["avg_fps"] >= TARGET_AVG and r["low1_fps"] >= TARGET_LOW and r["vram_mb"] <= TARGET_VRAM
    return "pass" if ok else "miss"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--seconds", type=float, default=12.0)
    ap.add_argument("--pos", default="")
    ap.add_argument("--yaw", type=float, default=None)
    ap.add_argument("--pitch", type=float, default=None)
    ap.add_argument("--view", default="third")
    ap.add_argument("--presets", default="low,medium,high")
    ap.add_argument("--gi", default="sdfgi,voxel,none")
    ap.add_argument("--hours", default="13,22")
    a = ap.parse_args()
    out_dir = os.path.join(ROOT, "docs", "bench")
    os.makedirs(out_dir, exist_ok=True)
    rows = []
    for preset in a.presets.split(","):
        for gi in a.gi.split(","):
            for hour in a.hours.split(","):
                r = run_one(preset, gi, float(hour), a.seconds, a.pos, a.yaw, a.pitch, a.view, out_dir)
                rows.append(r)
                print("  %s %s %s -> %s" % (preset, gi, hour, verdict(r)), file=sys.stderr)
    print("| Preset | GI | Hour | Avg fps | 1% low fps | Video memory MB | Verdict |")
    print("|---|---|---|---|---|---|---|")
    for r in rows:
        if "error" in r:
            print("| %s | %s | %s | - | - | - | %s |" % (r["preset"], r["gi"], r["hour"], r["error"]))
        else:
            print("| %s | %s | %s | %s | %s | %s | %s |" % (
                r["preset"], r["gi"], r["hour"], r["avg_fps"], r["low1_fps"], r["vram_mb"], verdict(r)))
    with open(os.path.join(out_dir, "summary.json"), "w", encoding="utf-8") as f:
        json.dump(rows, f, indent=2)


if __name__ == "__main__":
    main()
