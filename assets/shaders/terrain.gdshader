// The overworld ground (stream A4, v0.6): one pass over the whole meadow.
// The node's TEXTURE is the splat mask (assets/sprites/terrain/terrain_mask.png,
// made by tools/render_terrain.py from the sketch):
//   R road, G position across the road (0 top edge .. 1 bottom edge, stored as
//   (v + 0.25) / 1.5), B packed soil, A ground (0 = sky above the horizon).
// Four tileable 2x textures are blended in WORLD space: grass, dirt (the road),
// cobbles (the road through the village) and packed soil. Their alpha is a
// height map: layers are height-blended (grass blades hang over the road edge,
// pebbles poke through thin grass), and lamp light at night picks out the
// bumps (light()).
// On top: anti-tiling, macro colour variation, wheel ruts with a grassy crown,
// AO along the road edges, wind gusts over the grass, drifting cloud shadows,
// and distance haze + foreshortening toward the horizon.
shader_type canvas_item;

uniform sampler2D grass_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D dirt_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D cobble_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D soil_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
// World px covered by one texture tile (tiles are 1024 texels at 2x).
uniform float tile_world = 512.0;
uniform float darkness : hint_range(0.0, 1.0) = 0.0;
// Colour the far meadow fades into (Atmosphere sets it from the sky).
uniform vec3 haze_color = vec3(0.72, 0.84, 0.86);
// Haze/foreshortening between these world y (far end = the horizon).
uniform float far_start = 600.0;
uniform float far_end = 340.0;
// The road is cobbled between these world x (the village), dirt elsewhere.
uniform vec2 cobble_x = vec2(-60.0, 1080.0);
uniform float cloud_shadow = 0.2;
uniform vec2 wind = vec2(26.0, 4.0);

varying vec2 world;
varying float ground_h;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float noise1(vec2 p) {
	return texture(noise_tex, p).r;
}

// Texture without visible repetition (after Inigo Quilez, "texture repetition
// 3"): a slow noise picks one of 8 random offsets; neighbouring offsets are
// blended with their height maps, so the seam looks like more blades/stones.
vec4 sample_notile(sampler2D tex, vec2 uv, float k) {
	float l = k * 8.0;
	float f = fract(l);
	float ia = floor(l);
	vec2 offa = sin(vec2(3.0, 7.0) * ia);
	vec2 offb = sin(vec2(3.0, 7.0) * (ia + 1.0));
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	vec4 a = textureGrad(tex, uv + offa, dx, dy);
	vec4 b = textureGrad(tex, uv + offb, dx, dy);
	float t = clamp((f - 0.5) * 4.0 + (b.a - a.a) * 2.5 + 0.5, 0.0, 1.0);
	return mix(a, b, t);
}

// Height blend: w = weight of b (0..1). Returns colour + blended height.
vec4 hblend(vec4 a, vec4 b, float w, float softness) {
	float ha = a.a + (1.0 - w) * 1.4;
	float hb = b.a + w * 1.4;
	float m = max(ha, hb) - softness;
	float ba = max(ha - m, 0.0);
	float bb = max(hb - m, 0.0);
	return (a * ba + b * bb) / (ba + bb);
}

