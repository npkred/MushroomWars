class_name FolkDirector
extends Node
## v0.12 FOLK: the rules of the named folk (the Main/Folk slot, group "folk_director").
## Who they are and what they say is data (FolkCatalog, FolkStory); numbers are in GameConfig
## ("FOLK") and GameState (get_folk_*()). Everything it remembers is in
## GameState.get_extra(&"folk") (JSON-safe; reading never creates it: peek()):
##   pts {id: points}      friendship (hearts = GameState.get_folk_hearts_for(points))
##   met {id: 1}, talk {id: day}, talks {id: count}, gift {id: day}
##   known {id: [item ids]} likes and dislikes found out by giving
##   got {id: hearts}      the highest heart whose one-time reward was paid
##   req {id: {i, n, on}}  the request they are on, its count, whether it was asked yet
##   story [n], mail [letter ids unread], read [...], sent [...]
##   daily                 the day the morning post was last handed out
##   fest {day, harvest, fish, gift, claimed}
##   trader {met, letter, day, bought {ware: n}}
## * Friendship: talk() (first chat of a day), give_gift() (one a day each), requests.
##   A new heart pays what FolkCatalog says (once), and all stat mods live in ONE Arcade
##   state (MODS_STATE), rebuilt from the hearts.
## * Requests: asked when you talk; counting ones finish by themselves, deliveries are handed
##   over in the talk menu.
## * Story: chapters open when their teller is talked to (or their letter is read).
## * The living part (morning post, letters, festival days, Perry, allies at night, Doc's
##   house call, routines) is OFF in scripted runs unless enabled_override = 1.

const HELPER_SCENE := preload("res://scenes/characters/helper/helper.tscn")
const MODS_STATE := &"folk_hearts"
const PERRY := &"perry"

## -1 = automatic (off while Arcade.paused: tests, shots), 0 = off, 1 = on.
var enabled_override: int = -1
## Tests: pretend this weather (&"" = ask GameState.get_weather() if SEASON has it).
var weather_override: StringName = &""
## How last night went: "", "won" or "lost" (not saved: a loaded morning has no gossip).
var last_night: String = ""

var talk_menu: FolkTalkMenu
var journal: FolkJournal
var sarge_ally: Node2D = null
var final_ally: Node2D = null

var _night_bad: bool = false
var _other_menu_open: bool = false


func _ready() -> void:
	add_to_group("folk_director")
	Events.day_started.connect(_on_day_started)
	Events.night_started.connect(_on_night_started)
	Events.progress_made.connect(_on_progress_made)
	Events.house_destroyed.connect(func(team: int) -> void:
		if team == GameConfig.Team.RED:
			_night_bad = true)
	Events.player_knocked_out.connect(func() -> void: _night_bad = true)
	Events.run_strike.connect(func(_s: int, _n: int) -> void: _night_bad = true)
	Events.game_loaded.connect(apply_mods)
	Events.menu_visibility_changed.connect(func(open: bool) -> void: _other_menu_open = open)
	talk_menu = FolkTalkMenu.new()
	talk_menu.name = "TalkMenu"
	talk_menu.director = self
	add_child(talk_menu)
	journal = FolkJournal.new()
	journal.name = "Journal"
	journal.director = self
	add_child(journal)
	apply_mods()


func _exit_tree() -> void:
	Arcade.set_state_mods(MODS_STATE, {})


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"open_journal") or event.is_echo():
		return
	if journal.is_open():
		journal.close()
		get_viewport().set_input_as_handled()
	elif can_open_menu():
		journal.open_menu()
		get_viewport().set_input_as_handled()


## False while another menu is up, the game is paused or over, or the tutorial runs.
func can_open_menu() -> bool:
	return not (_other_menu_open or get_tree().paused or GameState.is_game_over or tutorial_active())


func is_live() -> bool:
	return enabled_override == 1 or (enabled_override == -1 and not Arcade.paused)


func tutorial_active() -> bool:
	if not is_inside_tree():
		return false
	var tutorial := get_tree().get_first_node_in_group("tutorial")
	return tutorial != null and tutorial.has_method("is_active") and tutorial.is_active()


# --- State --------------------------------------------------------------------------------

## The saved state for WRITING (made on first use).
func state() -> Dictionary:
	return GameState.get_extra(&"folk")


