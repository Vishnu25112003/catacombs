# Catacombs issue list

**Status, 31 Dec 2026:** issues 1 to 13 are fixed in the code, and 14 to 19 are changed too. All of it is in `main`. **Every phone must get the new build**: old and new versions cannot play together (network version 13). Next: a real match on the phones, then tick the boxes that are still open.

- **Tested:** 29 Dec 2026, version 0.3.0 (code 4), on a vivo V2355 (issues 1 to 11) and a Xiaomi 2302EPCC4I (issues 12 and 13), and a Samsung Galaxy J7 2016, SM-J710F (issues 14 to 16)
- **How:** two same Wi-Fi matches with 4 players (luffy, Miguel, joel, johnwick). The phone was luffy, a guest. Miguel hosted the second match.
- **Evidence:** screen recordings, the phone's log and the code. No crashes were found on either phone.
- **Not checked:** the other players' phones, the results screen, and every single shot. Distances are estimates from the video.

| # | Issue | Priority | Evidence | Fix |
|---|---|---|---|---|
| 1 | Bullets don't start at the gun | High | Seen on video | Fixed, check in a real match |
| 2 | A phone call may drop you from the match | High | Needs a test | Fixed, check with a real call |
| 3 | Buttons and top panels hide fighters | Medium | Seen on video | Fixed |
| 4 | Death message covers the middle of the screen | Medium | Seen on video | Fixed |
| 5 | "The host ended the game" can be wrong | Medium | Found in code | Fixed |
| 6 | Names and health bars overlap | Low | Seen on video | Fixed |
| 7 | Kill list overlaps the swap button | Low | Seen on video | Fixed |
| 8 | Some bullets may be invisible on weak Wi-Fi | Low | Possible, not seen | Fixed |
| 9 | Bullets start from the body near walls and floors | Low | Possible, not seen | Changed: starts at the wall |
| 10 | Aiming at opponents is hard | High | Reported by player | Fixed, player to confirm |
| 11 | Add a scope zoom to every gun | Medium | New feature | Added, player to confirm |
| 12 | The match picture is broken on some phones | **Critical** | Seen on a Xiaomi phone | Fixed, needs a real match to confirm |
| 13 | The match runs slowly on a low-power phone | Medium | Measured | Faster, player to confirm |
| 14 | Zoom loses sight of your own fighter | High | Seen on a Samsung phone | Fixed, player to confirm |
| 15 | Kill list covers a button on a changed layout | Low | Seen on a Samsung phone | Fixed |
| 16 | The game runs slowly on the Samsung | Medium | Measured | Changed, speed not measured again yet |
| 17 | Remove the aim line | High | Asked by player | Removed |
| 18 | Zoom should show more of the map | High | Asked by player | Changed, player to confirm |
| 19 | Health in the middle of the top board | Medium | Asked by player | Changed, player to confirm |

---

## 1. Bullets don't start at the gun
**What was done:** Each screen now starts the bullet at the gun as that screen draws it. The bullet then joins its true path within a few steps, so it still lands where the host says. Tested in `tests/rules.gd`.

**Priority:** High

**What happens:** When a fighter is moving, the flash is at the gun but the bullet appears somewhere else: by the legs, above the head or behind the body. It still travels in the right direction.

**What should happen:** Every bullet appears at the tip of the gun, as drawn on that player's screen.

**How to see it**
1. Join someone else's room on the same Wi-Fi.
2. Fly up or fall fast while shooting.
3. Look at where the bullet first appears. It is clearest with the Bone Scatter.

**What the video shows**

| Shooter | Moving or aiming | Where the bullet appears |
|---|---|---|
| luffy (own fighter) | Flying up | About 12 px below the gun |
| luffy | Aiming down | Beside or above the head |
| luffy | Aiming left | Behind the head, on the right |
| luffy | Aiming up and right | By the legs |
| joel | Falling | About 58 px below the gun, under the feet |
| Miguel | Flying up | Above the gun |

In the worst of luffy's shots the gap is roughly 60 to 70 px.

