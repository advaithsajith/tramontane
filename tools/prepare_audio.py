#!/usr/bin/env python3
"""Puts the game's sounds in place.

Copies the chosen files from assets-src/scout into game/assets/audio/<group>/
under clear names, trims leading silence from one-shot WAVs, converts the one
file that needs it, writes Godot .import sidecars where a file must loop, and
appends one CREDITS.md line per newly used pack (taken from the scout report).

    python tools/prepare_audio.py

Safe to run again: unchanged files are left alone and credit lines are never
duplicated. Only packs whose manifest licence is CC0 (or offers CC0) are used;
anything else stops the run before a single file or credit line is written.
Pure standard library, no audioop. After it runs, import the new files:

    GODOT --headless --path game --import
"""

from __future__ import annotations

import array
import json
import math
import re
import sys
import wave
from io import BytesIO
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCOUT = ROOT / "assets-src" / "scout"
OUT = ROOT / "game" / "assets" / "audio"
CREDITS = ROOT / "CREDITS.md"
REPORT = SCOUT / "REPORT.md"
MANIFEST = SCOUT / "manifest.json"
MAX_TOTAL_BYTES = 60 * 1024 * 1024

# Pack folders, relative to assets-src/scout.
FANTOZZI = "sfx/opengameart__fantozzis-footsteps-grasssand-stone"
ARMOUR_STEPS = "sfx/opengameart__footsteps-leather-cloth-armor"
APPAREL = "sfx/opengameart__fantasy-weapons-and-apparel-sfx-library"
KENNEY_IMPACT = "sfx/kenney__impact-sounds"
KENNEY_RPG = "sfx/kenney__rpg-audio"
RPG_PACK = "sfx/opengameart__rpg-sound-pack"
WIND_LOOPS = "sfx/opengameart__wind1"
WIND_GUSTS = "sfx/opengameart__wind"
CICADAS = "sfx/opengameart__cicada-sounds"
BIRDS = "sfx/opengameart__ambient-bird-sounds"
CRICKETS_LOOP = "sfx/opengameart__crickets-ambient-noise-loopable"
CRICKETS = "sfx/opengameart__cricket-sounds"
CROW = "sfx/opengameart__crow"
GULLS = "sfx/opengameart__solo-seagull-sound-effects"
ANVIL = "sfx/opengameart__hammer-on-anvil"
TREE_CREAK = "sfx/opengameart__tree-creaking"
DOORS = "sfx/opengameart__door-open-door-close-set"
FIREPLACE = "sfx/opengameart__fireplace-sound-loop"
SWISHES = "sfx/opengameart__swishes-sound-pack"
SWORDS = "sfx/opengameart__20-sword-sound-effects-attacks-and-clashes"
BLOCKS = "sfx/opengameart__10-impactshield-blocks"
FALLS = "sfx/opengameart__75-cc0-breaking-falling-hit-sfx"
MUSIC_EXPLORATION = "music/opengameart__medieval-exploration"
MUSIC_HARVEST = "music/opengameart__medieval-harvest-season"
MUSIC_LAMENT = "music/opengameart__fantasy-lament-for-a-warriors-soul"

