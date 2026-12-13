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
##   needs     optional condition: "minions" = the neighbor has helpers
##
## Progress kinds reported by the game:
##   plant, water (one per plant), harvest (flowers), sell (coins earned),
##   wood (from trees you fell), golden (golden flowers harvested),
##   neighbor_ko, minion_ko, raid_damage (damage to his house), crit,
##   combo (current combo), dodge (attacks avoided with a roll), steal (flowers)

const DAY_GOALS := [
	{"kind": "plant", "text": "Plant %d seeds", "base": 8, "per_day": 2, "max": 32, "reward": 6, "reward_per_day": 2},
	{"kind": "water", "text": "Water %d plants", "base": 10, "per_day": 3, "max": 40, "reward": 6, "reward_per_day": 2},
	{"kind": "harvest", "text": "Harvest %d flowers", "base": 12, "per_day": 4, "max": 60, "reward": 8, "reward_per_day": 3},
	{"kind": "sell", "text": "Earn %d coins selling flowers", "base": 30, "per_day": 12, "max": 220, "reward": 8, "reward_per_day": 3},
	{"kind": "wood", "text": "Chop %d wood", "base": 8, "per_day": 2, "max": 24, "reward": 8, "reward_per_day": 2, "from_day": 2},
	{"kind": "golden", "text": "Harvest a golden flower", "base": 1, "per_day": 0, "max": 1, "reward": 12, "reward_per_day": 2, "from_day": 2},
]

const NIGHT_GOALS := [
	{"kind": "neighbor_ko", "text": "Knock out the neighbor", "base": 1, "per_day": 0, "max": 1, "reward": 12, "reward_per_day": 3},
	{"kind": "raid_damage", "text": "Deal %d damage to his house", "base": 60, "per_day": 20, "max": 400, "reward": 10, "reward_per_day": 3},
	{"kind": "crit", "text": "Land %d critical hits", "base": 3, "per_day": 0.5, "max": 10, "reward": 8, "reward_per_day": 2},
	{"kind": "combo", "text": "Reach a %d-hit combo", "base": 5, "per_day": 1, "max": 15, "reward": 10, "reward_per_day": 2, "best": true},
	{"kind": "dodge", "text": "Dodge %d attacks with a roll", "base": 2, "per_day": 0.34, "max": 6, "reward": 10, "reward_per_day": 2},
	{"kind": "minion_ko", "text": "Knock out %d minions", "base": 2, "per_day": 0.34, "max": 6, "reward": 10, "reward_per_day": 2, "needs": "minions"},
]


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
		"target": target,
		"count": 0,
		"reward": int(template.reward) + int(template.reward_per_day) * (day - 1),
		"best": bool(template.get("best", false)),
		"night": night,
		"done": false,
	}
