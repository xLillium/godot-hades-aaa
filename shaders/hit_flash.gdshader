shader_type canvas_item;
render_mode blend_mix;

// STYXBORN outline-preserving hit-flash + coloured rim-light. Apply to any Sprite2D / AnimatedSprite2D.
// flash_amount 0..1 pushes the sprite toward a flash colour, but the dark comic-ink linework is ALWAYS
// preserved (ink_preserve) and the white blend is capped (flash_cap), so enemies never blow out to a
// flat white blob. rim_strength adds a crisp Hades-style coloured rim-glow on the upper/side silhouette.
// outline_amount > 0 additionally paints an outer silhouette halo.

uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float hdr_boost : hint_range(1.0, 3.0) = 1.35;
uniform float detail_keep : hint_range(0.0, 1.0) = 0.3;
uniform float flash_cap : hint_range(0.0, 1.0) = 0.65;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.8;
uniform vec4 rim_color : source_color = vec4(1.0, 0.52, 0.26, 1.0);
uniform float rim_px : hint_range(0.5, 6.0) = 2.0;
uniform float outline_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 outline_color : source_color = vec4(1.0, 0.82, 0.45, 1.0);
uniform float outline_px : hint_range(0.5, 6.0) = 1.5;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	float ink_preserve = smoothstep(0.08, 0.22, luma);
	// Stylised "ink snap": saturates fast then relaxes, but never exceeds the cap and never touches ink.
	float f = clamp(flash_amount, 0.0, 1.0);
	float snap = 1.0 - pow(1.0 - f, 2.2);
	float k = clamp(snap, 0.0, flash_cap) * ink_preserve;
	vec3 flat_col = flash_color.rgb * hdr_boost * (1.0 - detail_keep + detail_keep * luma);
	vec3 rgb = mix(tex.rgb, flat_col, k);
	float a = tex.a;

	// Coloured rim-light on the upper and side silhouette (the lit edge), never under the feet.
	if (rim_strength > 0.001) {
		vec2 px = TEXTURE_PIXEL_SIZE * rim_px;
		float m_a = 1.0;
		m_a = min(m_a, texture(TEXTURE, UV + vec2(px.x, 0.0)).a);
		m_a = min(m_a, texture(TEXTURE, UV - vec2(px.x, 0.0)).a);
		m_a = min(m_a, texture(TEXTURE, UV - vec2(0.0, px.y)).a);
		m_a = min(m_a, texture(TEXTURE, UV + vec2(px.x, -px.y)).a);
		m_a = min(m_a, texture(TEXTURE, UV - px).a);
		float edge = clamp(tex.a - m_a, 0.0, 1.0);
		// crisp hard-stepped rim, independent of flash_amount; during a flash it warms toward the flash colour
		float rim_mask = smoothstep(0.35, 0.65, edge) * rim_strength;
		vec3 rim_rgb = mix(rim_color.rgb * 1.2, flash_color.rgb * hdr_boost, k * 0.5);
		rgb = mix(rgb, rim_rgb, rim_mask);
	}

	if (outline_amount > 0.001) {
		vec2 opx = TEXTURE_PIXEL_SIZE * outline_px;
		float n = 0.0;
		n = max(n, texture(TEXTURE, UV + vec2(opx.x, 0.0)).a);
		n = max(n, texture(TEXTURE, UV - vec2(opx.x, 0.0)).a);
		n = max(n, texture(TEXTURE, UV + vec2(0.0, opx.y)).a);
		n = max(n, texture(TEXTURE, UV - vec2(0.0, opx.y)).a);
		n = max(n, texture(TEXTURE, UV + opx).a);
		n = max(n, texture(TEXTURE, UV - opx).a);
		n = max(n, texture(TEXTURE, UV + vec2(opx.x, -opx.y)).a);
		n = max(n, texture(TEXTURE, UV + vec2(-opx.x, opx.y)).a);
		float rim = clamp(n - tex.a, 0.0, 1.0) * outline_amount;
		rgb = mix(rgb, outline_color.rgb * 1.15, rim);
		a = max(a, rim * outline_color.a);
	}

	vec4 base = vec4(max(rgb, vec3(0.0)), clamp(a, 0.0, 1.0));
	COLOR = vec4(base.rgb * mix(vec3(1.0), v_modulate.rgb, 1.0 - snap), base.a * v_modulate.a);
}