# (destination under game/assets/audio, pack, file inside the pack, options)
# Options:
#   trim        cut leading silence (WAV one-shots only)
#   loop        write a .import sidecar that makes Godot loop the file
#   mono16      rewrite as mono 16-bit with this linear gain (WAV only)
#   loop_xfade  with mono16: fold this many seconds of the tail into the head
#               so the loop point cannot click
SOUNDS: list[tuple[str, str, str, dict]] = [
    # Footsteps on stone: three left and three right takes.
    ("footsteps/stone_1.ogg", FANTOZZI, "Fantozzi-footsteps/ogg/Fantozzi-StoneL1.ogg", {}),
    ("footsteps/stone_2.ogg", FANTOZZI, "Fantozzi-footsteps/ogg/Fantozzi-StoneR1.ogg", {}),
    ("footsteps/stone_3.ogg", FANTOZZI, "Fantozzi-footsteps/ogg/Fantozzi-StoneL2.ogg", {}),
    ("footsteps/stone_4.ogg", FANTOZZI, "Fantozzi-footsteps/ogg/Fantozzi-StoneR2.ogg", {}),
    ("footsteps/stone_5.ogg", FANTOZZI, "Fantozzi-footsteps/ogg/Fantozzi-StoneL3.ogg", {}),
    ("footsteps/stone_6.ogg", FANTOZZI, "Fantozzi-footsteps/ogg/Fantozzi-StoneR3.ogg", {}),
    # Armour movement layered on each step: mail and leather.
    ("footsteps/mail_1.ogg", ARMOUR_STEPS, "footsteps/step_metal.ogg", {}),
    ("footsteps/mail_2.ogg", ARMOUR_STEPS, "footsteps/step_metal (2).ogg", {}),
    ("footsteps/mail_3.ogg", ARMOUR_STEPS, "footsteps/step_metal (3).ogg", {}),
    ("footsteps/mail_4.ogg", ARMOUR_STEPS, "footsteps/step_metal (4).ogg", {}),
    ("footsteps/leather_1.ogg", ARMOUR_STEPS, "footsteps/step_lth1.ogg", {}),
    ("footsteps/leather_2.ogg", ARMOUR_STEPS, "footsteps/step_lth2.ogg", {}),
    ("footsteps/leather_3.ogg", ARMOUR_STEPS, "footsteps/step_lth33.ogg", {}),
    ("footsteps/leather_4.ogg", ARMOUR_STEPS, "footsteps/step_lth4.ogg", {}),
    # Landing: boots, a body thud for hard falls, and a heavy mail rustle.
    ("footsteps/land_1.wav", APPAREL, "sfx/boots-leather-jump-01.wav", {"trim": True}),
    ("footsteps/land_2.wav", APPAREL, "sfx/boots-leather-jump-02.wav", {"trim": True}),
    ("footsteps/land_3.wav", APPAREL, "sfx/boots-leather-jump-03.wav", {"trim": True}),
    ("footsteps/thud_1.ogg", KENNEY_IMPACT, "Audio/impactSoft_heavy_000.ogg", {}),
    ("footsteps/thud_2.ogg", KENNEY_IMPACT, "Audio/impactSoft_heavy_002.ogg", {}),
    ("footsteps/thud_3.ogg", KENNEY_IMPACT, "Audio/impactSoft_heavy_004.ogg", {}),
    ("footsteps/mail_heavy_1.wav", RPG_PACK, "RPG Sound Pack/inventory/chainmail1.wav", {"trim": True}),
    ("footsteps/mail_heavy_2.wav", RPG_PACK, "RPG Sound Pack/inventory/chainmail2.wav", {"trim": True}),
    # Jump effort: cloth only, no voice.
    ("footsteps/cloth_1.ogg", KENNEY_RPG, "Audio/cloth1.ogg", {}),
    ("footsteps/cloth_2.ogg", KENNEY_RPG, "Audio/cloth2.ogg", {}),
    ("footsteps/cloth_3.ogg", KENNEY_RPG, "Audio/cloth3.ogg", {}),
    # Ambience beds.
    ("ambience/wind_day.wav", WIND_LOOPS, "wind1.wav", {"loop": True}),
    ("ambience/wind_night.wav", WIND_LOOPS, "wind3.wav", {"loop": True}),
    ("ambience/cicadas_a.ogg", CICADAS, "082526-cicadasounds2.ogg", {}),
    ("ambience/cicadas_b.ogg", CICADAS, "082526-cicadasounds.ogg", {}),
    ("ambience/birds.ogg", BIRDS, "birds-isaiah658.ogg", {}),
    ("ambience/crickets.mp3", CRICKETS_LOOP, "crickets.mp3", {"loop": True}),
    ("ambience/crickets_far.mp3", CRICKETS, "cricketsounds090613.mp3", {}),
    # Sparse one-shots placed around the listener.
    ("oneshots/crow.ogg", CROW, "crow.ogg", {}),
    ("oneshots/gull_1.wav", GULLS, "Seagull Ambient 4.wav", {"trim": True}),
    ("oneshots/gull_2.wav", GULLS, "Seagull Ambient 5.wav", {"trim": True}),
    ("oneshots/gull_3.wav", GULLS, "Seagull Ambient 6.wav", {"trim": True}),
    ("oneshots/anvil.ogg", ANVIL, "forger.ogg", {}),
    ("oneshots/creak_1.ogg", KENNEY_RPG, "Audio/creak1.ogg", {}),
    ("oneshots/creak_2.ogg", KENNEY_RPG, "Audio/creak2.ogg", {}),
    ("oneshots/timber_creak.ogg", TREE_CREAK, "tree_creak.ogg", {}),
    ("oneshots/gust.ogg", WIND_GUSTS, "wind/Wind.ogg", {}),
    ("oneshots/door_far.ogg", DOORS, "qubodup-DoorSet/ogg/qubodup-DoorClose02.ogg", {}),
    # Torch. The source is 32-bit stereo recorded 22 dB below full scale; a
    # positional source is mono anyway, so it is rewritten mono 16-bit.
    ("torch/crackle.wav", FIREPLACE, "fire.wav", {"mono16": 8.0, "loop_xfade": 0.25, "loop": True}),
    # Combat: swing, hit on a body, blocked steel, parry ring, body fall.
    ("combat/swish_1.wav", SWISHES, "swishes/swish-1.wav", {}),
    ("combat/swish_2.wav", SWISHES, "swishes/swish-2.wav", {}),
    ("combat/swish_3.wav", SWISHES, "swishes/swish-3.wav", {}),
    ("combat/swish_4.wav", SWISHES, "swishes/swish-4.wav", {}),
    ("combat/swish_5.wav", SWISHES, "swishes/swish-5.wav", {}),
    ("combat/hit_1.ogg", BLOCKS, "impact.1.ogg", {}),
    ("combat/hit_2.ogg", BLOCKS, "impact.2.ogg", {}),
    ("combat/hit_3.ogg", BLOCKS, "impact.3.ogg", {}),
    ("combat/hit_4.ogg", BLOCKS, "impact.6.ogg", {}),
    ("combat/block_1.ogg", SWORDS, "sword_clash.1.ogg", {}),
    ("combat/block_2.ogg", SWORDS, "sword_clash.2.ogg", {}),
    ("combat/block_3.ogg", SWORDS, "sword_clash.3.ogg", {}),
    ("combat/block_4.ogg", SWORDS, "sword_clash.4.ogg", {}),
    ("combat/parry_1.ogg", SWORDS, "sword_clash.6.ogg", {}),
    ("combat/parry_2.ogg", SWORDS, "sword_clash.7.ogg", {}),
    ("combat/parry_3.ogg", SWORDS, "sword_clash.9.ogg", {}),
    ("combat/fall_1.ogg", FALLS, "bfh1_falling_03.ogg", {}),
    ("combat/fall_2.ogg", FALLS, "bfh1_falling_05.ogg", {}),
    ("combat/fall_3.ogg", FALLS, "bfh1_falling_06.ogg", {}),
    # Music.
    ("music/explore_1.mp3", MUSIC_EXPLORATION, "Exploration.mp3", {}),
    ("music/explore_2.mp3", MUSIC_HARVEST, "harvestseason.mp3", {}),
    ("music/night_1.mp3", MUSIC_LAMENT, "Lament_for_a_Warriors_Soul.mp3", {}),
]


