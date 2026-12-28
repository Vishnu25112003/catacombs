# Credits

Catacombs' characters, map, weapons and interface panels were made for this game. The art in `assets/art/` is modelled and rendered by `art/build_art.py` in Blender.
The app icon (`icon.png`, `assets/app_icon/`) is cropped from a picture the game's owner generated with Google Gemini.
Third-party files, with their licences:

| Files | Source | Licence | Changes |
| --- | --- | --- | --- |
| `assets/stone.jpg` | "Medieval Blocks 03", Poly Haven, https://polyhaven.com/a/medieval_blocks_03 | CC0 | Resized, greyscale |
| `assets/icons/` swords, cog, hourglass, laurel, skull | Lorc, https://game-icons.net | CC BY 3.0, https://creativecommons.org/licenses/by/3.0/ | Background removed, resized |
| `assets/icons/` person, sound, mute, reload, door, wifi | Delapouite, https://game-icons.net | CC BY 3.0, as above | Background removed, resized |
| `fonts/` | Grenze and Grenze Gotisch, Omnibus-Type | SIL Open Font License, see `fonts/OFL-*.txt` | None |

Added 2026-12-22. The CC BY icons, the fonts and Godot Engine require the texts shown under Settings > Credits and licences (`licences()` in `scripts/ui/text_page.gd`); keep them there.

## Sounds and music

Everything in `assets/sound/` is a recording released as CC0 (public domain) on OpenGameArt.org, downloaded 2026-12-23. `art/build_sound.py` cuts, cleans and levels them; `<name>` below stands for `<name>_*.wav`, `<name>_*.ogg` or `<name>.ogg`.

Formats: short one-shots are mono 16-bit wav under 60 kB. The gunshots (nailer, scatter, taper) are mono Ogg Vorbis at 48 kHz, quality 6, so they keep the crack above 11 kHz and their full tail. Re-cut 2026-12-25 after testers found them unrealistic. Their imports must keep `loop=false`, because Godot imports Ogg as looping by default.

| Files | Source | Page |
| --- | --- | --- |
| nailer, scatter, taper (gunshots) | The Free Firearm Sound Library ("Prepared SFX Library.7z"), by Ben Jaszczak, Brian Nelson, Kevin Heras and Matthew Nanney. Near-distance takes only: nailer PPSh `P_30P`, scatter Mossberg `N_30P` and Nova `O_21P`, taper Mosin Nagant `M_21P` | https://opengameart.org/content/the-free-firearm-sound-library |
| grunt, death | Grunts, male death and pain, by thebardofblasphemy | https://opengameart.org/content/grunts-male-death-and-pain |
| flesh, fall | 40 wet towel hits, by qubodup | https://opengameart.org/content/40-wet-towel-clubpoundhitattack-sounds |
| flesh | 37 hits and punches, by Independent.nu | https://opengameart.org/content/37-hitspunches |
| step | Footsteps on stone, by Fantozzi | https://opengameart.org/content/fantozzis-footsteps-grasssand-stone |
| boom | Explosions, by EZduzziteh | https://opengameart.org/content/explosions-4 |
| boom | Chunky Explosion, by Joth | https://opengameart.org/content/chunky-explosion |
| urn, boom | Cannon fire, by Thimras | https://opengameart.org/content/cannon-fire |
| bellows, wax, jet | Flare ignition, by qubodup | https://opengameart.org/content/flare-ignition |
| jet | Fireplace sound loop, by PagDev | https://opengameart.org/content/fireplace-sound-loop |
| reload_nailer | Handgun reload, by zer0_sol | https://opengameart.org/content/handgun-reload-sound-effect |
| reload_scatter | Shotgun reload, by zer0_sol | https://opengameart.org/content/shotgun-reload-sound-effects |
| reload_heavy | Gun reload sounds, by SpringySpringo | https://opengameart.org/content/gun-reload-sounds |
| stone, swap, pickup, tap | 80 CC0 RPG SFX, by rubberduck | https://opengameart.org/content/80-cc0-rpg-sfx |
| clink, fall, land, splash, tap, bell | 100 CC0 SFX, by rubberduck | https://opengameart.org/content/100-cc0-sfx |
| throw | Swishes sound pack, by artisticdude | https://opengameart.org/content/swishes-sound-pack |
| splash | Water splash, by Peludo | https://opengameart.org/content/water-splash-and-sand-footsteps |
| music_match | Dark Forces (loop), by Pro Sensory | https://opengameart.org/content/dark-forcesloop |
| music_menu | Dark Forest Theme, by cynicmusic | https://opengameart.org/content/dark-forest-theme |
