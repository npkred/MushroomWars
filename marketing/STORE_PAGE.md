# Store page kit (Steam, also fine for itch.io)

> **"Shroom Feud" is a working title** (`GameConfig.GAME_TITLE`; the old name is taken).
> Do the trademark search in `LAUNCH_PLAN.md` before the page goes public. If the name
> changes, change the constants in `data/game_config.gd` and search-and-replace this folder.
>
> Feature lines marked *(v0.9)* come from the v0.9 streams (run ending, legacy, grudge
> levels, co-op/versus, controller). Check they made it into the build before publishing.

Paste-ready text below. Steam's description editor uses BBCode-style tags (`[h2]`,
`[b]`, `[list][*]`); images you upload under *Store page > Description* become
`[img]{STEAM_APP_IMAGE}/extras/<file>[/img]`.

---

## Name
Shroom Feud

## Short description (Steam: max 300 characters; this one is 260)
Farm by day, raid your neighbor by night! Grow a mushroom village, build turrets and walls, buy six silly guns, then hold off his raid waves and smash his house before dawn. A bite-sized base builder meets an arcade shooter, solo or with a friend on the couch.

Shorter variants (for itch.io / social bios):
- *Farm by day. Raid your neighbor by night.* (the in-game tagline, `GameConfig.GAME_TAGLINE`)
- *A mushroom village base builder where the nights are a top-down shooter.*
- *Grow flowers. Buy guns. Settle the feud.*

## Long description ("About this game")

```
[img]{STEAM_APP_IMAGE}/extras/gif_rocket.gif[/img]

[h2]Farm by day. Raid your neighbor by night.[/h2]
You are the little red mushroom, mayor of a little red mushroom village. Next door lives the smuggest blue mushroom in the forest, and he wants your flowers, your coins and your house. Every day you farm and build. Every night he sends his raiders. And every night you can sneak over and return the favor.

[img]{STEAM_APP_IMAGE}/extras/gif_village.gif[/img]

[h2]By day: build your village[/h2]
[list]
[*][b]Plant, water, harvest.[/b] Every flower is planted by hand. Golden blooms pay extra.
[*][b]Grow your Town Hall[/b] through five levels and unlock new buildings, lots and guns.
[*][b]Villagers move in[/b], pay taxes and take day jobs: farming, chopping wood, guarding.
[*][b]Build defenses:[/b] spore turrets, mortars, tesla shrooms and barricades.
[*][b]Supply drops, a loot goblin and a target range[/b] keep the days busy.
[/list]

[img]{STEAM_APP_IMAGE}/extras/gif_ko_launch.gif[/img]

[h2]By night: defend, then strike back[/h2]
[list]
[*][b]Six guns[/b] with mouse or right-stick aim: pistol, boomstick, SMG, rifle, rocket launcher and a spinning shredder. Plus fists, a sword and a bow.
[*][b]Raid waves[/b] of grunts, gunners, bombers and shield bearers march on your Town Hall.
[*][b]Your neighbor fights dirty:[/b] he dodges, lunges, throws spore bombs and gets angrier as you hit him.
[*][b]Knock him out[/b] and smash his house while he's down.
[*][b]Blood moon nights[/b] bring MEGA BLUE: your neighbor, huge and furious.
[/list]

[h2]Win the feud[/h2]
[list]
[*][b]A run with an ending[/b] (v0.9): survive the final blood moon, or flatten his house on three different nights, and he moves out.
[*][b]Grudge levels[/b] (v0.9): win to unlock the next, harder challenge.
[*][b]Legacy[/b] (v0.9): every run earns points for permanent unlocks.
[*][b]Arcade layer:[/b] score multiplier, combos, crits, perk cards on level-up, daily goals, night stars and dozens of medals.
[/list]

[h2]Play together[/h2]
[list]
[*][b]Local co-op[/b] (v0.9): a friend joins as your buddy on a second controller.
[*][b]Local versus[/b] (v0.9): your friend [i]is[/i] the evil neighbor. Raid each other's farms tonight.
[*][b]Steam Remote Play Together[/b] works with both.
[/list]

[h2]Made for short sessions[/h2]
A day is 70 seconds, a night 50. One more day is always just two minutes away. The game saves at every dawn. Full controller support (v0.9), difficulty from EASY to BRUTAL.
```