class PrepareError(Exception):
    pass


# --- licences and credits ---

def licence_is_cc0(licence: str) -> bool:
    """True for a plain CC0 licence or a multi-licence that offers CC0."""
    text = licence.strip()
    if text.lower().startswith("public domain"):
        return False  # author dedications (the Wikimedia items) are not CC0 deeds
    if text == "CC0" or text.startswith("CC0 ") or text.startswith("Creative Commons CC0"):
        return True
    return text.startswith("multi-licensed") and re.search(r"\bCC0\b", text) is not None


def load_packs() -> dict[str, dict]:
    """Manifest entries keyed by folder relative to assets-src/scout."""
    data = json.loads(MANIFEST.read_text(encoding="utf-8"))
    prefix = "assets-src/scout/"
    return {a["folder"][len(prefix):]: a for a in data["assets"] if a["folder"].startswith(prefix)}


def report_credit_lines() -> dict[str, str]:
    """The scout report's ready-made credit lines, keyed by source page URL."""
    lines: dict[str, str] = {}
    in_section = False
    for line in REPORT.read_text(encoding="utf-8").splitlines():
        if line.startswith("## "):
            in_section = line.startswith("## Credit lines")
            continue
        if in_section and line.startswith("- "):
            m = re.search(r" — (https?://\S+) — ", line)
            if m:
                lines[m.group(1)] = line.rstrip()
    return lines


