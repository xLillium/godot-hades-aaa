shader_type canvas_item;

// Lit pillar / brazier painting. NORMAL_TEXTURE holds the carved relief; a column-shaped
// rounding is added here so braziers and combat flashes wrap around the shaft.

// The tilted jade cap only exists on the Tartarus painting.
uniform float cap_light : hint_range(0.0, 1.0) = 0.0;
uniform float rounding : hint_range(0.0, 1.0) = 0.55;
uniform float relief_gain : hint_range(0.0, 3.0) = 1.4;
uniform vec3 rim_tint = vec3(0.35, 0.75, 0.55);

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 stone = texture(TEXTURE, UV);
	if (cap_light > 0.0) {
		// The tilted top face occupies this lozenge on the 256 x 384 pillar painting.
		vec2 cap = (UV / TEXTURE_PIXEL_SIZE - vec2(125.0, 36.0)) / vec2(58.0, 28.0);
		float distance_to_center = dot(abs(cap), vec2(1.0));
		float face = 1.0 - smoothstep(0.94, 1.04, distance_to_center);
		float graze = smoothstep(-1.0, 0.9, cap.x - cap.y);
		float arris = smoothstep(0.84, 0.97, distance_to_center) * graze;
		stone.rgb += vec3(0.13, 0.081, 0.044) * face * (0.25 + 0.65 * graze + arris) * cap_light;
	}
	vec2 normal = texture(NORMAL_TEXTURE, UV).rg;
	float across = clamp((UV.x - 0.5) * 3.4, -1.0, 1.0);
	normal.x = clamp(normal.x + across * rounding * 0.42, 0.04, 0.96);
	NORMAL_MAP = vec3(normal, 1.0);
	// Contact shading where the plinth meets the paving.
	stone.rgb *= mix(1.0, 0.52, smoothstep(0.80, 0.97, UV.y));
	COLOR = stone * tint;
}

void light() {
	float ndl = max(dot(NORMAL, LIGHT_DIRECTION), 0.0);
	float flat_ndl = max(LIGHT_DIRECTION.z, 0.0);
	float diffuse = max(0.12 + 0.36 * ndl + (ndl - flat_ndl) * relief_gain, 0.0);
	float rim = pow(clamp(1.0 - NORMAL.z, 0.0, 1.0), 1.6) * smoothstep(0.35, 0.85, ndl);
	vec3 lit = COLOR.rgb * diffuse + (COLOR.rgb * 0.8 + rim_tint * 0.035) * rim;
	LIGHT = vec4(LIGHT_COLOR.rgb * LIGHT_ENERGY * lit, LIGHT_COLOR.a * COLOR.a);
}
