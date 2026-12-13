shader_type canvas_item;
// v0.7 (V1): damage look for pre-rendered village buildings (BuildSite).
// damage 0 = intact; 0.5 = cracked + sooty; 1 = badly burnt (wrecked buildings
// swap to their _ruin art instead). Works on any sprite: the cracks and soot are
// drawn from the tileable fx noise (R big blobs, G medium, B fine) in TEXTURE
// pixel space, so they stick to the building and scale with it.

uniform float damage : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear;
// Different buildings get different crack patterns.
uniform vec2 seed = vec2(0.0);

void fragment() {
	if (damage > 0.001 && COLOR.a > 0.0) {
		vec2 px = UV / TEXTURE_PIXEL_SIZE;
		float big = texture(noise_tex, px / 300.0 + seed).r;
		float med = texture(noise_tex, px / 150.0 + seed * 1.7).g;
		float fine = texture(noise_tex, px / 70.0 + seed * 2.3).b;
		// Soot blotches grow with the damage.
		float s = big * 0.7 + med * 0.3;
		float soot = smoothstep(0.64 - 0.2 * damage, 0.8 - 0.18 * damage, s) * (0.45 + 0.55 * damage);
		// Cracks: thin wiggly iso-lines of the medium noise, only inside a few zones.
		float wig = med + (fine - 0.5) * 0.12;
		float line = 1.0 - smoothstep(0.006, 0.022, abs(wig - 0.5));
		float zone = smoothstep(0.58 - 0.22 * damage, 0.66 - 0.22 * damage, big);
		float crack = line * zone;
		// Chipped specks (bare wood / flesh showing).
		float chip = smoothstep(0.83, 0.9, fine) * zone * damage;
		vec3 col = COLOR.rgb;
		col = mix(col, vec3(0.93, 0.82, 0.62), chip * 0.6);
		col = mix(col, vec3(0.1, 0.075, 0.065), soot * 0.78);
		col *= 1.0 - crack * 0.88;
		float g = dot(col, vec3(0.3, 0.59, 0.11));
		col = mix(col, vec3(g), damage * 0.22) * (1.0 - damage * 0.1);
		COLOR.rgb = col;
	}
}
