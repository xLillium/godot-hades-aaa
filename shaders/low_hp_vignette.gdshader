shader_type canvas_item;
render_mode blend_mix;

// STYXBORN low-HP crimson-ink vignette. Put on a full-screen ColorRect (mouse_filter ignore).
// When the danger level passes 0.2 the outer `edge_band` (18 %) of the screen fills with a deep
// scarlet vignette and pulsing jagged crimson ink strokes clawing inward; everything inside the band
// is 100 % clear so the protagonist, telegraphs and projectiles never lose readability.
// Danger is the max of: danger_ratio, intensity (HUD driver), the HP-derived ratio and damage_pulse.

uniform float danger_ratio : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float hp_ratio : hint_range(0.0, 1.0) = 1.0;
uniform float threshold : hint_range(0.05, 1.0) = 0.4;
uniform float damage_pulse : hint_range(0.0, 1.0) = 0.0;
uniform vec4 crimson : source_color = vec4(0.78, 0.03, 0.07, 1.0);
uniform float max_alpha : hint_range(0.1, 1.0) = 0.88;
uniform float edge_band : hint_range(0.08, 0.3) = 0.18;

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

		// distance to the nearest screen edge in UV (0 at the edge); the aspect-aware band keeps it even
		vec2 dd = min(UV, vec2(1.0) - UV);
		float ed = min(dd.x, dd.y);
		float depth = 1.0 - ed / edge_band;
		float inside_band = step(0.0, depth);

		// deep scarlet vignette hugging the rim
		float vig = pow(clamp(depth, 0.0, 1.0), 1.7) * (0.5 + 0.12 * beat);

		// jagged crimson ink teeth: strokes clawing inward, lengths vary per tooth and surge with the beat
		bool horiz = dd.y < dd.x;
		float along = horiz ? UV.x * 26.0 + step(0.5, UV.y) * 7.0 : UV.y * 15.0 + step(0.5, UV.x) * 13.0 + 3.0;
		along += (vnoise(vec2(along * 0.45, 3.0 + (horiz ? 0.0 : 9.0))) - 0.5) * 2.2;
		float cell = floor(along);
		float tooth_h = hash11(cell * 1.37 + (horiz ? 0.0 : 41.0));
		float tri = abs(fract(along) - 0.5) * 2.0;
		float reach = edge_band * mix(0.4, 1.0, tooth_h) * (0.7 + 0.3 * k) * (1.0 + 0.28 * beat * k);
		float tooth_edge = reach * (1.0 - pow(tri, 0.75));
		float brush = vnoise(vec2(along * 0.7, ed * 24.0 + TIME * 0.4));
		float stroke = 1.0 - smoothstep(0.0, 0.006, ed - tooth_edge - (brush - 0.5) * 0.012);
		float stroke_rim = (1.0 - smoothstep(0.0, 0.006, abs(ed - tooth_edge))) * stroke;

		vec3 scarlet = crimson.rgb * mix(0.55, 1.15, clamp(beat * 0.7, 0.0, 1.0));
		vec3 ink = vec3(0.07, 0.0, 0.02);
		vec3 stroke_col = mix(crimson.rgb * 0.5, ink, clamp(depth, 0.0, 1.0));
		stroke_col = mix(stroke_col, crimson.rgb * 1.3, stroke_rim * 0.55);

		float a_vig = vig * 0.8;
		float a_stroke = stroke * 0.88;
		vec3 col = mix(scarlet * 0.8, stroke_col, a_stroke);
		float a = max(a_vig, a_stroke) * (0.62 + 0.38 * (0.5 + 0.5 * beat)) * k * inside_band;
		COLOR = vec4(col, clamp(a, 0.0, max_alpha));
	}
}