## For READING: never creates the entry.
func peek() -> Dictionary:
	var folk: Variant = GameState.extras.get("folk")
	return folk if folk is Dictionary else {}


func _dict(key: String) -> Dictionary:
	var s := state()
	if not (s.get(key) is Dictionary):
		s[key] = {}
	return s[key]


func _read(key: String) -> Dictionary:
	var d: Variant = peek().get(key)
	return d if d is Dictionary else {}


func _list(key: String) -> Array:
	var s := state()
	if not (s.get(key) is Array):
		s[key] = []
	return s[key]


func _read_list(key: String) -> Array:
	var l: Variant = peek().get(key)
	return l if l is Array else []


func _player() -> Node2D:
	return get_tree().get_first_node_in_group("player") as Node2D if is_inside_tree() else null


func get_weather() -> StringName:
	if weather_override != &"":
		return weather_override
	if GameState.has_method("get_weather"):
		return StringName(GameState.call("get_weather"))
	return &"clear"


# --- Friendship ---------------------------------------------------------------------------

func get_points(id: StringName) -> int:
	return int(_read("pts").get(String(id), 0))


func get_hearts(id: StringName) -> int:
	return GameState.get_folk_hearts_for(get_points(id))


func has_met(id: StringName) -> bool:
	return _read("met").has(String(id))


## Points still missing for the next heart (0 at 5 hearts).
func get_points_to_next(id: StringName) -> int:
	var hearts := get_hearts(id)
	if hearts >= GameConfig.FOLK_HEART_POINTS.size() - 1:
		return 0
	return GameConfig.FOLK_HEART_POINTS[hearts + 1] - get_points(id)


func add_points(id: StringName, amount: int) -> void:
	if amount == 0 or FolkCatalog.get_folk(id).is_empty():
		return
	var before := get_hearts(id)
	var top: int = GameConfig.FOLK_HEART_POINTS[GameConfig.FOLK_HEART_POINTS.size() - 1]
	_dict("pts")[String(id)] = clampi(get_points(id) + amount, 0, top)
	var after := get_hearts(id)
	if after > before:
		_pay_hearts(id, after)
	if after != before:
		apply_mods()
	Events.folk_friendship_changed.emit(id, after, get_points(id))
	Events.folk_changed.emit()


## Pays the one-time part of every heart up to `hearts` that was not paid yet.
func _pay_hearts(id: StringName, hearts: int) -> void:
	var f := FolkCatalog.get_folk(id)
	var got := _dict("got")
	var paid := int(got.get(String(id), 0))
	for h in range(paid + 1, hearts + 1):
		var reward: Dictionary = f.hearts[h - 1]
		for item: String in reward.get("items", {}):
			if reward.has("fallback_coins") and not ItemCatalog.has_item(StringName(item)):
				GameState.add_coins(int(reward.fallback_coins))
			else:
				GameState.add_item(StringName(item), int(reward.items[item]))
		if reward.has("coins"):
			GameState.add_coins(int(reward.coins))
		if reward.has("flowers"):
			GameState.add_flowers(int(reward.flowers))
		Events.show_message.emit(tr("%s: %d hearts! %s") % [tr(f.name), h, tr(reward.text)])
		if h == GameConfig.FOLK_FRIEND_HEARTS:
			Medals.bump("friends_made")
			Events.progress_made.emit(&"friend", 1)
	if hearts > paid:
		got[String(id)] = hearts
		Events.sfx_cue.emit(&"folk_heart", Vector2.ZERO)


## Every stat mod the hearts give, as one Arcade state.
func apply_mods() -> void:
	var mods := {}
	for f in FolkCatalog.FOLK:
		var hearts := get_hearts(f.id)
		for h in hearts:
			var add: Dictionary = f.hearts[h].get("mods", {})
			for stat: StringName in add:
				var m: Array = mods.get(stat, [0.0, 1.0])
				mods[stat] = [float(m[0]) + float(add[stat][0]), float(m[1]) * float(add[stat][1])]
	Arcade.set_state_mods(MODS_STATE, mods)


## True if `id` has reached a heart whose reward has `key` ("ally", "heal"); `count` = how many such hearts.
func _heart_perks(id: StringName, key: String) -> int:
	var f := FolkCatalog.get_folk(id)
	var n := 0
	for h in get_hearts(id):
		if f.hearts[h].get(key, false):
			n += 1
	return n


