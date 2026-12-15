# Steam: GodotSteam, achievements, leaderboard, cloud saves, Steam Deck

The game runs the same with or without Steam. All Steam code is in
`scripts/autoload/platform.gd` (`Platform`), and it only switches on when **both** are true:

1. GodotSteam is installed (the GDExtension registers a `Steam` class + singleton), and
2. `GameConfig.STEAM_APP_ID` is not 0 (`data/game_config.gd`, `# --- v0.9 [PAD]`).

Otherwise every `Platform` call is a silent no-op (itch.io builds, the editor, tests).
Scripted runs (`-s`, the tests) never start Steam, even when it is installed.
`Platform.status` says why Steam is off ("no app id", "GodotSteam not installed", ...).

## 1. Install GodotSteam (Godot 4.7)

Use the **GDExtension** flavour of GodotSteam (it works with the normal Godot editor and
export templates; the "pre-compiled editor" flavour is not needed).

1. Download the newest **GodotSteam GDExtension 4.x** release (Godot Asset Library:
   "GodotSteam GDExtension 4.x", or github.com/GodotSteam/GodotSteam releases, the
   `gdextension` branch). A GDExtension made for an older 4.x minor version loads in
   newer ones, so a 4.4+ build is fine for 4.7.2; prefer one that lists 4.7.