def append_credits(pages: list[str], credit_lines: dict[str, str]) -> list[str]:
    existing = CREDITS.read_text(encoding="utf-8") if CREDITS.exists() else ""
    new = [credit_lines[p] for p in pages if f" {p} " not in existing]
    if new:
        with CREDITS.open("a", encoding="utf-8", newline="\n") as f:
            if existing and not existing.endswith("\n"):
                f.write("\n")
            for line in new:
                f.write(line + "\n")
    return new


# --- WAV handling ---

def read_wav(path: Path) -> tuple[wave._wave_params, bytes]:
    try:
        with wave.open(str(path), "rb") as w:
            params = w.getparams()
            frames = w.readframes(params.nframes)
    except (wave.Error, EOFError) as e:
        raise PrepareError(f"{path} is not a PCM WAV this script can read ({e}); pick another file") from e
    return params, frames


def wav_bytes(channels: int, width: int, rate: int, frames: bytes) -> bytes:
    buf = BytesIO()
    with wave.open(buf, "wb") as w:
        w.setnchannels(channels)
        w.setsampwidth(width)
        w.setframerate(rate)
        w.writeframes(frames)
    return buf.getvalue()


def samples(frames: bytes, width: int) -> list[int]:
    """Signed integer samples, channels interleaved."""
    if width == 1:
        return [b - 128 for b in frames]
    if width == 2:
        a = array.array("h")
    elif width == 4:
        a = array.array("i")
    elif width == 3:
        return [int.from_bytes(frames[i:i + 3], "little", signed=True) for i in range(0, len(frames), 3)]
    else:
        raise PrepareError(f"unsupported sample width {width}")
    a.frombytes(frames)
    if sys.byteorder == "big":
        a.byteswap()
    return a.tolist()


def trim_leading_silence(params: wave._wave_params, frames: bytes) -> bytes:
    """Cuts everything before the first sample louder than 1.5% of the file's
    peak, keeping 2 ms of run-in so the attack is not clipped."""
    data = samples(frames, params.sampwidth)
    peak = max((abs(s) for s in data), default=0)
    if peak == 0:
        return frames
    threshold = peak * 0.015
    first = next(i for i, s in enumerate(data) if abs(s) > threshold) // params.nchannels
    start = max(0, first - int(params.framerate * 0.002))
    return frames[start * params.nchannels * params.sampwidth:]


def to_mono16(params: wave._wave_params, frames: bytes, gain: float, loop_xfade: float) -> bytes:
    data = samples(frames, params.sampwidth)
    ch = params.nchannels
    scale = gain / float(1 << (8 * params.sampwidth - 1)) / ch
    mono = [sum(data[i:i + ch]) * scale for i in range(0, len(data), ch)]
    n = int(loop_xfade * params.framerate)
    if 0 < n < len(mono) // 2:
        # Equal-power fold of the tail into the head; the file ends where the
        # tail began, so the last sample runs straight on into the first.
        body = len(mono) - n
        for i in range(n):
            x = (i + 0.5) / n
            mono[i] = mono[i] * math.sin(x * math.pi / 2) + mono[body + i] * math.cos(x * math.pi / 2)
        del mono[body:]
    out = array.array("h", (max(-32768, min(32767, round(v * 32767.0))) for v in mono))
    if sys.byteorder == "big":
        out.byteswap()
    return wav_bytes(1, 2, params.framerate, out.tobytes())


def build(src: Path, opts: dict) -> bytes:
    wants_wav_work = opts.get("trim") or "mono16" in opts
    if not wants_wav_work:
        return src.read_bytes()
    if src.suffix.lower() != ".wav":
        raise PrepareError(f"{src.name}: trim and mono16 only work on WAV files")
    params, frames = read_wav(src)
    if opts.get("trim"):
        frames = trim_leading_silence(params, frames)
    if "mono16" in opts:
        return to_mono16(params, frames, float(opts["mono16"]), float(opts.get("loop_xfade", 0.0)))
    return wav_bytes(params.nchannels, params.sampwidth, params.framerate, frames)


# --- Godot import sidecars ---

