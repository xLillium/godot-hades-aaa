shader_type canvas_item;
render_mode blend_mix;

// STYXBORN signature painted crescent slash-arc smear (Hades-style).
// Quad is centred on the swing origin; local +X is the facing direction (rotate the node).
// Layers: dark ink speed-lines -> thin ink outline -> god-tinted vivid mid-band -> blinding
// white-hot HDR core (>= 1.35 luminance) with a jagged dry-brush taper.

uniform float progress : hint_range(0.0, 1.0) = 0.4;
uniform vec4 god_tint : source_color = vec4(1.0, 0.55, 0.12, 1.0);
uniform float arc_degrees : hint_range(20.0, 300.0) = 150.0;
uniform float side : hint_range(-1.0, 1.0) = 1.0;
uniform float radius : hint_range(0.2, 0.9) = 0.62;
uniform float band_width : hint_range(0.04, 0.5) = 0.26;
uniform float core_intensity : hint_range(1.35, 3.0) = 1.55;
uniform float core_width : hint_range(0.05, 0.9) = 0.34;
uniform float jaggedness : hint_range(0.0, 1.0) = 0.4;
uniform float ink_streaks : hint_range(0.0, 1.0) = 1.0;
uniform float seed : hint_range(0.0, 64.0) = 1.0;
uniform float global_alpha : hint_range(0.0, 1.0) = 1.0;

const float PI_C = 3.14159265;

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
	vec4 m = COLOR;
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float arc = radians(arc_degrees);
	float ang = 0.0;
	if (r > 0.002) {
		ang = atan(p.y * side, p.x);
	}
	float u = ang / max(arc, 0.01) + 0.5;

	// head sweeps out fast then eases; tail is erased behind it until the crescent collapses
	float sweep = clamp(progress / 0.6, 0.0, 1.0);
	float head = 1.0 - pow(1.0 - sweep, 2.6);
	float tail = head * smoothstep(0.3, 1.0, progress);
	float span = max(head - tail, 0.0001);
	float v = (u - tail) / span;
	float vc = clamp(v, 0.0, 1.0);
	float in_win = step(0.0, v) * step(v, 1.0) * step(0.015, span);

	// brush taper: thin tail, fat shoulder, sharp curled head tip
	float env = 1.25 * pow(vc, 0.55) * (1.0 - pow(vc, 7.0));
	float jag = (vnoise(vec2(u * 46.0 * (arc / 2.6) + seed * 3.1, seed)) - 0.5) * jaggedness * band_width * 0.9 * env;
	float w = band_width * env;
	float r_out = radius + w * 0.62 + jag;
	float r_in = radius - w * 0.38 - jag * 0.5;
	float sd = max(r - r_out, r_in - r);
	float inside = 1.0 - smoothstep(0.0, 0.010, sd);

	// cross-band coordinate for tinted mid-band and white-hot core
	float c = clamp((r - r_in) / max(r_out - r_in, 0.0001), 0.0, 1.0);
	float k = clamp(abs(c - 0.55) * 2.0, 0.0, 1.0);
	float core = 1.0 - smoothstep(core_width * 0.55, core_width, k);
	core *= mix(0.4, 1.0, pow(vc, 1.6));

	vec3 tint = god_tint.rgb;
	vec3 edge_col = tint * 0.6;
	vec3 mid_col = tint * 1.25 + vec3(0.05);
	vec3 col = mix(edge_col, mid_col, 1.0 - smoothstep(0.3, 1.0, k));
	col = mix(col, vec3(core_intensity), core);

	// dry-brush bristles near the tail
	float hair = vnoise(vec2(r * 95.0, seed + u * 2.0));
	float dry = mix(1.0, smoothstep(0.18, 0.7, hair + 0.35), (1.0 - vc) * jaggedness * 0.9);
	float life = 1.0 - smoothstep(0.78, 1.0, progress);
	float a_band = inside * dry * life * in_win * mix(0.55, 1.0, smoothstep(0.0, 0.35, vc));

	// thin ink outline just outside the band
	float outline = (1.0 - smoothstep(0.0, 0.016, sd - 0.006)) * (1.0 - inside);
	float a_ink = outline * 0.9 * life * in_win;

	// dark ink speed-line streaks trailing behind the head on the outer side
	float lanes = 10.0;
	float q = (r - (radius + 0.05)) / 0.5;
	if (ink_streaks > 0.001 && q > 0.0 && q < 1.0) {
		float lane = floor(q * lanes);
		float lf = fract(q * lanes);
		float hl = hash11(lane + seed * 7.0);
		float hs = hash11(lane * 1.7 + seed * 3.0 + 4.0);
		float thick = mix(0.12, 0.27, hl);
		float line = 1.0 - smoothstep(thick, thick + 0.05, abs(lf - 0.5));
		float len = mix(0.2, 0.62, hs);
		float u_end = head - 0.03 - 0.12 * hl;
		float u_start = u_end - len;
		float along = smoothstep(u_start, u_start + 0.10, u) * (1.0 - smoothstep(u_end - 0.03, u_end, u));
		float present = step(0.34, hl);
		float streak = line * along * present * ink_streaks * (1.0 - smoothstep(0.6, 1.0, progress));
		a_ink = max(a_ink, streak * 0.95);
	}

	vec3 ink_col = vec3(0.025, 0.0, 0.035);
	vec3 acc = ink_col * a_ink;
	float acc_a = a_ink;
	acc = col * a_band + acc * (1.0 - a_band);
	acc_a = a_band + acc_a * (1.0 - a_band);
	COLOR = vec4(max(acc / max(acc_a, 0.0001), vec3(0.0)), clamp(acc_a, 0.0, 1.0) * global_alpha * m.a);
}
