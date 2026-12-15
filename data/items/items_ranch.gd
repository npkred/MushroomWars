extends RefCounted
## v0.11 [RANCH] items (see docs/swarm/BRIEF_v11.md "Items"). One dictionary per item:
## {"id": &"stone", "name": "Stone", "desc": "...", "icon": "res://...png", "kind": &"material", "price": 2}
## Prices repeat GameConfig.RANCH_PRODUCT_PRICES (33_ranch checks they match).
const ITEMS: Array[Dictionary] = [
	{"id": &"honey", "name": "Honey", "desc": "Golden honey from your hive. More when your fields bloom.",
		"icon": "res://assets/sprites/ranch/hd/item_honey.png", "kind": &"product", "price": 12},
	{"id": &"ladybug_egg", "name": "Ladybug Egg", "desc": "A spotted egg. Ladybugs lay more when they are happy.",
		"icon": "res://assets/sprites/ranch/hd/item_ladybug_egg.png", "kind": &"product", "price": 14},
	{"id": &"snail_silk", "name": "Snail Silk", "desc": "A spool of shiny thread spun by a silk snail.",
		"icon": "res://assets/sprites/ranch/hd/item_snail_silk.png", "kind": &"product", "price": 16},
	{"id": &"beetle_milk", "name": "Beetle Milk", "desc": "A bottle of creamy milk from a dairy beetle.",
		"icon": "res://assets/sprites/ranch/hd/item_beetle_milk.png", "kind": &"product", "price": 22},
]
