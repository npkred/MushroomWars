extends RefCounted
## Power-ups (v0.6, stream B3): what drops, how it looks, what it says.
## Numbers (durations, multipliers, chances) live in GameConfig [B3 MAYHEM];
## what each one DOES is in MayhemDirector.apply_powerup().
##   id        StringName (Events.powerup_collected(id))
##   name      shown over the pickup when you grab it
##   callout   big comic text (Events.callout)
##   style     callout style (&"hit", &"crit", &"ko", &"epic", &"troll")
##   color     glow / aura colour
##   texture   2x art (shown at scale 0.5), from tools/render_mayhem.py
##   weight    how often it drops (relative)

const POWERUPS := {
	&"rage": {"name": "Rage Shroom", "callout": "RAAAGE!", "style": &"epic", "color": Color(1.0, 0.3, 0.15),
		"texture": "res://assets/sprites/mayhem/powerup_rage.png", "weight": 3.0},
	&"spore_bomb": {"name": "Spore Bomb", "callout": "KA-BOOM!", "style": &"crit", "color": Color(0.6, 1.0, 0.3),
		"texture": "res://assets/sprites/mayhem/powerup_spore_bomb.png", "weight": 2.0},
	&"speedy": {"name": "Speedy Spores", "callout": "ZOOM ZOOM!", "style": &"troll", "color": Color(0.3, 0.95, 1.0),
		"texture": "res://assets/sprites/mayhem/powerup_speedy.png", "weight": 3.0},
	&"heal": {"name": "Heal Cap", "callout": "NOM NOM!", "style": &"hit", "color": Color(1.0, 0.45, 0.65),
		"texture": "res://assets/sprites/mayhem/powerup_heal.png", "weight": 2.5},
}


static func ids() -> Array:
	return POWERUPS.keys()


static func get_def(id: StringName) -> Dictionary:
	return POWERUPS.get(id, {})


static func get_texture(id: StringName) -> Texture2D:
	var path: String = get_def(id).get("texture", "")
	if path != "" and ResourceLoader.exists(path):
		return load(path) as Texture2D
	return preload("res://assets/sprites/ui/icons/gift.png")
