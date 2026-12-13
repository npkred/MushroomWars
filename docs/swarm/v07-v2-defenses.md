# V2 Defenses: Spore Turret, Spike Barricade, Puffball Mortar, Tesla Shroom

Branch `swarm7/v2-defenses`. Four tower-defense buildings for the `DefenseSite*`
lots (`lot_kind = &"defense"`). Each one is a normal `BuildingData` (`category` and
`lot_kind` `&"defense"`) whose `scene_path` scene the BuildSite (V1) instantiates
as its `BuildingScene` child. The lot still owns HP, wrecking, dawn repair, upgrade
costs, the footprint body and the HD base art. The scene adds the moving parts:
the turret head, mortar tube, orb, shots, range ring and level pips.

## What you get

| Building | Unlock (Town Hall) | Cost (coins/wood) | Upgrades Lv 2 / Lv 3 | HP (+/level) | What it does |
|---|---|---|---|---|---|
| **Spore Turret** `spore_turret` | Lv 1 | 50 / 12 | 90c 20w / 170c 35w | 160 (+80) | Machine gun on a rotating red-cap head (24 rendered directions). Turns toward the target's predicted position (`turn_speed`) and fires bursts with alternating barrels, tracers, a muzzle flash and casings. **Lv 3** adds a spore cannon shell after every 3rd burst (explosive, splash 60). |
| **Spike Barricade** `barricade` | Lv 2 | 30 / 25 | 60c 30w / 120c 45w | 320 (+160) | Solid wall (the lot's footprint body, 128x22). Enemies touching it take `spike_damage` every `spike_tick`. Every hit it takes pricks the nearest enemy within `thorns_reach` of the wall back (`thorns`). Art changes below 50% HP. When wrecked it becomes rubble you can walk through. Repaired at dawn. |
| **Puffball Mortar** `mortar` | Lv 3 | 150 / 35 | 210c 45w / 320c 60w | 180 (+90) | A brass tube (16 directions) lobs a shell, aimed ahead of the target's movement, at the nearest enemy between `min_range` and `range`. The shell has a ground marker (dashed red ring + filling disk + shadow) and a whistle cue 0.55 s before it lands, then a splash explosion with knockback. **Lv 3** fires twin shells (the second 0.22 s later). |
| **Tesla Shroom** `tesla_shroom` | Lv 4 | 260 / 40 | 330c 50w / 480c 70w | 200 (+100) | A glowing orb charges, flares and zaps. The bolt chains to up to `chain` more enemies within `chain_range`, losing damage per jump (`chain_falloff`). Jagged animated bolts with idle arcs between shots. |

All four:
- work **only at night**, only against `enemy` targets in range (never knocked-out ones), and
  stop completely while `site.is_wrecked()` (dark tint, drooping head, smoke puffs);
- show a **range ring**: a squashed ellipse (ground squash 0.6) with dashes moving
  around it. It fades in when the player stands within `DEFENSE_RING_SHOW_DIST` (190) at night,
  or while this lot's build menu is open (`open_build_menu_requested` +
  `menu_visibility_changed`). The mortar also draws its dead zone (`min_range`);
- show **level pips** (3 diamonds under the base: gold = level), faint at a distance, full when
  you're close or the menu is open;
- on a fresh build or a level-up: `Events.sfx_cue(&"turret_build", pos)` plus an Fx.pop of the
  sprites (no cue on loading a save: `_fresh` is only set when the lot's parent
  is already ready);
- add no PointLight2D. The glow is unshaded/additive sprites plus a `NightGlow` on the
  turret head. The lot's own `glow` (BuildSite.glow) gets the base's glow texture,
  set to null while wrecked.

