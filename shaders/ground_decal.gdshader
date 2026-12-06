shader_type canvas_item;
render_mode blend_mix;

// STYXBORN interactive ground decals, painted procedurally on a square quad.
// kind 0 = scorch (star-fracture cracks + translucent charcoal ash flecks),
// kind 1 = dash trail (+X ash streak), kind 2 = floor crack (inked star fracture),
// kind 3 = bloodstone (dark-crimson ink spatter flecks).
// Decals are deliberately sparse, soft and dark-stone toned (peak alpha <= 0.48 for cracks), never opaque
// discs or harsh black spikes: telegraphs, pillars, urns and actors always read.

uniform int kind : hint_range(0, 3) = 0;
uniform vec4 tint : source_color = vec4(1.0, 0.45, 0.1, 1.0);
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float seed : hint_range(0.0, 64.0) = 1.0;
uniform float glow : hint_range(0.0, 1.0) = 0.6;

const float TAU_C = 6.2831853;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float hash11(float p) {
	float q = fract(p * 0.1031);
	q *= q + 33.33;
	q *= q + q;
	return fract(q);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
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

// Crisp inked star fracture: `rays` jagged cracks radiating from the centre, tapering to nothing.
// Returns the line mask; `core` receives a thinner hairline mask for the hot ember seam.
float star_cracks(vec2 p, float rays, float reach, float width, out float core) {
	float line = 0.0;
	core = 0.0;
	for (int i = 0; i < 9; i++) {
		float fi = float(i);
		if (fi >= rays) {
			break;
		}
		float h = hash11(fi * 3.17 + seed * 1.91);
		float ang = (fi + (h - 0.5) * 0.7) / rays * TAU_C;
		vec2 d = vec2(cos(ang), sin(ang));
		vec2 n = vec2(-d.y, d.x);
		float along = dot(p, d);
		float len = reach * mix(0.55, 1.0, hash11(fi * 5.3 + seed));
		float jitter = (vnoise(vec2(along * 7.0 + fi * 11.0, seed + fi)) - 0.5) * 0.07;
		float perp = abs(dot(p, n) + jitter);
		float taper = clamp(1.0 - along / len, 0.0, 1.0);
		float wd = width * (0.35 + 0.65 * taper);
		float on = step(0.0, along) * step(along, len);
		float l = (1.0 - smoothstep(wd, wd + 0.012, perp)) * on;
		line = max(line, l);
		core = max(core, (1.0 - smoothstep(wd * 0.35, wd * 0.35 + 0.008, perp)) * on * taper);
	}
	return line;
}

// Elongated radial ink flecks (spatter): returns coverage.
float spatter(vec2 p, float count, float reach, float size) {
	float cover = 0.0;
	for (int i = 0; i < 14; i++) {
		float fi = float(i);
		if (fi >= count) {
			break;
		}
		float h1 = hash11(fi * 2.31 + seed * 1.37);
		float h2 = hash11(fi * 4.77 + seed * 2.11);
		float h3 = hash11(fi * 7.13 + seed * 0.73);
		float ang = (fi / count + h1 * 0.18) * TAU_C;
		vec2 d = vec2(cos(ang), sin(ang));
		float dist = reach * (0.2 + 0.8 * h2);
		vec2 q = p - d * dist;
		float along = dot(q, d);
		float perp = dot(q, vec2(-d.y, d.x));
		float s = size * mix(0.35, 1.0, h3) * (1.0 - 0.45 * dist / reach);
		float e = length(vec2(along / (s * 2.2), perp / s));
		cover = max(cover, 1.0 - smoothstep(0.85, 1.0, e));
	}
	return cover;
}

void fragment() {
	vec4 m = COLOR;
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	vec3 col = vec3(0.0);
	float a = 0.0;
	float edge_mask = 1.0 - smoothstep(0.82, 0.98, r);

	if (kind == 0) {
		// star-fracture + translucent charcoal ash flecks; the centre is faintly smudged, never a disc
		float core = 0.0;
		float cr = star_cracks(p, 5.0, 0.72, 0.014, core);
		float ash = spatter(p, 14.0, 0.7, 0.07);
		float smudge = (1.0 - smoothstep(0.0, 0.5, r)) * (0.5 + 0.5 * vnoise(p * 3.5 + vec2(seed))) * 0.16;
		vec3 ink = vec3(0.10, 0.085, 0.095);
		vec3 ash_col = vec3(0.12, 0.11, 0.12);
		vec3 base = mix(ash_col, ink, cr);
		float a_ash = clamp(ash * 0.42 + smudge, 0.0, 0.42);
		float a_crack = cr * 0.46;
		a = clamp(max(a_ash, a_crack), 0.0, 0.48) * edge_mask;
		col = mix(base, tint.rgb * 1.3, core * glow * 0.8);
		a = max(a, core * glow * 0.4 * edge_mask);
	} else if (kind == 1) {
		// elongated charcoal streak along +X, tapering at both ends, dotted with ink flecks
		float lx = p.x;
		float env = pow(clamp(1.0 - abs(lx), 0.0, 1.0), 0.7);
		float wob = (vnoise(vec2(lx * 6.0 + seed, seed)) - 0.5) * 0.14;
		float band = 1.0 - smoothstep(0.0, 0.07 + 0.16 * env, abs(p.y - wob) / max(env, 0.05) * 0.5);
		float wisps = smoothstep(0.35, 0.85, vnoise(vec2(lx * 14.0 + seed, p.y * 9.0)));
		float line = (1.0 - smoothstep(0.0, 0.012, abs(p.y - wob))) * env;
		vec3 ash_col = vec3(0.07, 0.065, 0.08);
		col = mix(ash_col, tint.rgb * 1.1, line * 0.45 * glow);
		a = clamp(band * (0.18 + wisps * 0.16) * env + line * 0.4, 0.0, 0.4);
	} else if (kind == 2) {
		// inked star-fracture cracks with a delicate hairline web; ember seam only at the core
		float core = 0.0;
		float cr = star_cracks(p, 6.0, 0.74, 0.016, core);
		float core2 = 0.0;
		float cr2 = star_cracks(p * 1.9 + vec2(0.13, -0.07), 4.0, 0.8, 0.007, core2) * (1.0 - smoothstep(0.1, 0.5, r)) * 0.5;
		vec3 ink = vec3(0.09, 0.08, 0.09);
		col = mix(ink, tint.rgb * 1.1, core * glow * 0.5);
		a = clamp(max(cr * 0.46, cr2 * 0.9), 0.0, 0.48) * edge_mask;
	} else {
		// bloodstone: small ink pool + radial dark-crimson spatter flecks with a thin ink rim
		float pool = 1.0 - smoothstep(0.07, 0.1 + 0.04 * vnoise(p * 6.0 + vec2(seed)), r);
		float flecks = spatter(p, 14.0, 0.8, 0.055);
		float m_all = max(pool, flecks);
		float rim = clamp(m_all, 0.0, 1.0);
		float spec = (1.0 - smoothstep(0.0, 0.03, length(p - vec2(-0.025, -0.025)))) * pool;
		vec3 blood = mix(vec3(0.3, 0.0, 0.035), tint.rgb * 0.8, glow * 0.25);
		vec3 ink = vec3(0.06, 0.0, 0.015);
		col = mix(ink, blood, smoothstep(0.35, 0.85, rim));
		col = mix(col, vec3(1.0, 0.62, 0.58), spec * 0.5);
		a = m_all * 0.7 * edge_mask;
	}
	COLOR = vec4(max(col, vec3(0.0)), clamp(a * fade, 0.0, 1.0) * m.a);
}