# --- Talking ------------------------------------------------------------------------------

## A chat with `id`: the day's friendship, a story chapter if they have one to tell, their
## request (asked from now on). Returns {"text": translated line or chapter, "chapter": n or 0}.
func talk(id: StringName) -> Dictionary:
	var f := FolkCatalog.get_folk(id)
	if f.is_empty():
		return {"text": "", "chapter": 0}
	var key := String(id)
	var line := pick_line(id)
	var first_today := int(_read("talk").get(key, 0)) != GameState.day_number
	_dict("met")[key] = 1
	_dict("talks")[key] = int(_read("talks").get(key, 0)) + 1
	if first_today:
		_dict("talk")[key] = GameState.day_number
		add_points(id, GameConfig.FOLK_TALK_POINTS + (GameConfig.FOLK_FESTIVAL_POINTS if is_festival_on() else 0))
	_ask_request(id)
	var chapter := pending_chapter_for(id)
	var text := tr(line)
	if chapter > 0:
		open_chapter(chapter)
		text = FolkStory.join(FolkStory.chapter(chapter).text)
	Events.sfx_cue.emit(&"folk_talk", Vector2.ZERO)
	Events.folk_changed.emit()
	return {"text": text, "chapter": chapter}


## The (untranslated) line `id` would say now. No randomness: it turns with the day, the
## person and how often you talked.
func pick_line(id: StringName) -> String:
	var f := FolkCatalog.get_folk(id)
	var lines: Dictionary = f.lines
	var key := String(id)
	if not has_met(id):
		return lines.intro
	var first_today := int(_read("talk").get(key, 0)) != GameState.day_number
	if first_today:
		if is_festival_on():
			return lines.festival
		var topic := (GameState.day_number + FolkCatalog.index_of(id)) % 3
		if topic == 0 and lines.night.has(last_night):
			return lines.night[last_night]
		if topic == 1:
			var weather := get_weather()
			if lines.weather.has(weather):
				return lines.weather[weather]
			return lines.season.get(GameState.get_season(), lines.low[0])
	var hearts := get_hearts(id)
	var tier: Array = lines.low if hearts < 2 else (lines.mid if hearts < 4 else lines.high)
	return tier[int(_read("talks").get(key, 0)) % tier.size()]


# --- Gifts --------------------------------------------------------------------------------

func gifted_today(id: StringName) -> bool:
	return int(_read("gift").get(String(id), 0)) == GameState.day_number


## How many of `item` you could give (flowers count in bunches).
func get_gift_stock(item: StringName) -> int:
	if item == &"flowers":
		return GameState.flowers / GameConfig.FOLK_FLOWER_GIFT
	return GameState.get_item_count(item)


## "" = `item` can be given to `id` now; else why not.
func get_gift_problem(id: StringName, item: StringName) -> String:
	var f := FolkCatalog.get_folk(id)
	if f.is_empty():
		return "Nobody by that name."
	if item in FolkCatalog.NOT_GIFTS:
		return "That is not yours to give away."
	if gifted_today(id):
		return f.lines.gift_again
	if get_gift_stock(item) <= 0:
		return "You don't have that."
	return ""


## Everything in the bag that can be given, flowers first: [[item id, stock]].
func get_giftables() -> Array:
	var out: Array = []
	if GameState.flowers >= GameConfig.FOLK_FLOWER_GIFT:
		out.append([&"flowers", get_gift_stock(&"flowers")])
	var bag := GameState.get_items()
	var names := bag.keys()
	names.sort()
	for item: String in names:
		if not (StringName(item) in FolkCatalog.NOT_GIFTS) and int(bag[item]) > 0:
			out.append([StringName(item), int(bag[item])])
	return out


## What `id` thinks of `item` if you found out by giving it before (&"" = not known yet).
func get_known_reaction(id: StringName, item: StringName) -> StringName:
	var known: Variant = _read("known").get(String(id))
	if known is Array and String(item) in known:
		return FolkCatalog.reaction(id, item)
	return &""


func get_known(id: StringName) -> Array:
	var known: Variant = _read("known").get(String(id))
	return known if known is Array else []


