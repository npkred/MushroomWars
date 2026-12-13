// Grass blades and wildflowers (one mesh built by GrassField). UV.y is 0 at a
// blade's tip and 1 at its root, so only the tips move in the wind.
shader_type canvas_item;

uniform float strength = 3.0;

void vertex() {
	vec2 world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	float tip = 1.0 - UV.y;
	float gust = sin(TIME * 0.6 + world.x * 0.004) * 0.5 + 0.5;
	float wave = sin(TIME * 2.1 + world.x * 0.045 + world.y * 0.02);
	VERTEX.x += wave * strength * tip * (0.5 + gust);
}
