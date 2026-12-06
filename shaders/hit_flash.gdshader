shader_type canvas_item;
render_mode blend_mix;

// STYXBORN white hit-flash + silhouette outline. Apply to any Sprite2D / AnimatedSprite2D.
// flash_amount 0..1 snaps the sprite to a flat HDR flash colour while keeping its alpha silhouette.
// outline_amount > 0 adds a crisp ink/god-coloured rim so protagonists and enemies always read.

uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float hdr_boost : hint_range(1.0, 3.0) = 1.35;
uniform float detail_keep : hint_range(0.0, 1.0) = 0.18;
uniform float outline_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 outline_color : source_color = vec4(1.0, 0.82, 0.45, 1.0);
uniform float outline_px : hint_range(0.5, 6.0) = 1.5;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float f = clamp(flash_amount, 0.0, 1.0);
	// Stylised "ink snap": the flash saturates fast then relaxes instead of a linear crossfade.
	float snap = 1.0 - pow(1.0 - f, 2.2);
	float luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	vec3 flat_col = flash_color.rgb * hdr_boost * (1.0 - detail_keep + detail_keep * luma);
	vec3 rgb = mix(tex.rgb, flat_col, snap);
	float a = tex.a;

	if (outline_amount > 0.001) {
		vec2 px = TEXTURE_PIXEL_SIZE * outline_px;
		float n = 0.0;
		n = max(n, texture(TEXTURE, UV + vec2(px.x, 0.0)).a);
		n = max(n, texture(TEXTURE, UV - vec2(px.x, 0.0)).a);
		n = max(n, texture(TEXTURE, UV + vec2(0.0, px.y)).a);
		n = max(n, texture(TEXTURE, UV - vec2(0.0, px.y)).a);
		n = max(n, texture(TEXTURE, UV + px).a);
		n = max(n, texture(TEXTURE, UV - px).a);
		n = max(n, texture(TEXTURE, UV + vec2(px.x, -px.y)).a);
		n = max(n, texture(TEXTURE, UV + vec2(-px.x, px.y)).a);
		float rim = clamp(n - tex.a, 0.0, 1.0) * outline_amount;
		rgb = mix(rgb, outline_color.rgb * 1.15, rim);
		a = max(a, rim * outline_color.a);
	}

	vec4 base = vec4(max(rgb, vec3(0.0)), clamp(a, 0.0, 1.0));
	COLOR = vec4(base.rgb * mix(vec3(1.0), v_modulate.rgb, 1.0 - snap), base.a * v_modulate.a);
}