## Hands `item` to `id` (one gift per person and day). Returns the reaction, &"" if it
## could not be given. The line they said is in `last_gift_line`.
var last_gift_line: String = ""

func give_gift(id: StringName, item: StringName) -> StringName:
	if get_gift_problem(id, item) != "":
		return &""
	if item == &"flowers":
		GameState.add_flowers(-GameConfig.FOLK_FLOWER_GIFT)
	elif not GameState.take_item(item, 1):
		return &""
	var key := String(id)
	var how := FolkCatalog.reaction(id, item)
	last_gift_line = FolkCatalog.gift_line(id, item, how)
	_dict("gift")[key] = GameState.day_number
	_dict("met")[key] = 1
	var known := _dict("known")
	if not (known.get(key) is Array):
		known[key] = []
	if not (String(item) in known[key]):
		known[key].append(String(item))
	if is_festival_on():
		_fest()["gift"] = int(_fest().get("gift", 0)) + 1
	Medals.bump("gifts_given")
	Events.progress_made.emit(&"gift", 1)
	Events.folk_gift_given.emit(id, item, how)
	Events.sfx_cue.emit({&"loved": &"folk_gift_loved", &"liked": &"folk_gift_liked"}.get(how,
		&"folk_gift_bad" if how == &"disliked" else &"folk_talk"), Vector2.ZERO)
	add_points(id, GameState.get_folk_gift_points(how))
	Events.folk_changed.emit()
	return how


# --- Requests -----------------------------------------------------------------------------

func _req(id: StringName) -> Dictionary:
	var r: Variant = _read("req").get(String(id))
	return r if r is Dictionary else {}


## The request `id` is on: its catalog entry plus "index", "asked" (it counts / can be
## handed in), "locked" (needs more hearts), "have" and "need". {} when all are done.
func get_request(id: StringName) -> Dictionary:
	var f := FolkCatalog.get_folk(id)
	if f.is_empty():
		return {}
	var saved := _req(id)
	var index := int(saved.get("i", 0))
	if index >= f.requests.size():
		return {}
	var out: Dictionary = (f.requests[index] as Dictionary).duplicate()
	out["index"] = index
	out["asked"] = int(saved.get("on", 0)) == 1
	out["locked"] = get_hearts(id) < int(out.hearts)
	if out.has("count"):
		out["need"] = int(out.count[1])
		out["have"] = mini(int(saved.get("n", 0)), out.need)
	else:
		var item: String = out.deliver.keys()[0]
		out["need"] = int(out.deliver[item])
		out["have"] = mini(_stock(item), out.need)
	return out


func get_requests_done(id: StringName) -> int:
	return int(_req(id).get("i", 0))


## Talking to them is how a request gets asked.
func _ask_request(id: StringName) -> void:
	var r := get_request(id)
	if r.is_empty() or r.asked or r.locked:
		return
	var saved := _dict("req")
	saved[String(id)] = {"i": int(r.index), "n": 0, "on": 1}
	Events.sfx_cue.emit(&"folk_request", Vector2.ZERO)


func can_deliver_request(id: StringName) -> bool:
	var r := get_request(id)
	return not r.is_empty() and r.asked and r.has("deliver") and _can_pay(r.deliver)


## Hands over what a delivery request asks for.
func deliver_request(id: StringName) -> bool:
	if not can_deliver_request(id):
		return false
	var r := get_request(id)
	_pay(r.deliver)
	_finish_request(id, r)
	return true


func _finish_request(id: StringName, r: Dictionary) -> void:
	var f := FolkCatalog.get_folk(id)
	_dict("req")[String(id)] = {"i": int(r.index) + 1, "n": 0, "on": 0}
	GameState.add_coins(int(r.get("coins", 0)))
	last_gift_line = r.thanks
	Events.show_message.emit("%s: \"%s\"" % [tr(f.name), tr(r.thanks)])
	Events.sfx_cue.emit(&"quest_done", Vector2.ZERO)
	Events.folk_request_done.emit(id, int(r.index))
	add_points(id, GameConfig.FOLK_REQUEST_POINTS)
	Events.folk_changed.emit()


