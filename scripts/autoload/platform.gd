extends Node
## Store platform glue (autoload name: Platform). v0.9 groundwork: the PAD stream
## owns this file and adds Steam (GodotSteam when it is installed: achievements from
## medals, leaderboards, rich presence, overlay). Without Steam every call is a
## harmless no-op, so the game runs the same on itch.io, in the editor and in tests.
##
## Contract (keep these names):
##   is_steam() -> bool
##   unlock_achievement(id: StringName) -> void
##   submit_score(board: StringName, score: int) -> void
##   has_store_page() -> bool, open_store_page() -> void   (GameConfig.STORE_URL)


func is_steam() -> bool:
	return false


func unlock_achievement(_id: StringName) -> void:
	pass


func submit_score(_board: StringName, _score: int) -> void:
	pass


func has_store_page() -> bool:
	return GameConfig.STORE_URL != ""


func open_store_page() -> void:
	if has_store_page():
		OS.shell_open(GameConfig.STORE_URL)
