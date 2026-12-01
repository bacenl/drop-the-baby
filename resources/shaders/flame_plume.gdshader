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
	float h = clamp(1.0 - UV.y, 0.0, 1.0); // 0 at the baby, 1 at the far tip
	float x = UV.x - 0.5;
	// Scrolls toward the tip, so tongues of flame flow away from the baby.
	float n = fbm(vec2(UV.x * 4.0 + seed, UV.y * 3.0 + TIME * speed));
	float n2 = fbm(vec2(UV.x * 7.0 - seed, UV.y * 5.0 + TIME * speed * 1.6));
	// Plume narrows toward the tip and wavers sideways.
	float sway = (n - 0.5) * 0.25 * h;
	float half_width = mix(0.42, 0.04, pow(h, 0.7));
	float side = 1.0 - smoothstep(half_width * 0.5, half_width, abs(x + sway));
	// Flame length grows as the baby burns.
	float reach = mix(0.35, 1.0, intensity);
	float tip = 1.0 - smoothstep(reach * 0.55, reach, h + (n2 - 0.5) * 0.35);
	float shape = side * tip;
	float heat = clamp(shape * (1.15 - h) + (n2 - 0.5) * 0.3, 0.0, 1.0);
	vec3 color = mix(edge_color.rgb, mid_color.rgb, smoothstep(0.2, 0.55, heat));
	color = mix(color, core_color.rgb, smoothstep(0.72, 0.98, heat));
	// Soft base so the plume blends into the baby instead of ending in a hard line.
	float base = smoothstep(0.0, 0.12, h);
	float alpha = smoothstep(0.05, 0.35, shape) * base * smoothstep(0.0, 0.1, intensity) * opacity;
	COLOR = vec4(color, alpha);
}