func _on_progress_made(kind: StringName, amount: int) -> void:
	if amount <= 0:
		return
	if is_festival_on() and kind in [&"harvest", &"fish"]:
		_fest()[String(kind)] = int(_fest().get(String(kind), 0)) + amount
		Events.folk_changed.emit()
	if not GameState.extras.has("folk"):
		return
	for f in FolkCatalog.FOLK:
		var r := get_request(f.id)
		if r.is_empty() or not r.asked or not r.has("count") or StringName(r.count[0]) != kind:
			continue
		var saved: Dictionary = _dict("req")[String(f.id)]
		saved["n"] = int(saved.get("n", 0)) + amount
		if int(saved.n) >= int(r.need):
			_finish_request(f.id, r)
		else:
			Events.folk_changed.emit()


# --- Paying and getting ({"flowers" / "coins" / "wood" / item id: n}) -----------------------

func _stock(what: String) -> int:
	match what:
		"flowers":
			return GameState.flowers
		"coins":
			return GameState.coins
		"wood":
			return GameState.wood
	return GameState.get_item_count(StringName(what))


func _can_pay(cost: Dictionary) -> bool:
	for what: String in cost:
		if _stock(what) < int(cost[what]):
			return false
	return true


func _pay(cost: Dictionary) -> void:
	for what: String in cost:
		_give_one(what, -int(cost[what]))


func _give(goods: Dictionary) -> void:
	for what: String in goods:
		_give_one(what, int(goods[what]))


func _give_one(what: String, n: int) -> void:
	match what:
		"flowers":
			GameState.add_flowers(n)
		"coins":
			GameState.add_coins(n)
		"wood":
			GameState.add_wood(n)
		_:
			if n > 0:
				GameState.add_item(StringName(what), n)
			else:
				GameState.take_item(StringName(what), -n)


# --- Story --------------------------------------------------------------------------------

func is_chapter_open(n: int) -> bool:
	for c in _read_list("story"):
		if int(c) == n:
			return true
	return false


func get_open_chapters() -> int:
	return _read_list("story").size()


func can_open_chapter(n: int) -> bool:
	var c := FolkStory.chapter(n)
	if c.is_empty() or is_chapter_open(n) or GameState.day_number < GameConfig.FOLK_STORY_DAYS[n]:
		return false
	for need: int in c.needs:
		if not is_chapter_open(need):
			return false
	if FolkCatalog.index_of(c.teller) >= 0 and get_hearts(c.teller) < int(c.hearts):
		return false
	if n == 6 and int(_read("trader").get("letter", 0)) != 1:
		return false
	return true


## The chapter `teller` (a folk id or &"perry") would tell now, 0 if none.
func pending_chapter_for(teller: StringName) -> int:
	for c in FolkStory.CHAPTERS:
		if c.teller == teller and can_open_chapter(int(c.n)):
			return int(c.n)
	return 0


func open_chapter(n: int) -> void:
	if is_chapter_open(n) or FolkStory.chapter(n).is_empty():
		return
	_list("story").append(n)
	if n == 5:
		GameState.add_item(&"gift_invitation", 1)
	Medals.bump("story_chapters")
	Events.progress_made.emit(&"story", 1)
	Events.sfx_cue.emit(&"folk_story", Vector2.ZERO)
	Events.folk_story_unlocked.emit(n)
	Events.show_message.emit(tr("Story, chapter %d: %s ([N] Journal)") % [n, tr(FolkStory.chapter(n).title)])
	Events.folk_changed.emit()


# --- The mailbox --------------------------------------------------------------------------

func get_mail() -> Array:
	return _read_list("mail")


func has_mail() -> bool:
	return not get_mail().is_empty()


func get_read_letters() -> Array:
	return _read_list("read")


## Puts a letter in the mailbox (once per run; `again` lets a festival letter come every year).
func post_letter(id: StringName, again: bool = false) -> bool:
	if FolkStory.letter(id).is_empty() or String(id) in _read_list("mail"):
		return false
	if String(id) in _read_list("sent") and not again:
		return false
	if not (String(id) in _read_list("sent")):
		_list("sent").append(String(id))
	_list("mail").append(String(id))
	Events.sfx_cue.emit(&"folk_mail", GameConfig.FOLK_MAILBOX_POS)
	Events.folk_letter_arrived.emit(id)
	Events.folk_changed.emit()
	return true


