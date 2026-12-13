// Full-screen overlay: darker corners (more at night), a red pulse when you
// get hurt, and a red rim under the blood moon.
shader_type canvas_item;

uniform float strength = 0.25;
uniform float hurt = 0.0;
uniform float blood = 0.0;

void fragment() {
	vec2 p = UV - 0.5;
	p.x *= 1.6;
	float d = length(p);
	float vig = smoothstep(0.45, 1.05, d);
	vec3 tint = mix(vec3(0.02, 0.01, 0.05), vec3(0.45, 0.0, 0.02), max(hurt, blood * 0.6));
	float a = vig * (strength + hurt * 0.7 + blood * 0.25);
	COLOR = vec4(tint, clamp(a, 0.0, 0.9));
}
