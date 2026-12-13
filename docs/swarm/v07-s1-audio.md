# v0.7 stream S1: Audio

Branch `swarm7/s1-audio`. Every v0.7 sound is synthesized offline by
`tools/make_sounds.py` (numpy/scipy, deterministic, no downloads) and hooked in
`scripts/autoload/audio.gd` to the v0.7 events and `sfx_cue` kinds of the brief.
A new "siege" music loop plays on nights with raid waves.

## Files
| File | What |
|---|---|
| `tools/make_sounds.py` | New section "v0.7 SFX (stream S1)": gun / impact / explosion / village / fun / UI recipes + helpers (`_crack`, `_blast`, `_bark`, `_metal`, `_clack`, `_rolling_echo`, `_slide`, `_debris`, `_horn`, `_war_drum`, `_mushroom_cheer`, `_hammer_hit`, `_saw_rasp`, `_gibberish`, `_whistle`). New instruments `i_lead_brass`, `i_hey`, new song `song_siege()`. Existing sounds are unchanged (a full rerun rewrites them byte for byte). |
| `assets/audio/sfx/*.wav` | 108 new files (71 sounds, some with 2-6 takes) + `.import`. |
| `assets/audio/music/siege.wav` | D minor, 152 BPM, 16 bars, 25.3 s seamless loop: galloping bass, power chords, taiko 3-3-2 toms, march snare, pluck hook then brass lead, string ostinato, a "HEY! HEY!" crowd and a riser into the loop point. K-loudness -15.5 dB like the other 4 tracks (spread 0.00 dB). |
| `scripts/autoload/audio.gd` | v0.7 hooks + a mixer for automatic fire (below). All v0.6 behaviour kept. |
| `tests/sections/82_audio_v07.gd` | 58 checks (mapping, hooks, placement, spam, ducking, reactions, music). |

Regenerate: `python3 tools/make_sounds.py` (all, ~12 s) or `python3 tools/make_sounds.py gun_smg siege`
(some), then `$GODOT --headless --path . --import`. The tool rewrites the `TRIM` table in
`audio.gd`; checks: ALL AUDIO CHECKS PASSED.

## Sounds
- **Guns** (each its own sound and rule): `gun_pistol` x3 (snappy crack), `gun_shotgun` x2
  (boom) + `shotgun_pump` 0.34 s later, `gun_smg` x4 (short rattle), `gun_rifle` x2 (crack +
  rolling echo tail), `gun_rocket` (whoosh), `gun_minigun` x3 (buzz) + `minigun_spin` /
  `minigun_stop`, `gun_raider` x3 + `gun_neighbor` x2 (blue "alien spore blaster"),
  `gun_turret_mg` x3, `gun_cannon`, `gun_mortar` (hollow tube thump).
- **Gun handling**: `reload_start`, `reload_mag`, `reload_end` (slide), `reload_shell`,
  `reload_heavy` (rocket tube), `reload_belt` (minigun), `dry_fire`, `shell_drop` x4,
  `weapon_swap`, `ammo_low` (tick on the last rounds, rising pitch), `mag_empty` (PING).
- **Impacts / blasts**: `impact_flesh` x3, `impact_wood` x3, `impact_ground` x3 (one is a
  ricochet), `impact_shield` x2, `explosion_small`, `explosion_big` (the v0.6 `explosion` is the
  middle tier), `debris` (falls after a blast), `mortar_whistle`, `tesla_zap` x3,
  `barricade_hit` x2, `turret_build`.
- **Waves**: `wave_horn` (war horn + drums), `wave_start`, `wave_clear`, `waves_victory`
  (fanfare), `raider_warcry` x3, `raider_spawn`, `bomber_fuse`.
