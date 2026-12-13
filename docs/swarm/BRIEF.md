> **Historical brief for v0.6** (the swarm build, archived). Current docs are in `docs/`; the story is in decision 0013.

# v0.6 swarm brief: "hyper-detailed, troll-faced, Miniclip-addictive"

The user asked: *"hyper realistic graphics with trollface style faces, extremely
detailed, fun like an old Miniclip game, extremely addictive."* Eight streams
build it in parallel, each in its own git worktree, then the lead merges.
Read this whole file before you start. Also read `CLAUDE.md` (project rules) and
`docs/ARCHITECTURE.md`.

## The vision
- **Look: "pre-rendered 3D".** Think late-90s/2000s pre-rendered sprites
  (Donkey Kong Country, the best Flash/Miniclip games): every sprite looks like a
  lit, textured 3D model. Real shading (key light + sky fill + rim light),
  ambient occlusion, specular highlights, surface texture (mushroom cap pores,
  stem fibres, wood grain, bark, moss, stone), soft contact shadows. Lots of
  small detail, but still a clean silhouette with a thin dark outline so it reads
  at game size. NOT flat vector art, NOT pixel art.
- **Faces: rage-comic "troll" energy.** Every mushroom has an exaggerated, smug,
  mischievous mug: a huge crescent grin full of teeth stretching most of the
  face, squinted eyes, high-arched brows, crease lines on the cheeks and
  forehead, drawn as bold black ink on the shaded stem. The funny contrast is
  the point: realistic rendered body + meme-comic face. It must be an
  **original drawing in that spirit. Do not trace or reproduce the actual
  Trollface image** (it's copyrighted). Expressions: `smug` (idle/walk),
  `rage` (attacking: mouth wide open yelling, angry brows), `pain` (hurt:
  squeezed eyes, wobbly grimace), `ko` (spiral or X eyes, tongue out), and for the
  blue neighbor an extra-evil smug.
- **Play: old Miniclip / Flash-game addictive.** Big score with multipliers,
  XP bar and level-ups with **pick-1-of-3 perk cards**, medals with toasts, loud
  comic callouts ("SPLAT!", "OWNED!", "PROBLEM?", "U MAD?"), enemies launched
  spinning across the screen when KO'd, coins that fly into your counter,
  power-ups, a boss on blood moon nights, a results screen with "PLAY AGAIN".
  Every 10 seconds something should pop, ding or level up.

## Technical art rules (all art streams)
- Generate art with **Python** tools in `tools/` (numpy, scipy and PIL are
  installed). A tool must be deterministic (fixed seeds) and rerunnable.
  Raymarched or analytic 3D rendering, height-field normals, procedural textures:
  all fair game. Keep a render reasonably fast (under ~2 min per tool).
- **Resolution: 2x.** Draw at 2x world size and show at `scale = 0.5` (the
  camera zooms 2x, so 2x art is pixel-perfect at 1080p). Put new art in
  NEW files (e.g. `assets/sprites/characters/hd/...`); don't overwrite old
  PNGs unless you own them and nothing else uses them.
- **Light:** key light from the upper left, slightly in front
  (direction toward the light ≈ (-0.45, -0.75, 0.5)), warm white (1.0, 0.96, 0.88).
  Sky fill from above, cool (0.55, 0.65, 0.85) at ~35%. Rim light from the
  back right, subtle. Same for every sprite, so the world looks lit by one sun.
- **Palette continuity:** red player cap (≈ #D8201F) with cream spots, blue
  neighbor (≈ #2A5BE0), stems warm cream/tan, outlines near-black (#120A06),
  2-3 px at 2x.
- **Anchor:** every world sprite's origin is its **bottom-centre** (feet/base).
  Sprite2D: `centered = false`, `offset = (-w/2, -h)` (at 2x, with scale 0.5),
  or keep `centered` with an offset that puts the feet at the origin.
  Collision shapes and gameplay positions must not move.
- Check your art **in the game**: write a screenshot script in
  `tests/shots/<stream>.gd` (modeled on `tests/screenshot_tour.gd`; don't edit
  that file), run it with xvfb, and LOOK at the PNGs (Read tool). Iterate until it
  looks great next to everything else. Compare to `docs/screenshots/`.

## Streams and file ownership
Only edit files you own. If you need a change in a file you don't own, use the
contracts below, or write it in your notes for the lead. Shared files have rules.

| Stream | What | Owns |
|---|---|---|
| **A1 Characters** | Pre-rendered player, neighbor, helpers (red/blue, with their tools held as now), shopkeeper; troll faces + expressions; walk/idle/attack/hurt/ko frames; a `CharacterLook` component that picks frame + expression by polling the parent's state (moving? attacking? `is_knocked_out()`? hurt flash? neighbor `_windup`?) so character scripts need no edits. Also a 2.2x "MEGA BLUE" boss sprite sheet for B3 at `assets/sprites/characters/hd/boss_*.png`. Title-screen character art may use your sprites later. | `tools/render_characters.py`, `assets/sprites/characters/hd/`, `scripts/components/character_look.gd`, the **Sprite2D/BodyAnimator/WeaponPivot nodes** in `player.tscn`, `neighbor.tscn`, `helper.tscn`, shopkeeper scene. NOT the character `.gd` scripts (B3 owns those), except tiny read-only accessors if unavoidable (note them). |
| **A2 Buildings & props** | Pre-rendered red/blue mushroom houses (+2 damaged states each, swap by HP; destroyed look), shop, town sign, trees + stumps (with sway), huts (farmhand/woodcutter/guard/blue), market stall, build lot, field FOR SALE sign, lamp post, contact shadows under buildings. Decor scatter: rocks, bushes, ferns, fences, little wild mushrooms, logs, flower patches: placed by `Props` (`scenes/world/decor/prop_scatter.gd`, already in Overworld/YSort), away from paths, plots, doors and walk lanes. | `tools/render_buildings.py`, `assets/sprites/{buildings,environment,village}/hd/`, `scenes/buildings/**`, `scenes/world/tree/**`, `scenes/village/**` (art parts; keep gameplay working), `scenes/world/lamp_post/**`, `scenes/world/decor/prop_scatter.gd`. Houses get their texture from `overworld.tscn`: switch to HD inside `house.gd` (e.g. pick the hd variant automatically), don't edit `overworld.tscn`. |
| **A3 Farm, items & interiors** | Detailed soil plots (tilled rows, clods, moisture darkening when watered), per-spot flower plants for every stage (seedling → bud → bloom, red and blue variants, golden variant), replacing the atlas look while keeping `CropSpot` behaviour; weapons (sword, bow, arrow, fists icon), tools (watering can, axe, spear, club), furniture, the 3 interior rooms (detailed floors, walls, windows, rugs, shelves), chest, counter. | `tools/render_props.py`, `assets/sprites/{farm,weapons,tools,furniture,interiors}/hd/`, `scenes/farm/**`, `scenes/interiors/**`, `data/weapons/*.tres` (icon/texture fields only). `crop_spot.gd`: visuals only, keep all gameplay + save fields + signals (the golden `coin_burst` emit stays). |
| **A4 World** | Realistic terrain replacing the sketch background: tileable, detailed grass, a dirt/cobble road following the sketch's path (derive a mask from `overworld_ground*.png`), soft edges, pebbles, dirt patches under plots and doors; upgrade the sky (better clouds, sun glow, distant tree-lined hills), grass tufts (denser, realistic blades), color grading for day/dusk/night/blood moon, optional glow if the Compatibility renderer supports it, light rays at dusk. Keep it fast (one shader pass, tileable textures). | `tools/render_terrain.py`, `assets/sprites/terrain/`, `assets/shaders/**`, `scenes/world/atmosphere/**`, `scenes/world/decor/grass_field.gd`, **`scenes/world/overworld.tscn` (only you)**, `scenes/main/main.gd` tint + `scenes/main/screen_fx.gd`. |
| **B1 Arcade** | Fill out `Arcade` (score sources + multiplier rules, XP sources, level-up flow), `PerkCatalog` (25+ perks, rarities, some with special effects: e.g. spore explosion on KO, lifesteal, chain lightning, extra harvest, auto-water aura, double coins on crits...), the overlay: score counter with multiplier, XP bar + level badge, floating score pops in the world, callouts, **level-up perk cards** (pauses the game, pick with mouse or 1/2/3), high score (global file `user://arcade_records.json`, off in tests). | `scripts/autoload/arcade.gd` (keep the contract API), `data/perks/**`, `scenes/ui/arcade/**`. |
| **B2 Meta** | `Medals` (30+ medals: bronze/silver/gold/platinum, tracked from Events; global file), medal toasts ("MEDAL GET!"), a Medals screen, Miniclip-style **title screen** (big PLAY, MEDALS, HOW TO PLAY; high score + level; bouncy), a **results screen** at game over (score, high score, level, nights, medals this run, PLAY AGAIN / TITLE), restyled pause menu. | `scripts/autoload/medals.gd`, `data/medals/**`, `scenes/ui/meta/**`, `scenes/ui/title_screen/**`, `scenes/ui/hud/hud.gd` + `hud.tscn` (**pause and game-over panels only**; keep the unique names the tests use). |
| **B3 Mayhem** | Enemies launched spinning when KO'd (arc, bounce, trail, poof), coins flying from `coin_burst` into the HUD coin counter (top-left), power-ups dropped at night (Rage Shroom: frenzy buff; Spore Bomb: AoE knockback blast; Speedy Spores; Heal Cap) as pickups that magnet to you (`GameState.get_magnet_radius()`), the **blood-moon boss**: the neighbor hulks out into MEGA BLUE (bigger, boss HP bar, telegraphed ground-slam shockwave you dodge-roll, charge, minion summon), big explosions, screen flash, slow-mo on boss KO. | `scenes/mayhem/**`, `scenes/characters/neighbor/neighbor.gd`, `scenes/characters/helper/helper.gd`, `scripts/utils/fx.gd` (add, don't break), `scripts/utils/combat.gd`. Not the character `.tscn` files (A1); create extra nodes in code. |
| **B4 Audio** | Punchier, meatier SFX for everything new (level up, perk card, medal, callouts, power-ups, explosions, boss roar/slam, coin flight ticks, KO launch whoosh, splat), better music: an energetic Miniclip-style day theme, tense night theme, a boss theme, a menu theme. Hook every new `Events` signal in `audio.gd`. | `tools/make_sounds.py`, `assets/audio/**`, `scripts/autoload/audio.gd`. |

### Shared files: rules
- `data/game_config.gd`: add your numbers **only below your own marker**
  (`# --- v0.6 [B1 ARCADE] ...`). Never edit other lines.
- `scripts/autoload/events.gd`: the v0.6 signals already exist (below). If you
  truly need another, add it at the very end with a `## [stream]` comment line
  above it and mention it in your notes.
- `scripts/autoload/game_state.gd`: the "Derived stats" functions route through
  `Arcade.modify()`. B1 may add new derived getters at the END of that section;
  others: notes only.
- `scenes/characters/player/player.gd`: nobody edits it except for a bug that
  blocks you (keep it minimal, note it).
- `project.godot`: don't edit (if you need an input action or setting, note it).
- `tests/smoke_test.gd`, `tests/screenshot_tour.gd`: don't edit. Add your tests in
  `tests/sections/<NN>_<stream>.gd` (see `00_core_modifiers.gd`; numbers:
  A1=10 A2=20 A3=30 A4=40 B1=50 B2=60 B3=70 B4=80).
- Docs (`CHANGELOG`, `DEVLOG`, `ARCHITECTURE`, `CLAUDE.md`, README...): don't
  edit. Write `docs/swarm/<stream>.md` instead (what you built, how it works,
  files, numbers, new signals/stats, gotchas). The lead merges it into the docs.

## Contracts (already in the code)
**Arcade autoload** (`scripts/autoload/arcade.gd`):
- `Arcade.modify(base, stat)`: `(base + adds) * mults` from perks + buffs.
  Stats: `damage, crit_chance, crit_damage, attack_cooldown, move_speed, max_hp,
  dodge_cooldown, knockback, growth, golden_chance, magnet_radius`.
  `GameState` already applies them in its derived getters (`get_weapon_damage`,
  `get_attack_cooldown`, `get_player_max_hp`, `get_dodge_cooldown`,
  `get_knockback`, `get_magnet_radius`, `get_crit_chance`, `get_crit_damage`,
  `get_player_speed`, `get_growth_multiplier`, `get_golden_chance`).
- `Arcade.add_buff(id, {stat: [add, mult]}, seconds)`, `has_buff`, `clear_buffs`.
- `Arcade.add_score(points, world_pos, reason)`, `add_xp(amount)`,
  `add_perk(id)`, `choose_perk(id)`, `perk_count(id)`, `has_perk(id)`.
- `Arcade.paused`: tests set it true (no score/XP from events).

**Medals autoload**: `Medals.unlock(id)`, `is_unlocked(id)`, `persist` (false in tests).

**New Events signals** (see the end of `events.gd`): `score_changed`,
`score_popped`, `xp_changed`, `level_up`, `perk_choice_requested`,
`perk_chosen`, `stats_changed`, `callout(text, style)`, `buff_changed`,
`game_results_ready`, `medal_unlocked`, `enemy_knocked_out(enemy, pos, kind)`,
`coin_burst(pos, amount)`, `powerup_collected`, `boss_spawned`,
`boss_health_changed`, `boss_defeated`.
Already emitted: `enemy_knocked_out` (neighbor + minions), `coin_burst`
(KO, raid, chest, golden flower). B3 emits the boss/powerup ones, B1 the arcade
ones, B2 the medal one.

**Scene slots** (placeholders already in `main.tscn` / `overworld.tscn`):
`Main/ArcadeOverlay` (CanvasLayer 4, B1), `Main/MetaOverlay` (CanvasLayer 6,
B2), `Main/Mayhem` (Node2D, B3), `Overworld/YSort/Props` (A2).
Canvas layers in use: -1 sky, 0 world, 2 screen fx, 3 HUD, 4 arcade, 5 shop/build
menus, 6 meta, 20 door fade.

**Screen real estate** (1920x1080 UI): the HUD uses top-left (resource chips +
goals panel + toasts, ~640x400), top-centre (day clock, 300x140), top-right
(3 health bars, ~340x130), right-middle (combo counter), bottom-left (weapon
card), bottom-centre (prompt pill + controls hint), centre (phase banner at
y 210-430, night report below it). Put new UI where it doesn't fight these.

**Save**: format v6 adds `"arcade"`. If you need more saved data, note it for the
lead rather than bumping the version yourself.

## Gameplay must keep working
- All existing tests must pass: `GODOT=<bin> tools/run_checks.sh`.
- Don't change existing balance numbers that tests depend on unless you also
  keep the tests green (and note why).
- Randomness must be pinnable in tests (follow the `*_override` / `paused` pattern).
- Anything that pauses the tree (perk cards, results) must not trigger while
  `Arcade.paused` is true, or must have a test-mode bypass.

## How to work
1. You are in your own git worktree. First: `git checkout -b swarm/<stream>`
   (e.g. `swarm/a1-characters`).
2. Godot binary: `GODOT=/tmp/claude-0/s/535982821226/scratchpad/Godot_v4.5.1-stable_linux.x86_64`.
   Import your worktree first (`$GODOT --headless --path . --import`, twice
   after adding new resources).
3. Build, test, look at screenshots, iterate. Screenshot runs:
   `xvfb-run -a -s "-screen 0 1920x1080x24" $GODOT --rendering-driver opengl3 --path . -s res://tests/shots/<stream>.gd -- <outdir>`
   (outdir under `/tmp/claude-0/s/535982821226/scratchpad/<stream>/`).
4. Finish with `tools/run_checks.sh` passing, notes in `docs/swarm/<stream>.md`,
   and ONE commit (or a few) on your branch, including generated `.import` and
   `.uid` files (never `.godot/`). End the commit message with:
   ```
   Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
   Claude-Session: https://claude.ai/code/session_01QTrwfQ2ssEY739VC8cWu6Y
   ```
   Do not push. Do not merge other branches.
5. Report back: branch, commit, what you built, files, checks result,
   screenshot paths, anything the lead must do when merging.
