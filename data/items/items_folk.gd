extends RefCounted
## v0.11 [FOLK] items (see docs/swarm/BRIEF_v11.md "Items"). One dictionary per item:
## {"id": &"stone", "name": "Stone", "desc": "...", "icon": "res://...png", "kind": &"material", "price": 2}
const ITEMS: Array[Dictionary] = [
	{"id": &"gift_blue_jam", "name": "Blue Jam", "desc": "Jam from the other side of the feud. Annoyingly good.",
		"icon": "res://assets/sprites/folk/icons/gift_blue_jam.png", "kind": &"gift", "price": 12},
	{"id": &"gift_scarf", "name": "Granny's Scarf", "desc": "Nine feet of sorry. Warm, though. They pay well for these out east.",
		"icon": "res://assets/sprites/folk/icons/gift_scarf.png", "kind": &"gift", "price": 8},
	{"id": &"gift_ribbon", "name": "Festival Ribbon", "desc": "First prize. Everybody wants one. Nobody says so.",
		"icon": "res://assets/sprites/folk/icons/gift_ribbon.png", "kind": &"gift", "price": 40},
	{"id": &"gift_invitation", "name": "Granny's Letter", "desc": "Thirty years late. Take it to someone who goes east.",
		"icon": "res://assets/sprites/folk/icons/gift_invitation.png", "kind": &"gift", "price": 0},
]