IMPORTERS = {
    ".wav": ("wav", "AudioStreamWAV", "edit/loop_mode", "2"),  # 2 = Forward
    ".ogg": ("oggvorbisstr", "AudioStreamOggVorbis", "loop", "true"),
    ".mp3": ("mp3", "AudioStreamMP3", "loop", "true"),
}


def write_loop_import(dest: Path) -> bool:
    """Makes sure dest's .import sidecar asks Godot to loop it. A sidecar Godot
    has already filled in is edited in place; otherwise a minimal one is
    written and Godot completes it on the next import. Returns True if changed."""
    importer, res_type, key, value = IMPORTERS[dest.suffix.lower()]
    sidecar = dest.with_name(dest.name + ".import")
    wanted = f"{key}={value}"
    if sidecar.exists():
        text = sidecar.read_text(encoding="utf-8")
        pattern = re.compile(rf"^{re.escape(key)}=.*$", re.MULTILINE)
        if pattern.search(text):
            if wanted in text.splitlines():
                return False
            sidecar.write_text(pattern.sub(wanted, text), encoding="utf-8", newline="\n")
            return True
    sidecar.write_text(
        f'[remap]\n\nimporter="{importer}"\ntype="{res_type}"\n\n[params]\n\n{wanted}\n',
        encoding="utf-8", newline="\n")
    return True


# --- main ---

def main() -> int:
    packs = load_packs()
    credit_lines = report_credit_lines()

    # Check everything before writing anything.
    problems: list[str] = []
    used_pages: list[str] = []
    for dest, pack, rel, opts in SOUNDS:
        entry = packs.get(pack)
        src = SCOUT / pack / rel
        if entry is None:
            problems.append(f"{dest}: pack '{pack}' is not in the scout manifest")
            continue
        if not licence_is_cc0(entry["licence"]):
            problems.append(f"{dest}: pack '{entry['name']}' is not CC0 ({entry['licence'][:60]})")
        if entry["page"] not in credit_lines:
            problems.append(f"{dest}: no credit line in the scout report for {entry['page']}")
        if not src.is_file():
            problems.append(f"{dest}: source file missing: {src}")
        if opts.get("loop") and Path(dest).suffix.lower() not in IMPORTERS:
            problems.append(f"{dest}: no importer known for looping this file type")
        if entry["page"] not in used_pages:
            used_pages.append(entry["page"])
    if len({d for d, _, _, _ in SOUNDS}) != len(SOUNDS):
        problems.append("two entries share a destination name")
    if problems:
        print("prepare_audio: nothing written.", file=sys.stderr)
        for p in problems:
            print("  " + p, file=sys.stderr)
        return 1

    written = 0
    total = 0
    try:
        outputs = [(OUT / dest, build(SCOUT / pack / rel, opts), opts) for dest, pack, rel, opts in SOUNDS]
    except PrepareError as e:
        print(f"prepare_audio: nothing written. {e}", file=sys.stderr)
        return 1
    total = sum(len(data) for _, data, _ in outputs)
    if total > MAX_TOTAL_BYTES:
        print(f"prepare_audio: nothing written. The set is {total / 1048576:.1f} MB, over the "
              f"{MAX_TOTAL_BYTES // 1048576} MB limit.", file=sys.stderr)
        return 1

    for path, data, opts in outputs:
        path.parent.mkdir(parents=True, exist_ok=True)
        if not path.exists() or path.read_bytes() != data:
            path.write_bytes(data)
            written += 1
        if opts.get("loop") and write_loop_import(path):
            written += 1

    listed = {path for path, _, _ in outputs}
    for stray in sorted(OUT.rglob("*")):
        if stray.is_file() and stray.suffix != ".import" and stray not in listed:
            print(f"  note: {stray.relative_to(ROOT)} is not in the sound list")

    new_credits = append_credits(used_pages, credit_lines)
    groups: dict[str, int] = {}
    for path, data, _ in outputs:
        group = path.parent.name
        groups[group] = groups.get(group, 0) + len(data)
    for group, size in sorted(groups.items()):
        print(f"  {group:10s} {size / 1048576:6.2f} MB")
    print(f"prepare_audio: {len(outputs)} sounds from {len(used_pages)} packs, {total / 1048576:.1f} MB; "
          f"{written} files written, {len(new_credits)} credit lines added.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
