shader_type canvas_item;
render_mode blend_mix;

// STYXBORN razor-tapered calligraphic crescent slash smear (Hades-style).
// Quad is centred on the swing circle; local +X is the facing direction (rotate the node).
// Layers (back to front): crisp dark-ink speed-lines in the wake -> smooth cel-banded god-colour
// crescent body -> blinding white-hot leading edge (HDR >= 1.45, so bloom kisses only the blade).
// The thickness profile is a pure analytic taper (razor tip -> bold belly -> feathered ink tail);
// there is deliberately NO noise on the outline, so the silhouette is always a clean blade.

uniform float progress : hint_range(0.0, 1.0) = 0.4;
uniform vec4 god_tint : source_color = vec4(1.0, 0.55, 0.12, 1.0);
uniform float arc_degrees : hint_range(20.0, 300.0) = 170.0;
uniform float side : hint_range(-1.0, 1.0) = 1.0;
uniform float radius : hint_range(0.2, 0.9) = 0.6;
uniform float band_width : hint_range(0.04, 0.5) = 0.11;
uniform float core_intensity : hint_range(1.35, 3.0) = 1.55;
uniform float core_width : hint_range(0.05, 0.9) = 0.12;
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

	// The head sweeps out fast then eases; the tail is erased behind it until the crescent collapses.
	float sweep = clamp(progress / 0.55, 0.0, 1.0);
	float head = 1.0 - pow(1.0 - sweep, 2.6);
	float tail = head * smoothstep(0.3, 1.0, progress);
	float span = max(head - tail, 0.0001);
	float v = (u - tail) / span;
	float vc = clamp(v, 0.0, 1.0);
	float in_win = step(0.0, v) * step(v, 1.0) * step(0.015, span);

	// Analytic razor taper: needle tips at both ends, thin belly; outer edge razor-sharp, wake extends inward.
	float env = sin(PI_C * pow(vc, 0.85));
	env = pow(max(env, 0.0), 0.9);
	float w = band_width * env;
	float r_out = radius + w * 0.1;
	float r_in = radius - w * 0.9;
	float inside = 1.0 - smoothstep(-0.0015, 0.0035, r - r_out);

	// cross-band coordinate: 0 = trailing inner edge (transparent), 1 = leading outer edge
	float c = clamp((r - r_in) / max(r_out - r_in, 0.0001), 0.0, 1.0);

	vec3 tint = god_tint.rgb;
	float lum_t = dot(tint, vec3(0.299, 0.587, 0.114));
	vec3 sat = clamp(mix(vec3(lum_t), tint, 1.18), 0.0, 1.0);
	vec3 col = mix(sat * 0.7, sat * 1.15, smoothstep(0.0, 0.8, c));
	col = mix(col, mix(sat, vec3(1.0, 0.95, 0.85), 0.45) * 1.2, smoothstep(0.6, 0.88, c));

	// translucent wake: smooth god-colour gradient fading to 0 alpha toward the inner radius
	float a_wake = pow(smoothstep(0.0, 0.92, c), 1.5) * 0.62;

	// razor white-hot HDR leading edge (thin ~12 % of the band), crisp
	float hot_lo = 1.0 - core_width;
	float hot = smoothstep(hot_lo - 0.02, hot_lo + 0.03, c) * smoothstep(0.02, 0.2, vc);
	col = mix(col, vec3(core_intensity), hot);

	float life = 1.0 - smoothstep(0.7, 1.0, progress);
	float a_band = inside * max(a_wake, hot) * life * in_win * mix(0.35, 1.0, smoothstep(0.0, 0.3, vc));

	// crisp thin dark-ink speed-lines trailing along the wake
	float a_ink = 0.0;
	float q = (r - (radius - 0.2)) / 0.34;
	if (ink_streaks > 0.001 && q > 0.0 && q < 1.0 && u > 0.0 && u < head) {
		float lanes = 12.0;
		float lid = floor(q * lanes);
		float lf = fract(q * lanes);
		float hl = hash11(lid + seed * 7.0);
		float hs = hash11(lid * 1.7 + seed * 3.0 + 4.0);
		float len = mix(0.18, 0.55, hs);
		float u_end = head - 0.04 - 0.14 * hl;
		float u_start = u_end - len;
		float along = smoothstep(u_start, u_start + 0.12, u) * (1.0 - smoothstep(u_end - 0.025, u_end, u));
		float thick = mix(0.04, 0.09, hl) * along;
		float line = 1.0 - smoothstep(thick, thick + 0.03, abs(lf - 0.5));
		float present = step(0.45, hl);
		a_ink = line * present * ink_streaks * 0.85 * (1.0 - smoothstep(0.5, 1.0, progress));
	}

	vec3 ink_col = vec3(0.02, 0.0, 0.03);
	vec3 acc = col * a_band + ink_col * a_ink * (1.0 - a_band);
	float acc_a = a_band + a_ink * (1.0 - a_band);
	COLOR = vec4(max(acc / max(acc_a, 0.0001), vec3(0.0)), clamp(acc_a, 0.0, 1.0) * global_alpha * m.a);
}
