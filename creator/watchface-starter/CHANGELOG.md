# Changelog — BHUVI watch face (Venu 3 / Venu 3S)

Versions are what goes in the Connect IQ *App Version* field. Git tags mark released code
(`v1.4.0` = the preserved baseline: `git checkout v1.4.0` returns to it at any time).

## [1.4.3] — 2026-11-04 (branch `release/v1.4.3`, from 1.4.2; not tagged until validated)
Re-release of 1.4.2 with the final power-reserve polish, so it can be uploaded over an earlier 1.4.2.

### Changed
- **Power reserve** behaves like a real gauge: the engraved scale is constant and only the needle
  moves. 21 grooves at 5 % steps drawn as fine anti-aliased slivers, brighter at 25/50/75/100,
  a bright needle that reaches the scale. No index bar at full, no mark at empty, and the rim ends
  exactly at the last groove, so neither end shows a stub.
- **Moon Phase** is on by default.

Checks: unit tests 5/5; venu3 + venu3s build clean at `-l 3`; every edge checked anti-aliased on
the exact 454×454 simulator frame; always-on 8.6 % lit.

## [1.4.2] — 2026-11-03 (branch `feature/v1.4.2-moonphase-complications`, includes 1.4.1; not tagged until validated)
Optional moon phase (issue #13), designed with the owner over five rounds.

### Added
- **Moon Phase** (**on by default**, so it shows right after updating): classic moon disc in a semicircular window at 6 o'clock, the
  owner's first design made 10% larger with no bottom line. Two moons on a disc that turns half a
  revolution per lunar month; the new moon parks behind one of two humps. Real-mechanism proportions
  (moon 0.40 × window on a 0.59 path): the full moon is completely visible, the new moon hidden.
  Waxes on the left, wanes on the right. Sky and stars are left out in always-on.
- **Accurate phase:** `lunarAge()` uses the Moon-Sun elongation with Meeus' main periodic terms in
  double precision, recomputed hourly. Unit test against the 2024 solar eclipse, the 2025 lunar
  eclipse and the published 2026-11-17 first quarter and 2026-11-24 full moon (all within 1 h).
- **Power Reserve Position:** Automatic (10–11 when the moon is on, otherwise 7–8) / Lower left /
  Upper left. The upper position sits 0.227R from the centre, clear of BHUVI.

## [1.4.1] — 2026-11-03 (branch `feature/v1.4.1-dial-refinement`, not tagged until validated)
Visual refinement of 1.4.0 (issue #12). Same identity, every 1.4.0 setting kept.

### Changed
- **Power reserve** is now a mechanical quarter plate between 7 and 8 with an engraved scale on its
  edge: a groove every 5 %, long at full (left), shrinking to dots at empty (top), brighter quarter
  marks. Like a real gauge the scale is constant and only the hand moves: a bright, sharp needle on
  a ring pivot that reaches the scale. No index bar and no "hours left" number: the scale
  itself shows full and empty. Plate fill is left out in always-on.
- **Dial textures** catch the light (relief stronger up-left, a slightly darker rim, calmer fine
  grain). **Mottled washi** is lower in contrast: nearly black at wrist distance.
- **Hour markers** gain a flat polished top between the bevels; uniform lengths.
- **Hands** keep the 1.4.0 proportions; a touch more facet contrast, layered centre pivot.
- **Date window** slightly smaller (42×34) with centred numerals; steel bevel frame 1.5 px a side;
  the white wheel gets a soft inside-top shadow.

### Added
- **Windswept** dial texture (feathery brushed strokes), the fourth Dial Texture option.

## [1.4.0] — 2026-11-03 (tag `v1.4.0`, commit 88b11bf)

Baseline preserved before 1.4.1. Installed as a beta on the owner's Venu 3.

### Added
- **Dial Texture** (off by default): Mottled washi, Snowfall, Birch bark. One RGB565-dithered
  PNG per pattern and screen (`tools/make_textures.py`, baked at Bold).
- **Texture Strength**: Subtle / Medium (default) / Strong / Bold, applied at draw time with a
  `drawBitmap2` tint.
- **Hour Markers** (off by default): slim faceted batons in the hand metal, doubled at 12;
  the title moves under the 12 baton.
- **Date Style**: Classic gold frame (default) / Steel bevel / White date wheel / Frameless.
- **Battery Reserve Gauge** (off by default): arc between 7 and 8; hand follows battery %,
  plus an hours-left figure from `batteryInDays`.

### Notes
- Always-on keeps markers, date and gauge; drops the seconds hand and the texture (Garmin's
  10% lit-pixel rule). Measured 8.3–8.7% with everything on.
- All options off is pixel-identical to 1.3.2.

## [1.3.2] — 2026-11-03 (commit c2b57ed)
- Seconds hand and centre cap follow Hand Color (a fixed blue-grey read lavender beside gold).
- Silver retuned to a neutral steel and made the default Hand Color.

## [1.3.1]
- Hour and minute hands 40% narrower.
- Always-on shows the same face minus the seconds hand, shifted 2 px a minute for burn-in.

## [1.3.0]
- Sharp-edged blade hands (flat top, two bevels, spear point), proportions from a reference.
- Seconds hand sweeps ~20 steps/s while awake; minute hand creeps.
- Removed the Hand Style setting and the day window.

## [1.2.0] — tag-less, PR #1
- Vintage analog redesign: gold title, lance hands, day/date windows, full settings.

---

## Feature and settings reference (as of 1.4.0)

**Face:** analog (default) or digital. Analog: black dial (optionally textured), BHUVI title
in gold at 12 (under the 12 marker when markers are on), faceted blade hour/minute hands,
thin needle seconds with faceted counterweight, layered centre cap, date at 3, optional hour
markers and battery gauge. Sweep runs only while awake (~10 s after a wrist raise).

| Setting (key) | Options (default) | Analog | Digital |
|---|---|---|---|
| Title Text (`Title`) | text, max 20 (`B H U V I`) | ✓ | – |
| Title Size (`TitleSize`) | 8–40 (18) | ✓ | – |
| Face Style (`FaceStyle`) | Digital / **Analog** | ✓ | ✓ |
| Hand Color (`HandColor`) | Ivory / Gold / White / Rose Gold / **Silver** | ✓ | – |
| Accent Color (`AccentColor`) | **White** / Blue / Green / Orange / Red | – | ✓ |
| Show Title (`ShowTitle`) | **on** / off | ✓ | – |
| Show Date (`ShowDate`) | **on** / off | ✓ | – |
| Date Style (`DateStyle`) | **Classic gold** / Steel bevel / White wheel / Frameless | ✓ | – |
| Hour Markers (`HourMarkers`) | on / **off** | ✓ | – |
| Battery Reserve Gauge (`BatteryReserve`) | on / **off** | ✓ | – |
| Dial Texture (`DialTexture`) | **Off** / Mottled washi / Snowfall / Birch bark | ✓ | – |
| Texture Strength (`TextureStrength`) | Subtle / **Medium** / Strong / Bold | ✓ | – |
| Show Seconds (`ShowSeconds`) | **on** / off | ✓ | ✓ |
| Show Steps (`ShowSteps`) | on / **off** | – | ✓ |
| Show Battery (`ShowBattery`) | **on** / off | – | ✓ |

**Targets:** `venu3` (454×454), `venu3s` (390×390), minApiLevel 3.2.0 (both devices run 5.2).
**Tests:** `source/FaceMathTest.mc` (4 Toybox.Test unit tests).
