// Short glowing tail in the baby's zone colour, for a Line2D in stretch mode.
// UV.x runs 0 (head, at the baby) -> 1 (tail); UV.y runs across the width.
shader_type canvas_item;

uniform vec4 tint : source_color = vec4(1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.85;
uniform float tail_fade_power : hint_range(0.5, 4.0) = 1.6;
uniform float sparkle : hint_range(0.0, 1.0) = 0.6;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float along = UV.x;
	float across = abs(UV.y - 0.5) * 2.0;
	// Narrow toward the tail so the line reads as a comet, not a bar.
	float half_width = mix(1.0, 0.2, along);
	float body = 1.0 - smoothstep(half_width * 0.45, half_width, across);
	float core = 1.0 - smoothstep(0.0, half_width * 0.35, across);
	float fade = pow(1.0 - along, tail_fade_power);
	// Full-brightness hue so dark zone colours still glow; white-hot core.
	vec3 hue = tint.rgb / max(max(max(tint.r, tint.g), tint.b), 0.001);
	vec3 color = mix(hue, vec3(1.0), core * 0.6);
	// Sparks drifting back along the tail.
	vec2 grid = vec2(along * 18.0 - TIME * 5.0, UV.y * 3.0);
	vec2 cell = floor(grid);
	float dot_shape = 1.0 - smoothstep(0.12, 0.3, length(fract(grid) - 0.5));
	float spark = step(0.85, hash(cell)) * dot_shape * fade * sparkle * body;
	float alpha = (body * 0.75 + core * 0.5) * fade * opacity + spark * 0.5;
	COLOR = vec4(color + spark, clamp(alpha, 0.0, 1.0));
}
