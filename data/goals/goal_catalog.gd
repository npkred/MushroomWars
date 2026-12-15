class_name GoalCatalog
extends RefCounted
## Daily goal templates. Every morning Progress picks GameConfig.GOALS_PER_DAY
## of them: (GOALS_PER_DAY - 1) from DAY_GOALS and one from NIGHT_GOALS.
##
## Fields:
##   kind      what gameplay reports via Events.progress_made(kind, amount)
##   text      shown in the HUD; %d is replaced by the target
##   base, per_day, max   target = min(max, round(base + per_day * (day - 1)))
##   reward, reward_per_day   coins = reward + reward_per_day * (day - 1)
##   best      true = counts the best single value (combo), not a running sum
##   from_day  first day the goal can show up (default 1)
##   needs     optional condition: "minions" = the neighbor has helpers;
##             v0.7 F1: "drops" = supply drops planned today, "goblin" = a loot
##             goblin comes today, "range" = a Target Range is built, "gun" = you
##             own a gun, "waves" = the raid-wave director is active,
##             "village_up" = the Town Hall can still level up
##
## Progress kinds reported by the game:
##   plant, water (one per plant), harvest (flowers), sell (coins earned),
##   wood (from trees you fell), golden (golden flowers harvested),
##   neighbor_ko, minion_ko, raid_damage (damage to his house), crit,
##   combo (current combo), dodge (attacks avoided with a roll), steal (flowers)
## v0.7 F1 kinds: crate (supply crates opened), goblin (loot goblin caught),
##   range_score (a Target Range round, best), build (buildings built or
##   upgraded), village_up (Town Hall upgrades), gun_hit / gun_ko (your hits /
##   KOs with a gun, Progress works them out), wave (raid waves cleared),
##   all_waves (every wave of a night cleared)
## v0.10 kinds (the brief's table; docs/swarm/v10-day.md lists who reports what):
##   fish (catches at the pond), forage (forage spots picked), quest (town quests
##   finished), trap (enemies caught in your traps), defend_field (flower thieves
##   stopped), wreck_blue (buildings wrecked in his village).
##   Their "needs" ("quests", "traps", "blue_village") are not known to
##   Progress._is_available() yet: an unknown need counts as met.
## v0.12 kinds (docs/swarm/BRIEF_v11.md; docs/swarm/v11-skill.md): mine (rocks), creature
##   (meadow creatures beaten), craft, cook, eat, ranch (products collected), pet, gift,
##   loot (gear picked up), skill_up (a skill level gained; SkillsDirector reports it).
##   needs: "wild", "craft", "ranch", "folk", "gear", "skills" (Progress._is_available()).

const DAY_GOALS := [
	{"kind": "plant", "text": "Plant %d seeds", "base": 8, "per_day": 2, "max": 32, "reward": 6, "reward_per_day": 2},
	{"kind": "water", "text": "Water %d plants", "base": 10, "per_day": 3, "max": 40, "reward": 6, "reward_per_day": 2},
	{"kind": "harvest", "text": "Harvest %d flowers", "base": 12, "per_day": 4, "max": 60, "reward": 8, "reward_per_day": 3},
	{"kind": "sell", "text": "Earn %d coins selling flowers", "base": 30, "per_day": 12, "max": 220, "reward": 8, "reward_per_day": 3},
	{"kind": "wood", "text": "Chop %d wood", "base": 8, "per_day": 2, "max": 24, "reward": 8, "reward_per_day": 2, "from_day": 2},
	{"kind": "golden", "text": "Harvest a golden flower", "base": 1, "per_day": 0, "max": 1, "reward": 12, "reward_per_day": 2, "from_day": 2},
	# v0.7 F1 fun
	{"kind": "crate", "text": "Open a supply crate", "base": 1, "per_day": 0, "max": 1, "reward": 10, "reward_per_day": 2, "needs": "drops"},
	{"kind": "goblin", "text": "Catch the loot goblin", "base": 1, "per_day": 0, "max": 1, "reward": 20, "reward_per_day": 3, "needs": "goblin"},
	{"kind": "range_score", "text": "Score %d at the Target Range", "base": 120, "per_day": 15, "max": 420, "reward": 12, "reward_per_day": 3, "best": true, "needs": "range"},
	{"kind": "build", "text": "Build or upgrade %d buildings", "base": 1, "per_day": 0.25, "max": 3, "reward": 12, "reward_per_day": 3, "from_day": 2},
	{"kind": "village_up", "text": "Upgrade your Town Hall", "base": 1, "per_day": 0, "max": 1, "reward": 25, "reward_per_day": 4, "from_day": 2, "needs": "village_up"},
	# v0.10 more to do by day
	{"kind": "fish", "text": "Catch %d fish at the pond", "base": 2, "per_day": 0.25, "max": 5, "reward": 10, "reward_per_day": 2, "from_day": 2},
	{"kind": "forage", "text": "Forage %d wild plants", "base": 3, "per_day": 0.25, "max": 6, "reward": 8, "reward_per_day": 2, "from_day": 2},
	{"kind": "quest", "text": "Finish a quest for the town", "base": 1, "per_day": 0, "max": 1, "reward": 14, "reward_per_day": 3, "from_day": 3, "needs": "quests"},
	# v0.12 a deeper game
	{"kind": "skill_up", "text": "Gain a skill level", "base": 1, "per_day": 0, "max": 1, "reward": 10, "reward_per_day": 2, "from_day": 2, "needs": "skills"},
	{"kind": "mine", "text": "Mine %d rocks", "base": 4, "per_day": 0.5, "max": 10, "reward": 10, "reward_per_day": 2, "from_day": 2, "needs": "wild"},
	{"kind": "creature", "text": "Beat %d meadow creatures", "base": 2, "per_day": 0.34, "max": 6, "reward": 12, "reward_per_day": 2, "from_day": 2, "needs": "wild"},
	{"kind": "craft", "text": "Craft %d things", "base": 1, "per_day": 0.2, "max": 3, "reward": 10, "reward_per_day": 2, "from_day": 2, "needs": "craft"},
	{"kind": "cook", "text": "Cook %d meals", "base": 1, "per_day": 0.2, "max": 3, "reward": 10, "reward_per_day": 2, "from_day": 3, "needs": "craft"},
	{"kind": "eat", "text": "Eat a meal", "base": 1, "per_day": 0, "max": 1, "reward": 8, "reward_per_day": 2, "from_day": 3, "needs": "craft"},
	{"kind": "ranch", "text": "Collect %d animal products", "base": 2, "per_day": 0.34, "max": 6, "reward": 10, "reward_per_day": 2, "from_day": 2, "needs": "ranch"},
	{"kind": "pet", "text": "Pet %d animals", "base": 2, "per_day": 0.2, "max": 4, "reward": 8, "reward_per_day": 2, "from_day": 2, "needs": "ranch"},
	{"kind": "gift", "text": "Give %d gifts", "base": 1, "per_day": 0.2, "max": 3, "reward": 10, "reward_per_day": 2, "from_day": 2, "needs": "folk"},
]

