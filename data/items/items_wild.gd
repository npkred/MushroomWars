extends RefCounted
## v0.11 [WILD] items (see docs/swarm/BRIEF_v11.md "Items"). One dictionary per item:
## {"id": &"stone", "name": "Stone", "desc": "...", "icon": "res://...png", "kind": &"material", "price": 2}
## Materials come from the meadow's rocks, the mine and the creatures; relics from the ruins
## (three over a run) and from the mine's guardian. Icons: tools/render_v11_wild.py.
const ITEMS: Array[Dictionary] = [
	{"id": &"stone", "name": "Stone", "desc": "A good plain rock. Mined in the meadow and the mine.",
		"icon": "res://assets/sprites/wild/hd/icon_stone.png", "kind": &"material", "price": 2},
	{"id": &"ore", "name": "Ore", "desc": "Shiny copper lumps from an ore vein. Smiths and tinkerers want it.",
		"icon": "res://assets/sprites/wild/hd/icon_ore.png", "kind": &"material", "price": 6},
	{"id": &"crystal", "name": "Crystal", "desc": "A rare purple crystal from deep in the mine. It hums a little.",
		"icon": "res://assets/sprites/wild/hd/icon_crystal.png", "kind": &"material", "price": 20},
	{"id": &"fiber", "name": "Fiber", "desc": "Tough reed fiber. Cut it in the meadow or shake it out of a puffmoth.",
		"icon": "res://assets/sprites/wild/hd/icon_fiber.png", "kind": &"material", "price": 2},
	{"id": &"bug_shell", "name": "Bug Shell", "desc": "A hard beetle shell. Light, strong, slightly smelly.",
		"icon": "res://assets/sprites/wild/hd/icon_bug_shell.png", "kind": &"material", "price": 8},
	{"id": &"relic_idol", "name": "Golden Idol", "desc": "A little golden mushroom from the ruins. Somebody prayed to this.",
		"icon": "res://assets/sprites/wild/hd/icon_relic_idol.png", "kind": &"gift", "price": 70},
	{"id": &"relic_tablet", "name": "Old Tablet", "desc": "A stone tablet from the ruins. The scratches might be a recipe. Or a grudge.",
		"icon": "res://assets/sprites/wild/hd/icon_relic_tablet.png", "kind": &"gift", "price": 90},
	{"id": &"relic_mask", "name": "Feud Mask", "desc": "A painted mask from the ruins. Red on one side, blue on the other.",
		"icon": "res://assets/sprites/wild/hd/icon_relic_mask.png", "kind": &"gift", "price": 120},
	{"id": &"relic_crown", "name": "Crystal Crown", "desc": "The crown of the mine's guardian. Worth a small fortune.",
		"icon": "res://assets/sprites/wild/hd/icon_relic_crown.png", "kind": &"gift", "price": 250},
]
