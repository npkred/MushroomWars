extends Node
## The first autoload (autoload name: Boot). Runs before anything reads user://.
##
## v0.9: the game was renamed (GameConfig.GAME_TITLE) and its user data moved to a
## fixed folder (project.godot custom_user_dir_name = "ShroomFeud"), so a future
## rename never moves it again. Godot used to keep it in a per-name folder
## (<data dir>/godot/app_userdata/Mushroom Wars; "Godot" on Windows and macOS).
## On the first start after the update Boot copies the files from there (save,
## medals, high scores, settings) into the new folder, once: user://migrated.cfg
## remembers it, so a save you delete later doesn't come back.

const MARKER := "user://migrated.cfg"
## Only these files are copied (logs and caches are left behind).
const EXTENSIONS: Array[String] = ["json", "cfg"]

## How many files the last migration copied (tests, logs).
var copied: int = 0


func _init() -> void:
	copied = migrate()


## Copies the old folder's files once. Returns how many files were copied.
func migrate() -> int:
	if FileAccess.file_exists(MARKER):
		return 0
	var dest := OS.get_user_data_dir()
	DirAccess.make_dir_recursive_absolute(dest)
	var count := 0
	var source := find_old_dir()
	if source != "":
		count = copy_missing(source, dest)
		if count > 0:
			print("Boot: copied %d file(s) of your old user data from %s" % [count, source])
	var cfg := ConfigFile.new()
	cfg.set_value("migration", "from", source)
	cfg.set_value("migration", "files", count)
	cfg.save(MARKER)
	return count


## The first old per-name folder that exists ("" = none).
static func find_old_dir() -> String:
	var data := OS.get_data_dir()
	for old_name in GameConfig.OLD_USER_DIR_NAMES:
		for vendor in ["godot", "Godot"]:
			var path: String = data.path_join(vendor).path_join("app_userdata").path_join(old_name)
			if DirAccess.dir_exists_absolute(path):
				return path
	return ""


## Copies the files of `source` (top level, EXTENSIONS only) that `dest` doesn't
## have yet. Never overwrites. Returns how many were copied.
static func copy_missing(source: String, dest: String) -> int:
	var dir := DirAccess.open(source)
	if dir == null:
		return 0
	var count := 0
	for file_name in dir.get_files():
		if not file_name.get_extension().to_lower() in EXTENSIONS:
			continue
		var to := dest.path_join(file_name)
		if FileAccess.file_exists(to):
			continue
		if DirAccess.copy_absolute(source.path_join(file_name), to) == OK:
			count += 1
	return count
