# B4 Audio (v0.6 swarm stream)

Punchier, meatier SFX for everything v0.6 adds, four new music loops, a real
mixer (buses, limiter, ducking, voice stealing, rate limits), a volume API for a
later settings menu, and tests. Everything is still synthesized offline by
`tools/make_sounds.py` (numpy + scipy, deterministic per sound (seeded from the name,
so partial reruns give byte-identical files), ~9 s for the whole set).

## Files
| File | What |
|---|---|
| `tools/make_sounds.py` | Rewritten generator: band-limited oscillators (PolyBLEP), time-varying filters, formant singer (vocals, growls, roars, crowds), drums, brass, FM bells/marimba, a step sequencer that renders **seamless loops** (everything circular), a level/loop checker, the TRIM writer and a tour analyser. |
| `assets/audio/sfx/*.wav` | 71 files (69 sounds; `hit` has 3 takes). All the old names still exist. |
| `assets/audio/music/{day,night,boss,menu}.wav` | 28-35 s loops with a RIFF `smpl` loop chunk (Godot imports them as forward loops). |
| `scripts/autoload/audio.gd` | Mixer + every reaction to `Events` (see tables below). |
| `tests/sections/80_audio.gd` | Assets/loops/volume API/hooks/logic tests (headless: data + API only). |
| `tests/shots/b4_audio.gd` | Audio tour: plays every moment through the real game; record it with `--write-movie` (see the file header) to hear or measure the real mix. |

Regenerate: `python3 tools/make_sounds.py` (all), `python3 tools/make_sounds.py hit crit boss`
(some), `--report` (measure only), `--sheet DIR` (spectrogram PNGs), `--tour WAV LOG`
(levels of a recorded tour). Then import in Godot (new files get `.import` files).
The script measures every file and **rewrites the `TRIM` table in `audio.gd`**
(between the `make_sounds TRIM` markers): each sound has a loudness target in the
generator (`@sound("name", target)`), so a regenerated or replaced file stays
balanced. Checks (exit code 1 on failure): peak <= 0.9, no NaN, no edge clicks,
music loop seam no bigger than the local sample steps, `smpl` chunk present,
music K-weighted loudness identical (all at -15.5 dB, spread 0.0 dB; plain RMS
spread < 1 dB), loops <= 42 s.

## Mixer (audio.gd)
- Buses created at runtime: `Master` > `Music`, `SFX`. Master has a hard limiter
  (-0.5 dB) so pile-ups (KO + coins + callout + score) never clip. Music has an
  Amplify (ducking) and a LowPass (muffle) effect.
- `play(name, volume_db, pitch, jitter)`: per-sound `RULES` = [min gap, max copies,
  priority]. Over the cap = the oldest copy restarts; all 24 voices busy = steal the
  oldest voice of equal/lower priority (0 ticks/UI < 1 normal < 2 impacts < 3 big
  moments). `VARIANTS` picks a random take (`hit`, `hit_2`, `hit_3`).
- `play_later(name, delay, ...)`: timers that run while paused and ignore slow-mo.
- `play_music(track, pitch, fade)`, `stop_music()`, `tape_stop(sec)` (pitch dive),
  `duck(db, hold)`, `get_current_track()`. Delayed music changes are cancelled
  by any newer `play_music()` (epoch counter), so a quick PLAY AGAIN wins.
- Any `get_tree().paused` (perk cards, pause menu) muffles the music (low-pass
  850 Hz), except on the results screen.
- **Volume API**: `Audio.set_volume(&"master" | &"music" | &"sfx", linear 0..1)` (bus
  names `Master`/`Music`/`SFX` work too), `Audio.get_volume(kind)`. Saved with mute
  in `user://settings.cfg` `[audio] muted, master_volume, music_volume, sfx_volume`.
  `Audio.settings_path` can be pointed elsewhere (tests do).
- Music players sit at `MUSIC_DB` (-7.5 dB) under the SFX: measured on a recorded tour,
  music sits about 10 dB (K-weighted) below a normal hit, and the master limiter only
  touches the biggest pile-ups.
