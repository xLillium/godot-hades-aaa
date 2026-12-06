shader_type canvas_item;
render_mode blend_mix, unshaded;

// STYXBORN rising pit vapour: flat translucent tongues of mist that curl upward out of a chasm
// (UV.y = 1 is the mouth of the pit). Used for Styx emerald mist and volcanic heat wisps.

uniform vec3 body_color : source_color = vec3(0.18, 0.85, 0.62);
uniform vec3 crest_color : source_color = vec3(0.68, 1.0, 0.82);
uniform float opacity : hint_range(0.0, 1.0) = 0.34;
uniform float rise_speed : hint_range(0.0, 2.0) = 0.30;
uniform float tongues : hint_range(1.0, 8.0) = 3.4;
uniform float seed : hint_range(0.0, 64.0) = 0.0;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + 1.0), u.x), u.y);
}

void fragment() {
	float t = TIME * rise_speed;
	float rise = 1.0 - UV.y;
	float curl = (vnoise(vec2(UV.y * 3.1 + t * 1.4, seed)) - 0.5) * 0.34 * rise
			+ sin(UV.y * 8.0 + t * 3.0 + seed) * 0.035;
	vec2 p = vec2((UV.x + curl) * tongues + seed, UV.y * 1.7 + t);
	float n = vnoise(p) * 0.68 + vnoise(p * 2.3 + vec2(0.0, t * 0.9) + 11.0) * 0.32;
	float shape = smoothstep(0.38 + rise * 0.18, 0.62 + rise * 0.18, n);
	float sides = smoothstep(0.0, 0.30, UV.x) * smoothstep(0.0, 0.30, 1.0 - UV.x);
	float ends = smoothstep(0.0, 0.52, UV.y) * smoothstep(0.0, 0.20, 1.0 - UV.y);
	// A wide, gentle crest: pale hotspots would pull the eye away from the fight.
	float core = smoothstep(0.60, 0.86, n);
	COLOR = vec4(mix(body_color, crest_color, core), (shape * 0.72 + core * 0.28) * sides * ends * opacity);
}
