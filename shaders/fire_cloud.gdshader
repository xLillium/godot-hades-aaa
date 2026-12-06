shader_type canvas_item;
render_mode blend_mix;

// STYXBORN cel-shaded painterly fire cloud (Hades / Sakurai explosion look).
// A bounded cluster of overlapping circular puffs fused into ONE lumpy cloud silhouette with a single
// dark-ink outline; inside, each puff owns a cel-shaded patch (yellow lit crescent -> orange body ->
// red shade) separated by thin ink seams, topped by a white-gold HDR core that burns out early and by
// dark-ink smoke curls that rise late. Everything lives inside the quad (max radius 0.95), never a beam.
// mode 0 = explosion (filled cloud), mode 1 = nova (hollow ring of puffs travelling outward).

uniform int mode : hint_range(0, 1) = 0;
uniform float progress : hint_range(0.0, 1.0) = 0.3;
uniform vec4 tint : source_color = vec4(1.0, 0.55, 0.12, 1.0);
uniform float seed : hint_range(0.0, 64.0) = 1.0;
uniform float intensity : hint_range(0.2, 2.0) = 1.0;

const float TAU_C = 6.2831853;
const int PUFFS = 12;
const int FIRE_PUFFS = 8;

float hash11(float p) {
	float q = fract(p * 0.1031);
	q *= q + 33.33;
	q *= q + q;
	return fract(q);
}

