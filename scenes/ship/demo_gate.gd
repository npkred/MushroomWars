class_name DemoGate
extends Node
## Main/Demo (v0.9 SHIP): the demo build's ending + the playtest session hooks.
##
## Demo builds (custom feature "demo": the "* Demo" export presets; tests set
## `demo_override = 1`): the dawn after night GameConfig.DEMO_LAST_NIGHT shows the
## "Thanks for playing the demo" screen (DemoEndScreen: stats, WISHLIST when there is a
## store page, TITLE, QUIT) and pauses the game. The dawn autosave runs first, and the
## demo uses the same user folder as the full game, so the full game continues the
## demo's save. Loading a demo save that is already past the end shows the screen at
## once. Not a demo build: nothing changes.
##
## Playtest: opens the Playtest session when the world loads, closes it when it goes.

const END_SCREEN := preload("res://scenes/ship/demo_end_screen.gd")

## -1 = automatic (OS.has_feature("demo")), 0 = never a demo, 1 = always (tests).
var demo_override: int = -1
## Seconds of morning before the screen (tests shorten it).
var end_delay: float = GameConfig.DEMO_END_DELAY_SEC
## The demo is over in this world (the screen is up or about to be).
var ended: bool = false
## The end screen's layer (added to Main as its last child = on top, input first).
var end_layer: CanvasLayer


## True in exported demo builds (title screen ribbons etc. may ask this).
static func is_demo_build() -> bool:
	return OS.has_feature("demo")


func is_demo() -> bool:
	return demo_override == 1 or (demo_override == -1 and is_demo_build())


func _ready() -> void:
	Events.day_started.connect(_on_day_started)
	Playtest.begin_session()
	if is_demo():
		print("Demo build: the demo ends at the dawn after night %d." % GameConfig.DEMO_LAST_NIGHT)


func _exit_tree() -> void:
	var reason := "left_world"
	if ended:
		reason = "demo_end"
	elif GameState.is_game_over:
		reason = "game_over"
	Playtest.end_session(reason)


func _on_day_started(day: int) -> void:
	if ended or not is_demo() or day <= GameConfig.DEMO_LAST_NIGHT:
		return
	ended = true
	if TimeManager.resuming:
		# A demo save from after the end: straight to the screen.
		end_demo.call_deferred()
		return
	# Let the sun come up (and the dawn autosave run) first. A menu open meanwhile
	# pauses this timer too, so the screen never lands under a menu.
	await Fx.node_timer(self, end_delay)
	end_demo()


## Shows the end screen and pauses the game (idempotent).
func end_demo() -> void:
	ended = true
	if end_layer and is_instance_valid(end_layer):
		return
	var nights := maxi(0, GameState.day_number - 1)
	end_layer = CanvasLayer.new()
	end_layer.name = "DemoEndLayer"
	end_layer.layer = 8
	end_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var screen: Control = END_SCREEN.new()
	screen.name = "DemoEndScreen"
	end_layer.add_child(screen)
	var host := get_parent() if get_parent() else self
	host.add_child(end_layer)
	get_tree().paused = true
	screen.show_screen(collect_stats())
	Events.demo_ended.emit(nights)


## What the end screen shows (all from autoloads, so it also works after a load).
static func collect_stats() -> Dictionary:
	return {
		"nights": maxi(0, GameState.day_number - 1),
		"score": Arcade.score,
		"kos": Arcade.kos,
		"village_level": GameState.village_level,
		"villagers": GameState.get_population(),
		"best_combo": int(Progress.records.get("best_combo", 0)),
		"medals": Medals.get_unlocked_count(),
		"medals_total": MedalCatalog.size(),
	}
