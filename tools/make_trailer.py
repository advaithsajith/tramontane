"""Cuts the trailer from the recorded clips in build/trailer/ with title cards and the game's CC0 music.

  python tools/make_trailer.py        -> build/trailer/tramontane-trailer-beta.mp4 and -thumb.jpg

Record the clips first (see docs/plans/milestone-1-ledger.md): tour, glide, holdup.
"""
import os
import subprocess

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), ".."))
T = os.path.join(ROOT, "build", "trailer")
FFMPEG = os.path.expandvars(r"%APPDATA%\Python\Python313\site-packages\imageio_ffmpeg\binaries\ffmpeg-win-x86_64-v7.1.exe")
MUSIC = os.path.join(ROOT, "game", "assets", "audio", "music", "explore_1.mp3")
SERIF = r"C:\Windows\Fonts\BOOKOS.TTF"
SERIF_B = r"C:\Windows\Fonts\BOOKOSB.TTF"
GOLD = (222, 178, 96)
INK = (236, 226, 200)
W, H = 1920, 1080

# (kind, source or text, start, length)
CUT = [
    ("card", ["You were a lord.", "Now you are nothing."], 0, 3.2),
    ("clip", "tour", 6.5, 17.0),
    ("card", ["Fight like it matters."], 0, 2.2),
    ("clip", "tour", 23.5, 21.0),
    ("card", ["Rob the rich."], 0, 2.0),
    ("clip", "holdup", 0.5, 9.0),
    ("card", ["Take to the air."], 0, 2.0),
    ("clip", "glide", 0.3, 10.5),
    ("title", ["TRAMONTANE", "Beta out now  ·  free on GitHub", "github.com/advaithsajith/tramontane"], 0, 5.5),
]


def card(lines, path, title=False, bg=None):
    img = Image.new("RGB", (W, H), (10, 8, 7)) if bg is None else bg
    d = ImageDraw.Draw(img)
    if title:
        fonts = [ImageFont.truetype(SERIF_B, 150), ImageFont.truetype(SERIF, 52), ImageFont.truetype(SERIF, 36)]
        colours = [GOLD, INK, (200, 190, 170)]
        ys = [H * 0.36, H * 0.56, H * 0.64]
    else:
        fonts = [ImageFont.truetype(SERIF, 78)] * len(lines)
        colours = [INK] * len(lines)
        ys = [H * 0.5 - 60 * (len(lines) - 1) + 120 * i for i in range(len(lines))]
    for text, f, c, y in zip(lines, fonts, colours, ys):
        if title and text == "TRAMONTANE":
            # wide letter-spacing for the name
            text = " ".join(text)
        box = d.textbbox((0, 0), text, font=f)
        d.text(((W - (box[2] - box[0])) / 2, y - (box[3] - box[1]) / 2), text, font=f, fill=c)
    img.save(path)


def run(args):
    subprocess.run([FFMPEG, "-y", "-loglevel", "error"] + args, check=True)


def main():
    parts = []
    for i, (kind, what, start, length) in enumerate(CUT):
        out = os.path.join(T, "seg_%02d.mp4" % i)
        fade = "fade=t=in:st=0:d=0.4,fade=t=out:st=%.2f:d=0.4" % (length - 0.4)
        if kind in ("card", "title"):
            png = os.path.join(T, "seg_%02d.png" % i)
            card(what, png, title=kind == "title")
            run(["-loop", "1", "-i", png, "-t", str(length), "-vf", fade + ",format=yuv420p", "-r", "30",
                 "-c:v", "libx264", "-crf", "18", out])
        else:
            src = os.path.join(T, "tramontane-%s.mp4" % what)
            run(["-ss", str(start), "-i", src, "-t", str(length), "-vf", "scale=%d:%d,%s,format=yuv420p" % (W, H, fade),
                 "-r", "30", "-an", "-c:v", "libx264", "-crf", "18", out])
        parts.append(out)
    total = sum(c[3] for c in CUT)
    lst = os.path.join(T, "segments.txt")
    with open(lst, "w") as f:
        for p in parts:
            f.write("file '%s'\n" % p.replace("\\", "/"))
    final = os.path.join(T, "tramontane-trailer-beta.mp4")
    run(["-f", "concat", "-safe", "0", "-i", lst, "-ss", "8", "-i", MUSIC, "-t", "%.2f" % total,
         "-filter_complex", "[1:a]afade=t=in:st=0:d=1.5,afade=t=out:st=%.2f:d=3,volume=0.9[a]" % (total - 3),
         "-map", "0:v", "-map", "[a]", "-c:v", "libx264", "-crf", "19", "-preset", "slow", "-pix_fmt", "yuv420p",
         "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", final])
    # Thumbnail: a frame from the fight, darkened, with the name.
    frame = os.path.join(T, "thumb_frame.jpg")
    run(["-ss", "32", "-i", final, "-frames:v", "1", frame])
    bg = Image.open(frame).convert("RGB").resize((W, H))
    shade = Image.new("RGB", (W, H), (0, 0, 0))
    bg = Image.blend(bg, shade, 0.35).filter(ImageFilter.GaussianBlur(1.2))
    card(["TRAMONTANE", "A knight's road back to the crown", ""], os.path.join(T, "tramontane-trailer-beta-thumb.jpg"), title=True, bg=bg)
    for p in parts:
        os.remove(p)
    print("trailer", final, "%.1f s" % total, os.path.getsize(final) // 1024, "KB")


main()
