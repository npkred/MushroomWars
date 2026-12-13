// Wind sway for small foliage props (stream A2). Like sway.gdshader, but done
// per pixel and pinned at the anchor row (props are centred sprites with their
// shadow baked below the anchor), so the base and the shadow stay put and only
// the leaves bend (more at the top).
shader_type canvas_item;

uniform float strength = 5.0;  // texture px of sway at the very top
uniform float speed = 1.6;
uniform float anchor_v = 0.5;  // UV.y of the anchor (prop's foot)

varying float wind;
varying vec4 tint;

void vertex() {
	vec2 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xy;
	wind = sin(TIME * speed + origin.x * 0.013 + origin.y * 0.007) * 0.7
		+ sin(TIME * speed * 2.1 + origin.x * 0.037) * 0.3;
	tint = COLOR;
}

void fragment() {
	float top = clamp((anchor_v - UV.y) / anchor_v, 0.0, 1.0);
	vec2 uv = UV;
	uv.x -= wind * strength * top * top * TEXTURE_PIXEL_SIZE.x;
	COLOR = texture(TEXTURE, uv) * tint;
}
