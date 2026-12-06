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
// Pale chipping on the arrises; low values keep joints quiet under the fighters.
uniform float wear_amount : hint_range(0.0, 1.0) = 0.50;
// Value hierarchy: the walkable albedo of the biome and the falloff toward the arena rim.
uniform vec3 floor_tint = vec3(1.0);
uniform float rim_shade : hint_range(0.0, 1.0) = 0.0;
// Chamber pixels per texture pixel, and the size of one half flag.
uniform float bake_scale = 1.24;
uniform vec2 half_tile = vec2(82.0, 43.0);
// Coloured ambient bounce pooled beneath a boss.
uniform vec2 bounce_pos;
uniform vec3 bounce_color = vec3(0.72, 0.07, 0.56);
uniform float bounce_strength : hint_range(0.0, 2.0) = 0.0;
// Warm sunlight pools lying under the light shafts (same lanes as god_rays.gdshader).
uniform float sun_strength : hint_range(0.0, 1.0) = 0.0;
uniform float sun_slant = 0.62;
uniform vec3 sun_center = vec3(-430.0, 40.0, 480.0);
uniform vec3 sun_width = vec3(120.0, 165.0, 95.0);

varying vec2 world_pos;
varying vec2 chamber_pos;
varying float material;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	chamber_pos = VERTEX * bake_scale;
}

// The hash of the four corners of a noise cell, evaluated in one vector pass.
vec4 corner_hash(vec2 i) {
	vec4 x = fract((i.x + vec4(0.0, 1.0, 0.0, 1.0)) * 0.1031);
	vec4 y = fract((i.y + vec4(0.0, 0.0, 1.0, 1.0)) * 0.1031);
	vec4 d = x * (y + 33.33) + y * (x + 33.33) + x * (x + 33.33);
	return fract((x + y + 2.0 * d) * (x + d));
}

// Value noise (x) with its analytic gradient (yz).
vec3 noise_grad(vec2 p) {
	vec2 f = fract(p);
	vec4 h = corner_hash(floor(p));
	vec2 u = f * f * (3.0 - 2.0 * f);
	float k = h.x - h.y - h.z + h.w;
	vec2 slope = vec2(h.y - h.x, h.z - h.x);
	return vec3(h.x + dot(slope, u) + k * u.x * u.y, 6.0 * f * (1.0 - f) * (slope + k * u.yx));
}

void fragment() {
	vec4 base = COLOR;
	vec3 data = texture(NORMAL_TEXTURE, UV).rgb;
	// Translucent paint over open void was decoded while premultiplied. Decode it straight.
	if (linear_canvas && base.a > 0.004 && base.a < 0.995) {
		vec3 encoded = mix(base.rgb * 12.92, 1.055 * pow(max(base.rgb, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055,
				step(vec3(0.0031308), base.rgb));
		vec3 straight = clamp(encoded / base.a, 0.0, 1.0);
		base.rgb = mix(straight / 12.92, pow((straight + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), straight)) * base.a;
	}

	float flags = smoothstep(0.72, 0.95, data.b);
	float solid = smoothstep(0.18, 0.42, data.b);
	material = solid;
	// World-space weathering from two noise taps: broad stains, then fine grit with its slope.
	// A pair of slow sine bends stands in for the broad octave so nothing lines up with the flags.
	float broad = 0.5 + 0.25 * (sin(world_pos.x * 0.0121 + 2.0 * sin(world_pos.y * 0.0087))
			+ sin(world_pos.y * 0.0163 - world_pos.x * 0.0049 + 1.7));
	float stain = noise_grad(mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * world_pos / 93.0 + 17.0).x;
	vec3 grit = noise_grad(mat2(vec2(0.28, -0.96), vec2(0.96, 0.28)) * world_pos / 9.0 + 5.0);
	float grime = smoothstep(0.48, 0.80, broad * 0.45 + stain * 0.55) * solid;
	base.rgb *= mix(vec3(1.0), grime_tint, grime * grime_amount);
	base.rgb *= 1.0 + (stain - 0.5) * drift_amount * flags;

	vec2 encoded_normal = data.rg + vec2(-grit.y, grit.z) * 0.056 * flags;
	NORMAL_MAP = vec3(encoded_normal, 1.0);

	// A fixed cool key from the upper left keeps the bevels readable between light pools.
	vec2 tilt = vec2(encoded_normal.x * 2.0 - 1.0, 1.0 - encoded_normal.y * 2.0);
	float facing = dot(vec3(tilt, sqrt(max(0.0, 1.0 - dot(tilt, tilt)))), vec3(-0.54, -0.63, 0.557)) - 0.557;
	base.rgb *= max(0.0, 1.0 + facing * key_strength * solid);

	// Edge wear: chipped arrises catch a paler, drier stone.
	float worn = smoothstep(0.24, 0.58, length(tilt)) * smoothstep(0.56, 0.78, grit.x) * flags;
	base.rgb += base.rgb * worn * wear_amount;

	float heat = smoothstep(0.16, 0.42, base.r - base.g * 1.7) * solid;
	// Live fire keeps its painted hue: the albedo lift must not push embers into white bloom.
	base.rgb *= mix(vec3(1.0), floor_tint, flags * (1.0 - heat * step(0.001, seam_glow.r)));

	if (sun_strength > 0.0) {
		// Warm key in the pools, cool fill between them.
		float lane = chamber_pos.x + chamber_pos.y * sun_slant;
		vec3 reach = 1.0 - smoothstep(vec3(0.15), vec3(1.30), abs(vec3(lane) - sun_center) / sun_width);
		float pool = clamp((reach.x + reach.y + reach.z) * (0.90 + 0.20 * stain), 0.0, 1.0) * sun_strength * solid;
		base.rgb *= mix(mix(vec3(1.0), vec3(0.88, 0.96, 1.12), sun_strength), vec3(1.80, 1.46, 0.98), pool);
		base.rgb += vec3(0.018, 0.012, 0.001) * pool;
	}

	// Chiaroscuro: the rim of the platform and everything past it sinks into shadow.
	float ring = dot(abs(chamber_pos) / half_tile, vec2(1.0));
	base.rgb *= 1.0 - rim_shade * smoothstep(5.0, 11.4, ring);

	if (bounce_strength > 0.0) {
		vec2 away = (chamber_pos - bounce_pos) / vec2(270.0, 155.0);
		float pool = exp(-dot(away, away) * 1.5) * bounce_strength * solid;
		base.rgb += pool * bounce_color * (base.rgb * 1.5 + 0.034);
	}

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
	LIGHT = vec4(LIGHT_COLOR.rgb * LIGHT_ENERGY * lit * material, LIGHT_COLOR.a);
}
