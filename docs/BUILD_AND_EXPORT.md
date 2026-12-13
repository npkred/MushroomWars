# Building and exporting

## Play in the editor
Open `project.godot` in Godot 4.7 (4.7.2 or newer) and press F5.
Older editors (4.5, 4.6) will warn that the project was made with a newer version: don't open it with them.

## Make a standalone game (.exe etc.)
1. **Editor > Manage Export Templates > Download and Install** (one time; the templates must match the editor version, 4.7.2).
2. **Project > Export... > Add...** and choose Windows Desktop / Linux / macOS / Web.
3. Export path: `builds/<platform>/MushroomWars.exe` (`builds/` is git-ignored).
4. Untick **Export With Debug** for release builds. That also disables the F9 phase skip.
5. Click **Export Project**.

`export_presets.cfg` is created the first time; commit it so presets aren't forgotten.

## Before every release
- [ ] `tools/run_checks.sh` passes
- [ ] Bump `application/config/version` in Project Settings (shown on the title screen)
- [ ] Add a section to `CHANGELOG.md`
- [ ] Save format changed? Bump `GameConfig.SAVE_VERSION` + migration
- [ ] Play one full day + night by hand
