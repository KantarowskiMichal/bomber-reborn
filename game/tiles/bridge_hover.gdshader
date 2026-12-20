shader_type canvas_item;
// The hover pad bridge (brittle - see BridgeTile, BridgeLooks), drawn on the
// GPU: a steel pad on thrusters, bobbing over their glow on the void. Stepped
// on, it sputters - lights blinking red, sparks flying - and drops, shrinking
// away into the dark; gone, its thrusters glow deep down before it's back,
// and it springs up out of the void.

#include "res://game/tiles/bridge_look.gdshaderinc"

const vec2 PAD_CENTER = vec2(32.0, 29.0);
const vec2 PAD_HALF = vec2(25.0, 21.0);

varying vec2 local;

void vertex() {
	local = VERTEX;
}

// Gone: its thrusters' glow deep down, rising as it comes back.
vec4 draw_hint(vec4 col, vec2 p, float px) {
	float hint = warning.y;
	float dist = length(p - vec2(32.0, 34.0));
	col = over(col, CYAN, hint * 0.25 * cover(dist - (6.0 + hint * 10.0), px));
	return over(col, CYAN, hint * 0.6 * cover(dist - (2.0 + hint * 3.0), px));
}

vec4 draw_pad(vec4 col, vec2 p, float px) {
	float t = now;
	float fall = motion.x;
	float rise = motion.y;
	float crack = motion.z;
	float k = max(crack, 0.0);
	bool cracking = crack >= 0.0;
	float size = 1.0;
	float sink = 0.0;
	float dark = 0.0;
	float alpha = 1.0;
	vec3 lights = CYAN;
	if (fall >= 0.0) {
		float f = clamp(fall, 0.0, 1.0);
		size = 1.0 - f * f * 0.65;
		sink = f * f * 6.0;
		dark = f;
		alpha = 1.0 - max(f - 0.7, 0.0) / 0.3;
		lights = DANGER;
	} else if (rise >= 0.0) {
		size = 0.35 + 0.65 * ease_out_back(clamp(rise, 0.0, 1.0));
		dark = 1.0 - clamp(rise, 0.0, 1.0);
	}
	float bob = cracking ? 0.0 : sin(t * 2.2) * 1.5;
	vec2 offset = vec2(0.0, bob + sink + k * 3.0);
	if (cracking) {
		lights = mix(CYAN, DANGER, 0.5 + 0.5 * sin(t * (10.0 + k * 30.0)));
	}
	// Thruster glow on the void under it (smaller the higher it bobs).
	float glow = (1.0 - dark) * (cracking ? 0.3 + 0.4 * abs(sin(t * 25.0)) : 0.55);
	for (int i = 0; i < 2; i++) {
		float dist = length(p - vec2(i == 0 ? 18.0 : 46.0, 54.0));
		col = over(col, lights, 0.18 * glow * cover(dist - (7.0 - bob), px));
		col = over(col, lights, 0.5 * glow * cover(dist - 3.0, px));
	}

	// The pad, in its own coordinates (shrunk as it falls, round its middle).
	vec2 q = (p - PAD_CENTER - offset) / size;
	float qx = px / size;
	col = over(col, vec3(0.0), 0.35 * alpha * cover(rect_distance(q - vec2(0.0, 8.0), -PAD_HALF, PAD_HALF, 0, 6.0), qx));
	col = over(col, mix(STEEL_FRONT, vec3(0.0), dark), alpha * cover(rect_distance(q - vec2(0.0, 5.0), -PAD_HALF, PAD_HALF, 0, 6.0), qx));
	float top = rect_distance(q, -PAD_HALF, PAD_HALF, 0, 6.0);
	col = over(col, mix(STEEL_TOP, vec3(0.0), dark), alpha * cover(top, qx));
	col = over_color(col, STEEL_RIM, alpha * cover(abs(top) - 0.75, qx));
	for (int i = 0; i < 4; i++) {
		vec2 bolt = vec2(i % 2 == 0 ? -19.0 : 19.0, i < 2 ? -15.0 : 15.0);
		col = over(col, mix(BOLT, vec3(0.0), dark), alpha * cover(length(q - bolt) - 2.0, qx));
	}
	float middle = length(q);
	col = over(col, lights, alpha * (1.0 - dark * 0.7) * cover(abs(middle - 9.0) - 1.25, qx));
	col = over(col, lights, alpha * 0.8 * (1.0 - dark) * cover(middle - 3.5, qx));
	// Sparks off it as it sputters.
	if (cracking && k > 0.3) {
		for (int i = 0; i < 3; i++) {
			float phase = fract(t * 4.0 + float(i) * 0.33);
			vec2 from = vec2(-22.0 + float(i) * 22.0, 22.0);
			float dist = segment_distance(q, from + vec2(0.0, phase * 8.0), from + vec2(phase * 4.0 - 2.0, phase * 8.0 + 3.0));
			col = over(col, HOT, (1.0 - phase) * cover(dist - 0.75, qx));
		}
	}
	return col;
}

void fragment() {
	vec2 p = local;
	float px = max(fwidth(p.x), 1e-3);
	bool gone = motion.x < 0.0 && motion.y < 0.0 && !is_up();
	vec4 col = gone ? draw_hint(vec4(0.0), p, px) : draw_pad(vec4(0.0), p, px);
	COLOR = unpremultiplied(col) * COLOR;
}
