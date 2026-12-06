shader_type canvas_item;

instance uniform vec4 rim_color : source_color = vec4(1.0);
instance uniform float rim_strength = 0.45;
instance uniform float rim_px = 2.0;
instance uniform float flash_amount = 0.0;
instance uniform bool enemy_flash = false;
instance uniform float rim_floor = 0.0;
// Banish dissolve: 0 = whole, 1 = fully burnt away along a texel-locked noise front.
instance uniform float dissolve_amount = 0.0;
instance uniform vec4 dissolve_color : source_color = vec4(1.0, 0.62, 0.30, 1.0);

varying vec4 body_value;

void vertex() {
	body_value = COLOR;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
			mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	// Temporal stability: the paintings are drawn at ~0.6x, so a single bilinear tap
	// crawls along the ink as the figure bobs. Average four premultiplied taps inside
	// this pixel's footprint (a cheap box prefilter) to keep the contour still.
	vec2 fx = dFdx(UV) * 0.25;
	vec2 fy = dFdy(UV) * 0.25;
	vec4 t0 = texture(TEXTURE, UV + fx + fy);
	vec4 t1 = texture(TEXTURE, UV + fx - fy);
	vec4 t2 = texture(TEXTURE, UV - fx + fy);
	vec4 t3 = texture(TEXTURE, UV - fx - fy);
	float coverage = (t0.a + t1.a + t2.a + t3.a) * 0.25;
	vec3 premul = t0.rgb * t0.a + t1.rgb * t1.a + t2.rgb * t2.a + t3.rgb * t3.a;
	// Drop the faint fringe that otherwise flickers in and out between frames.
	float alpha = clamp((coverage - 0.012) / 0.976, 0.0, 1.0);
	if (alpha < 0.004) {
		discard;
	}
	vec4 art = vec4(premul / max(coverage * 4.0, 0.0001), alpha);
	float facing = dFdx(UV.x) < 0.0 ? -1.0 : 1.0;
	// Graze the painted planes from the upper right, with a cooler bounce on the left.
	// Leave black contour ink intact and keep the original silhouette alpha.
	vec2 px = TEXTURE_PIXEL_SIZE * rim_px;
	px.x *= facing;
	vec2 key = vec2(px.x * 0.72, -px.y);
	float warm = max(0.0, art.a - 0.5 * (texture(TEXTURE, UV + key).a
			+ texture(TEXTURE, UV + key * 0.44).a));
	float cool = max(0.0, art.a - texture(TEXTURE, UV - px * 0.75).a);
	float luma = dot(art.rgb, vec3(0.299, 0.587, 0.114));
	float paint = max(rim_floor, smoothstep(0.008, 0.19, luma)) * art.a * rim_strength;
	vec3 ink = art.rgb * body_value.rgb;
	if (rim_floor > 0.0) {
		// Lift the painted half-tones on Nyxara's face, wing folds and gauntlet.
		float reflected = 0.30 * rim_floor * smoothstep(0.004, 0.055, luma);
		ink = mix(ink, sqrt(max(ink, vec3(0.0))), reflected);
	}
	ink += (rim_color.rgb * warm * (0.42 + rim_floor) + vec3(0.11, 0.20, 0.34) * cool) * paint;
	if (enemy_flash) {
		// Crisp white-gold strike: tint the lit planes, keep the dark ink and
		// interior anatomy readable, and burn the silhouette rim brightest.
		float strike = clamp(flash_amount, 0.0, 0.58);
		float flash = strike * smoothstep(0.008, 0.15, luma);
		ink = mix(ink, vec3(1.0, 0.89, 0.69), flash);
		ink += vec3(1.0, 0.84, 0.52) * clamp(warm * 1.5 + cool * 0.7, 0.0, 1.0) * strike * 0.9;
	} else if (flash_amount > 0.0) {
		float flash = min(0.65, 1.0 - pow(1.0 - flash_amount, 2.2));
		ink = mix(ink, vec3(1.0, 0.83, 0.65) * (0.1 + 0.9 * luma), flash * smoothstep(0.08, 0.22, luma));
	}
	if (dissolve_amount > 0.0) {
		// Texel-locked noise so the burning front never swims as the body scales.
		vec2 texel = UV / TEXTURE_PIXEL_SIZE;
		float n = value_noise(texel * 0.085) * 0.68 + value_noise(texel * 0.29) * 0.32;
		float front = n - dissolve_amount * 1.12 + 0.06;
		if (front < 0.0) {
			discard;
		}
		float ember = 1.0 - smoothstep(0.0, 0.08, front);
		ink = mix(ink, dissolve_color.rgb * 1.5, ember);
	}
	COLOR = vec4(ink, art.a * body_value.a);
}
