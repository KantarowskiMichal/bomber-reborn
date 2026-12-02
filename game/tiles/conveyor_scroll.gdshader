// Scrolls the texture upwards forever. Used for the conveyor chevrons;
// the sprite needs texture_repeat enabled so the texture wraps around.
shader_type canvas_item;

// How many texture-heights the pattern moves per second.
uniform float speed = 0.5;

void fragment() {
	COLOR = texture(TEXTURE, vec2(UV.x, UV.y + TIME * speed));
}
