extends RefCounted
## v0.11 [CRAFT] items (see docs/swarm/BRIEF_v11.md "Items"). One dictionary per item:
## {"id": &"stone", "name": "Stone", "desc": "...", "icon": "res://...png", "kind": &"material", "price": 2}
## Icons: tools/render_v11_craft.py (assets/sprites/craft/icons/<id>.png, 96 x 96).
## What a usable one does: scenes/craft/craft_director.gd (use_item); meal numbers: GameConfig.CRAFT_MEALS.
const ITEMS: Array[Dictionary] = [
	{"id": &"fish", "name": "Fish", "desc": "Fresh from the pond. The cooking pot wants it.",
		"icon": "res://assets/sprites/craft/icons/fish.png", "kind": &"material", "price": 3},
	{"id": &"berry", "name": "Berries", "desc": "Sweet forest berries for pies and salads.",
		"icon": "res://assets/sprites/craft/icons/berry.png", "kind": &"material", "price": 2},
	{"id": &"herb", "name": "Herbs", "desc": "Wild herbs: tea, stew and bandages start here.",
		"icon": "res://assets/sprites/craft/icons/herb.png", "kind": &"material", "price": 2},
	{"id": &"meal_skewer", "name": "Fish Skewer", "desc": "A quick bite. Faster reloads and a harder shove for a minute.",
		"icon": "res://assets/sprites/craft/icons/meal_skewer.png", "kind": &"food", "price": 5},
	{"id": &"meal_salad", "name": "Forest Salad", "desc": "Light on the stem. You run and roll faster.",
		"icon": "res://assets/sprites/craft/icons/meal_salad.png", "kind": &"food", "price": 6},
	{"id": &"meal_stew", "name": "Pond Stew", "desc": "Thick and warm. More health and a good heal.",
		"icon": "res://assets/sprites/craft/icons/meal_stew.png", "kind": &"food", "price": 10},
	{"id": &"meal_pie", "name": "Petal Pie", "desc": "A farmer's lunch. Your flowers grow faster and turn golden more often.",
		"icon": "res://assets/sprites/craft/icons/meal_pie.png", "kind": &"food", "price": 12},
	{"id": &"meal_tea", "name": "Honey Tea", "desc": "Calm hands. You swing faster and roll much more often.",
		"icon": "res://assets/sprites/craft/icons/meal_tea.png", "kind": &"food", "price": 14},
	{"id": &"meal_cake", "name": "Honey Cake", "desc": "Sugar rush. More critical hits and more damage.",
		"icon": "res://assets/sprites/craft/icons/meal_cake.png", "kind": &"food", "price": 20},
	{"id": &"meal_feast", "name": "Harvest Feast", "desc": "The whole table. Damage, health and speed for a long time.",
		"icon": "res://assets/sprites/craft/icons/meal_feast.png", "kind": &"food", "price": 40},
	{"id": &"fertilizer", "name": "Fertilizer", "desc": "Use it by day: every field grows much faster until the next dawn.",
		"icon": "res://assets/sprites/craft/icons/fertilizer.png", "kind": &"tool", "price": 6},
	{"id": &"bandage", "name": "Bandage", "desc": "Use it to patch yourself up at once.",
		"icon": "res://assets/sprites/craft/icons/bandage.png", "kind": &"tool", "price": 5},
	{"id": &"bomb", "name": "Bomb", "desc": "Use it to throw it where you aim. Your side is safe from the blast.",
		"icon": "res://assets/sprites/craft/icons/bomb.png", "kind": &"tool", "price": 10},
	{"id": &"scarecrow_kit", "name": "Scarecrow Kit", "desc": "Use it next to one of your fields: thieves and tramplers leave that field alone tonight.",
		"icon": "res://assets/sprites/craft/icons/scarecrow_kit.png", "kind": &"tool", "price": 10},
	{"id": &"seed_pouch", "name": "Seed Pouch", "desc": "Use it next to one of your fields: every empty spot gets the seed you have selected, for free.",
		"icon": "res://assets/sprites/craft/icons/seed_pouch.png", "kind": &"tool", "price": 8},
	{"id": &"build_kit", "name": "Build Kit", "desc": "Keep it in the bag: the next wall, trap or mine you place gives its coins and wood back.",
		"icon": "res://assets/sprites/craft/icons/build_kit.png", "kind": &"tool", "price": 10},
]
