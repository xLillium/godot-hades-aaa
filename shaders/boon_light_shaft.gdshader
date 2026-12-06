shader_type canvas_item;
render_mode blend_add;

// STYXBORN heavenly boon / death-defiance light shaft with rising motes and a base flare.
// UV.y = 0 is the sky, UV.y = 1 is the floor contact point. Additive: it can never darken
// the protagonist, and the shaft is brightest at the base, fading toward the sky.

uniform vec4 tint : source_color = vec4(1.0, 0.82, 0.38, 1.0);
uniform float intensity : hint_range(0.0, 3.0) = 1.0;
uniform float progress : hint_range(0.0, 1.0) = 0.5;
uniform float shaft_width : hint_range(0.1, 0.9) = 0.34;
uniform float motes : hint_range(0.0, 1.0) = 1.0;
uniform float seed : hint_range(0.0, 64.0) = 1.0;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void fragment() {
	vec4 m = COLOR;
	float x = UV.x - 0.5;
	float h = clamp(1.0 - UV.y, 0.0, 1.0);
	float prog = clamp(progress, 0.0, 1.0);
	float env = smoothstep(0.0, 0.16, prog) * (1.0 - smoothstep(0.62, 1.0, prog));
	float grow = smoothstep(0.0, 0.24, prog);
	float reveal = 1.0 - smoothstep(grow * 1.15 - 0.15, grow * 1.15, h);

	float sway = (vnoise(vec2(h * 3.0 - TIME * 0.6, seed)) - 0.5) * 0.08 * h;
	float half_w = max(shaft_width * 0.5 * mix(1.0, 0.45, h), 0.01);
	float dist = abs(x - sway) / half_w;
	float body = 1.0 - smoothstep(0.55, 1.0, dist);
	float core = 1.0 - smoothstep(0.0, 0.5, dist);
	float stripes = 0.78 + 0.22 * sin(x * 46.0 + TIME * 2.2 + vnoise(vec2(h * 6.0, seed)) * 5.0);
	float vert = pow(1.0 - h, 0.9);

	float lum = (body * 0.55 + core * 0.9) * stripes * vert * reveal;

	// rising motes
	float m_acc = 0.0;
	for (int i = 0; i < 2; i++) {
		float fi = float(i);
		vec2 g = vec2(x * (14.0 + fi * 9.0), h * (9.0 + fi * 5.0) - TIME * (0.8 + fi * 0.5));
		vec2 cell = floor(g);
		vec2 f = fract(g) - vec2(0.5);
		float rnd = hash21(cell + vec2(seed, fi * 7.3));
		vec2 off = (vec2(hash21(cell + 3.7), hash21(cell + 9.1)) - vec2(0.5)) * 0.5;
		float dot_mask = 1.0 - smoothstep(0.04, 0.13, length(f - off));
		m_acc += dot_mask * step(0.55, rnd) * body;
	}
	lum += m_acc * motes * 0.9 * vert;

	// floor flare
	vec2 fp = vec2(x / max(half_w * 1.5, 0.02), (UV.y - 0.965) / 0.04);
	float flare = (1.0 - smoothstep(0.0, 1.0, length(fp))) * reveal;
	lum += flare * 1.1;

	lum *= env * intensity;
	vec3 col = tint.rgb * (0.9 + core * 0.55) + vec3(0.18) * core;
	COLOR = vec4(max(col, vec3(0.0)), clamp(lum, 0.0, 2.0) * m.a);
}