- `TUNED` sounds (fanfares, medal jingles, callouts, stingers) are never pitch-jittered
  so they stay in tune with each other.
- Still disabled when headless (`enabled = false`): every call is a safe no-op, but
  state (current track, volumes) still updates, so tests can check it.

## What plays when
| Trigger | Sound(s) |
|---|---|
| `player_hit_landed` | `hit` (3 takes, sub thump + crunch), `crit` on crits, `house_hit` on the blue house |
| `enemy_knocked_out` neighbor | `ko` (impact + launch whoosh + slide whistle + spring) + `splat` |
| `enemy_knocked_out` minion | `ko` pitched up (helper.gd's own `ko` call is rate-limited away) |
| `enemy_knocked_out` boss | `explosion` |
| `coin_burst(pos, amount)` | `coin_shower` (rising ticks, +80 ms), then 3-9 `coin_tick`s at 0.42 s + 60 ms steps, each higher, as the coins land in the counter; the plain `coin` ding is skipped that frame |
| `coins_changed` (up, no burst) | `coin` |
| `score_popped` | `score_pop`, pitch rises with the multiplier, max one per 65 ms |
| `score_changed` | `multi_up` when the multiplier climbs +0.5 / crosses an integer (pitch rises); `multi_lost` when it falls back to x1 |
| `level_up` | `level_up` fanfare, music ducked |
| `perk_choice_requested` | `cards_in`, then a `card_flip` per card (rising), `shine` if an epic/legendary is offered; delayed 0.4 s if a level-up fanfare just started |
| `perk_chosen` | `stamp` (+ `shine` for legendaries) |
| `callout(text, style)` | `callout_hit` / `callout_crit` / `callout_ko` / `callout_epic` (orchestra hit + crowd "ooh") / `callout_troll` (original "tro-lo-lo-LO-lo-lo, laaa... HA!" formant-sung riff with oom-pah) |
| `medal_unlocked(id)` | `medal_bronze` / `_silver` / `_gold` / `_platinum` by tier; several at once are queued 0.9 s apart; music ducked |
| `powerup_collected(id)` | by keyword in the id: rage/frenzy `pu_rage` (growl + war drum), bomb/boom `pu_bomb` (fuse + big explosion), speed/zoom/fast `pu_speed` (zip), heal/life `pu_heal` (shimmer), else `powerup` |
| `buff_changed` | `buff_on` when a buff starts without a power-up pickup, `buff_end` (power-down) when one runs out |
| `boss_spawned` | `boss_roar` (pitched-down formant growl), music ducked, `boss` theme |
| `boss_health_changed` | `boss_hurt` on damage; at 50% and 25% an enraged roar and the boss music speeds up (pitch 1.03 / 1.06) |
| `boss_defeated` | music tape-stops, `boss_defeated` (boom + victory fanfare + choir), phase music back after 5.2 s |
| `game_over` | music tape-stops, `game_over` (sad plunger trombone "wah wah wah waaah") |
| `game_results_ready` | `highscore` (fanfare + crowd cheer) if `new_high_score`, else `results` (drum roll + chord), after the trombone; then the `menu` theme |
| `player_knocked_out` | `player_down` (bonk + falling whistle + dizzy tweets) |
| `house_destroyed` | `tree_fall` + `explosion` |
| `day_started` / `night_started` | `day` chime / `night` gong / `blood_moon` horn (not when resuming) + `day` / `night` music (night 0.94 pitch on blood moons) |
| Any Button | `click` on press, `hover` on mouse enter |
| unchanged | `swing`, `arrow`, `dodge`, `hurt`, `respawn`, `combo`, `goal`, `sweep`, `build`, `buy`, `golden`, `door`, `water`, `plant`, `harvest`, `chop`, `tree_fall`, `star` |

### For other streams (direct calls; no signal exists for these)
- **B3 Mayhem**: `Audio.play(&"boing")` on each KO bounce, `Audio.play(&"poof")` when a
  launched enemy vanishes, `Audio.play(&"boss_windup")` when the slam/charge is
  telegraphed, `Audio.play(&"slam")` + `Audio.play(&"shockwave")` on the ground slam,
  `Audio.play(&"explosion")` for other big blasts. Coins: Audio already ticks the
  landings from `coin_burst`, no extra calls needed.
- **B2 Meta**: title screen `Audio.play_music(&"menu")`; results tally
  `Audio.play(&"tally", 0.0, 1.0 + i * 0.05, 0.0)` per counted step (rising pitch);
  a settings menu uses `Audio.set_volume()` / `get_volume()`. Results/high-score
  stingers and the menu music after game over come from `game_results_ready`.
- Medal tiers are looked up duck-typed: `Medals.get_tier(id)` / `get_medal(id)`
  (Dictionary with `tier`, or an object with a `tier` property), or a const list in
  `data/medals/medal_catalog.gd`; tiers may be names or 0-3. Unknown = silver.
- Power-up ids are matched by keyword (see above), so any naming works.

## Music
| Track | Feel | Tempo / length |
|---|---|---|
| `day` | C major, bouncy octave bass, plucky square/saw lead hook, organ off-beat stabs, marimba arps in the B part, swung drums | 126 BPM, 16 bars, 30.5 s |
| `night` | A minor, driving 16th bass with kick side-chain pump, dark lead with dotted-8th delay, pluck ostinato, pad, staccato strings, tom fills, riser into the loop | 138 BPM, 16 bars, 27.8 s |
| `boss` | E Phrygian-dominant: distorted chug riff + power chords, double-time kicks, siren lead, then a half-time choir breakdown with timpani and a snare-roll back to the top | 168 BPM, 24 bars, 34.3 s |
| `menu` | G major funk: slap-style bass, clav stabs, marimba + bell hook, claps and shaker | 116 BPM, 16 bars, 33.1 s |

## Gotchas
- Don't edit the `TRIM` table by hand: rerun `tools/make_sounds.py` (it rewrites it).
- Music `.wav`s carry loop points; Godot's import "Loop Mode: Detect From WAV" (the
  default `edit/loop_mode=0`) picks them up. A replacement recording without loop
  points still loops (play_music sets a whole-file loop).