- **Village**: `hammer` x3, `village_upgrade`, `village_level_up` (big fanfare),
  `building_upgrade`, `building_wreck` (crash), `building_repair`, `villager_chatter` x6
  (mushroom gibberish), `villager_cheer`, `tax_collected`, `blue_grow` (the neighbor's camp grows).
- **Fun**: `plane_flyby`, `crate_land`, `crate_open`, `goblin_laugh` x2, `goblin_coin`,
  `target_pop`, `target_hit`, `range_start`, `range_end`, `fun_alert`, `fun_win`, `fun_fail`.
- **UI**: `ui_open`, `ui_close`, `ui_tab`, `ui_buy`, `ui_deny`, `ui_upgrade`.

Guns were rebalanced after a band analysis: the first drafts were mostly sub-bass (pistol
69% of K-weighted energy below 120 Hz), now they have a mid "bark" and a crack
(centroids: pistol ~2.0 kHz, SMG ~2.9 kHz, minigun ~0.9 kHz, turret MG ~2.1 kHz).

## What plays when
| Trigger | Sound(s) |
|---|---|
| `gun_fired(id, pos, team)` | `GUN_SOUNDS[id]`, placed at `pos`. Unknown ids: keyword guess (`GUN_KEYWORDS`: "shot", "mini", "uzi", "sniper", "cannon"...), else blue team = `gun_raider`, red = `gun_pistol`. Shotgun: pump after. Minigun: `minigun_stop` once the burst ends (4+ shots, 0.12 s silence). |
| `bullet_impact(pos, surface)` | `impact_<surface>` (unknown = ground). A bullet hit on flesh/wood replaces the melee `hit` that Combat's `player_hit_landed` would add in the same frame (crits still add `crit`). |
| `explosion(pos, radius, team)` | radius < 90 `explosion_small`, < 170 `explosion`, else `explosion_big`; pitch drops with the radius; `debris` 0.22 s later; ducks music; heard (quietly) from anywhere. |
| `ammo_changed` | `ammo_low` ticks for the last max(2, min(8, mag/4)) rounds, `mag_empty` at 0. Only on a real shot (same weapon, count - 1, not reloading). |
| `reload_started(id, sec)` | mag: `reload_start` + `reload_mag` at 55%; shotgun: 2-5 `reload_shell`; rocket: `reload_heavy`; minigun: `reload_belt`. Cancelled by `reload_finished`, another reload or `weapon_swap`. |
| `reload_finished(id)` | `reload_end` (slide rack); shotgun `shotgun_pump`; minigun + spin. |
| `wave_started` | siege on: `wave_start` + `wave_horn` (after the dusk gong), music -> `siege` (unless the boss theme plays). |
| `wave_cleared(w, total)` | `wave_clear` (not for the last wave: that one gets the fanfare). |
| `all_waves_cleared` | `waves_victory`, big duck, then back to the night music after `siege_return_sec` (3 s). |
| `village_level_changed(l, true)` | `village_level_up` + duck. `upgraded == false` (load/sync) is silent. |
| `building_upgraded` / `building_wrecked` / `building_repaired` | `building_upgrade` / `building_wreck` (at the lot, never fully inaudible) / `building_repair` (after the dawn stinger). |
| `building_health_changed` (down) | woody thunk at the lot (skipped if a wood bullet impact just sounded). |
| `blue_village_level_changed` (grows) | `blue_grow` (not on load). |
| `fun_event_started` / `ended` | `fun_alert` (not for the range: it has its whistle) / `fun_win` or `fun_fail`. |
| `menu_visibility_changed(open)` | music low-passed at 3.2 kHz while a menu is open (pause keeps 850 Hz). |
| `sfx_cue(kind, pos)` | `CUE_SOUNDS[kind]`: all 32 pre-agreed kinds. World cues are placed at `pos`; `bomber_fuse`, `raider_warcry`, `crate_land`, `goblin_laugh` are alerts (heard from anywhere, at least -10 dB). Unknown kinds print once `Audio: no sound for sfx_cue '...'` and are ignored. |

## Mixer (audio.gd)
- **32 voices** (was 24). Each new sound has a `RULES` entry [min gap, max copies, priority];
  explosions and the big stingers are priority 3 so they always get a voice.
- **Round-robin takes**: `VARIANTS` picks a random take but never the same one twice in a row.
- **Pitch/volume jitter** per gun (`GUN_SOUNDS[id][2]`); `TUNED` stingers are never jittered.
- **Density compensation** for automatic fire (`DENSITY_SOUNDS`): each extra start of the same
  sound within 0.3 s = -1.5 dB, max -7 dB. A fresh burst starts at full volume.
- **Positional sound**: `play_at(sound, world_pos, ...)` uses the distance from the camera
  centre in half-screen widths: full volume up to 0.7, -2 dB at the screen edge, then -8 dB
  per half-screen, dropped past 3.4 (no voice used). On-screen sounds pan a little
  (`SFX_L` / `SFX_R`), off-screen ones are panned more and low-passed (`SFX_FAR*`). All these
  buses send into `SFX`, so the SFX volume slider covers them. `Vector2.ZERO` = no position.
- **Ducking without pumping**: `duck(db, hold)` requests merge (deepest wins, longest hold);
  combat adds "heat" per shot that holds a steady -4 dB duck while the shooting lasts (no dip
  per shot: measured swing 0.00 dB). Smoothed attack 0.05 s / release 0.35 s in `_process`.
- **Duplicate guard** (`DUPLICATES`): `ui_buy` right after the v0.6 `buy` jingle (or vice
  versa) plays once; `ui_upgrade` is skipped when `building_upgrade` / `village_level_up` just
  played; the `village_upgrade` cue when the `village_level_up` fanfare just played; `fun_alert`
  when the goblin laugh / plane just played.
- **Music**: `boss` > `siege` (night with waves) > `night` > `day`. The blood-moon pitch only
  applies to the plain night music.
- Bullet impacts sit 2.5 dB under the guns (flesh/wood): under automatic fire they come as often
  as the shots.
- Offline emulation of a worst-case fight (minigun 22/s + impacts + turret MG 8/s + 4 raiders +
  5 explosions + ducked siege music, all on screen): short-term SFX level max -6.8 dB, the
  master limiter acts on 0.5% of the samples (on explosion pile-ups); without the explosions
  -11.7 dB and 0.05%. Script: `/tmp/claude-0/s/535982821226/scratchpad/v07/s1/mixsim.py`
  (scratch, not committed).

### Test hooks
`Audio.simulate = true` runs the mixer bookkeeping (voices, gaps, round-robin, density,
ducking) without playing, so headless tests can measure it; `Audio.clock` (>= 0) replaces the
real time; `Audio.siege_return_sec` shortens the post-fanfare wait; `_reset_mixer()` clears the
state. Audio stays disabled when headless (as in v0.6).

## Tests
`tests/sections/82_audio_v07.gd` calls Audio's handlers directly (other streams listen to the
same events), plus one real pistol `Bullet` into the neighbour. It checks: every gun id / cue /
surface / explosion tier maps to an existing file (incl. variants), Audio is connected to every
v0.7 signal, placement numbers, a 6 s spam at 60 fps (caps hold, all 32 voices used, minigun
never drops a shot, explosions always play, density, round-robin), ducking, every reaction
above, and the music switches (night -> siege -> boss -> siege -> night -> day).
`tools/run_checks.sh`: all checks passed.

## For the lead (merge)
- Run `$GODOT --headless --path . --import` after the merge (new `.wav`s; `.import` files are
  committed).
- Other streams must use exactly the pre-agreed weapon ids, surfaces and cue kinds. A new
  `sfx_cue` kind needs a row in `CUE_SOUNDS` (+ a sound); until then it prints once and stays
  silent. A new weapon id falls back to a keyword guess.
- `80_audio.gd` fails on any `Audio.play(&"name")` literal without a file: gameplay streams
  should emit cues, not call `Audio.play` with new names.
- If G2 emits the `wave_horn` cue AND `wave_started`, only one horn plays (3 s gap rule).
- If U1 plays `buy` and emits `ui_buy` for the same purchase, only one plays.
- If V1 emits `village_level_changed(..., true)` and then the `village_upgrade` cue, only the
  fanfare plays; in the other order both play (the fanfare covers the short sting).
- Nothing was added to `game_config.gd` or `events.gd`; no shared files touched.
