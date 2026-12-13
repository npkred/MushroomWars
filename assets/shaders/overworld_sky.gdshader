// The sky behind the overworld (stream A4, v0.6), on a CanvasLayer under the
// world; the meadow (Terrain) covers it below its crest. Every pixel is worked
// out from its WORLD position (cam_rect = the world rect on screen), so the
// layers scroll with parallax while the sun and moon stay put on screen.
// Gradient colours come from Atmosphere (one palette for sky + ground haze).
//
// Back to front: gradient + sun/moon glow, stars + milky way, moon (craters,
// halo) / sun (disc, bloom), high cirrus, two rows of cumulus (puffs melted
// together with a smooth-min distance field; lit by stepping toward the light:
// bright tops, grey flat bellies, silver linings), god rays through the cloud
// gaps at dusk/dawn, two ranges of blue mountains (ridged value noise, sunlit
// faces, snow caps), forested hills, a near tree line, horizon haze.
// Cost: clouds are only evaluated near each cloud's box and above the hills.
shader_type canvas_item;

uniform vec4 cam_rect = vec4(0.0, 0.0, 1920.0, 1080.0);  // world x, y, w, h on screen
uniform float darkness : hint_range(0.0, 1.0) = 0.0;     // 0 day .. 1 night
uniform float sunset : hint_range(0.0, 1.0) = 0.0;       // golden hour (dusk/dawn)
uniform float blood : hint_range(0.0, 1.0) = 0.0;        // blood moon
uniform float horizon_y = 380.0;                          // world y of the far horizon
uniform vec3 sky_top = vec3(0.17, 0.4, 0.78);
uniform vec3 sky_mid = vec3(0.38, 0.62, 0.9);
uniform vec3 sky_hor = vec3(0.76, 0.87, 0.92);
uniform vec2 sun_pos = vec2(960.0, 220.0);   // world
uniform vec3 sun_color = vec3(1.0, 0.95, 0.82);
uniform vec2 moon_pos = vec2(960.0, 200.0);  // world
uniform float cloud_cover = 0.5;
uniform sampler2D cloud_tex : repeat_enable, filter_linear_mipmap;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Smooth minimum of two distances that also blends their gradients (.yz).
vec3 smin3(vec3 a, vec3 b, float k) {
	float h = clamp(0.5 + 0.5 * (b.x - a.x) / k, 0.0, 1.0);
	return vec3(mix(b.x, a.x, h) - k * h * (1.0 - h), mix(b.yz, a.yz, h));
}

// One layer of cumulus: a row of clouds, each a cluster of round puffs melted
// together (smooth min) with a flat, slightly soft base. Returns the signed
// distance to the cloud (x, < 0 inside, cauliflower edges from noise), its
// gradient (yz) and the height above the base, 0..1 (w).
vec4 cumulus(vec2 w, float cam_x, float parallax, float spacing, float base_y, float size, float seed) {
	float x = w.x - cam_x * parallax + TIME * 4.0 * parallax;
	float c0 = floor(x / spacing);
	vec3 best = vec3(1e4, 0.0, -1.0);
	float rel = 0.0;
	for (int i = -1; i <= 1; i++) {
		float c = c0 + float(i);
		float h0 = hash(vec2(c, seed));
		if (h0 > 0.45 + cloud_cover * 0.5) {
			continue;
		}
		float cw = size * (0.55 + 0.9 * hash(vec2(c, seed + 1.7)));  // cloud width
		float cx = (c + 0.5 + (hash(vec2(c, seed + 2.9)) - 0.5) * 0.5) * spacing;
		float by = base_y + (hash(vec2(c, seed + 4.1)) - 0.5) * size * 0.35;
		// Far from this cloud's box: nothing to melt together.
		if (abs(x - cx) > cw * 0.72 + 30.0 || w.y > by + 30.0 || w.y < by - cw * 0.85 - 30.0) {
			continue;
		}
		vec3 cl = vec3(1e4, 0.0, -1.0);
		for (int k = 0; k < 6; k++) {
			float fk = float(k) / 5.0;
			float hk = hash(vec2(c * 7.0 + float(k), seed + 9.3));
			float bell = 1.0 - pow(abs(fk * 2.0 - 1.0), 1.6);
			float r = cw * (0.16 + 0.2 * bell + 0.07 * hk);
			vec2 pc = vec2(cx + (fk - 0.5) * cw * 0.95 + (hk - 0.5) * cw * 0.12,
				by - r * (0.55 + 0.55 * bell) - hk * cw * 0.05);
			vec2 q = vec2(x, w.y) - pc;
			float l = max(length(q), 0.001);
			cl = smin3(cl, vec3(l - r, q / l), cw * 0.08);
		}
		// Flat base.
		float d_base = w.y - by;
		if (d_base > cl.x) {
			cl = vec3(d_base, 0.0, 1.0);
		}
		if (cl.x < best.x) {
			best = cl;
			rel = clamp((by - w.y) / (cw * 0.7), 0.0, 1.0);
		}
	}
	// Cauliflower edges.
	float n = texture(cloud_tex, vec2(x, w.y) / 150.0 + seed).a - 0.5;
	n += (texture(cloud_tex, vec2(x, w.y) / 55.0 + seed * 1.7).g - 0.5) * 0.5;
	best.x += n * 16.0;
	return vec4(best, rel);
}

