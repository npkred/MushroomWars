// Full-screen overlay (ScreenFx): darker corners (more at night), a red pulse
// when you get hurt, a red rim under the blood moon, and at dusk/dawn warm
// light rays + golden haze streaming from the sun (sun_uv may be off screen).
// Premultiplied alpha: rgb = light added + vignette colour * alpha.
shader_type canvas_item;
render_mode blend_premul_alpha;

uniform float strength = 0.25;
uniform float hurt = 0.0;
uniform float blood = 0.0;
uniform vec2 sun_uv = vec2(0.8, -0.1);
uniform float rays = 0.0;
uniform vec3 ray_color = vec3(1.0, 0.72, 0.42);
uniform float aspect = 1.7778;
uniform sampler2D noise_tex : repeat_enable, filter_linear;

void fragment() {
	vec2 p = UV - 0.5;
	p.x *= 1.6;
	float d = length(p);
	float vig = smoothstep(0.45, 1.05, d);
	vec3 tint = mix(vec3(0.02, 0.01, 0.05), vec3(0.45, 0.0, 0.02), max(hurt, blood * 0.6));
	float a = clamp(vig * (strength + hurt * 0.7 + blood * 0.25), 0.0, 0.9);

	vec3 light = vec3(0.0);
	if (rays > 0.001) {
		vec2 q = (UV - sun_uv) * vec2(aspect, 1.0);
		float dist = length(q);
		float ang = atan(q.y, q.x);
		float s = texture(noise_tex, vec2(ang * 0.45, TIME * 0.006)).b * 0.65
			+ texture(noise_tex, vec2(ang * 1.2 + 0.3, TIME * 0.011)).b * 0.35;
		float beam = smoothstep(0.42, 0.8, s);
		// Fade near the source so the beams never visibly converge on a point
		// (the sun may sit behind the hills).
		float fall = exp(-dist * 0.9) * smoothstep(0.04, 0.35, dist);
		light = ray_color * (beam * 0.5 + 0.22) * fall * rays * 0.5;
	}
	COLOR = vec4(tint * a + light * (1.0 - a), a);
}