## Takes the oldest letter out of the mailbox; returns it ({} if there is none).
func read_next_letter() -> Dictionary:
	var mail := get_mail()
	if mail.is_empty():
		return {}
	var id := String(mail[0])
	_list("mail").remove_at(0)
	if not (id in _read_list("read")):
		_list("read").append(id)
	var letter := FolkStory.letter(StringName(id))
	Events.sfx_cue.emit(&"folk_letter", Vector2.ZERO)
	if letter.has("chapter"):
		open_chapter(int(letter.chapter))
	Events.folk_changed.emit()
	return letter


func _check_mail() -> void:
	var day := GameState.day_number
	if day >= GameConfig.FOLK_STORY_DAYS[1]:
		post_letter(&"complaint")
	if day >= GameConfig.FOLK_TRADER_FROM_DAY:
		post_letter(&"friend")
	if GameState.is_festival_day() and int(_read("fest").get("mail", 0)) != day:
		_dict("fest")["mail"] = day
		post_letter(StringName("festival_%s" % GameState.get_season()), true)
	_check_reply()
	if GameState.is_final_night(day) and not ("reply" in _read_list("sent")):
		post_letter(&"taunt")


## The neighbor answers once Granny's letter reached him (chapter 6 comes with reading it).
func _check_reply() -> void:
	if is_chapter_open(5) and int(_read("trader").get("letter", 0)) == 1 \
			and GameState.day_number >= GameConfig.FOLK_STORY_DAYS[6]:
		post_letter(&"reply")


# --- Day and night ------------------------------------------------------------------------

func _on_day_started(day: int) -> void:
	if TimeManager.resuming:
		return
	if day >= 2:
		last_night = "lost" if _night_bad else "won"
	_night_bad = false
	if not is_live():
		return
	_morning_post(day)
	_check_mail()
	if GameState.is_festival_day(day):
		Events.sfx_cue.emit(&"folk_festival", GameConfig.FOLK_FESTIVAL_POS)
		Events.banner_requested.emit(tr("%s FESTIVAL") % tr(String(GameState.get_season()).to_upper()),
			tr("At the meadow ground, south of the shop. Today only!"), Color(1.0, 0.82, 0.3))
		Events.festival_started.emit(GameState.get_season())
	Events.folk_changed.emit()


## What the hearts send every morning.
func _morning_post(day: int) -> void:
	if not GameState.extras.has("folk") or int(peek().get("daily", 0)) == day:
		return
	var got: PackedStringArray = []
	for f in FolkCatalog.FOLK:
		var hearts := get_hearts(f.id)
		for h in hearts:
			var daily: Dictionary = f.hearts[h].get("daily", {})
			if daily.is_empty():
				continue
			for item: String in daily.get("items", {}):
				GameState.add_item(StringName(item), int(daily.items[item]))
				got.append("%s x%d" % [FolkCatalog.item_name(StringName(item)), int(daily.items[item])])
			if daily.has("coins"):
				GameState.add_coins(int(daily.coins))
				got.append(tr("%d coins") % int(daily.coins))
			if daily.has("flowers"):
				GameState.add_flowers(int(daily.flowers))
				got.append(tr("%d flowers") % int(daily.flowers))
			for i in int(daily.get("finds", 0)):
				var find: StringName = FolkCatalog.BUTTON_FINDS[(day + h + i) % FolkCatalog.BUTTON_FINDS.size()]
				GameState.add_item(find, 1)
				got.append(FolkCatalog.item_name(find))
	if got.is_empty():
		return
	state()["daily"] = day
	Events.show_message.emit(tr("Morning post from your friends: %s.") % ", ".join(got))


func _on_night_started(night: int) -> void:
	if not is_live():
		return
	if talk_menu.is_open():
		talk_menu.close()
	if not TimeManager.resuming:
		_judge_festival_at_dusk()
		_check_reply()
		var heals := _heart_perks(&"doc", "heal")
		var player := _player()
		if heals > 0 and player and player.get("health") != null:
			player.health.heal(GameState.get_folk_dusk_heal(heals > 1))
			Events.show_message.emit(tr("Doc Enoki: \"Hold still.\" (+%d health)") % GameState.get_folk_dusk_heal(heals > 1))
	if _heart_perks(&"sarge", "ally") > 0 and not is_instance_valid(sarge_ally):
		_spawn_sarge.call_deferred()
	if GameState.is_final_night(night) and is_chapter_open(6) and not is_instance_valid(final_ally):
		_spawn_granny.call_deferred()


