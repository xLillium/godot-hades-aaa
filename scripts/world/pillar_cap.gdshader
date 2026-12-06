shader_type canvas_item;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 stone = texture(TEXTURE, UV);
	// The tilted top face occupies this lozenge on the 256 x 384 pillar painting.
	vec2 cap = (UV / TEXTURE_PIXEL_SIZE - vec2(125.0, 36.0)) / vec2(58.0, 28.0);
	float distance_to_center = dot(abs(cap), vec2(1.0));
	float face = 1.0 - smoothstep(0.94, 1.04, distance_to_center);
	float graze = smoothstep(-1.0, 0.9, cap.x - cap.y);
	float arris = smoothstep(0.84, 0.97, distance_to_center) * graze;
	stone.rgb += vec3(0.13, 0.081, 0.044) * face * (0.25 + 0.65 * graze + arris);
	COLOR = stone * tint;
}
