shader_type canvas_item;
// v0.12 [SEASON] Fog: you only see a soft circle around the player; beyond it the world
// sinks into a dark haze. `center` and `sight` are in UV space (sight = fraction of the
// screen's half height); `strength` fades the whole thing in and out.
uniform vec2 center = vec2(0.5, 0.5);
uniform float sight = 0.62;
uniform float strength = 0.0;
uniform float aspect = 1.7778;
uniform vec4 fog_color : source_color = vec4(0.17, 0.19, 0.23, 0.94);
uniform sampler2D noise_tex : repeat_enable, filter_linear;

void fragment() {
	vec2 p = (UV - center) * vec2(aspect, 1.0) * 2.0;
	float n = texture(noise_tex, UV * vec2(aspect, 1.0) * 0.9 + vec2(TIME * 0.012, TIME * 0.004)).r;
	float d = length(p) + (n - 0.5) * 0.22;
	float a = smoothstep(sight * 0.6, sight * 1.3, d);
	// A thin veil everywhere, thick beyond the sight line.
	a = mix(0.1 + 0.08 * n, 1.0, a);
	COLOR = vec4(fog_color.rgb, a * fog_color.a * strength);
}