void fragment() {
	vec4 m = COLOR;
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float prog = clamp(progress, 0.0, 1.0);
	float grow = 1.0 - pow(1.0 - clamp(prog / 0.55, 0.0, 1.0), 2.4);
	float life = 1.0 - smoothstep(0.62, 1.0, prog);
	float heat = 1.0 - smoothstep(0.0, 0.7, prog);

	vec3 hot_body = mix(vec3(1.0, 0.8, 0.2), tint.rgb * 1.2, 0.3);
	vec3 cool_body = mix(vec3(0.95, 0.3, 0.06), tint.rgb, 0.35);
	vec3 body_col = mix(cool_body, hot_body, heat);
	vec3 light_col = mix(vec3(1.0, 0.93, 0.5), vec3(1.0, 0.78, 0.28), 1.0 - heat);
	vec3 shade_col = mix(vec3(0.75, 0.12, 0.04), cool_body * 0.7, 1.0 - heat * 0.5);
	vec3 ink_col = vec3(0.045, 0.02, 0.03);

	// nearest and second-nearest fire puffs (for ownership + seams), nearest smoke puff
	float f1 = 9.0;
	float f2 = 9.0;
	vec2 fc = vec2(0.0);
	float fr = 0.2;
	float s1 = 9.0;
	vec2 sc = vec2(0.0);
	float sr = 0.2;

	for (int i = 0; i < PUFFS; i++) {
		float fi = float(i);
		float h1 = hash11(fi * 1.71 + seed * 2.3);
		float h2 = hash11(fi * 3.93 + seed * 1.1);
		float h3 = hash11(fi * 6.37 + seed * 0.7);
		bool smoke = i >= FIRE_PUFFS;
		float ang = (fi / float(PUFFS) + h1 * 0.2) * TAU_C;
		vec2 d = vec2(cos(ang), sin(ang));
		float dist;
		float rad;
		if (mode == 1) {
			dist = mix(0.12, 0.62, grow) * (0.92 + 0.16 * h2) * (smoke ? 1.12 : 1.0);
			rad = mix(0.12, 0.2, h3) * (1.0 - 0.3 * prog) * (smoke ? 0.9 : 1.0);
		} else if (smoke) {
			dist = mix(0.1, 0.6, grow) * (0.55 + 0.45 * h2);
			rad = mix(0.17, 0.28, h3) * mix(0.6, 1.0, grow);
		} else {
			dist = mix(0.02, 0.38, grow) * (0.2 + 0.8 * h2);
			rad = mix(0.2, 0.38, h3) * mix(0.55, 1.0, grow);
		}
		vec2 c = d * dist + vec2(0.0, -prog * (smoke ? 0.18 : 0.07));
		float sd = length(p - c) - rad;
		if (smoke) {
			if (sd < s1) {
				s1 = sd;
				sc = c;
				sr = rad;
			}
		} else if (sd < f1) {
			f2 = f1;
			f1 = sd;
			fc = c;
			fr = rad;
		} else if (sd < f2) {
			f2 = sd;
		}
	}

	vec3 acc = vec3(0.0);
	float acc_a = 0.0;

	// dark-ink smoke curls (behind the fire): charcoal body, warm lit crescent
	float smoke_life = (mode == 1) ? life : smoothstep(0.1, 0.35, prog) * life;
	float s_ink = (1.0 - smoothstep(0.0, 0.012, s1 - 0.026)) * smoke_life;
	float s_fill = (1.0 - smoothstep(-0.004, 0.006, s1)) * smoke_life;
	float s_lit = 1.0 - smoothstep(-0.003, 0.006, length(p - sc - vec2(-0.28, -0.28) * sr) - sr * 0.6);
	vec3 smoke_col = mix(vec3(0.13, 0.075, 0.095), mix(cool_body * 0.5, vec3(0.3, 0.12, 0.08), 0.5), s_lit);
	acc = ink_col * s_ink;
	acc_a = s_ink;
	acc = smoke_col * s_fill + acc * (1.0 - s_fill);
	acc_a = s_fill + acc_a * (1.0 - s_fill);

	// fire: one fused silhouette outline, per-puff cel patches, thin seams between neighbouring puffs
	float f_ink = (1.0 - smoothstep(0.0, 0.012, f1 - 0.028)) * life;
	float f_fill = (1.0 - smoothstep(-0.004, 0.006, f1)) * life;
	float lit = 1.0 - smoothstep(-0.003, 0.006, length(p - fc - vec2(-0.3, -0.3) * fr) - fr * 0.62);
	float lit_core = 1.0 - smoothstep(-0.003, 0.006, length(p - fc - vec2(-0.36, -0.36) * fr) - fr * 0.3);
	float rimshade = 1.0 - smoothstep(-0.003, 0.006, length(p - fc - vec2(-0.14, -0.14) * fr) - fr * 0.96);
	vec3 fire_col = mix(shade_col, body_col, rimshade);
	fire_col = mix(fire_col, light_col, lit * heat);
	fire_col = mix(fire_col, vec3(1.0, 0.97, 0.7), lit_core * heat * 0.8);
	float seam = (1.0 - smoothstep(0.0, 0.01, abs(f2 - f1) - 0.006)) * step(f2, -0.02) * 0.55;
	fire_col = mix(fire_col, shade_col * 0.55, seam);
	acc = ink_col * f_ink + acc * (1.0 - f_ink);
	acc_a = f_ink + acc_a * (1.0 - f_ink);
	acc = fire_col * f_fill + acc * (1.0 - f_fill);
	acc_a = f_fill + acc_a * (1.0 - f_fill);

	// white-gold HDR core with a ragged star-burst edge; burns out fast (explosion only)
	if (mode == 0) {
		float pa = atan(p.y, p.x);
		float rag = 1.0 + 0.22 * sin(pa * 6.0 + seed) + 0.1 * sin(pa * 11.0 + seed * 2.0);
		float cr = mix(0.14, 0.3, grow) * rag;
		float core = 1.0 - smoothstep(cr * 0.9, cr, length(p + vec2(0.0, prog * 0.05)));
		core *= (1.0 - smoothstep(0.1, 0.45, prog));
		acc = mix(acc, vec3(1.0, 0.97, 0.82) * 1.45 * intensity, core);
		acc_a = max(acc_a, core);
	}

	float bound = 1.0 - smoothstep(0.9, 0.98, length(p));
	COLOR = vec4(max(acc, vec3(0.0)), clamp(acc_a, 0.0, 1.0) * bound * m.a);
}
