// Procedural flame plume trailing behind a burning baby. Drawn on a quad
// whose bottom edge (UV.y = 1) sits at the baby and whose top points away
// from the planet. Ignores the texture; only its UVs are used.
shader_type canvas_item;

// Burn progress: 0 = just ignited, 1 = about to hit the ground.
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform vec4 core_color : source_color = vec4(1.0, 0.96, 0.7, 1.0);
uniform vec4 mid_color : source_color = vec4(1.0, 0.58, 0.1, 1.0);
uniform vec4 edge_color : source_color = vec4(0.92, 0.18, 0.05, 1.0);
uniform float speed = 2.2;
uniform float seed = 0.0;
// Height (0..1 of the quad) of the widest point; the baby sits here.
uniform float bulb_height : hint_range(0.05, 0.5) = 0.24;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float value = 0.0;
	float amplitude = 0.5;
	for (int i = 0; i < 4; i++) {
		value += amplitude * noise(p);
		p *= 2.0;
		amplitude *= 0.5;
	}
	return value;
}

void fragment() {
	float h = clamp(1.0 - UV.y, 0.0, 1.0); // 0 at the planet-side edge, 1 at the far tip
	float x = UV.x - 0.5;
	// Noise scrolls toward the tip, so tongues of flame flow away from the baby.
	float n = fbm(vec2(UV.x * 4.0 + seed, UV.y * 3.0 + TIME * speed));
	float n2 = fbm(vec2(UV.x * 7.0 - seed, UV.y * 5.0 + TIME * speed * 1.6));
	// The tip licks in and out over time; the flame grows as the baby burns.
	float lick = 0.85 + 0.3 * noise(vec2(seed, TIME * 3.0));
	float reach = mix(0.45, 1.0, intensity) * lick;
	// Teardrop: a rounded bulb around the baby (bulb_height) tapering to the tip.
	float below = 1.0 - clamp(h / bulb_height, 0.0, 1.0);
	float bulb = sqrt(1.0 - below * below); // circular underside, no flat bottom
	float taper = pow(clamp(1.0 - (h - bulb_height) / max(reach - bulb_height, 0.01), 0.0, 1.0), 0.8);
	// Kept well inside the quad so noise never pushes the edge into its border.
	float half_width = 0.3 * mix(0.55, 1.0, intensity) * bulb * mix(1.0, taper, step(bulb_height, h));
	float sway = (n - 0.5) * 0.3 * h;
	// Normalised distance from the flame's axis, roughened by noise for a ragged edge.
	float d = abs(x + sway) / max(half_width, 0.001) + (n2 - 0.5) * 0.5;
	float shape = (1.0 - smoothstep(0.45, 1.0, d)) * smoothstep(0.0, 0.06, half_width);
	float heat = clamp(shape * (1.1 - 0.7 * h / max(reach, 0.01)) + (n2 - 0.5) * 0.25, 0.0, 1.0);
	vec3 color = mix(edge_color.rgb, mid_color.rgb, smoothstep(0.2, 0.55, heat));
	color = mix(color, core_color.rgb, smoothstep(0.75, 1.0, heat));
	float border = smoothstep(0.5, 0.42, abs(x)) * smoothstep(0.0, 0.04, h);
	float alpha = smoothstep(0.0, 0.45, shape) * border * smoothstep(0.0, 0.1, intensity) * opacity;
	COLOR = vec4(color, alpha);
}
