shader_type canvas_item;
// v0.9 [VS]: draws player 2's half of the split screen (the SubViewport's texture).
// The world in both halves shares ONE CanvasModulate (the night tint, set by Main for
// player 1's area). When player 2 stands in a different kind of place (outdoors while
// player 1 is in a room, or the other way round), `factor` = the tint player 2 should
// have / the tint the canvas has, applied below `sky_v` (the sky is its own layer,
// already right).

uniform vec3 factor = vec3(1.0);
uniform float sky_v = 0.0;

// The vertex colour on its own (in fragment() COLOR already has the texture in it,
// so multiplying a texture() read by COLOR would square it: a darker, contrasty half).
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float below = step(sky_v, UV.y);
	c.rgb *= mix(vec3(1.0), factor, below);
	COLOR = c * tint;
}
