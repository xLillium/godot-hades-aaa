shader_type canvas_item;
render_mode blend_mix;

// STYXBORN interactive ground decals, painted procedurally on a square quad.
// kind 0 = scorch mark, 1 = dash trail (+X streak), 2 = floor crack, 3 = bloodstone spatter.
// Decals are deliberately low-contrast and darker than any actor so characters always pop.

uniform int kind : hint_range(0, 3) = 0;
uniform vec4 tint : source_color = vec4(1.0, 0.45, 0.1, 1.0);
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float seed : hint_range(0.0, 64.0) = 1.0;
uniform float glow : hint_range(0.0, 1.0) = 0.6;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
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

// returns vec2(F1, F2) distances of a jittered voronoi grid
vec2 voronoi(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = hash22(i + g + vec2(seed));
			float d = length(g + o - f);
			if (d < f1) {
				f2 = f1;
				f1 = d;
			} else if (d < f2) {
				f2 = d;
			}
		}
	}
	return vec2(f1, f2);
}

void fragment() {
	vec4 m = COLOR;
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	vec2 dir = p / max(r, 0.0001);
	vec3 col = vec3(0.0);
	float a = 0.0;

	if (kind == 0) {
		float n = vnoise(dir * 1.6 + vec2(seed)) * 0.5 + vnoise(dir * 4.5 + vec2(seed * 1.3)) * 0.25;
		float edge = 0.62 + n * 0.32;
		float body = 1.0 - smoothstep(edge - 0.05, edge, r);
		float ember = (1.0 - smoothstep(0.0, 0.07, abs(r - edge + 0.03))) * glow;
		float soot = (1.0 - smoothstep(0.0, 1.0, r)) * 0.4;
		vec3 dark = vec3(0.02, 0.012, 0.016);
		col = mix(dark, tint.rgb * 1.25, ember * 0.55);
		a = clamp(body * 0.82 + soot * 0.35 + ember * 0.4, 0.0, 0.9);
	} else if (kind == 1) {
		// elongated streak along +X, tapering at both ends
		float lx = p.x;
		float env = pow(clamp(1.0 - abs(lx), 0.0, 1.0), 0.7);
		float wob = (vnoise(vec2(lx * 6.0 + seed, seed)) - 0.5) * 0.18;
		float band = 1.0 - smoothstep(0.0, 0.08 + 0.2 * env, abs(p.y - wob) / max(env, 0.05) * 0.5);
		float wisps = smoothstep(0.35, 0.85, vnoise(vec2(lx * 14.0 + seed, p.y * 9.0)));
		float core = 1.0 - smoothstep(0.0, 0.05, abs(p.y - wob) * 0.8);
		vec3 dark = vec3(0.03, 0.02, 0.05);
		col = mix(dark, tint.rgb * 1.1, core * 0.5 * glow + wisps * 0.15);
		a = clamp(band * (0.55 + wisps * 0.3) * env, 0.0, 0.75);
	} else if (kind == 2) {
		vec2 vv = voronoi(p * 2.4);
		float line = 1.0 - smoothstep(0.0, 0.07, vv.y - vv.x);
		float mask = 1.0 - smoothstep(0.55, 0.98, r + (vnoise(p * 5.0 + vec2(seed)) - 0.5) * 0.3);
		float hot = (1.0 - smoothstep(0.0, 0.025, vv.y - vv.x)) * glow;
		vec3 dark = vec3(0.015, 0.01, 0.015);
		col = mix(dark, tint.rgb * 1.2, hot * 0.7);
		a = clamp(line * mask * 0.85, 0.0, 0.9);
	} else {
		// bloodstone: central pool + radial droplets, with a cel highlight
		float pool = 1.0 - smoothstep(0.16, 0.2 + 0.05 * vnoise(dir * 2.0 + vec2(seed)), r);
		float drops = 0.0;
		vec2 gp = p * 5.0;
		vec2 gi = floor(gp);
		vec2 gf = fract(gp) - vec2(0.5);
		vec2 o = (hash22(gi + vec2(seed)) - vec2(0.5)) * 0.5;
		float rnd = hash21(gi + vec2(seed * 2.0));
		float rad = mix(0.05, 0.19, rnd) * (1.0 - smoothstep(0.35, 1.0, r));
		drops = (1.0 - smoothstep(rad * 0.8, rad, length(gf - o))) * step(0.3, rnd);
		float m_all = clamp(pool + drops, 0.0, 1.0);
		float spec = (1.0 - smoothstep(0.0, 0.05, length(p - vec2(-0.05, -0.05)))) * pool;
		vec3 blood = mix(vec3(0.34, 0.0, 0.03), tint.rgb * 0.9, glow * 0.4);
		col = mix(blood, vec3(1.0, 0.7, 0.65), spec * 0.6);
		a = m_all * 0.88;
	}
	COLOR = vec4(max(col, vec3(0.0)), clamp(a * fade, 0.0, 1.0) * m.a);
}