2. Unzip it so you get `res://addons/godotsteam/` (the `.gdextension` file, the
   `win64/`, `linux64/`, `osx/` libraries and Valve's `steam_api` redistributables).
3. Restart the editor. `Steam` now shows up in autocompletion; our code does not need
   it (it calls `Engine.get_singleton("Steam")` dynamically).
4. **Never commit the binaries**: `addons/godotsteam/` is in `.gitignore`. Each machine
   that makes a Steam build installs GodotSteam itself.
5. Exports copy the libraries listed in the `.gdextension` file next to the executable
   (`steam_api64.dll`, `libsteam_api.so`, `libsteam_api.dylib`). Check they are there.

## 2. App ID

- Set `GameConfig.STEAM_APP_ID` to the real App ID before a Steam build. 0 = Steam off.
- `Platform` sets the `SteamAppId` / `SteamGameId` environment variables itself before
  `steamInitEx()`, so no `steam_appid.txt` is needed, also when you start the exported
  game outside the Steam client (the Steam client must be running and logged in).
- Before the store page exists you can test the plumbing with Valve's demo app **480**
  (Spacewar): init, overlay and rich presence work; our achievements do not exist there.
- The demo build gets its own App ID on Steam (a "demo" app attached to the main game).
  Its build uses the same code; set its id in the demo export (or keep one id and let the
  demo depot use it, as Steam suggests).

## 3. What Platform does with Steam on

| Feature | How |
|---|---|
| Achievements | `Events.medal_unlocked(id)` -> `setAchievement(id)` + `storeStats()`. API name = medal id (`Platform.achievement_id()`). At start, every medal already in `user://medals.json` is sent too (players who played before Steam). |
| Leaderboard | `Events.game_results_ready` -> best score to the board `GameConfig.STEAM_LEADERBOARD` (`"high_score"`): `findOrCreateLeaderboard` (descending, numeric) then `uploadLeaderboardScore(keep_best = true)`. |
| Rich presence | every `GameConfig.STEAM_PRESENCE_SEC`: `steam_display` = one of the tokens below, `day` = day number, `status` = plain text (friends list "view game info"). |
| Overlay | `overlay_toggled(true)` mid-game (not paused, no menu open) presses `pause`, like a pad unplugging does. |
| Store page | `Platform.open_store_page()` opens the Steam overlay on the store page (`activateGameOverlayToStore`); without Steam it opens `GameConfig.STORE_URL`. |
| Steam Deck | `Platform.is_steam_deck()`; `Controls` already shows pad prompts from the start when `SteamDeck=1`. |

## 4. Achievements (Steamworks upload)

```
python3 tools/export_achievements.py
```

writes `marketing/steam/achievements/achievements.csv` and 64x64 `icons/<id>.png`
(achieved) + `icons/<id>_locked.png` (greyscale) from the medal badges. Steamworks has no
bulk import for achievement definitions, so the CSV is the checklist:

1. Steamworks > your app > **Edit Steamworks Settings > Stats & Achievements > Achievements**.
2. For every CSV row, **New Achievement**: API Name = `api_name` (exactly the medal id,
   never rename medal ids: they are save keys too), Display Name, Description,
   **Hidden** = `hidden` (secret medals; their Steam description is the medal hint),
   Achieved Icon = `icon`, Unachieved Icon = `icon_locked`. Leave "Set by" = Client.
3. **Publish** (Steamworks > Publish tab). Unpublished achievements fail silently.
4. Medal renamed or new medal added? Rerun the tool and add/update the rows on Steam.

## 5. Leaderboard

Create it in **Stats & Achievements > Leaderboards** (or let the first upload create it):
name `high_score`, sort **descending**, display **numeric**, "Writes" = not trusted
(the client writes it). Community name: "High score".

## 6. Rich presence localization

Upload under **Stats & Achievements > Rich Presence Localization** (English file):

```
"lang"
{
	"language"	"english"
	"tokens"
	{
		"#Menu"		"In the menu"
		"#Day"		"Day %day%: farming"
		"#Night"	"Night %day%: defending the village"
		"#BloodMoon"	"Night %day%: BLOOD MOON"
		"#CoopDay"	"Day %day%: local co-op"
		"#CoopNight"	"Night %day%: local co-op defense"
		"#Versus"	"Day %day%: red vs blue (versus)"
	}
}
```

The token list lives in `Platform.PRESENCE_TOKENS`; keep both in sync.

## 7. Cloud saves (Steam Auto-Cloud)

The game writes into Godot's user dir with the custom name **ShroomFeud**
(`application/config/custom_user_dir_name`). No code is needed: use **Auto-Cloud**
(Steamworks > **Steam Cloud**: byte quota 10 MB, 20 files).

| OS | Folder | Auto-Cloud root |
|---|---|---|
| Windows | `%APPDATA%\ShroomFeud\` (`C:\Users\<you>\AppData\Roaming\ShroomFeud\`) | `WinAppDataRoaming`, subdirectory `ShroomFeud` |
| Linux / Steam Deck | `$XDG_DATA_HOME/ShroomFeud/` (default `~/.local/share/ShroomFeud/`) | `LinuxXdgDataHome`, subdirectory `ShroomFeud` |
| macOS | `~/Library/Application Support/ShroomFeud/` | `MacAppSupport`, subdirectory `ShroomFeud` |

Set one Root Path (Windows, `WinAppDataRoaming`, `ShroomFeud`, pattern below, OS
"Windows") and **Root Overrides** for Linux (`LinuxXdgDataHome`) and macOS (`MacAppSupport`)
with the same subdirectory. Files to sync (one row per pattern, not recursive):

| File | What |
|---|---|
| `savegame.json` | the run (village, day, upgrades) |
| `savegame_2.json`, `savegame_3.json` | save slots 2 and 3 (v0.10) |
| `medals.json` | medals + lifetime stats (also re-sent to Steam as achievements at start) |
| `arcade_records.json` | high score, best day, records |
| `legacy.json` | meta progression between runs (v0.9 RUN stream; only if it ships) |

Do **not** sync `settings.cfg` (screen mode, volume and key bindings differ between a PC
and a Deck), `migrated.cfg` (old-folder migration marker), `logs/` or `playtest/`.
Proton on Linux uses the Windows path inside the prefix; the Linux build uses the Linux one.

## 8. Steam Deck checklist (Deck Verified)

Already done in the game (v0.9 PAD, see `docs/swarm/v09-pad.md`):
- [x] Every screen and action works with the built-in controls; Xbox-style glyphs (A/B/X/Y,
      LB/RB, LT/RT, START/BACK) match the Deck's buttons. Prompts follow the last device.
- [x] Default controller layout without any setup; mouse cursor hidden while a pad is used.
- [x] 1280x800 (16:10) supported: stretch `canvas_items` + `expand` gives a 1920x1200
      canvas; every screen checked in shots (`tests/shots/v09_pad.gd`); important text
      >= 18 px on the 1080p canvas (12 px on the Deck screen, Valve's minimum is 9 px).
- [x] Pad unplugged / Steam overlay opened mid-game = pause.
- [x] Rumble (toggle in Settings > Controls), aim assist for the right stick (toggle).
- [x] Starts fullscreen; no launcher; native Linux build (Compatibility renderer, OpenGL 3).

To do in Steamworks / on a device:
- [ ] Steam Input: set the default configuration to **Gamepad** (Steamworks > Steam Input),
      so Steam presents a standard Xbox pad. PlayStation pads then also show Xbox glyphs
      (a known limitation: no PS glyph set yet).
- [ ] Text entry: the game has none for players except the F8 playtest box (debug/playtest
      builds only). If any text field ships, open the Deck keyboard with
      `Steam.showFloatingGamepadTextInput()`.
- [ ] Run the Linux build on a real Deck (or `SteamDeck=1` env var on Linux to preview
      the pad-first prompts), sleep/resume mid-night, check the default 1280x800 output.
- [ ] Submit for Deck compatibility review (Steamworks > Steam Deck Compatibility).
