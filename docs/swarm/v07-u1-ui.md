# v0.7 stream U1: UI (menus, shop, HUD)

Branch `swarm7/u1-ui`. Every menu became a juicy card-based "game shop" screen,
the HUD learned about guns, waves and the village, and there is a settings panel.

## What was built

### Shared menu kit (`scenes/ui/common/`)
- `GameMenu` (`game_menu.gd`): base CanvasLayer for full-screen menus (layer 5,
  process ALWAYS). Builds the frame: dimmed backdrop with slow rays, rounded panel
  with an accent rim, big title, wallet chips (coins / wood / flowers that roll and
  bump), round red X, a `UiFx` layer on top. `open_menu()` pauses the tree (only if
  nothing else paused it), emits `Events.menu_visibility_changed(true)`, cues
  `ui_open` and pops the panel in; `close()` hides at once (tests and doors rely on
  that), unpauses what it paused, emits `menu_visibility_changed(false)`, cues
  `ui_close`. Esc / `pause` / `ui_cancel` close. Wallet changes refresh the menu.
- `ItemCard` (`item_card.gd`): the big illustrated card (a `Button`, so mouse,
  keyboard focus and Enter all work). Drawn by hand: art well with rays + glow +
  floor shadow, bobbing art, tag pill, title, description, stat bars (with a ghost
  "next level" segment), level pips, NOW > NEXT row, trait pills, info chips, a
  footer button with the price (coin + wood icons, red when you can't pay), corner
  ribbon ("IN HAND", "OWNED", "MAXED", "YOU HAVE 1"), lock overlay with a red
  ribbon ("TOWN HALL LV 3"). Hover/focus lifts it with a gold glow. `bounce()`,
  `deny()` (shake + red flash) and `stamp("SOLD!")` (rubber stamp, `stamp` sound).
  Everything is driven by a spec dictionary (`set_spec()`), see the file header.
- `MenuTab` (tab with icon + count bubble), `ArtStage` (sky + rays + grass mound
  stage for a building, level star badge, HP bar, WRECKED ribbon, `celebrate()`
  hop), `UiFx` (coins/wood that fly in arcs to a target, bursts, rings, confetti,
  floating text), `UiKit` (fonts, icons, colours, drawing helpers: text, bars,
  pips, pills, ribbons, rays, cost boxes; `UiKit.cue(kind)` = `Events.sfx_cue`).

### Shop (`scenes/ui/shop_menu/`)
Tabs GUNS / MELEE / HERO / FARM / TOWN (Q/E or click; each shows how many things
you can afford). Gun cards show the big held-gun art, DMG (x pellets), RATE, RANGE,
AMMO bars and trait pills (AUTO, SPREAD, PIERCE n, BOOM, SPIN-UP, HEAVY...).
States: buy / IN HAND / OWNED (click = equip) / locked by
`GameState.get_weapon_lock_problem()`. Upgrade cards: level pips, the stat bar with
the next level ghosted, "now > next" value. TOWN tab: the Town Hall card (village
level up, coins + wood) + the house upgrades. Buying: card bounce, SOLD! stamp,
coins fly from the wallet into the card with ticks, burst, "-cost" float, a quip
from the shopkeeper (animated, bottom-left, speech bubble). Can't pay / locked:
shake, red text, a grumpy line. Header: SELL ALL flowers (count x price, coins fly
into the wallet).

### Build menu (`scenes/ui/build_menu/`)
- Empty lot: cards grouped by category sections side by side (WORKSHOPS, ECONOMY,
  later DEFENSES / HOMES / FUN), only buildings the lot `accepts()` (village vs
  defense lots), HD art, HP / villagers / HELPER chips, coin + wood price, lock
  ribbon from `GameState.get_build_problem()`, "YOU HAVE n". Building: BUILT! stamp,
  coins + wood fly, the menu closes itself after `GameConfig.U1_BUILT_CLOSE_SEC`.
  A lot with nothing to offer shows a big lock + "grow your Town Hall (T)".
- Built lot (`open(site_id)` on a site with a building): upgrade panel with the
  building on an `ArtStage` (level badge, HP bar, wrecked state), NOW > NEXT table
  (level, max HP, villagers), an ALL LEVELS ladder (done / next / "TOWN HALL n"),
  the cost from `get_building_upgrade_cost()`, the problem text and a big
  UPGRADE TO LV n button (`GameState.upgrade_building`, confetti + hop).

### Town Hall menu (`scenes/ui/town_menu/`, the `Main/TownMenu` slot)
Opens on `Events.open_town_menu_requested` and on the `open_town` key (T toggles;
only when nothing else paused the game). Left: the Town Hall on a stage with its
level, HP, pips, cost and UPGRADE button (`GameState.upgrade_village`, big
celebration). Middle: "LV n UNLOCKS" tiles (guns from
`WeaponCatalog.unlock_village_level`, buildings from
`BuildingCatalog.unlock_village_level`, new lots from BuildSite `unlock_level`,
building level cap, Town Hall HP) + a COMING LATER road of icons for the levels
after that. Right: villagers count/capacity bar (`population_changed`), the blue
village level (`blue_village_level_changed`), and your buildings (art, HP bar,
level / WRECKED); clicking one closes the Town menu and opens its build/upgrade menu.

### HUD (`scenes/ui/hud/`)
- `WeaponCard` (replaces the old Weapon panel, bottom-left): weapon art, name, DMG
  pill, big ammo count / magazine with bullet pips (bar for big magazines), a
  RELOADING bar (`reload_started` seconds), "PRESS R!" when empty, infinity for
  melee. Above it the 1-6 hotbar (owned weapons, key badges, equipped one raised
  in gold, EMPTY tag). Fed by `weapon_equipped/purchased`, `ammo_changed`,
  `reload_started/finished`.
- `WaveBadge` under the day clock: WAVE n / m, a pip per wave, a raiders-left bar
  (counts `enemy_knocked_out` with kind `&"raider"`), WAVE n CLEARED! /
  ALL WAVES CLEARED! +bonus flashes, hidden by day.
- New chips in the resource row: `%VillageChip` ("LV n", bumps + toast on a Town
  Hall upgrade) and `%PopulationChip` ("count/capacity", shown after the first
  RED `population_changed`).
- Alerts: "GUARD HUT WRECKED!" (`building_wrecked`) and "Guard Hut is under
  attack!" when a building loses HP (`building_health_changed`, max one per
  building every `GameConfig.U1_ATTACK_ALERT_SEC`).