GIF slots (made by `tools/trailer_cut.py`, up to 616 px wide and 3 MB, into `marketing/trailer/`):
`gif_rocket.gif` (top: the hook), `gif_village.gif` (day), `gif_ko_launch.gif` (night).
Re-record after the art merge (`tools/make_trailer.sh`), check each file is under ~3 MB.

## Tags (Steam lets you pick up to 20; most important first)
1. Base Building
2. Top-Down Shooter
3. Tower Defense
4. Farming Sim
5. Action
6. Strategy
7. Arcade
8. Local Co-Op *(v0.9)*
9. Local Multiplayer *(v0.9)*
10. Split Screen *(v0.9, only if VS shipped split screen)*
11. Cartoony
12. Funny
13. Cute
14. Colorful
15. Roguelite *(v0.9: runs + legacy unlocks; drop it if runs feel like a normal campaign)*
16. Replay Value
17. Casual
18. Singleplayer
19. 2D
20. Indie

## Genres (Steamworks "Genre" field)
Action, Strategy, Simulation, Indie. (Add Casual if the tag list keeps "Casual".)

## Features checkboxes (Steamworks)
Single-player; Shared/Split Screen Co-op and PvP *(v0.9)*; Remote Play Together *(v0.9)*;
Full controller support *(v0.9, after the Deck checklist in `docs/STEAM.md`)*; Steam
Achievements *(medals, PAD)*; Steam Leaderboards *(high score, PAD)*; Steam Cloud
*(PAD documents the paths)*. Only tick what the uploaded build really does.

## System requirements
The game uses Godot's Compatibility renderer (OpenGL 3.3 / OpenGL ES 3.0), so it runs on
old and integrated GPUs. Builds are ~110-150 MB (`tools/export_builds.sh`).

| | Minimum | Recommended |
|--|--|--|
| **Windows** | Windows 10 64-bit, 2 GHz dual core, 4 GB RAM, GPU with OpenGL 3.3 (Intel HD 4000 or newer), 300 MB disk | Windows 10/11 64-bit, quad core, 8 GB RAM, any GPU from the last 10 years |
| **macOS** | macOS 10.15, Intel or Apple Silicon (universal build), 4 GB RAM, 300 MB disk | macOS 12+, 8 GB RAM |
| **Linux / SteamOS** | 64-bit Ubuntu 20.04 or similar, OpenGL 3.3 (Mesa 20+), 4 GB RAM, 300 MB disk | Steam Deck (target: Verified, see `docs/STEAM.md`) |

Sound card: any. Network: not needed (local multiplayer only). Test the minimum spec on a
real old laptop before publishing these numbers.

## Content notes (Steam content survey + description)
- **Cartoon violence**: mushrooms fight with fists, a sword, a bow and cartoon guns
  (rockets, explosions). Knocked-out characters fly off with stars and come back; no
  blood, no gore, no death animations.
- Mild rude humor and taunts between the rivals; no swearing.
- No sexual content, no gambling, no real-money purchases, no online chat.
- Feels like PEGI 7 / ESRB E10+ (not an official rating). In the content survey, answer
  "no" to the mature-content questions and put the line below in the content description.

Content description line: *"Cartoon violence: mushrooms fight with cartoon weapons and
get knocked out (no blood or gore)."*

## Screenshots (Steam needs at least 5, 1920x1080)
Make them with the store-shots script (see `docs/BUILD_AND_EXPORT.md` > Marketing):
`marketing/screenshots/` gets 10 curated JPGs: `01_village_day`, `02_farm_golden`,
`03_build_menu`, `04_gun_shop`, `05_night_wave` (minigun vs a raid wave), `06_rocket_blast`,
`07_spore_bomb` (his), `08_ko_launch`, `09_raid_house` (STRIKE 1 on his house),
`10_mega_blue` (blood moon). Order on the page: action first (06, 10, 05, 09), then the
village (01, 02), then the menus (04, 03), then 08 and 07.

## Other store assets
Capsules, library art and the logo come from ID's `tools/render_store_art.py` into
`marketing/steam/` and `marketing/itch/`. The trailer (`marketing/trailer/trailer_draft.mp4`)
goes first in the media row; Steam autoplays the first video muted, so the first 3 seconds
must read without sound (the trailer opens on the rocket explosion for that reason).
