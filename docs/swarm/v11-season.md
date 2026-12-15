# v0.12 SEASON: seasons and weather that change how you play

## What is in
- **Four seasons** (3 days each; the groundwork calendar). Each changes
  - **growth per flower kind** (`GameConfig.SEASON_GROWTH`): spring x1.15 for everything, summer is
    the sunflower's season (x1.3), autumn the thornrose's (x1.25), winter is harsh (daisy x0.6,
    sunflower x0.45) except for the moonbell (x1.1);
  - **the flower price** (`SEASON_PRICE`: spring x0.9, summer x1.0, autumn x1.1, winter x1.35), on top of
    the market's daily factor; the market board's "tomorrow" price uses tomorrow's season;
  - **the look**: a multiply tint over the world, a thin colour veil, a tree tint (orange in
    autumn, frosty in winter), screen particles (pollen / falling leaves / flurries), snow patches on the
    ground in winter, darker winter days (`WINTER_DAY_LIGHT`; the day length is unchanged).
- **Weather**, one kind per day (it lasts from dawn to the next dawn, night included), rolled from the run's
  seed and the season's table (`WEATHER_TABLE`), so **tomorrow is known today** (`GameState.get_forecast()`).
  Day 1 is always clear.
  - `rain`: every thirsty outdoor spot (yours and his) is watered every 4 s, nothing dries, the can gets a
    pour per pass, growth x1.1, puddles.
  - `storm`: rain + **lightning**: a ring on the ground for 1.2 s (the tell), then the bolt hurts whoever
    stands inside (you, buddy, helpers, villagers; raiders / minions / the neighbor take x3). 30% of the
    strikes aim at you, 35% at a random enemy at night, the rest land somewhere in view. Night raid:
    waves x0.7 raiders, raider health x1.35.
  - `heat`: spots dry x1.7 faster; night raid: waves x1.2, raider health x0.85.
  - `snow`: you, the neighbor and the raiders walk x0.88 outdoors; the pond freezes (no fishing, an ice
    sheet); growth x0.9, drying x0.8; waves x0.85.
  - `fog`: a sight circle around the player (dark haze beyond it), turret range x0.7.
