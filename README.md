# Catacombs

An original 2.5D jetpack arena shooter for Godot 4.8 (GDScript). Candle-headed
wanderers fight through the Drowned Ossuary; your flame is your health.
The map, characters, weapons and art were made for this project. Art is
modelled in code and rendered with Blender, and the sounds and music are
public-domain recordings cut by `art/build_sound.py`. Third-party stone textures, icons
and fonts are listed with their licences in `CREDITS.md`.

## Play on this computer

    godot --path .

| Action | Keyboard and mouse | Touch |
| --- | --- | --- |
| Move, fly | A / D, W or Space | Left stick, push up to fly |
| Crouch: slower, half damage, harder to hit | S | Left stick, push down |
| Dive, in low gravity | S | Left stick, push down |
| Aim, fire | Mouse, left button | Right stick, push past the inner ring to fire, or tap |
| Firepot | G or right button | Pot button |
| Swing the candle snuffer: kills when touching, weaker with distance, a short dash on the move | F | Bell button |
| Swap, reload | Q, R | Arrow buttons |
| Zoom out to see more of the map: again for the next level, then back; each gun has its own limit | Z | Magnifier button |
| Pause | Esc | Top-right button |

Settings, and the pause menu during a match, have Touch controls: drag any stick or button to move it,
and make it bigger or smaller.
Settings also has Keyboard, to pick a new key for each action. The mouse buttons always fire and throw.

## Test

    tests/run.sh /tmp/catacombs-shots

Runs three full bot matches (normal, weightless and heavy), a check of every match rule, a touch-control test, a Wi-Fi match and an online match between
several processes, a guest whose game stops and rejoins (`tests/back.sh <dir>`), and a screenshot pass together. `tests/net.sh <dir>` runs only the Wi-Fi
match and `tests/online.sh <dir>` only the online one; `tests/crowd.sh <dir> lan` or `online` fills a room with 64 players (the online ones need Node, and fetch Wrangler).

## Android build

1. Install a JDK (17 or newer) and the Android SDK with `platform-tools` and `build-tools`.
2. Create a debug key:

       keytool -genkeypair -keystore ~/.android/debug.keystore -alias androiddebugkey \
         -storepass android -keypass android -keyalg RSA -validity 10000 -dname "CN=Android Debug"

3. In Godot, Editor Settings > Export > Android: set the Java SDK path, Android SDK path and debug keystore.
4. `godot --headless --export-debug Android build/catacombs.apk`

### Release files

The release key is `~/keys/catacombs-upload.keystore`, with its password in the file next to it. Keep a copy of both somewhere
safe, and never commit them. Raise `version/code` in both Android presets for every upload.

    export GODOT_ANDROID_KEYSTORE_RELEASE_PATH=~/keys/catacombs-upload.keystore
    export GODOT_ANDROID_KEYSTORE_RELEASE_USER=catacombs
    export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$(cat ~/keys/catacombs-upload-password.txt)"
    godot --headless --export-release Android build/catacombs.apk          # to give to testers
    godot --headless --export-release "Google Play" build/catacombs.aab    # to upload

The second needs `android_source.zip` among Godot's export templates, and once `--install-android-build-template`.
The privacy policy is `legal/privacy.txt`, shown under Settings. Change it when the game handles data differently.
The relay also shows it at `/privacy`, the link for the store pages, so deploy the relay after changing it. Store texts and form
answers are in `store/listing.md`.

## iOS build

Needs a Mac with Xcode, an Apple team ID (set it in the iOS export preset) and
Godot's iOS export template. Export the Xcode project, then sign and run it from Xcode.

The app ID is `com.catacombsplay.game` in `export_presets.cfg`. It can only be changed before the first store upload.

## Play worldwide

Tap Play worldwide. It needs internet and the same game version, but no code:

- **Playground:** Play now drops you into one endless match with no clock, 16 people at most in each.
  Only real people play. If nobody is there, your phone opens a new one and others join you.
  If the person whose phone runs it leaves, the others move to another by themselves; scores start again.
- **Public rooms:** Create public room lists your room for everyone, with your own rules. Others tap it, or
  tap Join a random room, before or during the match.

