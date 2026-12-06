shader_type canvas_item;
// The bake is premultiplied: open water and lava are holes onto the live StyxDepth layer.
render_mode blend_premul_alpha;

// Lit chamber floor. TEXTURE = baked albedo, NORMAL_TEXTURE = baked relief
// (R/G normal, B material: 1.0 flagstone, 0.5 masonry, 0.0 void).

// True when the viewport renders HDR 2D, which hands the shader linear colour.
uniform bool linear_canvas = true;
uniform vec3 grime_tint = vec3(0.55, 0.62, 0.55);
uniform float grime_amount : hint_range(0.0, 1.0) = 0.6;
uniform float drift_amount : hint_range(0.0, 0.6) = 0.26;
uniform float key_strength : hint_range(0.0, 1.0) = 0.30;
uniform float relief_gain : hint_range(0.0, 4.0) = 1.45;
uniform float spec_strength : hint_range(0.0, 1.0) = 0.18;
uniform vec3 seam_glow = vec3(0.0);

varying vec2 world_pos;
varying float material;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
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
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + 1.0), u.x), u.y);
}

void fragment() {
	vec4 base = COLOR;
	vec3 data = texture(NORMAL_TEXTURE, UV).rgb;
	material = data.b;
	// Translucent paint over open void was decoded while premultiplied. Decode it straight.
	if (linear_canvas && base.a > 0.004 && base.a < 0.995) {
		vec3 encoded = mix(base.rgb * 12.92, 1.055 * pow(max(base.rgb, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055,
				step(vec3(0.0031308), base.rgb));
		vec3 straight = clamp(encoded / base.a, 0.0, 1.0);
		base.rgb = mix(straight / 12.92, pow((straight + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), straight)) * base.a;
	}

	float flags = smoothstep(0.72, 0.95, data.b);
	float solid = smoothstep(0.18, 0.42, data.b);
	// World-space weathering. Two rotated octaves never line up with the flag grid.
	float broad = vnoise(world_pos / 287.0);
	float stain = vnoise(mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * world_pos / 93.0 + 17.0);
	float speck = vnoise(mat2(vec2(0.28, -0.96), vec2(0.96, 0.28)) * world_pos / 19.0 + 5.0);
	float grime = smoothstep(0.50, 0.80, broad * 0.60 + stain * 0.40) * solid;
	base.rgb *= mix(vec3(1.0), grime_tint, grime * grime_amount);
	base.rgb *= 1.0 + (stain - 0.5) * drift_amount * flags;

	vec2 grain_at = world_pos / 7.5;
	vec2 grain = vec2(vnoise(grain_at + vec2(0.5, 0.0)) - vnoise(grain_at - vec2(0.5, 0.0)),
			vnoise(grain_at + vec2(0.0, 0.5)) - vnoise(grain_at - vec2(0.0, 0.5)));
	vec2 encoded_normal = data.rg + vec2(-grain.x, grain.y) * 0.085 * flags;
	NORMAL_MAP = vec3(encoded_normal, 1.0);

	// A fixed cool key from the upper left keeps the bevels readable between light pools.
	vec2 tilt = vec2(encoded_normal.x * 2.0 - 1.0, 1.0 - encoded_normal.y * 2.0);
	float facing = dot(vec3(tilt, sqrt(max(0.0, 1.0 - dot(tilt, tilt)))), vec3(-0.54, -0.63, 0.557)) - 0.557;
	base.rgb *= max(0.0, 1.0 + facing * key_strength * solid);

	// Edge wear: chipped arrises catch a paler, drier stone.
	float worn = smoothstep(0.24, 0.58, length(tilt)) * smoothstep(0.56, 0.78, speck) * flags;
	base.rgb += base.rgb * worn * 0.50;

	float heat = smoothstep(0.16, 0.42, base.r - base.g * 1.7) * solid;
	base.rgb += seam_glow * heat * (0.65 + 0.35 * sin(TIME * 1.9 + broad * 23.0 + world_pos.x * 0.011));
	COLOR = base;
}

void light() {
	float flat_ndl = max(LIGHT_DIRECTION.z, 0.0);
	float ndl = max(dot(NORMAL, LIGHT_DIRECTION), 0.0);
	// The signed difference from a flat flag rakes both the lit and the shaded side of a bevel.
	float diffuse = max(0.16 + 0.42 * flat_ndl + (ndl - flat_ndl) * relief_gain, -0.18);
	vec3 half_vector = normalize(LIGHT_DIRECTION + vec3(0.0, 0.0, 1.0));
	float arris = clamp((1.0 - NORMAL.z) * 6.0, 0.0, 1.0);
	float spec = pow(max(dot(NORMAL, half_vector), 0.0), 18.0) * arris * spec_strength;
	vec3 lit = COLOR.rgb * diffuse + (COLOR.rgb * 1.6 + 0.014) * spec;
	LIGHT = vec4(LIGHT_COLOR.rgb * LIGHT_ENERGY * lit * smoothstep(0.18, 0.42, material), LIGHT_COLOR.a);
}
