shader_type canvas_item;
render_mode blend_mix;

// STYXBORN low-HP crimson-ink vignette. Put on a full-screen ColorRect (mouse_filter ignore).
// When the danger level passes 0.2 the outer `edge_band` (~14 %) of the screen fills with a lush,
// soft pulsing crimson vignette textured by low-frequency painterly fBM wisps (no hard teeth);
// everything inside the band is 100 % clear so the protagonist, telegraphs and projectiles read.
// Danger is the max of: danger_ratio, intensity (HUD driver), the HP-derived ratio and damage_pulse.

uniform float danger_ratio : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float hp_ratio : hint_range(0.0, 1.0) = 1.0;
uniform float threshold : hint_range(0.05, 1.0) = 0.4;
uniform float damage_pulse : hint_range(0.0, 1.0) = 0.0;
uniform vec4 crimson : source_color = vec4(0.78, 0.03, 0.07, 1.0);
uniform float max_alpha : hint_range(0.1, 1.0) = 0.88;
uniform float edge_band : hint_range(0.08, 0.3) = 0.14;

const float TAU_C = 6.2831853;

float hash11(float p) {
	float q = fract(p * 0.1031);
	q *= q + 33.33;
	q *= q + q;
	return fract(q);
}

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

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(7.1, 3.7);
		a *= 0.5;
	}
	return v / 0.875;
}

void fragment() {
	float hp_danger = clamp(1.0 - hp_ratio / max(threshold, 0.05), 0.0, 1.0);
	float danger = max(max(danger_ratio, intensity), max(hp_danger, damage_pulse * 0.8));
	float k = smoothstep(0.2, 0.55, danger);
	if (k < 0.002) {
		COLOR = vec4(0.0);
	} else {
		float bpm = mix(64.0, 120.0, k);
		float ph = fract(TIME * bpm / 60.0);
		float beat = exp(-pow((ph - 0.08) / 0.06, 2.0)) + 0.65 * exp(-pow((ph - 0.3) / 0.07, 2.0));

		// Rounded-box distance: soft along the edges, naturally deeper in the corners.
		vec2 q = abs(UV - vec2(0.5)) * 2.0;
		float bnd = 1.0 - 2.0 * edge_band;
		float dist_out = length(max(q - vec2(bnd), vec2(0.0)));
		float depth = clamp(dist_out / (2.0 * edge_band), 0.0, 1.3);
		depth *= 1.0 + 0.1 * beat * k;

		// Low-frequency painterly wisps (smooth fBM only, no hard teeth) drifting slowly.
		float n = fbm(UV * vec2(3.2, 2.0) + vec2(TIME * 0.06, -TIME * 0.045));
		float streak = fbm(vec2(UV.x * 2.0 + UV.y * 5.0, UV.x * 5.0 - UV.y * 2.0) + vec2(TIME * 0.03, 3.1));
		float shaped = clamp(depth * (0.6 + 0.8 * n), 0.0, 1.0);
		float vig = smoothstep(0.0, 1.0, shaped);
		vig = pow(vig, 1.25) * (0.78 + 0.22 * beat);

		vec3 deep = crimson.rgb * mix(0.35, 0.7, streak);
		vec3 bright = crimson.rgb * mix(0.9, 1.25, clamp(beat * 0.7, 0.0, 1.0));
		vec3 col = mix(bright, deep, smoothstep(0.35, 1.0, shaped));

		float a = vig * (0.7 + 0.3 * (0.5 + 0.5 * beat)) * k;
		COLOR = vec4(col, clamp(a, 0.0, max_alpha));
	}
}