void fragment() {
	vec4 mask = texture(TEXTURE, UV);
	if (mask.a < 0.02) {
		discard;
	}
	float road_w = mask.r;
	float across = mask.g * 1.5 - 0.25;
	float soil_w = mask.b;

	// Far = toward the horizon: textures shrink and squash, haze takes over.
	float far = clamp((far_start - world.y) / (far_start - far_end), 0.0, 1.0);
	float squash_y = far_start - (far_start - world.y) * (1.0 + 1.4 * far);
	vec2 p = vec2(world.x, min(world.y, squash_y));
	vec2 uv = p / tile_world;

	float k_big = texture(noise_tex, world / 2300.0).r;
	float k_mid = texture(noise_tex, world / 640.0 + vec2(0.37, 0.11)).a;
	float k_pick = texture(noise_tex, world / 1100.0 + vec2(0.71, 0.29)).g;

	// --- Grass --------------------------------------------------------------
	vec4 grass = sample_notile(grass_tex, uv, k_pick);
	if (far > 0.0) {
		vec4 grass_far = sample_notile(grass_tex, uv * 2.3 + vec2(0.5, 0.2), k_pick);
		grass = mix(grass, grass_far, smoothstep(0.0, 0.9, far) * 0.75);
	}
	// Macro variation: lush dark-green hollows, sunny yellow-green rises,
	// a few bluish damp patches.
	float lush = smoothstep(0.25, 0.75, k_big * 0.7 + k_mid * 0.3);
	vec3 tint_lush = vec3(0.80, 0.92, 0.80);
	vec3 tint_sun = vec3(1.10, 1.06, 0.84);
	grass.rgb *= mix(tint_lush, tint_sun, lush);
	float damp = smoothstep(0.62, 0.8, texture(noise_tex, world / 1500.0 + vec2(0.2, 0.6)).b);
	grass.rgb = mix(grass.rgb, grass.rgb * vec3(0.86, 0.95, 1.02), damp * 0.6);
	// Wind gusts: bands of grass bend and show their lighter side.
	float gust = texture(noise_tex, (world - wind * TIME) / vec2(900.0, 520.0)).r;
	gust = smoothstep(0.55, 0.85, gust) * (1.0 - darkness * 0.7);
	grass.rgb *= 1.0 + gust * 0.10 * smoothstep(0.25, 0.8, grass.a);

	// --- Road: dirt with wheel ruts and a grassy crown, cobbled in the village
	vec4 ground = grass;
	if (road_w > 0.003) {
		float k2 = texture(noise_tex, world / 900.0 + vec2(0.13, 0.77)).g;
		vec4 dirt = sample_notile(dirt_tex, uv * 0.9 + vec2(0.31, 0.47), k2);
		float wob = (texture(noise_tex, vec2(world.x / 700.0, 0.31)).g - 0.5) * 0.09;
		float a2 = across + wob;
		float rut = exp(-pow((a2 - 0.3) / 0.075, 2.0)) + exp(-pow((a2 - 0.7) / 0.075, 2.0));
		// Ruts: packed, smoother, darker and a little damp; streaks along them.
		vec4 dirt_smooth = textureGrad(dirt_tex, uv * 0.9 + vec2(0.31, 0.47), dFdx(uv) * 6.0, dFdy(uv) * 6.0);
		float streak = texture(noise_tex, vec2(world.x / 1400.0, a2 * 9.0)).b;
		vec3 rut_col = dirt_smooth.rgb * vec3(0.72, 0.68, 0.66) * (0.9 + 0.2 * streak);
		dirt.rgb = mix(dirt.rgb, rut_col, rut * 0.75);
		dirt.a = mix(dirt.a, dirt_smooth.a * 0.6, rut * 0.8);
		// Cobbles in the village stretch (worn away at the road's edges).
		// Ragged ends and edges, where stones went missing.
		float edge_n = texture(noise_tex, world / 260.0).a;
		float xr = world.x + (edge_n - 0.5) * 240.0;
		float cob = smoothstep(cobble_x.x - 50.0, cobble_x.x + 50.0, xr) * (1.0 - smoothstep(cobble_x.y - 50.0, cobble_x.y + 50.0, xr));
		cob *= smoothstep(0.04, 0.2, a2 + (edge_n - 0.5) * 0.25) * smoothstep(0.96, 0.8, a2 - (edge_n - 0.5) * 0.25);
		if (cob > 0.0) {
			vec4 cobble = sample_notile(cobble_tex, uv * 1.0 + vec2(0.11, 0.83), k2);
			cobble.rgb = mix(cobble.rgb, cobble.rgb * vec3(0.82, 0.79, 0.76), rut * 0.5);
			dirt = hblend(dirt, cobble, cob, 0.2);
		}
		// Grass crown between the ruts and grassy verges (patchy).
		float crown = smoothstep(0.38, 0.47, a2) * smoothstep(0.62, 0.53, a2);
		float verge = smoothstep(0.16, 0.04, a2) + smoothstep(0.84, 0.96, a2);
		float patchy = texture(noise_tex, world / vec2(420.0, 260.0) + vec2(0.4, 0.1)).r * 0.7
			+ texture(noise_tex, world / 90.0 + vec2(0.2, 0.9)).a * 0.3;
		crown = max(crown * smoothstep(0.38, 0.62, patchy), verge * smoothstep(0.5, 0.75, patchy) * 0.8);
		crown *= 1.0 - cob * 0.7;
		// The grass lip shades the road along both edges.
		float lip = mix(0.6, 1.0, smoothstep(-0.03, 0.14, a2)) * mix(0.8, 1.0, smoothstep(1.03, 0.9, a2));
		dirt.rgb *= lip;
		float w = clamp(road_w * (1.0 - crown * 0.62), 0.0, 1.0);
		ground = hblend(grass, dirt, w, 0.18);
	}

	// --- Packed soil around fields, doors and village lots --------------------
	if (soil_w > 0.003) {
		float k3 = texture(noise_tex, world / 800.0 + vec2(0.55, 0.05)).b;
		vec4 soil = sample_notile(soil_tex, uv * 1.1 + vec2(0.7, 0.3), k3);
		ground = hblend(ground, soil, clamp(soil_w * 1.15, 0.0, 1.0), 0.2);
	}

	vec3 col = ground.rgb;

	// Drifting cloud shadows (day only).
	vec2 cp = world / 2400.0 + TIME * vec2(0.0045, 0.0012);
	float cloud = smoothstep(0.5, 0.72, texture(noise_tex, cp).r);
	col *= 1.0 - cloud * cloud_shadow * (1.0 - darkness);

	// Distance: haze toward the horizon.
	col = mix(col, haze_color, pow(far, 1.6) * 0.6);

	ground_h = ground.a;

	// The crest of the meadow: blades stick out against the sky.
	float edge = smoothstep(0.42, 0.6, mask.a + (grass.a - 0.5) * 0.45);
	COLOR = vec4(col, edge);
}

// Lamp light (night): the tops of blades, pebbles and cobbles catch more of it
// than the gaps between them, so the light shows the relief of the ground.
void light() {
	LIGHT = vec4(COLOR.rgb * LIGHT_COLOR.rgb * LIGHT_ENERGY * (0.55 + 0.75 * ground_h), LIGHT_COLOR.a);
}