const NIGHT_GOALS := [
	{"kind": "neighbor_ko", "text": "Knock out the neighbor", "base": 1, "per_day": 0, "max": 1, "reward": 12, "reward_per_day": 3},
	{"kind": "raid_damage", "text": "Deal %d damage to his house", "base": 60, "per_day": 20, "max": 400, "reward": 10, "reward_per_day": 3},
	{"kind": "crit", "text": "Land %d critical hits", "base": 3, "per_day": 0.5, "max": 10, "reward": 8, "reward_per_day": 2},
	{"kind": "combo", "text": "Reach a %d-hit combo", "base": 5, "per_day": 1, "max": 15, "reward": 10, "reward_per_day": 2, "best": true},
	{"kind": "dodge", "text": "Dodge %d attacks with a roll", "base": 2, "per_day": 0.34, "max": 6, "reward": 10, "reward_per_day": 2},
	{"kind": "minion_ko", "text": "Knock out %d minions", "base": 2, "per_day": 0.34, "max": 6, "reward": 10, "reward_per_day": 2, "needs": "minions"},
	# v0.7 F1 guns + waves
	{"kind": "gun_hit", "text": "Land %d hits with guns", "base": 10, "per_day": 3, "max": 50, "reward": 10, "reward_per_day": 2, "needs": "gun"},
	{"kind": "gun_ko", "text": "Knock out %d enemies with guns", "base": 2, "per_day": 0.5, "max": 10, "reward": 12, "reward_per_day": 3, "needs": "gun"},
	{"kind": "wave", "text": "Clear %d raid waves", "base": 1, "per_day": 0.34, "max": 5, "reward": 12, "reward_per_day": 3, "needs": "waves"},
	{"kind": "all_waves", "text": "Clear every raid wave tonight", "base": 1, "per_day": 0, "max": 1, "reward": 20, "reward_per_day": 4, "from_day": 2, "needs": "waves"},
	# v0.10 more to defend
	{"kind": "defend_field", "text": "Stop %d flower thieves", "base": 1, "per_day": 0.34, "max": 5, "reward": 12, "reward_per_day": 3, "from_day": 2, "needs": "minions"},
	{"kind": "trap", "text": "Catch %d enemies in your traps", "base": 2, "per_day": 0.34, "max": 8, "reward": 10, "reward_per_day": 2, "from_day": 3, "needs": "traps"},
	{"kind": "wreck_blue", "text": "Wreck %d of his buildings", "base": 1, "per_day": 0.2, "max": 3, "reward": 14, "reward_per_day": 3, "from_day": 3, "needs": "blue_village"},
	# v0.12
	{"kind": "loot", "text": "Pick up a piece of gear", "base": 1, "per_day": 0, "max": 1, "reward": 14, "reward_per_day": 3, "from_day": 4, "needs": "gear"},
]


## The goal's text in the current language (v0.9). Goals saved before v0.9 have no
## "template": their English text is shown as it is.
static func display_text(goal: Dictionary) -> String:
	var tmpl := String(goal.get("template", ""))
	if tmpl == "":
		return String(TranslationServer.translate(String(goal.get("text", ""))))
	var t := String(TranslationServer.translate(tmpl))
	return t % int(goal.get("target", 0)) if t.contains("%d") else t


## A goal instance (what Progress stores and saves) for `day`.
## night = it comes from NIGHT_GOALS (the HUD shows a moon next to it).
static func make_goal(template: Dictionary, day: int, night: bool = false) -> Dictionary:
	var target := mini(int(template.get("max", 999)), maxi(1, roundi(float(template.base) + float(template.per_day) * (day - 1))))
	var text: String = template.text
	if text.contains("%d"):
		text = text % target
	return {
		"kind": String(template.kind),
		"text": text,
		"template": String(template.text),   # v0.9: translated when shown (display_text)
		"target": target,
		"count": 0,
		"reward": int(template.reward) + int(template.reward_per_day) * (day - 1),
		"best": bool(template.get("best", false)),
		"night": night,
		"done": false,
	}
