shader_type canvas_item;
render_mode blend_mix;

// STYXBORN molten lava / River Styx flow for chasm floors and hazard strips.
// molten = 1.0 -> Asphodel lava (cel-banded orange with dark crust blobs and hot cracks).
// molten = 0.0 -> Styx water (emerald-teal flow with dark ink eddies and pale foam).

uniform float molten : hint_range(0.0, 1.0) = 1.0;
uniform float flow_speed : hint_range(0.0, 2.0) = 0.22;
uniform float uv_scale : hint_range(0.5, 24.0) = 2.6;
uniform vec2 flow_dir = vec2(0.6, 0.25);
uniform vec4 deep_color : source_color = vec4(0.42, 0.04, 0.02, 1.0);
uniform vec4 mid_color : source_color = vec4(0.95, 0.28, 0.04, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.78, 0.18, 1.0);
uniform vec4 styx_deep : source_color = vec4(0.01, 0.07, 0.08, 1.0);
uniform vec4 styx_mid : source_color = vec4(0.03, 0.26, 0.24, 1.0);
uniform vec4 styx_foam : source_color = vec4(0.55, 1.0, 0.85, 1.0);
uniform float crust_amount : hint_range(0.0, 1.0) = 0.55;
uniform float edge_soft : hint_range(0.0, 0.5) = 0.06;
uniform float glow_hdr : hint_range(1.0, 2.5) = 1.25;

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
	for (int i = 0; i < 3; i++) {
		sum += amp * vnoise(p);
		p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.07 + vec2(11.3, 5.7);
		amp *= 0.5;
	}
	return sum / 0.875;
}

void fragment() {
	vec4 m = COLOR;
	float t = TIME * flow_speed;
	vec2 fd = normalize(flow_dir + vec2(0.0001));
	vec2 p = UV * uv_scale;
	// domain-warped flow (two octaves drifting in opposite shear directions)
	vec2 w = vec2(fbm(p * 0.9 + fd * t * 1.3), fbm(p * 0.9 + vec2(5.2, 1.3) - fd * t));
	vec2 q = p + (w - 0.5) * 2.4 + fd * t * 2.0;
	float f1 = fbm(q * 0.8);
	float f2 = fbm(q * 1.7 + vec2(3.1, t * 0.7));

	// cel bands: quantise the flow field into 4 hard painted steps
	float band_f = clamp(f1 * 0.7 + f2 * 0.45, 0.0, 1.0);
	float b0 = smoothstep(0.40, 0.415, band_f);
	float b1 = smoothstep(0.56, 0.575, band_f);
	float b2 = smoothstep(0.73, 0.745, band_f);

	vec3 lava = deep_color.rgb;
	lava = mix(lava, mid_color.rgb, b0);
	lava = mix(lava, mix(mid_color.rgb, hot_color.rgb, 0.55), b1);
	lava = mix(lava, hot_color.rgb * glow_hdr, b2);
	// dark crust islands with a hot rim (reference: lava plate blobs)
	float crust_n = fbm(q * 0.55 + vec2(t * 0.15, 0.0));
	float crust = smoothstep(0.62, 0.635, crust_n) * crust_amount;
	float rim = (smoothstep(0.595, 0.62, crust_n) - smoothstep(0.62, 0.645, crust_n)) * crust_amount;
	lava = mix(lava, vec3(0.04, 0.012, 0.015), crust);
	lava += hot_color.rgb * rim * 1.1 * glow_hdr;

	vec3 styx = styx_deep.rgb;
	styx = mix(styx, styx_mid.rgb, b0);
	styx = mix(styx, styx_mid.rgb * 1.45, b1);
	float foam_line = smoothstep(0.015, 0.0, abs(fract(f2 * 5.0 - t * 1.6) - 0.5) - 0.46) * b1;
	styx = mix(styx, styx_foam.rgb * glow_hdr, clamp(b2 * 0.3 + foam_line * 0.6, 0.0, 1.0));
	styx = mix(styx, styx_deep.rgb * 0.5, crust * 0.8);

	vec3 col = mix(styx, lava, clamp(molten, 0.0, 1.0));
	float edge = 1.0;
	if (edge_soft > 0.001) {
		vec2 e = min(UV, vec2(1.0) - UV);
		edge = smoothstep(0.0, edge_soft, min(e.x, e.y));
	}
	COLOR = vec4(max(col, vec3(0.0)) * m.rgb, edge * m.a);
}
