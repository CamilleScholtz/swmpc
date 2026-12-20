# App Store screenshots

3D-rendered App Store screenshots for swmpc: iPhone, iPhone Duo and Mac, five slides each.
Made in December 2026 with Blender 5.3 (Cycles) and ImageMagick.

Design: "Wide Shelf". Each family is one wide amber panorama with floating vinyl records,
cut into five equal slides so devices and records can run across slide edges.

| Family | Slide size | Panorama | `asc` device type | Upload from |
|---|---|---|---|---|
| iPhone 6.9" | 1320×2868 | 6600×2868 | `APP_IPHONE_69` | `final/iphone/` |
| iPhone Duo (inner) | 2007×2853 | 10035×2853 | `APP_IPHONE_DUO` | `final/duo/` |
| Mac | 2880×1800 | 14400×1800 | `APP_DESKTOP` | `final/mac/` |

Extra sizes: `final/iphone/1206x2622`, `final/iphone/1290x2796`, `final/iphone/1284x2778` (6.5", `APP_IPHONE_65`, made by hand with `magick -resize`), `final/mac/2560x1600`, `final/mac/1440x900`.

## Layout

| Path | What |
|---|---|
| `final/` | Finished screenshots (PNG, no alpha). This is what gets uploaded. |
| `previews/` | Contact sheet per family. |
| `swmpc-appstore.blend` | Scenes `iPhone`, `Duo`, `Mac`. All paths are relative to this folder. |
| `screens/` | Raw app captures used as the device screens. |
| `renders/` | Panoramas rendered by Blender (git-ignored, regenerable). |
| `compose.py` | Cuts a panorama into slides and sets the headline and subtitle. Holds all copy. |
| `tools/blender/` | Copies of the scripts stored inside the .blend (see below). |
| `tools/make_demo.py` | Generates the fictional demo music library. |
| `tools/wins.swift` | Lists a process's window ids, for `screencapture -l`. |
| `demo/` | Demo MPD server: config, `library.json`, playlists. Music and database are git-ignored. |
| `models/` | Third-party device and record models (git-ignored). |

## Changing things

**Copy only.** Edit `COPY` in `compose.py`, then:

```sh
python3 compose.py iphone duo mac
asc screenshots validate --path final/iphone --device-type APP_IPHONE_69
asc screenshots validate --path final/duo --device-type APP_IPHONE_DUO
asc screenshots validate --path final/mac --device-type APP_DESKTOP
```

Fonts: SF Pro Rounded Heavy (headline) and Bold (subtitle) from `/Library/Fonts`.
iPhone and Duo put the text centred at the top; Mac puts it in a left column (`side` in `SPEC`).

**A different app screen.** Replace the PNG in `screens/<family>/` under the same name, or point
the screen material's image at a new file, then re-render.

| Slide | iPhone (`Screen_A…E`) | Duo (`OLED IN`, `OLED IN B…E`) | Mac (`LCD`, `LCD B…E`) |
|---|---|---|---|
| 1 | 05-nowplaying | 02-nowplaying | desktop_01 |
| 2 | 01-albums | 01-albums | desktop_03 (artists) |
| 3 | 03-playlist | 05b-album-kites | desktop_02 (queue) |
| 4 | 04-smartfill-nokb | 03-playlist | desktop_04 (playlist) |
| 5 | 02-queue | 04-artists | desktop_01 |

The closed Duo on slide 1 uses `OLED OUT F` with `outer-02-nowplaying-clean.png`.
Mac `desktop_NN.png` files are the window capture placed on `desktop_bg_soft.png` at 3024×2019.

**Re-render.** Open the .blend, pick the scene, render (Cycles, GPU, 48 samples, denoise).
Output goes to `renders/<family>_pano.png`. iPhone takes about 2.5 minutes on an M4, Duo and Mac
about 5 each. Then run `compose.py`.

**Composition.** Objects are placed in camera space, so a position is "fraction of the panorama":
`x = u·HW·(d/D0)`, `y = d − D0`, `z = v·HH·(d/D0)`.

| Scene | Camera | Lens | D0 | HW | HH |
|---|---|---|---|---|---|
| iPhone | `PanoCam` | 125 | 0.85 | 0.28167 | 0.1224 |
| Duo | `DuoCam` | 155 | 1.2 | 0.49016 | 0.13935 |
| Mac | `MacCam` | 290 | 3.95 | 1.96138 | 0.24517 |

Scripts inside the .blend (Text editor), mirrored in `tools/blender/`:

- `vinyl_comp.py`: `vinyl_comp(scene, collection, D0, HW, HH, k, seed)` places the records from
  `LAYOUT`. iPhone uses it as is; Duo uses `k=1.3, seed=9`; Mac overrides `LAYOUT` with
  `mac_layout.py` and uses `k=1.0, seed=21`.
- `duo_fold.py`: `set_fold(rig, frame)` folds a Duo using the model's animation.
  Current folds: A 1, B 12, C 1, D 18, E 10, F 55 and G 55 (closed).
- Record material `Vinyl_swmpc` is procedural; per-record colours are the custom properties
  `vinyl_col`, `label_col`, `ring_col`.

## Capturing app screens

Screens come from a demo library so no real library is shown: 16 fictional albums, 138 silent
tracks with generated covers.

```sh
python3 tools/make_demo.py demo          # only if demo/music is missing
mpd --no-daemon demo/mpd.conf            # port 6601; paths in mpd.conf are absolute
```

- **iPhone and Duo:** simulators with a server pointing at the Mac on port 6601, light mode,
  status bar overridden with `xcrun simctl status_bar`, captured with
  `xcrun simctl io <udid> screenshot` (Duo: `--display=<n>` selects inner or outer).
- **Mac:** a Debug build launched with `-servers`, `-selected_server_id` and
  `-AppleInterfaceStyle Light` argument overrides, so saved servers stay untouched. Captured with
  `screencapture -x -l <window id>`. The window must be active or accents render grey.

## History

1. Three directions were proposed (Main, Daylight, Wide Shelf). Wide Shelf was picked, with
   floating records added.
2. iPhone set, several rounds: phones higher and more rotated, some crossing slide edges; records
   sharper, fewer and more varied, with white or tinted labels and procedural grooves; SF Pro
   Rounded Heavy; livelier copy; glass glare, soft shadows and a background gradient; a close-up
   phone on the smart fill slide; keyboard hidden; "AI" became "Apple Intelligence"; slides 3 and
   5 swapped.
3. Duo set: same language, plus partly folded Duos and two closed ones.
4. Mac set: desktop wallpaper changed from black to soft yellow. Then recomposed because it felt
   empty: text in a left column, larger laptop, window filling the screen, more records, and a
   Mac + Duo + iPhone group on slide 5.

Design canvas with all proposals and sheets: https://claude.ai/artifact/JznyDJL2m5KtezLX2PAaDb

## Known caveats

- Mac slide 5 says "Mac, iPhone and iPad" but shows a Mac, a Duo and an iPhone.
- Mac slide 3: the queue panel covers part of the artwork at this window size.
- MacBook screens have no reflection (display glass is transparent, screens are emission only).
- The closed Duo's outer screen has its status icons painted out.
- Mac slide 5 was rendered on its own (`renders/mac_s5.png`) and pasted into the panorama.

## Apple rules checked

1 to 10 screenshots per size, PNG or JPEG, no alpha. Required iPhone size is 1206×2622 or
1179×2556 if 6.9" is not supplied. Duo screenshots are required from April 2027 for apps built
with the iOS 27.1 SDK or later. Mac is 16:10 only.
