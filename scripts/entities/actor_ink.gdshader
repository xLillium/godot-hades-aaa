shader_type canvas_item;

instance uniform vec4 rim_color : source_color = vec4(1.0);
instance uniform float rim_strength = 0.45;
instance uniform float rim_px = 2.0;
instance uniform float flash_amount = 0.0;
instance uniform bool enemy_flash = false;
instance uniform float rim_floor = 0.0;

varying vec4 body_value;

void vertex() {
	body_value = COLOR;
}

void fragment() {
	vec4 art = texture(TEXTURE, UV);
	float facing = sign(dFdx(UV.x));
	if (art.a < 0.001) {
		discard;
	}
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
		float flash = clamp(flash_amount, 0.0, 0.58) * smoothstep(0.008, 0.15, luma);
		ink = mix(ink, vec3(1.0, 0.89, 0.69), flash);
	} else if (flash_amount > 0.0) {
		float flash = min(0.65, 1.0 - pow(1.0 - flash_amount, 2.2));
		ink = mix(ink, vec3(1.0, 0.83, 0.65) * (0.1 + 0.9 * luma), flash * smoothstep(0.08, 0.22, luma));
	}
	COLOR = vec4(ink, art.a * body_value.a);
}