- **Dawn**: `Events.weather_changed` every dawn, `Events.season_changed` + a banner + `Medals.bump("seasons_seen")`
  on a new season, a tip message 3 s after dawn (what today's weather does + "Tomorrow: ..."),
  `Events.progress_made(&"weather_day", 1)` after a day of bad weather, `Medals.bump("storms_survived")`
  after a storm day.
- **HUD chip** (`SeasonChip`, own CanvasLayer 3, x 1100..1340, y 20..70): season icon + name + day n/3,
  today's weather (name + icon), an arrow and tomorrow's icon. Hidden with menus, the tutorial, a hidden
  HUD and in scripted runs.

## How it works
- All rules are numbers: `GameConfig` ("v0.11 [SEASON] numbers") and `GameState` ("v0.11 [SEASON]"):
  `is_season_live()`, `get_season_on(day)`, `get_day_in_season()`, `get_weather(day = -1)`, `get_forecast()`,
  `get_season_growth(kind)`, `get_weather_dry_mult()`, `get_season_price_factor()`,
  `get_weather_speed_mult()`, `get_weather_turret_range_mult()`, `get_weather_raid_size_mult(night)`,
  `get_weather_raid_hp_mult()`, `is_pond_frozen()`, `get_lightning_damage(enemy)`.
- `Main/Season` = `SeasonDirector` (`scenes/season/season_director.gd`): dawn bookkeeping, the look
  (CanvasLayer 2 `SeasonSky`: `Tint` multiply rect, particles, `Fog` shader rect), rain passes, lightning
  (`LightningStrike`, `strike_at(pos, tell_sec)`), pond freezing (removes the `fishing_spot` from group
  `interactable`, adds `SeasonIce` to the pond: no edit in `scenes/day/`), the player's snow slowdown
  (`Arcade.set_state_mods(&"season_weather", {move_speed})`, off indoors), raiders slowed when they enter
  the tree (`node_added`), decor (`Overworld/SeasonDecor`, one small sprite per puddle / snow patch).
- **Nothing is saved.** The weather is a pure function of the run's town seed (`make_town_rng(day, 11)`)
  and the day. No `extras["season"]`, no save bump.
- **Scripted runs**: `is_season_live()` is false (`Arcade.paused` or `godot -s`): clear weather, every
  factor x1.0, no chip, no tint, no particles. Tests switch it on with
  `GameState.season_enabled_override = 1` and pin `weather_override` / `forecast_override`
  (reset all three to `-1` / `&""` at the end: `GameState.reset()` does not touch overrides);
  `Main/Season.lightning_enabled = false` stops the automatic bolts.

## Signals added (`events.gd`, SEASON marker): add to the ARCHITECTURE table
| Signal | When |
|---|---|
| `weather_changed(kind)` | every dawn, after a load / new game, when the weather flips |
| `season_changed(season)` | first dawn of a season, after a load / new game |
| `lightning_warned(world_position, radius)` | a strike's tell starts |
| `lightning_struck(world_position, radius)` | the bolt lands |

Contract names provided: `GameState.get_weather()`, `Events.weather_changed`, `Events.season_changed`,
`progress_made` kind `weather_day`, `Medals.bump` stats `seasons_seen`, `storms_survived`.
Useful for others: `GameState.get_forecast()` (FOLK dialogue, the fortune teller), `is_pond_frozen()`
(RANCH shelter), `lightning_struck`.

## Surgical edits (all tagged `v0.11 [SEASON]`)
- `scenes/farm/crop_spot/crop_spot.gd` `_process`: the two growth lines (`water -= delta * get_weather_dry_mult()`,
  `progress += ... * get_season_growth(kind)`).
- `game_state.gd` `get_flower_price()`: `x get_season_price_factor()` (inside the market price).
- `game_state.gd` `get_wave_size()`: `size *= get_weather_raid_size_mult(night)`; `get_raider_max_hp()`:
  `x get_weather_raid_hp_mult()`. (The brief allowed one WaveDirector hook; `wave_director.gd` itself is
  untouched because its numbers already come from these two derived stats.)
- `game_state.gd` `get_defense_stat()`: range `x get_weather_turret_range_mult()` (fog).
- `game_state.gd` `get_neighbor_speed()`: `x get_weather_speed_mult()` (snow).
- `audio.gd` `CUE_SOUNDS` (marker): `thunder`, `thunder_tell`, `weather_rain`, `season_turn`.

## Files
`scenes/season/` (`season_director.gd/.tscn`, `season_chip.gd`, `lightning_strike.gd`, `fog.gdshader`),
`tools/render_v11_season.py` -> `assets/sprites/season/hd/` (4 season icons, 6 weather icons, 4 particle
textures, `puddle.png`, `snow_patch.png`), `tests/sections/32_season.gd`, `tests/shots/v11_season.gd`.

## For the lead at the merge
- **i18n**: the player-facing strings live in GameConfig tables and are translated where shown
  (`tr(GameConfig.SEASON_NAMES[...])` etc.): `SEASON_NAMES`, `SEASON_BLURB`, `WEATHER_NAMES`, `WEATHER_TIPS`,
  plus `"Tomorrow: %s."` in the director. `tools/i18n.py extract` scans every string literal, so it should
  pick them up; I did not run it (the lead does).
- SKILL: medals for `seasons_seen` / `storms_survived` and a goal for `weather_day` (only when
  `GameState.is_season_live()`).
- Docs: the signals table, a CLAUDE.md gotcha ("seasons / weather are off in scripted runs unless
  `GameState.season_enabled_override`; weather is never saved").
- If another stream also edited `crop_spot.gd` `_process` or `get_flower_price()`, keep both factors.

## Left out / known issues
- The terrain shader ignores `modulate`, so the ground itself does not change colour: the season look is
  the screen tint + a thin veil (`SEASON_LOOK[season][3]`), the tree tint, particles and (winter) 120 snow
  patches. A `season_tint` uniform in `terrain.gdshader` would be the proper ground recolour (not my file).
  The director still sets `modulate` on the `terrain` group and `GrassField` (harmless).
- The fortune teller does not sell the forecast (TOWN's file; the chip shows tomorrow for free). A longer
  forecast (2 days) at the fortune teller would be a natural follow-up: `GameState.get_weather(day + 2)`.
- No new sounds: thunder = `explosion_big`, the tell = `shine`, rain start = `water`. Wished for: a rain
  loop, wind, real thunder, a soft snow ambience.
- Snow slows the player only outdoors, but the neighbor's factor also applies when he follows you indoors.
- The fog circle is centred on player 1; in split screen (co-op / versus) the overlay covers the whole
  screen, so player 2's half is mostly haze on fog days. The screen particles also span both halves.
- Lightning never hits buildings or crops. Villagers of both sides share the `villager` group and take the
  "red" damage.
- Heat has no visual shimmer, only a warm tint; no per-kind price lean (flowers are one counter).
- The weather of the Final Night is whatever the roll gives (a storm there is fewer / tougher raiders).
