// The animated sky behind the overworld (drawn on a CanvasLayer under the world;
// the ground picture has its sky cut out). Everything is computed from the
// WORLD position of each pixel (cam_rect = the world rect the camera shows), so
// hills, clouds and stars scroll with parallax while the sun and moon stay put.
shader_type canvas_item;

uniform vec4 cam_rect = vec4(0.0, 0.0, 1920.0, 1080.0);  // world x, y, w, h on screen
uniform float darkness : hint_range(0.0, 1.0) = 0.0;     // 0 day .. 1 night
uniform float sunset : hint_range(0.0, 1.0) = 0.0;       // warm dusk/dawn glow
uniform float blood : hint_range(0.0, 1.0) = 0.0;        // blood moon
uniform float phase_progress : hint_range(0.0, 1.0) = 0.5; // sun/moon path
uniform float horizon_y = 380.0;                          // world y of the far horizon
uniform sampler2D noise_tex : repeat_enable, filter_linear;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Rolling hill height (world y of the hilltop) at world x.
float hill(float x, float seed, float height, float base) {
	float h = sin(x * 0.0042 + seed) * 0.55 + sin(x * 0.011 + seed * 2.3) * 0.3 + sin(x * 0.023 + seed * 4.1) * 0.15;
	return base - height * (0.6 + 0.4 * h);
}

void fragment() {
	vec2 world = cam_rect.xy + UV * cam_rect.zw;
	vec2 cam_center = cam_rect.xy + cam_rect.zw * 0.5;
	// 0 at the horizon, 1 high up.
	float up = clamp((horizon_y - world.y) / 520.0, 0.0, 1.0);

	vec3 day_top = vec3(0.16, 0.56, 0.82);
	vec3 day_hor = vec3(0.66, 0.94, 0.88);
	vec3 dusk_top = vec3(0.36, 0.28, 0.58);
	vec3 dusk_hor = vec3(1.0, 0.6, 0.36);
	vec3 night_top = vec3(0.02, 0.03, 0.1);
	vec3 night_hor = vec3(0.1, 0.12, 0.28);
	vec3 blood_top = vec3(0.1, 0.01, 0.03);
	vec3 blood_hor = vec3(0.5, 0.08, 0.08);
	float b = blood * darkness;
	vec3 top = mix(mix(day_top, night_top, darkness), dusk_top, sunset * 0.8);
	vec3 hor = mix(mix(day_hor, night_hor, darkness), dusk_hor, sunset);
	top = mix(top, blood_top, b);
	hor = mix(hor, blood_hor, b);
	vec3 col = mix(hor, top, pow(up, 0.75));

	// Stars (night only), twinkling, scrolling slowly with the camera.
	vec2 star_p = (world - cam_center * 0.85) * 0.5;
	vec2 cell = floor(star_p / 6.0);
	float r = hash(cell);
	if (r > 0.985) {
		vec2 c = (cell + vec2(hash(cell + 3.1), hash(cell + 7.7))) * 6.0;
		float d = length(star_p - c);
		float tw = 0.6 + 0.4 * sin(TIME * (2.0 + r * 6.0) + r * 40.0);
		col += vec3(1.0, 0.95, 0.85) * smoothstep(1.4, 0.0, d) * tw * darkness * up;
	}

	// Sun by day, moon by night: they cross the screen during the phase.
	vec2 body_pos = vec2(cam_center.x + (phase_progress - 0.5) * cam_rect.z * 0.9,
		horizon_y - 50.0 - sin(phase_progress * 3.14159) * 110.0);
	float d = length(world - body_pos);
	vec3 sun_col = mix(vec3(1.0, 0.95, 0.7), vec3(1.0, 0.6, 0.3), sunset);
	vec3 moon_col = mix(vec3(0.95, 0.95, 0.85), vec3(1.0, 0.25, 0.2), blood);
	vec3 body_col = mix(sun_col, moon_col, darkness);
	float radius = mix(30.0, 22.0, darkness);
	col += body_col * smoothstep(radius + 1.5, radius - 1.0, d);
	col += body_col * exp(-d / mix(90.0, 60.0, darkness)) * mix(0.55, 0.35 + b * 0.5, darkness);
	// Moon craters.
	if (darkness > 0.5 && d < radius) {
		float crater = texture(noise_tex, (world - body_pos) / 70.0).b;
		col -= vec3(0.12) * smoothstep(0.55, 0.7, crater) * darkness;
	}

	// Drifting clouds (parallax 0.3).
	vec2 cloud_p = vec2(world.x - cam_center.x * 0.3 + TIME * 9.0, world.y * 2.2) / 900.0;
	float n = texture(noise_tex, cloud_p).r * 0.65 + texture(noise_tex, cloud_p * 2.7).g * 0.35;
	float band = smoothstep(horizon_y - 60.0, horizon_y - 150.0, world.y) * smoothstep(horizon_y - 420.0, horizon_y - 260.0, world.y);
	float cloud = smoothstep(0.52, 0.66, n) * band;
	vec3 cloud_col = mix(mix(vec3(1.0), vec3(0.24, 0.26, 0.42), darkness), vec3(1.0, 0.72, 0.6), sunset * 0.7);
	cloud_col = mix(cloud_col, vec3(0.4, 0.1, 0.12), b);
	float shade = smoothstep(0.66, 0.52, texture(noise_tex, cloud_p + vec2(0.0, 0.01)).r);
	col = mix(col, cloud_col * (0.85 + 0.15 * shade), cloud * 0.9);

	// Two layers of rolling hills (far = hazy).
	float far_x = world.x - cam_center.x * 0.55;
	float near_x = world.x - cam_center.x * 0.3;
	float far_top = hill(far_x, 1.7, 110.0, horizon_y - 10.0);
	float near_top = hill(near_x, 4.2, 95.0, horizon_y + 25.0);
	vec3 far_col = mix(mix(vec3(0.42, 0.72, 0.66), vec3(0.08, 0.1, 0.22), darkness), hor, 0.35);
	vec3 near_col = mix(vec3(0.3, 0.62, 0.42), vec3(0.06, 0.09, 0.16), darkness);
	far_col = mix(far_col, vec3(0.25, 0.06, 0.08), b);
	near_col = mix(near_col, vec3(0.18, 0.04, 0.05), b);
	col = mix(col, far_col, smoothstep(far_top - 1.0, far_top + 1.0, world.y));
	float near_edge = smoothstep(near_top - 1.0, near_top + 1.0, world.y);
	col = mix(col, near_col, near_edge);
	// Ink line on the near hills, to match the hand-drawn style.
	col = mix(col, vec3(0.05), (1.0 - smoothstep(0.0, 2.5, abs(world.y - near_top))) * 0.65);

	COLOR = vec4(col, 1.0);
}
