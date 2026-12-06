shader_type canvas_item;
render_mode blend_mix;

// STYXBORN painted fireball veil. After the impact frames the cloud burns open from the middle, so whoever
// stands at ground zero shows through it, while the outer billows keep the node's full modulate alpha.

uniform float veil : hint_range(0.0, 1.0) = 0.0;
uniform float core_alpha : hint_range(0.0, 1.0) = 0.2;

void fragment() {
	// COLOR already holds texture * modulate; radius is rotation-proof so the sprite can keep spinning
	float r = length(UV - vec2(0.5)) * 2.0;
	float core = 1.0 - smoothstep(0.3, 0.75, r);
	COLOR.a *= 1.0 - veil * (1.0 - core_alpha) * core;
}
