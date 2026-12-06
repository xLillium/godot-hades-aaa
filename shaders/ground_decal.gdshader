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
// Isometric flag half-size, so wear can settle into the real floor joints.
const vec2 FLAG_HALF = vec2(82.0, 43.0);

varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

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

// 1.0 inside a joint between flagstones, 0.0 on the open face.
float joint_mask(vec2 at) {
	float sum = at.y / FLAG_HALF.y + 10.0;
	float diff = at.x / FLAG_HALF.x;
	vec2 cell = vec2(sum + diff, sum - diff) * 0.5;
	vec2 edge = (0.5 - abs(fract(cell + 0.5) - 0.5)) * 76.2;
	return 1.0 - smoothstep(1.5, 4.5, min(edge.x, edge.y));
}

// Two or three shallow blade cuts sharing one swing direction.
float gouges(vec2 p) {
	float ang = hash11(seed * 3.31) * TAU_C;
	vec2 q = mat2(vec2(cos(ang), -sin(ang)), vec2(sin(ang), cos(ang))) * p;
	float cut = 0.0;
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float len = mix(0.42, 0.72, hash11(fi * 1.7 + seed));
		float x = q.x + (hash11(fi * 2.9 + seed) - 0.5) * 0.3;
		float y = q.y - (fi - 1.0) * 0.15 - x * x * 0.16;
		float taper = clamp(1.0 - abs(x) / len, 0.0, 1.0);
		cut = max(cut, (1.0 - smoothstep(0.018 * taper, 0.018 * taper + 0.01, abs(y))) * step(0.001, taper));
	}
	return cut;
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
	// Anti-tiling: warp every stamp with world-anchored noise so no two repeats share an outline.
	vec2 warp = vec2(vnoise(world_pos / 31.0 + seed), vnoise(world_pos / 31.0 + 19.0 - seed)) - 0.5;
	if (kind != 1) {
		p += warp * 0.13;
		r = length(p);
	}

	if (kind == 0) {
		// star-fracture + translucent charcoal ash flecks; the centre is faintly smudged, never a disc
		float core = 0.0;
		float cr = star_cracks(p, 5.0, 0.72, 0.014, core);
		float ash = spatter(p, 14.0, 0.7, 0.07);
		float smudge = (1.0 - smoothstep(0.0, 0.5, r)) * (0.5 + 0.5 * vnoise(p * 3.5 + vec2(seed))) * 0.16;
		vec3 ink = vec3(0.10, 0.085, 0.095);
		vec3 ash_col = vec3(0.12, 0.11, 0.12);
		vec3 base = mix(ash_col, ink, cr);
		// Soot licks outward in ragged tongues.
		float tongues = vnoise(vec2(atan(p.y, p.x) * 4.5 + seed * 3.0, r * 2.2));
		float soot = (1.0 - smoothstep(0.18 + 0.46 * tongues, 0.34 + 0.50 * tongues, r)) * 0.24;
		float a_ash = clamp(ash * 0.42 + smudge + soot, 0.0, 0.42);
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
		float cut = hash11(seed * 0.77 + 2.0) > 0.45 ? gouges(p) : 0.0;
		col = mix(ink, tint.rgb * 1.1, core * glow * 0.5);
		a = clamp(max(max(cr, cut) * 0.46, cr2 * 0.9), 0.0, 0.48) * edge_mask;
		// A pale chipped lip on the far side of each fracture reads as carved depth.
		float lip_core = 0.0;
		float lip = star_cracks(p - vec2(0.016, 0.024), 6.0, 0.74, 0.012, lip_core);
		float chip = clamp(lip - cr, 0.0, 1.0) * edge_mask;
		col = mix(col, vec3(0.55, 0.57, 0.52), chip);
		a = max(a, chip * 0.30);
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
	// Weathering: pigment collects in the joints and is scuffed off the high faces.
	float joint = joint_mask(world_pos);
	float scuff = vnoise(world_pos / 13.0 + seed * 7.0) * 0.6 + vnoise(world_pos / 4.7) * 0.4;
	float wear = mix(0.60, 1.0, smoothstep(0.28, 0.62, scuff));
	a = min(a * mix(wear, 1.22, joint), 0.70);
	col *= 1.0 - 0.30 * joint;
	COLOR = vec4(max(col, vec3(0.0)), clamp(a * fade, 0.0, 1.0) * m.a);
}
