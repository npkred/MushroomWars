shader_type canvas_item;
// v0.9 RUN cosmetic (legacy "Golden Cap" / "Royal Purple Cap"): repaints the strongly
// saturated red of the player's cap in `paint`, keeping its shading. Pale (skin, spots),
// dark (outlines, mouth) and unsaturated pixels stay as they are. Main/Run sets it as the
// player's Sprite2D material; modulate / self_modulate (hit flash) still apply (the vertex
// COLOR, kept in a varying: fragment()'s COLOR already holds the texture colour).

uniform vec4 paint : source_color = vec4(1.0, 0.76, 0.18, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 1.0;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float sat = mx > 0.001 ? (mx - mn) / mx : 0.0;
	// Red: red channel on top, green and blue well below it.
	float red = step(c.g, c.r * 0.62) * step(c.b, c.r * 0.62);
	float amount = red * smoothstep(0.3, 0.5, sat) * smoothstep(0.22, 0.38, mx) * strength;
	// Keep the shading (max channel) and the pale highlights (min channel).
	vec3 recol = paint.rgb * (mx / 0.82) + vec3(mn * 0.6);
	c.rgb = mix(c.rgb, clamp(recol, 0.0, 1.0), amount);
	COLOR = c * tint;
}
