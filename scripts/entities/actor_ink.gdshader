shader_type canvas_item;

instance uniform vec4 rim_color : source_color = vec4(1.0);
instance uniform float rim_strength = 0.45;
instance uniform float rim_px = 2.0;
instance uniform float outline_amount = 0.0;
instance uniform float flash_amount = 0.0;

varying vec4 body_value;

void vertex() {
	body_value = COLOR;
}

void fragment() {
	vec4 art = texture(TEXTURE, UV);
	if (art.a < 0.001 && outline_amount < 0.001) {
		discard;
	}
	// The same four alpha taps define the inner lit edge and the outer silhouette.
	vec2 px = TEXTURE_PIXEL_SIZE * rim_px;
	vec4 taps = vec4(texture(TEXTURE, UV - vec2(px.x, 0.0)).a,
			texture(TEXTURE, UV + vec2(px.x, 0.0)).a,
			texture(TEXTURE, UV - vec2(0.0, px.y)).a,
			texture(TEXTURE, UV - px).a);
	float interior = min(min(taps.x, taps.y), min(taps.z, taps.w));
	float rim = smoothstep(0.25, 0.68, art.a - interior) * rim_strength;
	vec3 ink = mix(art.rgb * body_value.rgb, rim_color.rgb * 1.2, rim);
	if (flash_amount > 0.0) {
		float luma = dot(art.rgb, vec3(0.299, 0.587, 0.114));
		float flash = min(0.65, 1.0 - pow(1.0 - flash_amount, 2.2));
		ink = mix(ink, vec3(1.0, 0.83, 0.65) * (0.1 + 0.9 * luma), flash * smoothstep(0.08, 0.22, luma));
	}
	float alpha = art.a;
	if (outline_amount > 0.001 && art.a < 0.99) {
		float below = texture(TEXTURE, UV + vec2(0.0, px.y)).a;
		float outside = max(below, max(max(taps.x, taps.y), max(taps.z, taps.w)));
		float edge = max(outside - art.a, 0.0) * outline_amount;
		ink = mix(ink, rim_color.rgb * 1.15, edge);
		alpha = max(alpha, edge);
	}
	COLOR = vec4(ink, alpha * body_value.a);
}