// Cumulus coverage (0..1) at a world position, for god-ray shafts.
float cloud_density(vec2 w, float cam_x) {
	float a = cumulus(w, cam_x, 0.8, 470.0, horizon_y - 190.0, 185.0, 3.1).x;
	return smoothstep(4.0, -8.0, a);
}

// Smooth 1D value noise (quintic, so slopes have no seams).
float vnoise(float x) {
	float i = floor(x);
	float f = x - i;
	float u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(hash(vec2(i, 0.37)), hash(vec2(i + 1.0, 0.37)), u);
}

// Distant land: world x -> height 0..~1 of a mountain range. Broad massifs
// with ridged peaks that grow on the high ground; `detail` adds rocky
// jaggies to the silhouette (left out for face shading).
float mountains(float x, float seed, float detail) {
	float a = vnoise(x / 1300.0 + seed * 57.0);
	float b = 1.0 - abs(vnoise(x / 340.0 + seed * 91.0) * 2.0 - 1.0);
	float c = 1.0 - abs(vnoise(x / 115.0 + seed * 13.0) * 2.0 - 1.0);
	float base = smoothstep(0.1, 0.9, a);
	float r = 0.38 * base + 0.5 * b * b * (0.35 + 0.65 * base) + 0.16 * c * c * (0.3 + base) - 0.06;
	r += detail * ((vnoise(x / 34.0 + seed * 7.0) - 0.5) * 0.05 + (vnoise(x / 10.0 + seed * 3.0) - 0.5) * 0.02);
	return r;
}

float hills(float x) {
	return horizon_y - 30.0 - 22.0 * (sin(x * 0.0031 + 0.7) * 0.5 + 0.5) - 14.0 * (sin(x * 0.0083 + 2.1) * 0.5 + 0.5);
}

float rolling(float x, float seed) {
	return texture(cloud_tex, vec2(x / 1700.0, seed)).r * 0.7 + texture(cloud_tex, vec2(x / 900.0, seed + 0.31)).r * 0.3;
}

// Scalloped canopy along a line: round crowns of radius ~r every `spacing`.
// Returns the canopy's top edge (world y) at x.
float canopy(float x, float base_y, float spacing, float r, float seed) {
	float c0 = floor(x / spacing);
	float top = base_y;
	for (int i = -1; i <= 1; i++) {
		float c = c0 + float(i);
		float cx = (c + 0.5 + (hash(vec2(c, seed)) - 0.5) * 0.8) * spacing;
		float cr = r * (0.7 + 0.6 * hash(vec2(c, seed + 3.3)));
		float dx = x - cx;
		if (abs(dx) < cr) {
			top = min(top, base_y - sqrt(cr * cr - dx * dx) * 0.9);
		}
	}
	return top;
}