- The old `neighbor_knocked_out -> ko` hook is gone: neighbor KOs sound through
  `enemy_knocked_out` (both are emitted, so it would double).
- `tests/shots/b4_audio.gd` drives Audio's handlers directly for v0.6 moments, so
  it stays a pure audio tour after the merge (no fake boss nodes reach B3's code).
- The movie writer records audio without a sound card: that's how the mix was
  measured (no clipping on the master over the whole tour; peak = limiter ceiling).
  With the dummy driver a still-playing `AudioStreamPlaybackWAV` shows up as
  "ObjectDB instances leaked" at exit of such a recording; that is the known
  pre-existing dummy-driver leak (CLAUDE.md), not a real leak (headless runs have none).
- Synthesis tricks worth knowing when adding sounds: `drive_os()` (4x oversampled
  saturation, no aliasing fizz), `voice()`/`sung()` (formant singer: vowels, growls,
  roars), `Song` (circular sequencer: loops are seamless by construction),
  `MIX_DEBUG=1 python3 tools/make_sounds.py day` prints per-stem loudness.

## Merge notes (for the lead)
- `tests/sections/80_audio.gd` also checks that every literal `Audio.play(&"x")`,
  `play_later` and `play_music` name anywhere in `res://scenes` + `res://scripts`
  has a file. A typo or a new sound name in another stream fails it: add the sound
  to `make_sounds.py` (or fix the name) and rerun the generator.
- `scenes/ui/title_screen/title_screen.gd` still calls `Audio.play_music(&"day")`
  (pre-v0.6); B2's new title should call `&"menu"`.
- `helper.gd` still plays `ko` itself for minion KOs; Audio now also reacts to
  `enemy_knocked_out` (minion) so the second call is rate-limited away. It can be
  removed when convenient (not my file).
- All worktrees share the same `user://` (same project name), so smoke tests run
  at the same time by different agents race on the save file (spurious
  "autosaved at dawn" / "load_game succeeds" failures). Rerun alone.
- After merging, run `godot --headless --path . --import` once so new wavs get
  their imports (the `.import` files are committed, so this is only a refresh).
