"""Slice Blender panoramas into App Store screenshots and set the headlines.

usage: python3 compose.py <family> [<family> ...]   (iphone, duo, mac)
Reads renders/<family>_pano.png, writes final/<family>/NN.png (no alpha).
"""
import os, subprocess, sys

ROOT = os.path.dirname(os.path.abspath(__file__))
FONT_B = "/Library/Fonts/SF-Pro-Rounded-Heavy.otf"
FONT_M = "/Library/Fonts/SF-Pro-Rounded-Bold.otf"
INK = "#1a1714"
SUB = "#3a2808"
AMBER = "#FCB300"

COPY = {
    "iphone": [
        ("Tired of janky\nMPD clients?", "Same. Meet swmpc."),
        ("Your whole library.\nInstantly.", "Search artists, albums and tracks."),
        ("Playlists, minus\nthe fight.", "Create, edit and fill them in seconds."),
        ("Name a mood.\nGet a playlist.", "Smart fill, powered by Apple Intelligence."),
        ("A queue that\nstays sane.", "Add, remove, reorder. No friction."),
    ],
    "duo": [
        ("Tired of janky\nMPD clients?", "Same. Meet swmpc."),
        ("Your whole library.\nInstantly.", "Search artists, albums and tracks."),
        ("Unfold the\nwhole album.", "Artwork and tracks, with room to breathe."),
        ("Playlists, minus\nthe fight.", "Create, edit and fill them in seconds."),
        ("Every artist.\nOne tap away.", "Fast browsing, however big the library."),
    ],
    "mac": [
        ("Tired of\njanky MPD\nclients?", "Same. Meet swmpc\nfor Mac."),
        ("Your whole\nlibrary.\nInstantly.", "Search artists, albums\nand tracks."),
        ("A queue\nthat stays\nsane.", "Add, remove, reorder.\nDrag and drop."),
        ("Playlists,\nminus\nthe fight.", "Create, edit and fill\nthem in seconds."),
        ("One price.\nEvery\ndevice.", "Mac, iPhone and iPad.\nDone."),
    ],
}

# slice size, extra export sizes, headline layout (fractions of slice height/width)
SPEC = {
    "iphone": dict(size=(1320, 2868), extra=[(1206, 2622), (1290, 2796)], head=0.0315, sub=0.0145, top=0.048),
    "duo": dict(size=(2007, 2853), extra=[], head=0.036, sub=0.0155, top=0.042),
    "mac": dict(size=(2880, 1800), extra=[(2560, 1600), (1440, 900)], head=0.066, sub=0.027, top=0.075, side=0.05),
}

def run(*a):
    subprocess.run(a, check=True)

def compose(family):
    spec = SPEC[family]; w, h = spec["size"]
    pano = os.path.join(ROOT, "renders", f"{family}_pano.png")
    out = os.path.join(ROOT, "final", family); os.makedirs(out, exist_ok=True)
    head_pt = round(h * spec["head"] * 1.33)
    sub_pt = round(h * spec["sub"] * 1.33)
    top = round(h * spec["top"])
    for i, (headline, sub) in enumerate(COPY[family]):
        name = os.path.join(out, f"{i + 1:02d}.png")
        lines = headline.count("\n") + 1
        sub_y = top + round(head_pt * 1.08 * lines) + round(h * 0.012)
        text = ["-gravity", "north",
                "-font", FONT_B, "-pointsize", str(head_pt), "-interline-spacing", str(round(-head_pt * 0.12)),
                "-kerning", str(round(-head_pt * 0.01)), "-fill", INK, "-annotate", f"+0+{top}", headline,
                "-font", FONT_M, "-pointsize", str(sub_pt), "-kerning", "0", "-fill", SUB,
                "-annotate", f"+0+{sub_y}", sub]
        if spec.get("side"):
            # text column on the left, vertically centred
            hh = round(lines * head_pt * 1.04); gap = round(h * 0.035)
            hs = round((sub.count("\n") + 1) * sub_pt * 1.2)
            y0 = (h - hh - gap - hs) // 2; x0 = round(w * spec["side"])
            text = ["-gravity", "northwest",
                    "-font", FONT_B, "-pointsize", str(head_pt), "-interline-spacing", str(round(-head_pt * 0.16)),
                    "-kerning", str(round(-head_pt * 0.01)), "-fill", INK, "-annotate", f"+{x0}+{y0}", headline,
                    "-font", FONT_M, "-pointsize", str(sub_pt), "-interline-spacing", "0", "-kerning", "0", "-fill", SUB,
                    "-annotate", f"+{x0 + round(head_pt * 0.03)}+{y0 + hh + gap}", sub]
        run("magick", pano, "-crop", f"{w}x{h}+{i * w}+0", "+repage",
            *text,
            "-alpha", "off", "-define", "png:color-type=2", name)
        for ew, eh in spec["extra"]:
            d = os.path.join(out, f"{ew}x{eh}"); os.makedirs(d, exist_ok=True)
            run("magick", name, "-resize", f"{ew}x{eh}^", "-gravity", "center", "-extent", f"{ew}x{eh}",
                "-alpha", "off", "-define", "png:color-type=2", os.path.join(d, f"{i + 1:02d}.png"))
        print("wrote", name)

for fam in sys.argv[1:]:
    compose(fam)
