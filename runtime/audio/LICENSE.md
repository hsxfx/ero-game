# Runtime SFX licenses

Shipped files under `runtime/audio/sfx/` are a curated subset of Kenney CC0 packs.
CC0 waives copyright; credit is requested but not required. The original license
files from each zip are kept next to this document.

## Packs

| Pack | Author | SPDX | Source | Original license file |
| --- | --- | --- | --- | --- |
| Interface Sounds 1.0 | Kenney (www.kenney.nl) | CC0-1.0 | https://kenney.nl/assets/interface-sounds | `kenney-interface-sounds-License.txt` |
| RPG Audio | Kenney Vleugels (www.kenney.nl) | CC0-1.0 | https://kenney.nl/assets/rpg-audio | `kenney-rpg-audio-license.txt` |

OpenGameArt mirrors used for download (same Kenney CC0 zips):

- https://opengameart.org/content/interface-sounds
- https://opengameart.org/content/50-rpg-sound-effects

Legal text: https://creativecommons.org/publicdomain/zero/1.0/

No files from other authors. Nothing was scraped without a published CC0 license.
Kenney files were copied as Ogg Vorbis; they were not pitch-shifted or re-composed.
Catalog events without a `file` (`rain`, `thunder`, `whisper`, `bell`, `horn`, `burn`, `alarm`)
are original one-shots rendered at runtime by `runtime/scripts/audio/audio_synth.gd` (MIT).
Mapping of in-game events to original filenames is in `ATTRIBUTION.md`.
Stage-direction keywords from 《暗红王座》分幕 are in `sfx/cues.json`.
