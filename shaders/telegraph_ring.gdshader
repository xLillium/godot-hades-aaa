shader_type canvas_item;
render_mode blend_mix;

// STYXBORN enemy attack telegraphs + shockwave rings. High-contrast by design: a bright HDR
// edge with a dark ink outline stays readable on lava, chasm and swarm VFX alike.
// shape 0 = circular AoE, 1 = cone / fan (+X facing), 2 = lane (+X), 3 = expanding shockwave.
// burst = true turns shapes 0..2 into an advancing front (tide wave / blade rift) instead of a fill.

uniform int shape : hint_range(0, 3) = 0;
uniform float progress : hint_range(0.0, 1.0) = 0.5;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform vec4 color : source_color = vec4(1.0, 0.16, 0.06, 1.0);
uniform float arc_degrees : hint_range(10.0, 360.0) = 90.0;
uniform float lane_half_width : hint_range(0.05, 0.9) = 0.28;
uniform float edge_width : hint_range(0.01, 0.12) = 0.045;
uniform float hatch_freq : hint_range(2.0, 40.0) = 14.0;
uniform float fill_alpha : hint_range(0.0, 1.0) = 0.28;
uniform float max_alpha : hint_range(0.1, 1.0) = 0.7;
// shape 3 only: how white-hot the ring's centre line burns (1 = comic shockwave, ~0 = quiet floor aura)
uniform float core_white : hint_range(0.0, 1.0) = 1.0;
uniform bool burst = false;
uniform float seed : hint_range(0.0, 64.0) = 2.0;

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
	float prog = clamp(progress, 0.0, 1.0);

	if (shape == 3) {
		// expanding comic-ink shockwave ring
		float ease_r = 1.0 - pow(1.0 - prog, 2.2);
		vec2 dir = p / max(r, 0.0001);
		float spikes = (vnoise(dir * 2.6 + vec2(seed, seed * 1.7)) - 0.5) * 0.14 * (1.0 - prog);
		float ring_r = mix(0.1, 0.9, ease_r) + spikes;
		float thick = mix(0.16, 0.03, ease_r);
		float ring = 1.0 - smoothstep(0.0, thick, abs(r - ring_r));
		float core_ring = 1.0 - smoothstep(0.0, thick * 0.38, abs(r - ring_r));
		float outline = (1.0 - smoothstep(0.0, 0.03, r - ring_r - thick * 0.9)) * step(ring_r + thick * 0.9, r);
		float disc = (1.0 - smoothstep(ring_r - 0.06, ring_r, r)) * pow(1.0 - prog, 3.0) * 0.38;
		float life = (1.0 - smoothstep(0.55, 1.0, prog)) * fade;
		vec3 ring_col = color.rgb * 1.15;
		vec3 col = mix(ring_col, vec3(1.0, 0.96, 0.88) * 1.5, core_ring * core_white);
		col = mix(col, color.rgb * 0.9, disc * (1.0 - ring));
		float a_main = clamp(ring * 0.9 + disc, 0.0, 1.0) * life;
		float a_ink = outline * 0.75 * life;
		vec3 acc = vec3(0.02, 0.0, 0.03) * a_ink;
		float acc_a = a_ink;
		acc = col * a_main + acc * (1.0 - a_main);
		acc_a = a_main + acc_a * (1.0 - a_main);
		COLOR = vec4(max(acc / max(acc_a, 0.0001), vec3(0.0)), clamp(acc_a, 0.0, 1.0) * m.a);
	} else {
		float s = 0.0;
		float d = 0.0;
		if (shape == 0) {
			d = r - 0.96;
			s = r / 0.96;
		} else if (shape == 1) {
			float half_arc = radians(arc_degrees) * 0.5;
			float ang = 0.0;
			if (r > 0.002) {
				ang = abs(atan(p.y, p.x));
			}
			d = max(r - 0.96, (ang - half_arc) * r);
			s = r / 0.96;
		} else {
			d = max(max(-p.x, p.x - 0.96), abs(p.y) - lane_half_width);
			s = clamp(p.x / 0.96, 0.0, 1.0);
		}
		float inside = 1.0 - smoothstep(-0.004, 0.004, d);
		float rim_in = 1.0 - smoothstep(0.0, edge_width, abs(d + edge_width * 0.5));
		float outline = (1.0 - smoothstep(0.0, 0.035, d)) * (1.0 - inside);
		vec3 hot = mix(color.rgb, vec3(1.0, 0.9, 0.72), 0.55) * 1.4;
		vec3 col;
		float a_main;
		float a_ink;
		if (burst) {
			float front = exp(-pow((s - prog) / 0.1, 2.0));
			float wake = smoothstep(prog - 0.55, prog, s) * step(s, prog);
			float life = pow(1.0 - prog, 1.1) * fade;
			float body = clamp(front + wake * 0.45, 0.0, 1.0) * inside;
			col = mix(color.rgb * 1.1, hot, clamp(front, 0.0, 1.0));
			a_main = clamp(body * 0.95 + rim_in * 0.5 * life, 0.0, 1.0) * life;
			a_ink = outline * 0.6 * life;
		} else {
			float fill = inside * step(s, prog);
			float hatch = step(0.5, fract((p.x + p.y) * hatch_freq * 0.5 - TIME * 0.7));
			float pulse = 0.85 + 0.15 * sin(TIME * 10.0 + prog * 6.0);
			float a_zone = inside * fill_alpha * mix(0.6, 1.0, hatch);
			float a_fill = fill * min(fill_alpha * 1.6, max_alpha) * mix(0.8, 1.0, hatch);
			float front = inside * (1.0 - smoothstep(0.0, 0.035, abs(s - prog)));
			float flash = smoothstep(0.9, 1.0, prog);
			float edge_k = max(rim_in, front);
			col = mix(color.rgb * 1.1, hot * pulse, edge_k);
			col = mix(col, vec3(1.6, 1.45, 1.2), flash * edge_k);
			a_main = max(min(max(a_zone, a_fill), max_alpha), max(rim_in * 0.96, front * 0.9)) * fade;
			a_ink = outline * 0.8 * fade;
		}
		vec3 acc = vec3(0.02, 0.0, 0.03) * a_ink;
		float acc_a = a_ink;
		acc = col * a_main + acc * (1.0 - a_main);
		acc_a = a_main + acc_a * (1.0 - a_main);
		COLOR = vec4(max(acc / max(acc_a, 0.0001), vec3(0.0)), clamp(acc_a, 0.0, 1.0) * m.a);
	}
}