func _spawn_ally(name_: String, sheet: StringName, offset: Vector2, hp: int, gun: StringName) -> Node2D:
	if not is_inside_tree() or not TimeManager.is_night():
		return null
	var house := get_tree().get_first_node_in_group("red_house") as Node2D
	if house == null:
		return null
	var ally := HELPER_SCENE.instantiate() as Helper
	ally.name = "Folk" + String(sheet).trim_prefix("folk_").capitalize()
	ally.setup(GameConfig.Team.RED, GameConfig.HelperJob.GUARD, house.global_position + offset, 5)
	ally.post_offset = offset
	ally.summoned = true
	house.get_parent().add_child(ally)
	ally.display_name = name_
	ally.health.setup(hp)
	if gun != &"":
		ally.set_gear(1.0, gun)
	var look := ally.get_node_or_null(^"CharacterLook") as CharacterLook
	if look:
		look.set_character(sheet)
	Fx.burst(ally.get_parent(), ally.global_position + Vector2(0, -20), &"dust")
	Events.sfx_cue.emit(&"folk_ally", ally.global_position)
	return ally


func _spawn_sarge() -> void:
	if is_instance_valid(sarge_ally):
		return
	var best := _heart_perks(&"sarge", "ally") > 1
	sarge_ally = _spawn_ally("Sarge Stinkhorn", &"folk_sarge", GameConfig.FOLK_ALLY_OFFSET,
		GameState.get_folk_ally_hp(best), GameConfig.FOLK_ALLY_GUN if best else &"")
	if sarge_ally:
		Events.show_message.emit(tr("Sarge Stinkhorn: \"Reporting for the night shift, Mayor!\""))


## The story's ending: Granny stands with you on the Final Night.
func _spawn_granny() -> void:
	if is_instance_valid(final_ally):
		return
	final_ally = _spawn_ally("Granny Inkcap", &"folk_granny", GameConfig.FOLK_FINAL_ALLY_OFFSET,
		GameState.get_folk_ally_hp(true, true), &"")
	if final_ally:
		Events.banner_requested.emit(tr("GRANNY JOINS THE FIGHT"),
			tr("\"I started this. I'll help finish it.\""), Color(0.82, 0.5, 0.78))


# --- The festival -------------------------------------------------------------------------

## True on a festival day, by day (and only where the living part is on).
func is_festival_on() -> bool:
	return is_live() and GameState.is_festival_day() and TimeManager.is_day() and not tutorial_active()


## Today's festival sheet for WRITING (a new day starts a new one).
func _fest() -> Dictionary:
	var fest := _dict("fest")
	if int(fest.get("day", 0)) != GameState.day_number:
		var mail := int(fest.get("mail", 0))
		fest.clear()
		fest["day"] = GameState.day_number
		fest["mail"] = mail
		fest["claimed"] = -1
	return fest


func _fest_read() -> Dictionary:
	var fest := _read("fest")
	return fest if int(fest.get("day", 0)) == GameState.day_number else {}


func get_festival_score() -> int:
	var fest := _fest_read()
	match GameState.get_season():
		&"spring":
			return int(fest.get("harvest", 0))
		&"summer":
			return int(fest.get("fish", 0))
		&"autumn":
			return int(fest.get("gift", 0))
	var total := 0
	for kind: StringName in GameConfig.FESTIVAL_WINTER_WEIGHTS:
		total += int(fest.get(String(kind), 0)) * int(GameConfig.FESTIVAL_WINTER_WEIGHTS[kind])
	return total


## 0 nothing, 1 bronze, 2 silver, 3 gold for today's score.
func get_festival_tier() -> int:
	var tier := 0
	for need: int in GameConfig.FESTIVAL_TIERS.get(GameState.get_season(), []):
		if get_festival_score() >= need:
			tier += 1
	return tier


func is_festival_claimed() -> bool:
	return int(_fest_read().get("claimed", -1)) >= 0


## Takes the prize for the tier reached so far (once: claim early or keep going).
## Returns the tier paid, 0 if there was nothing to take.
func claim_festival() -> int:
	if not is_festival_on() or is_festival_claimed():
		return 0
	var tier := get_festival_tier()
	if tier <= 0:
		return 0
	_pay_festival(tier)
	return tier


