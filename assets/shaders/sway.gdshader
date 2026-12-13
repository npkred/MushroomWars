// Wind sway for upright sprites (trees, lamp posts). The top of the texture
// moves, the bottom (roots) stays put. Each sprite sways a little differently
// because the phase depends on its world position.
shader_type canvas_item;

uniform float strength = 3.0;  // pixels of sway at the very top
uniform float speed = 1.4;

void vertex() {
	vec2 world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	float top = 1.0 - UV.y;
	float wind = sin(TIME * speed + world.x * 0.01) * 0.7 + sin(TIME * speed * 2.3 + world.x * 0.031) * 0.3;
	VERTEX.x += wind * strength * top * top;
}
