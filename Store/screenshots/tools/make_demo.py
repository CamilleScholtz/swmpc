"""Build a fictional demo music library for swmpc App Store screenshots.

Silent FLAC tracks with real-looking tags, a generated abstract cover.png per
album, and a few stored playlists. Nothing here is real music or real art.
"""
import json, math, os, random, struct, subprocess, sys, zlib
import numpy as np

OUT = sys.argv[1]
MUSIC = os.path.join(OUT, "music")
PLAYLISTS = os.path.join(OUT, "playlists")
os.makedirs(MUSIC, exist_ok=True)
os.makedirs(PLAYLISTS, exist_ok=True)
rng = random.Random(42)
nrng = np.random.default_rng(42)

def hexc(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])

def write_png(path, img):
    a = (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)
    h, w, _ = a.shape
    raw = b"".join(b"\x00" + a[y].tobytes() for y in range(h))
    def chunk(t, d):
        c = struct.pack(">I", len(d)) + t + d
        return c + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    open(path, "wb").write(png)

N = 1400  # supersampled, downsampled to 700
yy, xx = np.mgrid[0:N, 0:N] / N

def down(img):
    return img.reshape(N // 2, 2, N // 2, 2, 3).mean(axis=(1, 3))

def grain(img, amt=0.035):
    return img + nrng.normal(0, amt, img.shape[:2])[..., None]

def blobs(p):
    img = np.zeros((N, N, 3)) + p[0]
    for c in p[1:]:
        for _ in range(2):
            cx, cy, r = rng.random(), rng.random(), rng.uniform(0.25, 0.5)
            w = np.exp(-(((xx - cx) ** 2 + (yy - cy) ** 2) / (r * r)) * 2.2)[..., None]
            img = img * (1 - w) + c * w
    return grain(img, 0.045)

def bauhaus(p):
    img = np.zeros((N, N, 3)) + p[0]
    shapes = rng.sample(["circle", "half", "bar", "quarter", "circle"], 4)
    for i, s in enumerate(shapes):
        c = p[1 + i % (len(p) - 1)]
        cx, cy = rng.uniform(0.2, 0.8), rng.uniform(0.2, 0.8)
        r = rng.uniform(0.14, 0.32)
        if s == "circle":
            m = (xx - cx) ** 2 + (yy - cy) ** 2 < r * r
        elif s == "half":
            m = ((xx - cx) ** 2 + (yy - cy) ** 2 < r * r) & (yy < cy)
        elif s == "quarter":
            m = ((xx - cx) ** 2 + (yy - cy) ** 2 < (r * 1.6) ** 2) & (xx > cx) & (yy > cy)
        else:
            m = (abs(xx - cx) < r * 0.25) & (abs(yy - cy) < r * 1.5)
        img[m] = c
    return grain(img, 0.02)

def rings(p):
    cx, cy = rng.uniform(0.3, 0.7), rng.uniform(0.3, 0.7)
    d = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
    band = (d * rng.uniform(9, 16)).astype(int)
    img = np.zeros((N, N, 3))
    for i in range(len(p)):
        img[band % len(p) == i] = p[i]
    img[d > rng.uniform(0.38, 0.48)] = p[0]
    return grain(img, 0.02)

def waves(p):
    f = rng.uniform(2, 5); a = rng.uniform(0.02, 0.06)
    v = yy + a * np.sin(xx * math.tau * f + rng.random() * 6)
    band = (v * rng.uniform(7, 12)).astype(int)
    img = np.zeros((N, N, 3))
    for i in range(len(p)):
        img[band % len(p) == i] = p[i]
    return grain(img, 0.025)

def truchet(p):
    k = rng.choice([4, 5, 6]); s = 1 / k
    img = np.zeros((N, N, 3)) + p[0]
    for gy in range(k):
        for gx in range(k):
            c = p[1 + (gx + gy) % (len(p) - 1)]
            ox, oy = gx * s + s * rng.choice([0, 1]), gy * s + s * rng.choice([0, 1])
            m = ((xx - ox) ** 2 + (yy - oy) ** 2 < s * s) & (abs(xx - (gx + .5) * s) < s / 2) & (abs(yy - (gy + .5) * s) < s / 2)
            img[m] = c
    return grain(img, 0.02)

def sun(p):
    img = np.zeros((N, N, 3))
    t = yy[..., None]
    img = p[0] * (1 - t) + p[1] * t
    cx, cy, r = 0.5, rng.uniform(0.45, 0.6), rng.uniform(0.2, 0.28)
    m = (xx - cx) ** 2 + (yy - cy) ** 2 < r * r
    stripes = (((yy - (cy - r)) / (2 * r)) * 9).astype(int) % 2 == 1
    img[m & ~(stripes & (yy > cy))] = p[2]
    img[yy > rng.uniform(0.72, 0.8)] = p[3 % len(p)]
    return grain(img, 0.03)

def arches(p):
    cx, cy = 0.5, 1.02
    d = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
    img = np.zeros((N, N, 3)) + p[0]
    k = len(p) - 1
    for i in range(k * 2, 0, -1):
        r = 0.16 + i * 0.075
        img[d < r] = p[1 + i % k]
    img[d < 0.16] = p[0]
    return grain(img, 0.03)

def dots(p):
    k = rng.choice([5, 6]); s = 1 / k
    img = np.zeros((N, N, 3)) + p[0]
    for gy in range(k):
        for gx in range(k):
            r = s * rng.choice([0.18, 0.3, 0.42, 0.42])
            m = (xx - (gx + .5) * s) ** 2 + (yy - (gy + .5) * s) ** 2 < r * r
            img[m] = p[1 + rng.randrange(len(p) - 1)]
    return grain(img, 0.025)

STYLES = {"arches": arches, "dots": dots, "blobs": blobs, "bauhaus": bauhaus, "rings": rings, "waves": waves, "truchet": truchet, "sun": sun}

WORDS_A = ["Paper", "Golden", "Quiet", "Slow", "Neon", "Blue", "Late", "Silver", "Small", "Velvet", "Hollow", "Bright", "Distant", "Open", "Northern", "Lemon", "Static", "Gentle", "Coral", "Midnight"]
WORDS_B = ["Rooms", "Hours", "Lights", "Rivers", "Windows", "Signals", "Gardens", "Letters", "Mornings", "Shadows", "Engines", "Houses", "Weather", "Postcards", "Tides", "Satellites", "Corners", "Bridges", "Echoes", "Orchards"]
SOLO = ["Overture", "Driftwood", "Afterglow", "Undertow", "Halcyon", "Interlude", "Parallax", "Daybreak", "Wildflower", "Lullaby", "Kaleidoscope", "Monsoon", "Porchlight", "Riverbend", "Starling", "Tangerine", "Vesper", "Waltz for Mila", "Lantern", "Sea Glass"]

def title():
    r = rng.random()
    if r < 0.45:
        return f"{rng.choice(WORDS_A)} {rng.choice(WORDS_B)}"
    if r < 0.75:
        return rng.choice(SOLO)
    return f"{rng.choice(['Song', 'Letter', 'Dance', 'Prayer', 'Ballad', 'Theme'])} for {rng.choice(['June', 'the Harbor', 'Tomorrow', 'Someone', 'the Night Shift', 'Ana', 'Lisbon', 'Nobody'])}"

ALBUMS = [
    ("Low Tide Radio", "Marisol Vey", "Dream Pop", 2024, "arches", ["#f3d9c4", "#e8796b", "#6f8fd6", "#f6c35b"]),
    ("Copper Hours", "Ilse Marren Trio", "Jazz", 2021, "bauhaus", ["#1f2a44", "#e3a33a", "#e4ddd0", "#c4572c"]),
    ("Night Bus Home", "Ferro Lune", "Electronic", 2025, "rings", ["#120f24", "#6c4bd8", "#f06fa4", "#2bd1c2"]),
    ("Sundial", "Odalys Marrow", "Soul", 2023, "sun", ["#f7b267", "#f25c54", "#fff1d6", "#5b2a3c"]),
    ("Field Notes", "Hanne Østby", "Folk", 2022, "waves", ["#e9e4d4", "#7a9a6b", "#3d5a4a", "#c9a66b"]),
    ("Velvet Static", "Kilowatt Garden", "Shoegaze", 2020, "dots", ["#2b1b3d", "#c04d8f", "#f2a2c0", "#5b7fd1"]),
    ("Glass Harbor", "Arata Komine", "Ambient", 2024, "rings", ["#dfeaf0", "#9cc3d5", "#4f7c94", "#f4f1ea"]),
    ("Saltwater Sonnets", "Juniper Hollis", "Singer-Songwriter", 2023, "truchet", ["#f4ead8", "#2f6f73", "#e07a5f", "#f2cc8f"]),
    ("Orbit Club", "Neon Tamarind", "Disco", 2025, "bauhaus", ["#ffd23f", "#ee4266", "#3bceac", "#540d6e"]),
    ("Blue Hour Sessions", "Ilse Marren Trio", "Jazz", 2024, "waves", ["#0f2540", "#2f5d8a", "#9bbbd4", "#e4ddd0"]),
    ("Kites Over Lisbon", "Calla Moreau", "Bossa Nova", 2022, "sun", ["#bfe3e0", "#f4a259", "#f9e9c8", "#2e86ab"]),
    ("Midnight Arithmetic", "Quiet Circuitry", "Electronic", 2023, "truchet", ["#0d0d0d", "#f5f5f0", "#ff5e3a", "#7d7d7d"]),
    ("Honey & Smoke", "The Amberline Five", "Blues Rock", 2021, "arches", ["#2a1a0e", "#fcb300", "#c4572c", "#f3e2c0"]),
    ("Small Weather", "Marisol Vey", "Dream Pop", 2025, "waves", ["#f6e7f2", "#b8a1e3", "#f29ca3", "#8fd3c7"]),
    ("Long Way Round", "Juniper Hollis", "Singer-Songwriter", 2020, "bauhaus", ["#e8dcc6", "#3e5c76", "#d98e48", "#8c3b2f"]),
    ("Paper Moons", "The Quiet Arcade", "Indie Pop", 2024, "rings", ["#fdf0d5", "#c1121f", "#003049", "#669bbc"]),
]

library = []
for album, artist, genre, year, style, pal in ALBUMS:
    d = os.path.join(MUSIC, artist, album)
    os.makedirs(d, exist_ok=True)
    img = down(STYLES[style]([hexc(c) for c in pal]))
    write_png(os.path.join(d, "cover.png"), img)
    used = set()
    n = rng.randint(7, 11)
    for t in range(1, n + 1):
        name = title()
        while name in used or name == album:
            name = title()
        used.add(name)
        dur = rng.randint(150, 400)
        fn = f"{t:02d} {name}.flac"
        path = os.path.join(d, fn)
        if not os.path.exists(path):
            subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "lavfi", "-i", "anullsrc=r=44100:cl=stereo",
                            "-t", str(dur), "-c:a", "flac", "-sample_fmt", "s16",
                            "-metadata", f"title={name}", "-metadata", f"artist={artist}",
                            "-metadata", f"albumartist={artist}", "-metadata", f"album={album}",
                            "-metadata", f"track={t}/{n}", "-metadata", f"date={year}",
                            "-metadata", f"genre={genre}", path], check=True)
        library.append({"file": f"{artist}/{album}/{fn}", "album": album, "artist": artist, "genre": genre, "title": name})

def playlist(name, items):
    with open(os.path.join(PLAYLISTS, name + ".m3u"), "w") as f:
        f.write("\n".join(i["file"] for i in items) + "\n")

pick = lambda pred, k: rng.sample([i for i in library if pred(i)], k)
playlist("Favorites", pick(lambda i: True, 18))
playlist("Late Night Jazz", pick(lambda i: i["genre"] in ("Jazz", "Ambient", "Bossa Nova"), 14))
playlist("Sunday Morning", pick(lambda i: i["genre"] in ("Folk", "Singer-Songwriter", "Bossa Nova", "Dream Pop"), 16))
playlist("Focus", pick(lambda i: i["genre"] in ("Ambient", "Electronic"), 12))
playlist("Road Trip", pick(lambda i: i["genre"] in ("Disco", "Indie Pop", "Blues Rock", "Soul"), 15))
playlist("Rainy Day", pick(lambda i: i["genre"] in ("Shoegaze", "Dream Pop", "Ambient", "Folk"), 13))
json.dump(library, open(os.path.join(OUT, "library.json"), "w"), indent=1, ensure_ascii=False)
print(len(ALBUMS), "albums,", len(library), "tracks")