func _pay_festival(tier: int) -> void:
	_fest()["claimed"] = tier
	GameState.add_coins(GameConfig.FESTIVAL_PRIZE_COINS[tier])
	if tier >= 3:
		GameState.add_item(&"gift_ribbon", 1)
	Events.sfx_cue.emit(&"folk_prize", GameConfig.FOLK_FESTIVAL_POS)
	Events.show_message.emit(tr("Festival prize: %s! +%d coins%s") % [tr(FolkStory.TIER_NAMES[tier]),
		GameConfig.FESTIVAL_PRIZE_COINS[tier], tr(" and a Festival Ribbon") if tier >= 3 else ""])
	Events.festival_ended.emit(GameState.get_season(), tier)
	Events.folk_changed.emit()


## Dusk on a festival day: an unclaimed prize is handed out anyway.
func _judge_festival_at_dusk() -> void:
	if not GameState.is_festival_day() or is_festival_claimed():
		return
	var tier := get_festival_tier()
	if tier > 0:
		_pay_festival(tier)
	else:
		Events.festival_ended.emit(GameState.get_season(), 0)


# --- Perry, the trader from the blue side ---------------------------------------------------

func is_trader_here() -> bool:
	return is_live() and GameState.day_number >= GameConfig.FOLK_TRADER_FROM_DAY and TimeManager.is_day() \
		and not tutorial_active()


func _trader_day() -> Dictionary:
	var t := _dict("trader")
	if int(t.get("day", 0)) != GameState.day_number:
		t["day"] = GameState.day_number
		t["bought"] = {}
	return t


## A word with Perry: chapter 4 the first time it can open, else small talk.
func talk_trader() -> Dictionary:
	var t := _dict("trader")
	var n := int(t.get("talks", 0))
	t["met"] = 1
	t["talks"] = n + 1
	var chapter := pending_chapter_for(PERRY)
	var text := tr(FolkStory.PERRY_AFTER_REPLY) if "reply" in _read_list("sent") and n % 2 == 0 \
		else tr(FolkStory.PERRY_LINES[n % FolkStory.PERRY_LINES.size()])
	if chapter > 0:
		open_chapter(chapter)
		text = FolkStory.join(FolkStory.chapter(chapter).text)
	Events.sfx_cue.emit(&"folk_talk", Vector2.ZERO)
	return {"text": text, "chapter": chapter}


func _ware(id: StringName) -> Array:
	for w: Array in GameConfig.FOLK_TRADER_WARES:
		if w[0] == id:
			return w
	return []


func get_ware_left(id: StringName) -> int:
	var w := _ware(id)
	if w.is_empty():
		return 0
	var t := _read("trader")
	var bought: Variant = t.get("bought") if int(t.get("day", 0)) == GameState.day_number else null
	return int(w[3]) - (int(bought.get(String(id), 0)) if bought is Dictionary else 0)


## "" = the trade can be made now.
func get_ware_problem(id: StringName) -> String:
	var w := _ware(id)
	if w.is_empty():
		return "He doesn't have that."
	if get_ware_left(id) <= 0:
		return "That's all for today."
	if not _can_pay(w[1]):
		return "You can't pay for that."
	return ""


func buy_ware(id: StringName) -> bool:
	if get_ware_problem(id) != "":
		return false
	var w := _ware(id)
	_pay(w[1])
	_give(w[2])
	var bought: Dictionary = _trader_day()["bought"]
	bought[String(id)] = int(bought.get(String(id), 0)) + 1
	Events.sfx_cue.emit(&"town_buy", Vector2.ZERO)
	Events.folk_changed.emit()
	return true


func can_deliver_letter() -> bool:
	return GameState.get_item_count(&"gift_invitation") > 0 and int(_read("trader").get("letter", 0)) != 1


## Granny's letter goes east with Perry.
func deliver_letter() -> bool:
	if not can_deliver_letter() or not GameState.take_item(&"gift_invitation", 1):
		return false
	_dict("trader")["letter"] = 1
	Events.sfx_cue.emit(&"folk_letter", Vector2.ZERO)
	_check_reply()
	Events.folk_changed.emit()
	return true
