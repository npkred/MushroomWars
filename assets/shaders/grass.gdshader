// Grass blades, seed stalks and wildflowers (one mesh built by GrassField).
// UV.y is 0 at a blade's tip and 1 at its root, so only the upper part moves;
// UV.x is a random phase per blade. Gusts use the same noise and wind as the
// ground texture (terrain.gdshader), so blades lean where the meadow ripples.
shader_type canvas_item;

uniform float strength = 2.2;
uniform float gust_strength = 4.5;
uniform vec2 wind = vec2(26.0, 4.0);
uniform sampler2D noise_tex : repeat_enable, filter_linear;
// Same distance haze as the ground (GrassField copies it from the Terrain).
uniform vec3 haze_color = vec3(0.72, 0.84, 0.86);
uniform float far_start = 600.0;
uniform float far_end = 340.0;

varying float far;

void vertex() {
	vec2 world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	float tip = 1.0 - UV.y;
	float bend = tip * tip;
	float phase = UV.x * 6.2832;
	float gust = texture(noise_tex, (world - wind * TIME) / vec2(900.0, 520.0)).r;
	gust = smoothstep(0.5, 0.85, gust);
	float flutter = sin(TIME * 2.3 + world.x * 0.045 + world.y * 0.021 + phase) * 0.7
		+ sin(TIME * 3.7 + phase * 1.7) * 0.3;
	VERTEX.x += (flutter * strength * (0.6 + gust) + gust * gust_strength) * bend;
	VERTEX.y += gust * gust_strength * 0.25 * bend;  // pressed down a little
	far = clamp((far_start - world.y) / (far_start - far_end), 0.0, 1.0);
}

void fragment() {
	COLOR.rgb = mix(COLOR.rgb, haze_color, pow(far, 1.6) * 0.6);
}
