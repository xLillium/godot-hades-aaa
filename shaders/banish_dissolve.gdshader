shader_type canvas_item;
render_mode blend_mix;

// STYXBORN death "banish": the sprite burns away from the feet upward through ink-noise,
// leaving a glowing ember edge in the soul colour and an ash-darkened remainder.

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 edge_color : source_color = vec4(0.35, 1.0, 0.7, 1.0);
uniform vec4 ash_color : source_color = vec4(0.05, 0.04, 0.07, 1.0);
uniform float edge_width : hint_range(0.02, 0.4) = 0.12;
uniform float noise_scale : hint_range(1.0, 24.0) = 7.0;
uniform float rise : hint_range(0.0, 1.0) = 0.45;
uniform float hdr_edge : hint_range(1.0, 3.0) = 1.7;
uniform float seed : hint_range(0.0, 64.0) = 3.0;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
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

float fbm(vec2 p) {
	float amp = 0.5;
	float sum = 0.0;
	for (int i = 0; i < 4; i++) {
		sum += amp * vnoise(p);
		p = p * 2.03 + vec2(17.0, 9.0);
		amp *= 0.5;
	}
	return sum / 0.9375;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float t = clamp(progress, 0.0, 1.0);
	float n = clamp(fbm(UV * noise_scale + vec2(seed, seed * 0.37)), 0.0, 1.0);
	// field: 0 at the feet (burns first) to 1 at the crown, perturbed by ink noise
	float height = clamp(1.0 - UV.y, 0.0, 1.0);
	float field = mix(n, height, rise);
	float cut = t * (1.0 + edge_width) - edge_width;
	float m = field - cut;                       // < 0 : already banished
	float alive = smoothstep(0.0, 0.012, m);
	float edge = (1.0 - smoothstep(0.0, edge_width, m)) * alive;
	float hot = (1.0 - smoothstep(0.0, edge_width * 0.4, m)) * alive;

	vec3 body = mix(tex.rgb, ash_color.rgb, clamp(t * 0.55 + edge * 0.35, 0.0, 1.0));
	vec3 glow = edge_color.rgb * hdr_edge;
	vec3 rgb = mix(body, glow, edge);
	rgb = mix(rgb, vec3(hdr_edge), hot * 0.55);
	float a = tex.a * alive;
	COLOR = vec4(max(rgb, vec3(0.0)), clamp(a, 0.0, 1.0) * v_modulate.a);
}