void fragment() {
	vec2 world = cam_rect.xy + SCREEN_UV * cam_rect.zw;
	float cam_x = cam_rect.x + cam_rect.z * 0.5;
	float up = clamp((horizon_y - world.y) / 600.0, 0.0, 1.0);
	float b = blood * darkness;
	float day = 1.0 - darkness;

	// --- Gradient + glow around the sun (and its warm band along the horizon)
	vec3 col = mix(sky_hor, sky_mid, smoothstep(0.0, 0.3, up));
	col = mix(col, sky_top, smoothstep(0.25, 1.0, up));
	float ds = length(world - sun_pos);
	float sun_vis = clamp(1.2 - darkness * 1.25, 0.0, 1.0);
	col += sun_color * (0.32 * exp(-ds / 110.0) + 0.18 * exp(-ds / 380.0)) * sun_vis;
	float band = exp(-length((world - sun_pos) * vec2(0.28, 1.0)) / 160.0);
	col += vec3(1.0, 0.55, 0.22) * band * sunset * 0.55 * (1.0 - b);

	// --- Stars and the milky way (night) ------------------------------------
	float night = smoothstep(0.35, 1.0, darkness);
	if (night > 0.0) {
		vec2 sp = world - vec2(cam_x * 0.94, 0.0);
		vec2 r = vec2(sp.x * 0.86 + sp.y * 0.5, -sp.x * 0.5 + sp.y * 0.86);
		float way = exp(-pow((r.y + 80.0) / 140.0, 2.0)) * texture(cloud_tex, r / vec2(900.0, 300.0)).r;
		col += vec3(0.22, 0.24, 0.36) * way * 0.35 * night * up * (1.0 - b * 0.6);
		float stars = 0.0;
		vec3 star_col = vec3(0.0);
		for (int i = 0; i < 2; i++) {
			float size = i == 0 ? 7.0 : 3.5;
			vec2 cell = floor(sp / size);
			float h = hash(cell + float(i) * 17.0);
			float thresh = i == 0 ? 0.93 : 0.82 - way * 0.25;
			if (h > thresh) {
				vec2 c = (cell + vec2(hash(cell + 3.1), hash(cell + 7.7))) * size;
				float d = length(sp - c);
				float tw = 0.65 + 0.35 * sin(TIME * (1.5 + h * 5.0) + h * 40.0);
				float bright = (i == 0 ? 1.0 : 0.45) * (h - thresh) / (1.0 - thresh);
				float s = smoothstep(i == 0 ? 1.3 : 0.9, 0.0, d) * tw * (0.35 + 0.65 * bright);
				star_col += mix(vec3(0.75, 0.82, 1.0), vec3(1.0, 0.85, 0.65), hash(cell + 9.0)) * s;
			}
		}
		col += star_col * night * smoothstep(0.0, 0.15, up);
	}

	// --- Moon (night) -------------------------------------------------------
	float dm = length(world - moon_pos);
	float moon_r = 19.0;
	if (darkness > 0.05) {
		vec3 moon_col = mix(vec3(0.96, 0.95, 0.88), vec3(1.0, 0.3, 0.18), b);
		vec3 halo_col = mix(vec3(0.5, 0.58, 0.8), vec3(0.9, 0.12, 0.08), b);
		float halo = 0.45 * exp(-dm / 34.0) + 0.16 * exp(-dm / 120.0) + 0.05 * exp(-pow((dm - moon_r * 3.6) / 7.0, 2.0));
		col += halo_col * halo * darkness * (1.0 + b * 0.8);
		if (dm < moon_r + 1.5) {
			vec2 q = (world - moon_pos) / moon_r;
			float limb = sqrt(max(1.0 - dot(q, q), 0.0));
			float maria = smoothstep(0.5, 0.72, texture(cloud_tex, q * 0.22 + vec2(0.42, 0.18)).r);
			float crater = smoothstep(0.75, 0.9, texture(cloud_tex, q * 0.5 + vec2(0.1, 0.5)).a);
			vec3 m = moon_col * (0.72 + 0.28 * limb) * (1.0 - 0.22 * maria) * (1.0 - 0.12 * crater);
			m *= 1.0 + 0.1 * (-q.x - q.y);  // lit a touch more on the upper left
			col = mix(col, m * 1.15, smoothstep(moon_r + 1.2, moon_r - 0.8, dm) * darkness);
		}
	}

	// --- Sun disc -------------------------------------------------------------
	float sun_r = mix(24.0, 34.0, sunset);
	vec3 disc = mix(vec3(1.0, 0.98, 0.9), vec3(1.0, 0.62, 0.3), sunset) * 1.4;
	col = mix(col, disc, smoothstep(sun_r + 1.5, sun_r - 1.5, ds) * sun_vis);

	// --- High cirrus ----------------------------------------------------------
	vec2 cp = vec2(world.x - cam_x * 0.9 + TIME * 2.0, world.y);
	float wisp = texture(cloud_tex, cp / vec2(1500.0, 260.0)).b;
	float cir = smoothstep(0.62, 0.9, wisp) * smoothstep(horizon_y - 170.0, horizon_y - 330.0, world.y);
	vec3 cir_col = mix(vec3(1.0, 0.99, 0.96), vec3(1.0, 0.68, 0.5), sunset);
	cir_col = mix(cir_col, vec3(0.22, 0.26, 0.4), darkness * (1.0 - sunset * 0.5));
	cir_col = mix(cir_col, vec3(0.38, 0.08, 0.1), b);
	col = mix(col, cir_col, cir * 0.3);

	// --- Cumulus: two rows (far, small and hazy; near, big), lit from the sun
	// or moon through their surface normals; grey flat bellies, bright tops,
	// silver linings near the light.
	vec2 light_pos = mix(sun_pos, moon_pos, smoothstep(0.4, 0.8, darkness));
	float dl = length(world - light_pos);
	vec3 lit_c = mix(mix(vec3(1.04, 1.03, 1.0), vec3(1.05, 0.76, 0.5), sunset), vec3(0.34, 0.4, 0.58), smoothstep(0.5, 1.0, darkness));
	vec3 shade_c = mix(mix(vec3(0.6, 0.67, 0.8), vec3(0.5, 0.36, 0.52), sunset), vec3(0.06, 0.075, 0.13), smoothstep(0.5, 1.0, darkness));
	lit_c = mix(lit_c, vec3(0.56, 0.12, 0.1), b);
	shade_c = mix(shade_c, vec3(0.08, 0.012, 0.025), b);
	vec3 rim_c = mix(sun_color, vec3(0.75, 0.8, 0.95), smoothstep(0.5, 1.0, darkness));
	float dens = 0.0;
	vec2 to_l = normalize(normalize(light_pos - world + vec2(0.001)) + vec2(0.0, -0.9));
	for (int layer = 0; layer < 2 && world.y < horizon_y - 70.0; layer++) {
		bool far_l = layer == 0;
		float par = far_l ? 0.9 : 0.8;
		float spc = far_l ? 270.0 : 470.0;
		float cb = far_l ? horizon_y - 128.0 : horizon_y - 190.0;
		float csz = far_l ? 100.0 : 185.0;
		float cseed = far_l ? 7.7 : 3.1;
		vec4 cu = cumulus(world, cam_x, par, spc, cb, csz, cseed);
		float soft = far_l ? 4.0 : 6.0;
		float a = smoothstep(soft * 0.5, -soft, cu.x);
		if (a <= 0.0) {
			continue;
		}
		// Lighting from the distance field: stepping toward the light, how
		// fast do we leave the cloud? (near and far scale: lobes + body)
		float k1 = csz * 0.08;
		float k2 = csz * 0.3;
		float s1 = (cumulus(world + to_l * k1, cam_x, par, spc, cb, csz, cseed).x - cu.x) / k1;
		float s2 = (cumulus(world + to_l * k2, cam_x, par, spc, cb, csz, cseed).x - cu.x) / k2;
		float lit = 0.5 + 0.3 * clamp(s1, -1.0, 1.0) + 0.35 * clamp(s2, -1.0, 1.0);
		lit = lit * (0.75 + 0.25 * cu.w) + 0.12 * cu.w;
		lit *= 1.0 - 0.35 * smoothstep(0.25, 0.0, cu.w);  // flat grey base
		vec3 cc = mix(shade_c, lit_c, clamp(lit, 0.0, 1.0));
		cc += rim_c * smoothstep(-soft * 2.5, soft * 0.5, cu.x) * exp(-dl / 230.0) * 1.1 * (1.0 - b * 0.5);
		if (far_l) {
			cc = mix(cc, sky_hor, 0.35);
		}
		col = mix(col, cc, a);
		dens = max(dens, a);
	}
	float shaft = 1.0;
	if (sunset > 0.01) {
		// God rays: light that reached this pixel through the gaps.
		vec2 toward = light_pos - world;
		float g1 = cloud_density(world + toward * 0.25, cam_x);
		float g2 = cloud_density(world + toward * 0.5, cam_x);
		shaft = (1.0 - g1) * (1.0 - g2);
	}
	float ang = atan(world.y - sun_pos.y, world.x - sun_pos.x);
	float streak = texture(cloud_tex, vec2(ang * 0.9, TIME * 0.004)).b;
	float rays = shaft * smoothstep(0.35, 0.8, streak) * exp(-ds / 520.0) * smoothstep(sun_pos.y - 40.0, sun_pos.y + 220.0, world.y + 120.0);
	col += vec3(1.0, 0.72, 0.42) * rays * sunset * 0.35 * (1.0 - b) * (1.0 - dens * 0.7);

	// --- Distant land (far to near, each hazier than the next) ---------------
	vec3 haze = sky_hor;
	float night_k = smoothstep(0.3, 1.0, darkness);
	// Two ranges of blue mountains: snow on the high peaks, sunlit faces on
	// the side toward the sun, each range hazier with distance.
	for (int rng = 0; rng < 2; rng++) {
		bool back = rng == 0;
		float par = back ? 0.95 : 0.9;
		float xf = world.x - cam_x * par + (back ? 0.0 : 3100.0);
		float seed_m = back ? 0.21 : 0.61;
		float base_m = back ? horizon_y - 52.0 : horizon_y - 38.0;
		float amp = back ? 150.0 : 85.0;
		float r_m = mountains(xf, seed_m, 1.0);
		float top_m = base_m - amp * r_m;
		if (world.y < top_m - 1.0) {
			continue;
		}
		float below = world.y - top_m;
		// Faces: the slope of the ridge above, blurred more the further down
		// (sharp light/shadow split at the peaks, soft lower down).
		float sw = 6.0 + below * 0.6;
		float slope = (mountains(xf + sw, seed_m, 0.0) - mountains(xf - sw, seed_m, 0.0)) * amp / (2.0 * sw);
		float side = clamp(slope * 1.3 * clamp((sun_pos.x - world.x) / 260.0, -1.0, 1.0), -1.0, 1.0);
		vec3 rock = back ? vec3(0.42, 0.51, 0.67) : vec3(0.33, 0.43, 0.55);
		rock = mix(rock, back ? vec3(0.05, 0.065, 0.12) : vec3(0.035, 0.05, 0.095), night_k);
		vec3 mc = mix(haze, rock, back ? 0.6 : 0.75);
		// Sunlit and shaded faces, rocky texture just under the ridge.
		float grain = texture(cloud_tex, vec2(xf / 260.0, world.y / 90.0 + seed_m)).g;
		mc *= 1.0 + side * 0.13 * exp(-below / 110.0) + (grain - 0.5) * 0.08;
		if (back) {
			// Snow above a (ragged) snow line on the high peaks.
			float fingers = texture(cloud_tex, vec2(xf / 80.0, world.y / 260.0 + 0.3)).g;
			float snow_line = horizon_y - 158.0 + (fingers - 0.5) * 60.0 + (grain - 0.5) * 16.0;
			float snow = smoothstep(snow_line + 3.0, snow_line - 3.0, world.y);
			vec3 snow_c = mix(vec3(0.9, 0.93, 0.98), vec3(1.0, 0.8, 0.64), sunset) * (0.9 + 0.12 * side);
			snow_c = mix(snow_c, vec3(0.16, 0.2, 0.3), night_k);
			mc = mix(mc, mix(snow_c, haze, 0.3), snow * (1.0 - b));
		}
		mc = mix(mc, haze, smoothstep(horizon_y - 110.0, horizon_y - 10.0, world.y) * 0.45);
		mc += sun_color * exp(-ds / 320.0) * 0.1 * sun_vis;
		mc = mix(mc, back ? vec3(0.22, 0.04, 0.06) : vec3(0.17, 0.03, 0.05), b * 0.75);
		col = mix(col, mc, smoothstep(top_m - 0.8, top_m + 0.8, world.y));
	}
	// Forested hills with a scalloped canopy edge, mottled crowns.
	float xm = world.x - cam_x * 0.78;
	float mid_base = hills(xm);
	float mid_top = canopy(xm, mid_base, 9.0, 6.5, 1.7);
	vec3 forest = mix(vec3(0.2, 0.34, 0.28), vec3(0.025, 0.045, 0.09), night_k);
	vec3 mid_col = mix(haze, forest, 0.55);
	float mottle = texture(cloud_tex, vec2(xm / 90.0, world.y / 60.0)).a;
	mid_col *= 0.88 + 0.2 * mottle;
	mid_col *= 1.0 + 0.1 * smoothstep(mid_top + 8.0, mid_top, world.y);  // sunlit crown tops
	mid_col = mix(mid_col, haze, smoothstep(mid_base, horizon_y + 30.0, world.y) * 0.4);
	mid_col = mix(mid_col, vec3(0.14, 0.02, 0.04), b * 0.8);
	mid_col += vec3(1.0, 0.6, 0.3) * sunset * 0.12 * smoothstep(mid_top + 10.0, mid_top, world.y);
	col = mix(col, mid_col, smoothstep(mid_top - 0.8, mid_top + 0.8, world.y));
	// Near tree line: broadleaf crowns made of a few blobs (lit upper left,
	// shaded below), the odd conifer, a hedge along the foot.
	float xn = world.x - cam_x * 0.64;
	float ground_n = horizon_y - 12.0 - 16.0 * rolling(xn, 0.55);
	float hedge_top = canopy(xn, ground_n, 7.0, 6.0, 9.1);
	float tree_m = smoothstep(hedge_top - 0.8, hedge_top + 0.8, world.y);
	float shade_n = clamp((world.y - hedge_top) / 9.0, 0.0, 1.0) * 0.6 + 0.2;
	float spacing = 30.0;
	float cell = floor(xn / spacing);
	for (int i = -1; i <= 1; i++) {
		float c = cell + float(i);
		float hsh = hash(vec2(c, 4.2));
		if (hsh < 0.25) {
			continue;
		}
		float tx = (c + 0.5 + (hash(vec2(c, 1.3)) - 0.5) * 0.6) * spacing;
		float tr = 9.0 + 10.0 * hash(vec2(c, 7.9));
		float base_y = horizon_y - 12.0 - 16.0 * rolling(tx, 0.55);
		float m = 0.0;
		float sh = 0.0;
		if (hsh > 0.88) {
			// conifer: a tall, slightly ragged triangle
			float hgt = tr * 3.2;
			vec2 q = vec2(xn - tx, world.y - (base_y - hgt));
			float w = q.y / hgt * tr * 0.85 * (1.0 + 0.12 * sin(q.y * 1.3 + c));
			m = step(0.0, q.y) * step(q.y, hgt) * smoothstep(w + 0.8, w - 0.8, abs(q.x));
			sh = clamp(0.55 + q.x / max(w, 1.0) * 0.4, 0.0, 1.0);
		} else {
			// broadleaf: 3 overlapping blobs
			for (int k = 0; k < 3; k++) {
				float fk = float(k);
				vec2 off = vec2((fk - 1.0) * tr * 0.55, -tr * (0.9 + 0.35 * (1.0 - abs(fk - 1.0))))
					+ (vec2(hash(vec2(c, fk + 11.0)), hash(vec2(c, fk + 21.0))) - 0.5) * tr * 0.4;
				float br = tr * (0.62 + 0.25 * (1.0 - abs(fk - 1.0)));
				vec2 q = vec2(xn - tx, world.y - base_y) - off;
				float d = length(q) / br;
				float mb = smoothstep(1.0 + 1.0 / br, 1.0 - 1.0 / br, d);
				if (mb > m) {
					sh = clamp(0.45 + (q.x + q.y * 1.3) / br * 0.35, 0.0, 1.0);
				}
				m = max(m, mb);
			}
		}
		if (m > 0.5) {
			shade_n = sh;
		}
		tree_m = max(tree_m, m);
	}
	vec3 leaf = mix(vec3(0.16, 0.31, 0.16), vec3(0.02, 0.035, 0.065), night_k);
	vec3 tree_col = mix(haze, leaf, 0.7) * (1.14 - 0.38 * shade_n);
	tree_col *= 0.9 + 0.16 * texture(cloud_tex, vec2(xn / 34.0, world.y / 22.0)).a;
	tree_col = mix(tree_col, vec3(0.1, 0.01, 0.03), b * 0.85);
	tree_col += vec3(1.0, 0.62, 0.3) * sunset * 0.1 * (1.0 - shade_n);
	col = mix(col, tree_col, tree_m);
	// Low haze hugging the horizon.
	col = mix(col, haze, smoothstep(horizon_y - 30.0, horizon_y + 40.0, world.y) * 0.3);

	COLOR = vec4(col, 1.0);
}
