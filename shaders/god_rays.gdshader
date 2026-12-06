shader_type canvas_item;
render_mode blend_add, unshaded;

// STYXBORN volumetric-feel light shafts: slanted soft beams that breathe slowly, with dust motes
// that only sparkle while they drift through a beam. One additive quad per chamber.

uniform vec3 warm_color : source_color = vec3(1.0, 0.84, 0.50);
uniform vec3 cool_color : source_color = vec3(0.42, 0.95, 0.88);
uniform float intensity : hint_range(0.0, 1.0) = 0.16;
// Horizontal travel of a beam per unit of height.
uniform float slant : hint_range(-1.5, 1.5) = 0.55;
uniform float beam_count : hint_range(2.0, 24.0) = 8.0;
uniform float mote_amount : hint_range(0.0, 1.0) = 0.7;
uniform vec2 quad_size = vec2(2000.0, 1300.0);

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
	float t = TIME;
	float lane = UV.x * quad_size.x / quad_size.y + (UV.y - 0.5) * slant;
	float wide = vnoise(vec2(lane * beam_count * 0.62 + t * 0.035, 3.0));
	float thin = vnoise(vec2(lane * beam_count * 1.9 - t * 0.052, 11.0));
	float beam = smoothstep(0.52, 0.86, wide) * (0.62 + 0.38 * thin) + smoothstep(0.72, 0.95, thin) * 0.28;
	// Enter from above, die out before the floor edge.
	float fall = smoothstep(0.0, 0.26, UV.y) * (1.0 - smoothstep(0.55, 0.96, UV.y));
	float sides = smoothstep(0.0, 0.22, UV.x) * smoothstep(0.0, 0.22, 1.0 - UV.x);
	float envelope = beam * fall * sides;

	vec2 drift = UV * quad_size / 46.0 + vec2(t * 0.11, -t * 0.19);
	vec2 id = floor(drift);
	vec2 at = vec2(hash21(id), hash21(id + 37.0)) * 0.7 + 0.15;
	at += vec2(sin(t * 0.7 + id.y), cos(t * 0.6 + id.x)) * 0.08;
	float twinkle = 0.55 + 0.45 * sin(t * 2.1 + hash21(id + 9.0) * 6.28);
	float mote = (1.0 - smoothstep(0.015, 0.060, distance(fract(drift), at)))
			* step(0.78, hash21(id + 71.0)) * twinkle;

	vec3 tint = mix(cool_color, warm_color, smoothstep(0.22, 0.78, UV.x + 0.18 * (wide - 0.5)));
	COLOR = vec4(tint * (envelope + mote * smoothstep(0.08, 0.45, envelope) * mote_amount * 3.2), intensity);
}