![Top: joel falling. Bottom: luffy flying up](issues/1-bullets-joel-and-luffy.jpg)
![Four of luffy's shots, frame by frame, with the aim stick below each](issues/1-bullets-own-shots.jpg)

**Likely cause:** The host sends the bullet's start position and the guest draws it there unchanged. By then the guest is showing the fighter somewhere else:
- The guest's own fighter is drawn ahead of the host, which keeps about 4 inputs waiting (about 67 ms) on top of the Wi-Fi delay.
- Other fighters are drawn at least 6 ticks (about 100 ms) in the past.

**Code:** `scripts/autoload/net.gd:450` (`shot`) and `:462` (`lob`), `scripts/game/match.gd:315` (`_fire`) and `:332` (`show_shot`), `scripts/net/host_sync.gd:9` (`CUSHION`), `scripts/net/replica.gd:114` (`_show_others`).

**Fix idea:** On guests, start the drawn bullet at the gun as shown on that screen. The host keeps deciding hits and damage. Check that the bullet still appears to land where the host says it hit, and that thrown pots and mortar shots still burst in the right place.

**Done when**
- [ ] On a guest, bullets start at the gun while standing, running, flying up and falling.
- [ ] This is true for the guest's own fighter and for other players.
- [ ] It works with every weapon and with firepots.
- [ ] Hits and damage are the same as before.
- [ ] The host's own view and matches against bots are unchanged.

**Note:** Commit `41b84f4` (27 Dec) fixed the gun tip position itself. It did not cover this delay.

---

## 2. A phone call may drop you from the match
**What was done:** Tested with two copies of the game on a computer, by stopping the guest (`tests/back.sh`). A 12-second stop no longer drops you; a place is kept for about 20 seconds. After a longer stop, a **Rejoin** button brings you back with your score. After a crash, joining the same room again with the same name does too. If the host is the one interrupted, guests see "Waiting for the host". A real phone call has not been tried.

**Priority:** High. **Needs a test first.**

**What happens:** A call came in with just under a minute left. Android paused the game for about 15 seconds. When the game came back the match menu was open, and later the player was sent to the "Play with friends" screen with "The host ended the game."

**What should happen:** After a short interruption you are still in the match, or you can rejoin in one tap.

**Not known:** Whether the pause cut the connection or Miguel really ended the match.

**How to test**
1. Join a same Wi-Fi match as a guest.
2. Leave the app for 5, 15 and 30 seconds, then return. Also try a real call.
3. Note whether you are still in the match, and whether the host's match continues.
4. Repeat with the host's phone interrupted.

**Code:** `scripts/game/match.gd:429` (opens the menu when paused), `scripts/autoload/net.gd:69` (lost connection), `:324` (`_slot_for`, already gives a returning player their old place if the name matches).

**Fix idea:** Offer a "Rejoin" button after a lost connection.

**Done when**
- [ ] The test above is finished and its results are written here.
- [ ] A guest can get back into the match quickly, with their score kept.

---

## 3. Buttons and top panels hide fighters
**What was done:** A button or top panel turns see-through while a fighter is behind it. Unused controls are always slightly see-through.

**Priority:** Medium

**What happens:** The firepot, reload and aim controls cover fighters, including your own. The panels along the top hide enemies above you. In one moment Miguel's head and name were behind the score panel.

**What should happen:** You can always see your own fighter, and enemies are not fully hidden.

![Miguel behind the score panel and reload button](issues/3-panels-hide-enemy.jpg)

**Note:** The buttons on this phone are not in the default positions, so part of this comes from the player's own layout. Check the default layout too.

**Code:** `scripts/ui/touch_controls.gd` (drawing), `scripts/autoload/config.gd:9` (default positions), `scripts/ui/hud.gd:68` (top panels), `scripts/game/match.gd` `_physics_process` (camera).

**Fix ideas:** Fade a button or panel when a fighter is behind it, make unused controls more see-through, or make the top panels smaller.

**Done when**
- [ ] Fighters can be seen behind buttons and top panels.
- [ ] Controls are still easy to find and read.
- [ ] Checked with the default layout and a custom one.

---

## 4. Death message covers the middle of the screen
**What was done:** The message is now one small panel under the top board.

![The new death message](issues/4-fixed.jpg)

**Priority:** Medium

**What happens:** The "Killed by ..." panel sits in the middle for the 3 seconds before you respawn and hides the fight.

**What should happen:** You can see who killed you and still watch the fight.

![The death message over the fight](issues/4-death-message.jpg)

**Code:** `scripts/ui/hud.gd:84` (`_death`). The panel is at least 560 wide and 196 high on a 1280 x 720 screen.

**Fix idea:** Make it smaller and move it away from the centre.

**Done when**
- [ ] The middle of the screen is clear while you wait.
- [ ] The killer, weapon and countdown are still easy to read.

---

## 5. "The host ended the game" can be wrong
**What was done:** The host now tells guests when it ends the game. Anything else says "Connection lost. Check your Wi-Fi." Tested in `tests/back.sh`.

**Priority:** Medium

**What happens:** In same Wi-Fi play, a guest sees this message for any lost connection, even if the host is still playing. It appeared after both matches. The first match stopped with about 3 minutes left, and this phone had not been paused.

**What should happen:** The message says whether the host ended the game or the connection was lost.

**Code:** `scripts/autoload/net.gd:69`.

**Fix idea:** Have the host tell guests when it ends the game on purpose. Otherwise show "Connection lost."

**Done when**
- [ ] Ending the game as host shows "The host ended the game."
- [ ] Losing Wi-Fi or being paused too long shows "Connection lost."

**Ask Miguel**
- Did you end the first match, or did your game close?
- Did the second match continue after luffy dropped out?

---

## 6. Names and health bars overlap
**What was done:** Names now make room for each other in a row of any length. Tested with four.

**Priority:** Low

**What happens:** When fighters are close, one fighter's health bar can cover the other's name.

![joel's name partly covered by luffy's health bar](issues/6-names-overlap.jpg)

**Code:** `scripts/game/fighter_art.gd:159` (`_name_lift`). It only raises names for fighters within 150 across and 50 up, and a comment there already mentions a limit with three or more fighters in a row.

**Done when**
- [ ] Names and health bars can be read with 2, 3 and 4 fighters close together.

---

## 7. Kill list overlaps the swap button
**What was done:** They do not overlap in the default layout. If a player keeps a button there, the list moves to the left side.

**Priority:** Low

**What happens:** The list of kills on the right is drawn over the swap weapon button. See the picture in issue 4. This phone uses a custom button layout, so check the default layout too.

**Code:** `scripts/ui/hud.gd:177` (`_feed_row`).

**Done when**
- [ ] The kill list and the swap button do not overlap in the default layout.

---

## 8. Some bullets may be invisible on weak Wi-Fi
**What was done:** Bullets are now sent again when lost. Measured on a simulated bad link: with 3% of messages lost, all 363 bullets arrived (before: 357) and the usual delay stayed 48 ms. With 10% lost, all arrived (before: 332), but 1 in 10 came more than 165 ms late.

**Priority:** Low. **Possible, found in code only.**

**What could happen:** You take damage without seeing a shot, because a lost bullet message is not sent again.

**Code:** `scripts/autoload/net.gd:449` (`shot` is sent as "unreliable").

**Next step:** Test on weak Wi-Fi before changing anything. Resending every bullet could add delay.

---

## 9. Bullets start from the body near walls and floors
**What was done:** Decided: the bullet starts where the gun meets the wall, on the shooter's side. Nobody can shoot through walls.

**Priority:** Low. **Possible, found in code only.**

**What could happen:** If the gun tip is inside a wall or floor, the bullet starts from the middle of the body. This is deliberate, so nobody can shoot through walls, but it may look wrong.

**Code:** `scripts/game/match.gd:315` (`_fire`).

**Decide:** Keep it, or start the bullet where the gun meets the wall.

---

## 10. Aiming at opponents is hard
**What was done:** Four changes:
- **Fair hits for guests:** the host checks a guest's shot against where that guest saw the opponent, looking back at most 15 ticks (a quarter of a second).
- **Aim line (removed again, see issue 17):** a thin line shows where the shot will go, with the arc for the Urn Mortar. It turns orange on an opponent.
- **Touch aim help:** pulls a near miss towards the opponent. Settings has a switch for it.
- **More room to aim:** the gun fires at 70% of the stick, not 60%.

The offline against guest comparison was not played by a person.

**Priority:** High. **Reported by the player.** The exact cause is not confirmed yet.

**What happens:** Aiming does not feel right, and it is hard to hit an opponent even when you seem to be pointing at them.

**What should happen:** You can tell where a shot will go, and a shot that looks on target hits.

**Likely causes found in the code**

| Cause | Why it makes aiming hard | Code |
|---|---|---|
| Guests see opponents in the past | Others are drawn at least 100 ms late, and your shot takes at least 67 ms more to count on the host. A running opponent moves about 39 px in that time, but is only 38 px wide. The host does not make up for this. | `scripts/net/replica.gd:114`, `scripts/net/host_sync.gd:9` |
| Bullets start in the wrong place | You cannot correct your aim from what you see (issue 1). | See issue 1 |
| No aim line or crosshair | Nothing shows where the gun points at a distance. | `scripts/game/fighter_art.gd` (`_gun`) |
| No aim help on touch | A small thumb movement is a big miss far away. | `scripts/game/human_input.gd` |
| Little room to aim before firing | The gun fires once the stick passes 60%, so careful aiming easily becomes a shot. | `scripts/ui/touch_controls.gd` (`firing`) |
| Long shots go off screen | The Long Taper reaches 1500, but on this phone you see only about 780 ahead. | `scripts/game/weapons.gd`, `scripts/game/match.gd:8` |

**How to find the main cause:** Play the same fight against bots offline, then as a guest.
- Bad only as a guest: the delay is the main cause.
- Bad in both: the stick and the missing aim line are the main cause.

**Fix ideas, in order**
1. Fix issue 1 first, then test aiming again.
2. Add a thin aim line or crosshair.
3. Have the host check hits against where the shooter saw the opponent, with a limit so it stays fair.
4. Add light aim help on touch, with a setting to turn it off.

**Done when**
- [ ] The offline and guest test is finished and its results are written here.
- [ ] You can see where the gun points.
- [ ] As a guest, a shot that looks on target at a running opponent hits.
- [ ] The player who reported this agrees that aiming feels right.

**Still needed from the player:** Which gun, near or far, standing or flying, and does it also happen against bots?

---

## 11. Add a scope zoom to every gun
**Changed by issue 18:** zoom now shows more of the map. The text and picture below describe the first version, which made things bigger.

**What was done:** Added as in the table below. Tap the magnifier button (or Z) for the next level; after the last one the view returns to normal. The view moves to what the gun points at. Zoom ends when you change guns or die. An older saved layout gets the button in a free place.

![4x and 7x](issues/11-zoom.jpg)

**Priority:** Medium. **New feature, requested by the player.**

**What is wanted**
- Every gun has a zoom. The strongest zoom depends on the gun.
- The player chooses the zoom level during play.
- The sniper goes up to 7x: 2x, 3x, 4x, 5x, 6x, 7x.
- The Coffin Nailer goes up to 4x: 2x, 3x, 4x.
- The zoom button can be moved and resized on the Touch controls page, like the other buttons.

**Zoom for each gun.** Confirmed by the player on 29 Dec 2026. The game has no USP, so the Coffin Nailer gets its 4x limit. No new gun is needed.

| Gun in the game | Type | Zoom levels | Status |
|---|---|---|---|
| Long Taper | Sniper | 2x, 3x, 4x, 5x, 6x, 7x | Confirmed |
| Coffin Nailer | Rapid fire | 2x, 3x, 4x | Confirmed |
| Urn Mortar | Launcher | 2x, 3x | Confirmed |
| Bone Scatter | Shotgun, short range | 2x | Confirmed |
| Bellows | Flame, very short range | 2x | Confirmed |

**How it should work (suggested)**
- Tap the zoom button to go to the next level. After the last one it returns to normal view.
- The button shows the current level, for example "4x".
- Zoom resets when you swap guns or die.
- Aiming is slower and finer while zoomed.

**Important design point:** This is a side-view game, so zooming in also shows less of the map. At a true 7x, this phone would show an area only about 190 x 86, and a fighter is 66 tall. The view must therefore move ahead towards the aim, or the opponent will be off screen. Try 2x, 4x and 7x in a quick prototype first, and check that the art still looks sharp.

**Where the work is**
- [ ] Zoom levels for each gun: `scripts/game/weapons.gd`
- [ ] Camera zoom and looking ahead: `scripts/game/match.gd:8` (`ZOOM`) and `_physics_process`
- [ ] The zoom button: `scripts/ui/touch_controls.gd` (`BUTTONS`, `_button`)
- [ ] Its default place and saved position: `scripts/autoload/config.gd:9` (`CONTROLS`)
- [ ] Its name on the Touch controls page: `scripts/ui/controls_editor.gd` (`NAMES`)
- [ ] A keyboard key, also on the Keyboard page: `scripts/autoload/config.gd:16` (`KEYS`), `scripts/ui/menu.gd:246`
- [ ] Tests for the button, layout and zoom levels: `tests/touch.gd`, `tests/layout.gd`

Zoom changes only the player's own view, so it should not need any change to what is sent over the network.

**Done when**
- [ ] Every gun zooms, and only up to its own limit.
- [ ] Each gun offers exactly the levels in the table above.
- [ ] The opponent you aim at stays on screen while zoomed.
- [ ] The button can be moved, resized and reset on the Touch controls page, and stays there after a restart.
- [ ] Players with an older saved layout also get the button, without it covering another one.
- [ ] It works on a phone and with a keyboard.

**To decide**
- Tap to change the level, or hold and slide?

---

## 12. The match picture is broken on some phones
**Priority:** Critical. The match cannot be played on this phone.

**Status, 29 Dec 2026:** Fixed in `scripts/game/map_art.gd`. The cause was the 3D edge smoothing setting. It is now turned off on PowerVR phones only, so other devices are unchanged.

| Tested on this phone, bots playing | Picture | Frames per second |
|---|---|---|
| Edge smoothing on (as before) | Broken, 3 of 3 tries | 36 to 39 |
| Edge smoothing off | Clean, 2 of 2 tries | 41 to 48 |
| 3D room off | Clean, but no room | 56 |
| The fix, started like the real game | Clean, 2 matches in a row | 36 to 50 |

![The same phone with the fix](issues/12-fixed-xiaomi.jpg)

**Watch for:** In the first test app, which skipped the loading screen, fighters' bodies were not drawn on this phone. They were drawn when the game started normally. The reason is not known.

**Phone:** Xiaomi 2302EPCC4I, Android 13, PowerVR GE8320 graphics, 32-bit version 0.3.0. The menus look normal and the game does not crash. The vivo V2355 (Adreno 613) does not have this problem.

**What happens**
- The screen turns dark around the edges until only an oval is left.
- Fighters leave copies of themselves behind.
- Glows get brighter until part of the screen is solid white.
- Old messages stay on screen. "Killed by Miguel" was still there after the player had respawned with 100 health.

**What should happen:** The picture is the same as on other phones.

**Player report:** Free Fire runs smoothly on this same phone. So the phone is good enough for games, and this must be fixed in Catacombs. "Buy a better phone" is not an answer.

![Top: 4:53 left. Bottom: 4:23 left](issues/12-broken-picture-xiaomi.jpg)

**Likely cause:** The screen is not cleared and the 3D room is not redrawn every frame, so each new frame is drawn over the last one. This explains every symptom. The dark edge effect (`shaders/vignette.gdshader`) leaves exactly this oval untouched, and adds more darkness outside it every frame.

The tests above show that the 3D edge smoothing setting (`anti_aliasing/quality/msaa_3d=1`) triggers it on this graphics chip. Whether the fault is in Godot or in the phone's graphics driver is not known. Firefox and Unity have also had reports of old picture content staying on screen with PowerVR chips:
- https://bugzilla.mozilla.org/show_bug.cgi?id=1719345
- https://issuetracker.unity3d.com/issues/android-opengl-not-every-renderpass-calls-glinvalidateframebuffer-when-blit-type-is-set-to-never

**Code:** `project.godot:37` (`msaa_3d`), `scripts/game/map_art.gd` (3D room and camera), `shaders/vignette.gdshader`.

**Done when**
- [ ] A full match on this phone has no oval, copies, white areas or old messages.
- [ ] The vivo and a computer still look the same as before. (They do not use the new code path.)
- [ ] Another phone with a PowerVR chip is checked, if one is available.

---

## 13. The match runs slowly on a low-power phone
**What was done:** Measured part by part on the Xiaomi. The score board and touch buttons were redrawn every frame even when nothing changed, and the dark edge effect filled the whole screen. Both are fixed. Bot matches went from about 42 to 53 to 57 frames per second. One 0.4 second pause was seen in 32 seconds of play; its cause is not known.

**Priority:** Medium

**What happens:** On the Xiaomi phone in issue 12, the menu runs at about 60 frames per second, but a match runs at about 40, with drops to 19.

**What should happen:** A match stays close to 60, or at a steady lower speed. Free Fire is reported to run smoothly on this phone, so a smooth match is a fair target.

**Ideas to check after profiling:** Catacombs has no graphics quality setting and always draws at full screen resolution. A "Low" setting could turn off edge smoothing, simplify the water and glow effects, and draw the 3D room at a lower resolution.

**After the fix for issue 12:** bot matches ran at 36 to 50. With the 3D room off it reached 56, so drawing the room is a large part of the cost.

**What was measured before the fix:** The game's main drawing thread used 99% of one processor core. The phone was not overheating. The phone's storage was 98% full, which may also slow it down. This was measured for about 4 minutes in a 4-player match, while issue 12 was happening.

**Next step:** Profile a match on this phone before changing anything.

**Done when**
- [ ] The speed is measured again in a real 4-player match.
- [ ] A 4-player match feels smooth on this phone, and its owner agrees.

---

## 14. Zoom loses sight of your own fighter
**Replaced by issue 18:** your fighter stays in view at every level.

**What was done:** With no opponent in line, the zoomed view now stays close to you. It still goes to an opponent when one is in line. A firepot-style shot still shows where it lands. Tested in `tests/rules.gd`.

**Priority:** High

**What happens:** With zoom on and nobody in line, the view jumps to the far end of the aim line. The screen shows only wall and your own fighter is gone, at 2x and at 4x.

**What should happen:** You can always see your own fighter when there is nobody to look at.

**When it happens:** Coffin Nailer, bot match, Samsung.

**Done when**
- [ ] A player has used zoom in a real match and agrees it feels right.

---

## 15. Kill list covers a button on a changed layout
**What was done:** The list now looks for the nearest free place on either side, using the player's own button layout. Tested in `tests/touch.gd`.

**Priority:** Low

**What happens:** This phone has its own button layout. The kill list was drawn over the swap button, because the snuffer button was in the other corner the list could use.

**What should happen:** The list never covers a button.

**Done when**
- [ ] Checked on this phone with the new version.

---

## 16. The game runs slowly on the Samsung
**What was done:** The glow around the wall candles covered much of the screen and did a lot of work for each pixel. It now does much less and looks the same. The menu wall also does a little less work.

**Priority:** Medium

**What happens:** A bot match ran at about 39 frames per second and the menu at about 38. There were no long pauses (the worst was 67 ms).

**What was measured:** The graphics chip was 100% busy. In a test copy of the game, hiding the candle glow raised a match from about 50 to 57, and hiding the 3D room gave about 59. The test copy runs faster than the real game did, so compare its numbers only with each other.

**Next step:** Measure the new version on this phone, with edge smoothing on and off.

**Done when**
- [ ] The speed is measured again on this phone.
- [ ] A match feels smooth to its owner.

---

## 17. Remove the aim line
**What was done:** The line and its dot are gone, on touch and with a mouse. Touch aim help is still there, with its switch in Settings.

**Priority:** High. **Asked by the player.**

---

## 18. Zoom should show more of the map
**What was done:** Each level now moves the view back, so you see further. The limit for each gun is the same as before. The map is only about three screens wide, so 2x cannot show twice as much: the sniper's 7x shows as much of the map as fits the screen, and the other levels are even steps up to it. Names and health bars keep their size. Aiming is as fast as without zoom. Tested in `tests/rules.gd`.

**Priority:** High. **Asked by the player.**

**What happened:** 2x, 3x and so on made the fighters bigger and showed less of the map.

**Done when**
- [ ] The player agrees each level shows the right amount.

---

## 19. Health in the middle of the top board
**What was done:** The clock is on the left, health and gun in the middle, and the kill board on the right. With a very long name the row moves a little left, so it stays clear of the pause button. Tested in `tests/touch.gd`.

**Priority:** Medium. **Asked by the player.**

---

# Add new issues here

Copy this block, use the next number (20), and add a row to the table at the top. Rough notes are fine.

```
## 20. Short name of the issue
**Priority:** High / Medium / Low

**What happens:**

**What should happen:**

**When it happens:** (weapon, what you were doing, host or guest, phone)

**Picture or video:**
```
