// Adds life to the flat sketch ground: patches of lighter/darker grass, fine
// grain, gravel on the road and soft cloud shadows drifting across. Only the
// green and grey areas change; black ink lines and everything else stay as drawn.
shader_type canvas_item;

uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform float darkness = 0.0;  // fewer cloud shadows at night
uniform float shadow_strength = 0.16;

varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float green = clamp((c.g - max(c.r, c.b)) * 4.0, 0.0, 1.0);
	float grey = (1.0 - clamp(abs(c.r - c.g) * 8.0 + abs(c.g - c.b) * 8.0, 0.0, 1.0)) * step(0.18, c.g) * step(c.g, 0.6);

	float big = texture(noise_tex, world_pos / 1400.0).r;
	float mid = texture(noise_tex, world_pos / 420.0).g;
	float fine = texture(noise_tex, world_pos / 60.0).b;

	vec3 grass_dark = c.rgb * vec3(0.74, 0.86, 0.78);
	vec3 grass_light = c.rgb * vec3(1.04, 1.04, 0.86) + vec3(0.05, 0.04, 0.0);
	vec3 grass = mix(grass_dark, grass_light, smoothstep(0.25, 0.75, big * 0.65 + mid * 0.35));
	grass *= 0.93 + 0.14 * fine;
	vec3 col = mix(c.rgb, grass, green);
	vec3 road = c.rgb * (0.86 + 0.28 * fine) * (0.95 + 0.1 * mid);
	col = mix(col, road, grey);

	// Cloud shadows.
	vec2 cp = world_pos / 1600.0 + vec2(TIME * 0.006, TIME * 0.002);
	float cloud = smoothstep(0.52, 0.68, texture(noise_tex, cp).r);
	col *= 1.0 - cloud * shadow_strength * (1.0 - darkness) * max(green, grey);

	COLOR = vec4(col, c.a);
}
