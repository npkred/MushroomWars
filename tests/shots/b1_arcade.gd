extends SceneTree
## Stream B1 (arcade) screenshots: score panel + multiplier, score pops,
## XP bar + level badge, callouts, the LEVEL UP! perk cards, perk effects.
##
## Run (needs a display):
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --path . \
##       -s res://tests/shots/b1_arcade.gd -- <output_folder>
## Same caveat as smoke_test.gd: no class names that use autoloads.

var out_dir := "user://screenshots/b1"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func shot(shot_name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(shot_name + ".png"))
	print("saved ", shot_name)
	# Saving a PNG stalls the frame; let that long delta pass before acting
	# (real-time UI tweens would otherwise jump to their end).
	await process_frame


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	var sm: Node = root.get_node("SaveManager")
	var arcade: Node = root.get_node("Arcade")
	var events: Node = root.get_node("Events")
	var progress: Node = root.get_node("Progress")
	root.size = Vector2i(1920, 1080)
	arcade.persist = false
	root.get_node("Medals").persist = false

	gs.reset()
	tm.reset()
	sm.clear_pending()
	progress.reset()
	arcade.reset()
	arcade.paused = false
	arcade.offer_perks = false
	arcade.records.high_score = 48250
	arcade.record_at_start = 48250
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.6)
	var player = get_first_node_in_group("player")
	var plot = get_first_node_in_group("red_plot")
	current_scene.find_child("PhaseBanner", true, false).hide()

	# --- Day: farming builds score + a small multiplier, pops over the field.
	player.global_position = plot.global_position + Vector2(0, 70)
	await wait(0.4)
	for i in 6:
		var spot = plot.spots[i]
		spot.stage = 0
		spot._refresh_visual(false)
		player._current_interactable = spot
		spot.interact(player)
		await wait(0.3)
	for i in 6:
		plot.spots[i].water = 0.0
		plot.spots[i].interact(player)
		await wait(0.5)
	arcade.add_xp(70)
	await wait(0.35)
	await shot("b1_01_day_farming_score")

	# --- Night: fight, score pops, crit callout, KO callout, hot multiplier.
	tm.advance_phase()
	tm.time_left = 50.0
	await wait(0.2)
	current_scene.find_child("PhaseBanner", true, false).hide()
	var neighbor = get_first_node_in_group("enemy")
	gs.equip_weapon(&"fists")
	player.global_position = neighbor.global_position + Vector2(-40, 0)
	player.aim = Vector2.RIGHT
	arcade.add_heat(1.6)
	for i in 4:
		events.player_hit_landed.emit(neighbor, 10 + i * 3, i == 3)
		await wait(0.12)
	arcade.reset_callout_limit()
	await wait(0.18)
	await shot("b1_02_night_hits_crit")
	await wait(1.4)
	# A knock-out: big pop + callout.
	arcade.reset_callout_limit()
	arcade.credit(neighbor)
	neighbor.health.take_damage(99999)
	await wait(0.22)
	await shot("b1_03_ko_callout")
	await wait(1.6)

	# --- Callout styles, one by one.
	var styles := [["SOD OFF!", &"troll"], ["COMBO x20!", &"epic"], ["SPLAT!", &"ko"], ["NOPE!", &"hit"]]
	for s in styles:
		arcade.reset_callout_limit()
		arcade.shout(s[0], s[1])
		await wait(0.3)
		await shot("b1_04_callout_%s" % String(s[1]))
		await wait(1.5)

	# --- Hurt: the multiplier badge shakes and shows what you lost.
	arcade.add_heat(3.0)
	await wait(0.3)
	player.take_damage(5, neighbor)
	await wait(0.12)
	await shot("b1_05_hurt_multiplier")
	await wait(1.0)

	# --- Level up -> perk cards (pauses the game).
	arcade.offer_perks = true
	arcade.add_heat(2.0)
	arcade.add_xp(arcade.get_xp_to_next() - arcade.xp)
	await wait(0.25)
	await shot("b1_06_level_up_callout")
	await wait(1.4)
	await shot("b1_07_perk_cards")
	var cards_screen = current_scene.get_node("ArcadeOverlay").perk_cards
	cards_screen._highlight = 1
	await wait(0.4)
	await shot("b1_08_perk_card_hover")
	cards_screen._choose(1)
	await wait(0.2)
	await shot("b1_09_perk_picked")
	await wait(1.2)
	paused = false

	# --- 4 cards (Lucky Clover) with every rarity.
	arcade.add_perk(&"lucky_clover")
	arcade.add_perk(&"angry_spores")
	arcade.add_perk(&"angry_spores")
	var offer := [&"angry_spores", &"vampire_cap", &"kaboom_spores", &"mushroom_royalty"]
	arcade.current_offer = offer.duplicate()
	arcade.pending_perks = 2
	events.perk_choice_requested.emit(offer)
	await wait(1.6)
	await shot("b1_10_perk_cards_rarities")
	arcade.offer_perks = false
	arcade.pending_perks = 1
	cards_screen._choose(2)
	await wait(1.3)
	paused = false

	# --- Perk effects: Kaboom Spores blast and Zap Cap spark between minions.
	var camp = current_scene.get_node("Overworld/YSort/BlueCamp")
	gs.day_number = 7
	camp.hire_up_to_target(false)
	await wait(0.5)
	var minions: Array = camp.minions
	print("minions: ", minions.size())
	neighbor.global_position = Vector2(900, 700)
	neighbor.visible = true
	neighbor._reset_stats()
	neighbor.state = 1
	player.global_position = Vector2(820, 700)
	var spots := [Vector2(940, 660), Vector2(960, 740), Vector2(1010, 700)]
	for i in minions.size():
		minions[i].global_position = spots[i % spots.size()]
	await wait(0.2)
	arcade.add_perk(&"zap_cap")
	# Slow motion: the spark only lives a few frames (and xvfb frames are slow).
	Engine.time_scale = 0.1
	events.player_hit_landed.emit(neighbor, 12, false)
	await shot("b1_11_zap_cap")
	Engine.time_scale = 1.0
	await wait(0.6)
	arcade.add_perk(&"kaboom_spores")
	neighbor.health.take_damage(99999)
	await wait(0.1)
	await shot("b1_12_kaboom_spores")
	await wait(1.5)

	# --- Results on game over (printed; B2 shows the screen).
	var got := {}
	events.game_results_ready.connect(func(r: Dictionary) -> void: got.merge(r))
	get_first_node_in_group("red_house").take_damage(999999, null)
	await wait(0.5)
	print("results: ", got)
	await shot("b1_13_game_over")

	sm.delete_save()
	quit(0)
