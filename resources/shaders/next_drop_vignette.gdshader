// Screen-edge tint hinting at the colour of the next baby to drop.
shader_type canvas_item;
render_mode unshaded;

uniform vec4 tint : source_color = vec4(1.0);
// Overall fade, animated by the script (0 = hidden, 1 = fully shown).
uniform float strength : hint_range(0.0, 1.0) = 0.0;
// Alpha at the very edge when fully shown. Keep low: this is a hint, not a wash.
uniform float max_alpha : hint_range(0.0, 1.0) = 0.35;
// 0 = even band along every edge, 1 = radial (strongest in the corners).
uniform int shape = 0;
// Edge band width as a fraction of screen height (shape 0).
uniform float band : hint_range(0.01, 0.5) = 0.16;
// Radius where the radial falloff starts, 0 = centre, 1 = corner (shape 1).
uniform float radial_start : hint_range(0.0, 1.0) = 0.6;
// 0 = steady; >0 dips alpha by up to this fraction on a sine wave.
uniform float pulse_amount : hint_range(0.0, 1.0) = 0.0;
uniform float pulse_speed = 4.0;

void fragment() {
	vec2 screen = 1.0 / SCREEN_PIXEL_SIZE;
	float aspect = screen.x / screen.y;
	float alpha;
	if (shape == 0) {
		vec2 edge = min(UV, 1.0 - UV);
		float dist = min(edge.x * aspect, edge.y);
		alpha = 1.0 - smoothstep(0.0, band, dist);
		alpha *= alpha;
	} else {
		vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
		float r = length(p) / length(vec2(aspect, 1.0) * 0.5);
		alpha = smoothstep(radial_start, 1.0, r);
	}
	float pulse = 1.0 - pulse_amount * (0.5 + 0.5 * sin(TIME * pulse_speed));
	// Normalise to full brightness so dark tints (e.g. purple) still read
	// against the night sky; hue is preserved.
	vec3 rgb = tint.rgb / max(max(max(tint.r, tint.g), tint.b), 0.001);
	COLOR = vec4(rgb, alpha * max_alpha * strength * pulse);
}
