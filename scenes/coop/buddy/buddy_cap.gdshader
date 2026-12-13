shader_type canvas_item;
// v0.9 [VS]: the co-op buddy's fallback look until the ID stream's "buddy" sheet exists:
// the player's sheet with the red cap turned yellow-orange. Only strongly red pixels
// (the cap, r far above g and b) get the hue shift; the cream stem, the face and the
// cap's cream spots stay as they are. Modulate / self_modulate (hit flashes) still apply.

uniform float hue_shift = 0.105;
// r / max(g, b) from which a pixel counts as cap red (fades in over the next 0.9).
uniform float red_ratio = 1.7;

vec3 rgb2hsv(vec3 c) {
	vec4 k = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, k.wz), vec4(c.gb, k.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec4 k = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + k.xyz) * 6.0 - k.www);
	return c.z * mix(k.xxx, clamp(p - k.xxx, 0.0, 1.0), c.y);
}

// The vertex colour (modulate x self_modulate) on its own: in fragment() COLOR already
// has the texture multiplied in.
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec3 c = tex.rgb;
	float ratio = c.r / max(max(c.g, c.b), 0.02);
	float cap = smoothstep(red_ratio, red_ratio + 0.9, ratio);
	vec3 hsv = rgb2hsv(c);
	hsv.x = fract(hsv.x + hue_shift * cap);
	// Yellow reads darker than red at the same value: lift it a little.
	hsv.z = mix(hsv.z, min(1.0, hsv.z * 1.18 + 0.04), cap);
	hsv.y = mix(hsv.y, hsv.y * 0.92, cap);
	COLOR = vec4(hsv2rgb(hsv), tex.a) * tint;
}
