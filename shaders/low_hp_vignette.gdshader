shader_type canvas_item;
render_mode blend_mix;

// STYXBORN low-HP crimson pulse vignette. Put on a full-screen ColorRect (mouse_filter ignore).
// The centre stays completely clear so the protagonist, telegraphs and projectiles never lose
// readability; only the screen rim pulses with a lub-dub heartbeat as HP drops.

uniform float hp_ratio : hint_range(0.0, 1.0) = 1.0;
uniform float threshold : hint_range(0.05, 1.0) = 0.4;
uniform float damage_pulse : hint_range(0.0, 1.0) = 0.0;
uniform vec4 crimson : source_color = vec4(0.78, 0.03, 0.07, 1.0);
uniform float max_alpha : hint_range(0.1, 1.0) = 0.72;
uniform float clear_radius : hint_range(0.3, 1.0) = 0.62;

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
	float sev = clamp(1.0 - hp_ratio / max(threshold, 0.05), 0.0, 1.0);
	float dmg = clamp(damage_pulse, 0.0, 1.0);
	float active_k = max(sev, dmg * 0.8);
	if (active_k < 0.002) {
		COLOR = vec4(0.0);
	} else {
		float bpm = mix(64.0, 120.0, sev);
		float ph = fract(TIME * bpm / 60.0);
		float beat = exp(-pow((ph - 0.08) / 0.06, 2.0)) + 0.65 * exp(-pow((ph - 0.3) / 0.07, 2.0));
		vec2 c = (UV - vec2(0.5)) * 2.0;
		float e = length(c);
		float inner = mix(0.98, clear_radius, sev) - beat * 0.07 * sev;
		inner = max(inner, clear_radius * 0.9);
		float v = smoothstep(inner, inner + 0.62, e);
		vec2 dir = c / max(e, 0.0001);
		float brush = vnoise(dir * 3.2 + vec2(e * 2.5 - TIME * 0.35, 0.0));
		float a = pow(v, 1.35) * mix(0.72, 1.12, brush);
		a *= active_k * (0.5 + 0.42 * beat) + dmg * 0.35;
		vec3 col = mix(crimson.rgb * 0.55, crimson.rgb * 1.15, clamp(beat * 0.7 + v * 0.35, 0.0, 1.0));
		col = mix(col, vec3(0.06, 0.0, 0.02), pow(v, 3.0) * 0.55);
		COLOR = vec4(col, clamp(a, 0.0, max_alpha));
	}
}
