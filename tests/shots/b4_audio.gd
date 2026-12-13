extends SceneTree
## Audio tour (stream B4): walks through every sound moment of v0.6 in the real
## game (menu, day fight, KO, level-up + perk cards, medals, callouts, night,
## power-ups, the boss, game over + results) and prints a timeline, so the mix
## can be heard and measured without playing.
##
## Record the exact game mix with Godot's movie writer (no sound card needed):
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --path . \
##       --write-movie <dir>/tour.avi --fixed-fps 30 -s res://tests/shots/b4_audio.gd
##   ffmpeg -i <dir>/tour.avi -vn -ac 1 -ar 22050 <dir>/tour.wav
##   python3 tools/make_sounds.py --tour <dir>/tour.wav <log>  (levels per moment; <log> = the
##       printed output, for the TOUR timeline)
## v0.6 moments call Audio's handlers directly (pure audio: other streams' UI is
## not involved); phases and hits go through the real game.
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

const FPS := 30.0
var _start_frame := 0


func _initialize() -> void:
	_run.call_deferred()


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func mark(what: String) -> void:
	print("TOUR %7.2f %s" % [(Engine.get_frames_drawn() - _start_frame) / FPS, what])


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	var sm: Node = root.get_node("SaveManager")
	var ev: Node = root.get_node("Events")
	var audio: Node = root.get_node("Audio")
	root.get_node("Arcade").paused = true
	root.get_node("Progress").paused = true
	root.get_node("Medals").persist = false
	gs.crit_chance_override = 0.0
	_start_frame = Engine.get_frames_drawn()
	print("TOUR audio enabled: ", audio.enabled)

	change_scene_to_file("res://scenes/ui/title_screen/title_screen.tscn")
	await wait(0.3)
	audio.play_music(&"menu")
	mark("menu theme")
	await wait(7.0)
	mark("ui hover / click")
	audio.play(&"hover")
	await wait(0.35)
	audio.play(&"hover")
	await wait(0.35)
	audio.play(&"click")
	await wait(0.8)

	gs.reset()
	tm.reset()
	sm.clear_pending()
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.2)
	mark("day theme")
	await wait(5.0)

	mark("hits + score pops, multiplier climbing")
	for i in 6:
		ev.player_hit_landed.emit(null, 10, false)
		audio._on_score_changed(100 * (i + 1), 1.0 + i * 0.5)
		audio._on_score_popped(10 * (i + 1), Vector2.ZERO, &"hit")
		await wait(0.32)
	mark("crit + callout crit")
	ev.player_hit_landed.emit(null, 30, true)
	audio._on_callout("CRIT!", &"crit")
	await wait(1.2)
	mark("neighbor KO + coin burst + callout ko")
	ev.player_hit_landed.emit(null, 30, false)
	audio._on_enemy_knocked_out(null, Vector2.ZERO, &"neighbor")
	gs.add_coins(30)
	audio._on_coin_burst(Vector2.ZERO, 30)
	audio._on_callout("SPLAT!", &"ko")
	await wait(1.6)
	mark("minion KO (boing + poof for B3's bounce / vanish)")
	audio._on_enemy_knocked_out(null, Vector2.ZERO, &"minion")
	await wait(0.6)
	audio.play(&"boing")
	await wait(0.5)
	audio.play(&"poof")
	await wait(1.0)
	mark("multiplier lost")
	audio._on_score_changed(1000, 1.0)
	await wait(1.0)

	mark("level up + perk cards (game paused: music muffled)")
	audio._on_level_up(2)
	await wait(0.1)
	audio._on_perk_choice_requested([&"thicc_stem", &"angry_spores", &"zoomies"])
	paused = true
	await wait(2.4)
	mark("perk picked: stamp")
	audio._on_perk_chosen(&"angry_spores")
	await wait(0.3)
	paused = false
	await wait(1.5)

	for tier in ["bronze", "silver", "gold", "platinum"]:
		mark("medal " + tier)
		audio._on_medal_unlocked(StringName("tour_" + tier))
		await wait(3.6)

	for style in [&"hit", &"crit", &"ko", &"epic", &"troll"]:
		mark("callout " + style)
		audio._on_callout("TOUR", style)
		await wait(2.6 if style == &"troll" else 2.0)

	mark("coin ding (plain coins)")
	gs.add_coins(5)
	await wait(1.0)

	mark("night falls")
	tm.advance_phase()
	await wait(5.0)
	for id in [&"rage_shroom", &"spore_bomb", &"speedy_spores", &"heal_cap"]:
		mark("power-up " + id)
		audio._on_powerup_collected(id)
		audio._on_buff_changed(id, 6.0)
		await wait(2.6)
	mark("buff ends")
	audio._on_buff_changed(&"rage_shroom", 0.0)
	await wait(1.5)

	mark("BOSS spawns (roar, boss theme)")
	audio._on_boss_spawned(null)
	audio._on_boss_health_changed(100, 100)
	await wait(5.0)
	mark("boss wind-up, slam, shockwave")
	audio.play(&"boss_windup")
	await wait(0.9)
	audio.play(&"slam")
	audio.play(&"shockwave")
	await wait(2.2)
	mark("boss takes hits (enrages at 50% and 25%)")
	for hp in [90, 80, 70, 60, 50, 40, 30, 20, 10]:
		ev.player_hit_landed.emit(null, 10, hp % 30 == 0)
		audio._on_boss_health_changed(hp, 100)
		await wait(0.7)
	mark("boss defeated (tape stop + victory, back to night)")
	audio._on_boss_health_changed(0, 100)
	audio._on_enemy_knocked_out(null, Vector2.ZERO, &"boss")
	audio._on_boss_defeated()
	await wait(8.0)

	mark("player knocked out")
	audio.play(&"player_down")
	await wait(1.5)
	mark("house destroyed")
	audio._on_house_destroyed(0)
	await wait(2.0)
	mark("game over (sad trombone) + results (new high score) -> menu theme")
	audio._on_game_over("tour")
	audio._on_game_results_ready({"new_high_score": true})
	await wait(10.0)
	mark("end")
	quit()