- Controls hint updated (mouse aim, click/Space, R, 1-6/Q, T town).
- Pause menu: new SETTINGS button; pausing/resuming now emits
  `menu_visibility_changed(true/false)`.

### Settings, title, how to play (`scenes/ui/meta/`, `scenes/ui/title_screen/`)
- `SettingsPanel` (like `HowToPlay`: `SettingsPanel.create()`, `closed`): master /
  music / sound-effects sliders (`Audio.set_volume/get_volume`, gold track, round
  knob), SOUND ON/OFF (`Audio.set_muted`), FULLSCREEN ON/OFF
  (`DisplaySettings.toggle_fullscreen`), BACK; Esc closes. Opened from the pause
  menu (popup layer 7) and the title screen.
- Title: SETTINGS button in the button row, a spinning "NEW! GUNS + TOWNS"
  starburst next to the logo, new controls footer.
- How to play: step 2 is now about waves + guns (BLAM! art), step 3 is "GROW YOUR
  TOWN" (T, Town Hall levels), new key caps (MOUSE, CLICK, R, 1-6, Q, T...).

### Art (`tools/make_ui_art.py` -> `assets/sprites/ui/hd/`)
Deterministic PIL/numpy renderer (bevelled, lit, glossy, ink-outlined icons,
4x supersampled): coin, wood, lock, villager, town, swords, ammo, gear, tab icons
(guns, melee, hero, farm, town) and one icon per upgrade (walls, thorns,
fertilizer, harvest, quality, fields, watering can, muscles, boots).
`python3 tools/make_ui_art.py [--sheet contact.png]`.

## Numbers (`data/game_config.gd`, U1 section)
`U1_ATTACK_ALERT_SEC = 8.0`, `U1_BUILT_CLOSE_SEC = 0.55`. Everything else is layout.

## Signals / cues
- No new signals. Emits `menu_visibility_changed` from the shop, build, town and
  pause menus. Emits `Events.sfx_cue(kind, Vector2.ZERO)` with
  `ui_open ui_close ui_tab ui_buy ui_deny ui_upgrade` (for S1 to map).
- Direct sounds (all exist): `stamp` (card stamp), `coin_tick` (coins landing),
  `click` (settings slider released).

## Tests and screenshots
- `tests/sections/62_ui.gd`: shop (locked gun denies, buy + equip, tabs, upgrade,
  close/unpause), build menu (lot filter village vs defense, build pays wood, self
  close, upgrade panel + level cap), town menu (event + T toggle, unlock list,
  upgrade pays), HUD (weapon card, hotbar, ammo, reload, wave badge, village and
  population chips, wreck alert), pause + settings (volume slider, mute, restore),
  `menu_visibility_changed` everywhere.
- `tests/shots/u1_ui.gd -- <outdir> [prefix]`: u1_0x shop, u1_1x build, u1_2x town,
  u1_3x HUD at night, u1_4x pause/settings, u1_5x title/how to play.

## Gotchas
- Menus pause the tree: in tests wait with `t.wait_frames()` or `t.wait_sec()`
  (SceneTree timers run while paused), not with node timers.
- `ShopMenu`, `TownMenu` and `BuildMenu` build their whole UI in code; their
  `.tscn` is just the root CanvasLayer. `close()` is instant on purpose.
- Deferred focus re-checks `is_inside_tree()`: cards are rebuilt on tab switch.
- Gun art: cards use `held_texture` (big), the hotbar and unlock tiles use `icon`.
  They are G1's placeholders until its renders land; the UI needs no change.

## For the lead on merge
1. **Hotbar slots (G1)**: `WeaponCard.get_slot_weapons()` asks the player for
   `get_weapon_slots()` (ids or WeaponData, keys 1-6) if G1 added it; otherwise it
   shows the owned weapons in catalog order (the same order Q cycles). If G1 maps
   keys differently without that method, add it there (one line).
2. **Built lots (V1)**: `BuildMenu.open(site_id)` already shows the upgrade panel
   for a built site; V1's BuildSite should emit `open_build_menu_requested` for
   built sites too (today `interact()` only does it for empty lots).
3. **Population (V1)**: the villagers chip / town bar need V1's
   `population_changed(RED, count, capacity)`; until then the town menu counts
   `red_helper` nodes and the chip stays hidden.
4. **Waves (G2)**: the raiders-left bar counts `enemy_knocked_out` kind
   `&"raider"`; if raiders use another KO kind, adjust `WaveBadge`.
5. **Sounds (S1)**: map the `ui_*` cues. Note `upgrade_purchased` /
   `weapon_purchased` already play `buy`, and the shop also cues `ui_buy`: map
   `ui_buy` to something lighter (or skip it) to avoid a double sound.
6. `HUD` lost `%WeaponIcon/%WeaponLabel/%WeaponHint` (now `%WeaponCard`) and the
   MessagePanel moved down to y 224 (the wave badge sits under the clock).
7. The pause menu panel is 80 px taller (new SETTINGS button).