### Damage, knockback, rewards
- All defense hits go through the new **`Combat.try_hit_defense(body, damage, attacker, from, knockback)`**:
  the same rules as `try_hit()` (night unless any-time, enemies or blue house, never a KO'd body),
  `note_hit` + `take_damage` + knockback, a cyan spark and cyan damage number. Unlike `try_hit()`
  it causes **no screen shake, no hit-stop and no `player_hit_landed`**, so a turret
  firing across the field doesn't shake the camera, feed your combo or score, or give lifesteal or
  medals. KOs pay out through `enemy_knocked_out` as usual.
- Explosions (mortar shells, the Lv 3 cannon) use `DefenseBase.explode()`: `Events.explosion(pos, radius, RED)`,
  bursts, flash, ground ring, warm spores, embers, damage with falloff (1.0 at the centre
  to 0.5 at the edge), and a shake only if the player is within 560 px.
- Damage stats (`damage`, `cannon_damage`, `spike_damage`, `thorns`) pass through
  **`Arcade.modify(value, &"defense_damage")`** in `GameState.get_defense_stat()`, so F1/B1 can
  add a perk or buff with stat `&"defense_damage"` (e.g. "Overclocked: defenses +25%").
  Nothing uses it yet.

### Events / cues used (no new signals)
- `Events.gun_fired(&"turret_mg", muzzle_pos, GameConfig.Team.RED)` per bullet,
  `&"turret_cannon"` per Lv 3 cannon shell, `&"mortar"` per mortar shell.
- `Events.bullet_impact(pos, &"flesh")` on a bullet hit, `&"ground"` when it runs out of range.
- `Events.explosion(pos, radius, RED)` on mortar/cannon impacts.
- `Events.sfx_cue`: `turret_build` (built/upgraded), `mortar_whistle` (0.55 s before a shell lands,
  at the landing point), `barricade_hit` (each time the barricade takes damage), `tesla_zap` (each zap).
  These are exactly the pre-agreed V2 names. Listened to: `day_started`, `night_started`,
  `building_wrecked`, `building_repaired`, `building_health_changed`, `building_built`,
  `open_build_menu_requested`, `menu_visibility_changed`.

### For the build menu (U1): `DefenseRangePreview`
```gdscript
DefenseRangePreview.show_on(site, &"mortar")      # card hovered: ring on the empty lot
DefenseRangePreview.clear(site)                   # card unhovered
DefenseRangePreview.range_of(&"spore_turret", 2)  # 335.0 (0 for the barricade)
```
It removes itself when any menu closes, when something is built on the lot, or after
30 s. Built defenses already show their own ring while their lot's menu is open.

## Files
- `scenes/village/defenses/`
  - `defense.gd` (`DefenseBase`): the shared base. setup/set_level contract, ring and pips (`_draw_ground`),
    targeting (`find_target`, `predict`), `explode()`, wreck/repair/damage reactions,
    base-art refresh, build/upgrade celebration.
  - `spore_turret.gd/.tscn` (`SporeTurret`), `mortar.gd/.tscn` (`PuffballMortar`),
    `barricade.gd/.tscn` (`SpikeBarricade`), `tesla_shroom.gd/.tscn` (`TeslaShroom`).
  - `defense_shot.gd` (`DefenseShot`): the turret bullet/cannon shell. A ray-cast tracer on
    collision mask 4 (enemies only), drawn additive and unshaded.
  - `mortar_shell.gd` (`MortarShell`): the arc, ground marker, whistle, landing.
  - `range_preview.gd` (`DefenseRangePreview`): see above.
  - `defense_art.gd` (`DefenseArt`): **generated** constants (frame counts, sheet paths, muzzle offsets
    per frame, Tesla orb height) + helpers `frame_for(dir, frames)`, `frame_dir()`, `base_path()`.
- `data/buildings/{spore_turret,barricade,mortar,tesla_shroom}.tres` + 4 paths appended at the end
  of `BuildingCatalog.PATHS`.
- `tools/render_defenses.py`: deterministic SDF renderer built on `render_buildings.py`
  (`python3 tools/render_defenses.py`, about 80 s with `RENDER_WORKERS=6`; pass job names, e.g.
  `tube`, to rerender only part. Only a full run rewrites the generated block in `defense_art.gd`).
- `assets/sprites/defenses/`: `<id>.png` = 256 px build-menu portraits (`BuildingData.texture`);
  `hd/` = in-world 2x art: `<id>[_l2|_l3].png` bases (+ `_dmg`, `_wreck` for the barricade,
  `_glow`), `turret_head_l1..3.png` (24-frame sheets), `mortar_tube_l1..3.png` (16 frames),
  fx `muzzle_flash`, `spark_bolt`, `mortar_shell`, `casing`.
- `tests/sections/24_defenses.gd` (about 10 s of game time), `tests/shots/v2_defenses.gd`.
- Shared files: `data/game_config.gd` (V2 section: `DEFENSE_GROUND_SQUASH`,
  `DEFENSE_RING_SHOW_DIST`, `DEFENSE_STATS`, `DEFENSE_DAMAGE_STATS`),
  `scripts/autoload/game_state.gd` (V2 section: `get_defense_stat(building_id, stat, level)`),
  `scripts/utils/combat.gd` (appended `try_hit_defense()` only).

## Numbers
Everything per level lives in `GameConfig.DEFENSE_STATS` (index 0 = Lv 1). Costs, HP and
footprints are in the `.tres` files. Ranges are ground distances: y counts 1/0.6.
- Turret: range 300/335/370, damage 5/6/7 per bullet, bursts of 4/5/6 every 1.15/0.95/0.8 s
  (shots 0.08/0.07/0.06 s apart), spread 5/4/3.5 deg. Lv 3 cannon 24 damage, radius 60.
- Mortar: range 470/530/590 (dead zone 90), 28/36/46 damage, radius 72/82/94, reload 3.4/3.0/2.6 s,
  flight 1.15/1.1/1.05 s (+ up to 35% for far shots), knockback 520-600.
- Barricade: spikes 4/6/8 every 0.7/0.65/0.6 s within 20-24 px, thorns 5/8/12 within 70 px.
- Tesla: range 240/270/300, 20/26/34 damage, chain +2/+3/+4 within 150-170 px, keeps 80/80/85% per jump,
  reload 1.9/1.6/1.3 s.

These are first guesses tuned against today's minions. Once G2's waves are in, retune
with real waves: the turret is the cheap all-rounder, the mortar beats clumps and the
Tesla beats swarms.

## Gotchas / decisions
- **Turrets don't use `Bullet.spawn()`** (as the brief suggested). A RED `Bullet` goes
  through `Combat.try_hit()` (screen shake, hit-stop and `player_hit_landed` on every hit,
  which at 6 bullets per burst is a lot of shake and fake player combo) and stops at the
  buildings layer, so a turret behind the house or another lot would hit its own walls. `DefenseShot` is
  a small tracer on mask 4 + `try_hit_defense()`. If G1 later gives `Bullet` an "auto-turret"
  option (no player feedback, enemy mask only), switching over is a few lines in
  `spore_turret.gd` (`_fire_bullet`, `_fire_cannon`).
- **No `red_defense` group node.** The lot (`BuildSite`, group `red_building`) is the thing raiders hit:
  its `take_damage` drives wrecking and repair. G2 raiders should target `red_building` sites
  (barricades included). If G2 does look for `red_defense`, the lead can add
  `add_to_group(&"red_defense")` on the lot when `data.category == &"defense"`, or I can add it to
  the scene. Damage must still go to the site.
- The barricade's thorns react to `building_health_changed` drops on its own lot (the
  attacker isn't known there). The nearest enemy within 70 px of the wall gets pricked,
  even when the damage came from a bomb or a gunner.
- **Barricade wreck = passable**: `barricade.gd` sets `site.body.collision_layer` to 0 when wrecked
  and back to 8 (layer 4) on repair. This changes a node V1 owns. If V1 starts toggling the
  footprint itself on wreck, drop my two lines (`_on_wreck_changed`).
- After every `building_health_changed`, defenses re-apply their base art (deferred), so
  V1's damaged look (if it swaps `site.sprite.texture`) is overridden by the defense's own art.
  The barricade has its own `_dmg` art. If V1 adds a generic damage overlay, check that it
  still looks right on defenses.
- `data.texture` is the menu portrait (256 px icon). The in-world base is `hd/<id>.png`
  (`BuildingArt.hd_path()` convention), so the lot shows the right art before the scene's
  first `apply_base_art()`.
- Waits use `Fx.node_timer(self, ...)` (mortar twin shell). Shells and their markers free themselves
  on landing or `_exit_tree`. Bolts and casings are single nodes drawing many pieces.
- The screenshot script runs in slow motion (`Engine.time_scale = 0.15`) and
  waits on game state (shell mid-air, explosion signal, cannon ball in flight). On llvmpipe the
  renderer only makes a few frames per second, so real-time shots miss every flash.
- `DefenseSite3/4` used in `v2_defenses.gd` are added by the screenshot script only
  (at (470,540) and (880,565)). The real overworld still has V1's 2 provisional lots.

## Lead to-dos on merge
1. **S1 (audio)**: map `gun_fired` ids `turret_mg`, `turret_cannon`, `mortar` and `sfx_cue`
   kinds `mortar_whistle`, `turret_build`, `barricade_hit`, `tesla_zap`. The whistle fires 0.55 s
   before impact at the landing point. `turret_mg` fires per bullet (up to 6 per burst, 0.06 s
   apart at Lv 3), so S1 should keep that sound short and/or rate-limit it.
2. **V1 (village)**: more `DefenseSite*` lots on the overworld (e.g. near (470,540), (880,565),
   and east of the house facing the raid path). Leave about 150 px clear of decor around
   each lot for the range ring and fx. Check that `BuildSite` keeps calling `setup()`/`set_level()` and
   emitting `building_health_changed` before `building_wrecked`.
3. **U1 (build menu)**: optional: call `DefenseRangePreview.show_on(site, id)` when a defense card is
   hovered/selected on an empty lot, and `clear(site)` when it isn't.
4. **G2 (waves)**: raiders should attack defense lots (`red_building`, see above), and melee raiders
   should hit barricades (they block the way). `Combat.try_hit_defense()` works on raiders
   if they are in group `enemy` with `take_damage()` (+ optional `note_hit`, `apply_knockback`,
   `is_knocked_out`, `get_extra_height`).
5. **F1/B1 (perks)**: optional `&"defense_damage"` perk/buff (multiplier via `Arcade.modify`).
6. Docs: add the four defenses to `CHANGELOG.md`/`docs/ARCHITECTURE.md` (no new signals) and
   mention `tools/render_defenses.py` in `docs/ART_AND_ASSETS.md`.

## Best screenshots
`tests/shots/v2_defenses.gd` writes them to the folder given after `--`:
`v2_10_night_all_firing.png` (all four at night), `v2_11_tesla_chain_zap.png`, `v2_12_turret_l3_cannon.png`,
`v2_02_night_turret_firing.png`, `v2_08_all_four_l3_day.png`, `v2_05_turret_close_ring_night.png`,
`v2_00b_range_preview_empty_lot.png`, `v2_14_wrecked_night.png`.