Strangers never see the name you typed, only one the game picks, like "Tallow 27" (`ALIASES` in `net.gd`, and the same list
in `relay/worker.js`).

## Play with friends

Any number of players, in practice up to 64 (`MAX_PLAYERS` in `net.gd`). Everyone needs the same version. Tap Play with friends, then:

- **Same Wi-Fi or hotspot:** one person taps Create room. It shows up by itself on the
  others' screens, and they tap it. No internet needed.
- **Different places:** one person taps Create online room and sends the five-letter code.
  The others type it under Online and tap Join.

The host taps Customize to change the match, and starts once someone has joined (a public room can start
at once). There are no bots here; they are only in Play against bots. Everyone in
the room sees the chosen rules. Play against bots has the same page.

| Rule | Choices |
| --- | --- |
| Max players | 2 to 32, or unlimited (friends only) |
| Match length | 2 minutes to 2 hours, or no limit (the host ends it from the pause menu) |
| Gravity | 0% (weightless) to 200% |
| Boost | 25% to 300%, or endless |
| Weapon drops | Off, or 50% to 400% as fast |
| First weapon | Any of the five; it never runs out for good |
| Special | None, self healing, fast reload or double damage, for everyone |

The choices are the table in `scripts/game/rules.gd`.

The host's device runs the match, so the host must keep the game open. If a friend
drops out, their score stays in the table, and is theirs again if they come back with the same name.
Anyone can join during a match. On a computer
with a firewall, allow UDP ports 27431 (match) and 27432 (finding games).

### The online relay

Mobile networks block phones from reaching each other directly, so online matches pass
through a small relay, `relay/worker.js`, on Cloudflare's free plan. It hands out codes, keeps
the list of public rooms, passes messages on and turns away floods; the host's phone still runs the match. It is live, and `relay` in
`scripts/autoload/net.gd` holds its address. To update it, or move it to another account:

    cd relay
    npx wrangler@4.177.0 login
    npx wrangler@4.177.0 deploy

If the address changes, put the new one in `net.gd`, with `wss://` in place of
`https://`, and build again. `RELAY=wss://... tests/online.sh <dir>` plays a test match through it,
and `RELAY=wss://... tests/world.sh <dir>` tries the public rooms and the playground.

The free plan allows about 100,000 messages a day in Cloudflare's counting, which is roughly
2 hours of play a day with 8 friends or half an hour with 64. It starts again at 00:00 UTC.
Everyone in the world shares that allowance; when it runs out, online play stops until then, and Wi-Fi play goes on.
More needs the paid Workers plan (from $5 a month).

How it works: `net.gd` handles rooms and messages, `host_sync.gd` feeds guests' inputs
into the host's match and sends out its state, and `replica.gd` predicts a guest's own
fighter and smooths the others. Guests only ever send inputs. Bump `VERSION` in
`net.gd` whenever the messages or game rules change.

## Changing the map or art

The loading screen is `scripts/ui/loading.gd`, with `icon.png` brought to life by `shaders/emblem.gdshader` (the wick and
eyes are measured there). It can only show while the game loads if the scripts that start before it stay light:
`tests/loading.gd` fails when one of them pulls in the match. After changing the icon or the ring, run
`godot res://tests/loading.tscn -- <folder>` and copy its `boot.png` to `assets/`.

Play is flat 2D; the crypt around it is a 3D set with its light painted in. `scripts/game/map_art.gd`
slants a 3D camera so the set lines up exactly with the 2D play plane. The set is rendered from `SOLIDS`
and `LAMPS` in `scripts/game/crypt_map.gd`. After changing either, build it again (about 10 minutes;
`DRAFT=0.3` gives a rough look in 30 seconds). `tests/run.sh` fails if walls moved and the set did not.

1. `blender -b --factory-startup -P art/build_art.py -- OUT_DIR assets/stone.jpg TITLE_TTF room`
2. Copy `room.obj` and `props.png` from `OUT_DIR` to `assets/art/`, and save `room_0.png`, `room_1.png`
   and `faces.png` there as `.jpg` files.

The other jobs are the `job_` functions in `art/build_art.py`. `TITLE_TTF` is only read by the `title` job.
