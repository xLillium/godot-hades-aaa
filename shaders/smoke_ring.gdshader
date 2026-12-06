shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform sampler2D polar_field : filter_linear, repeat_disable;
uniform float progress = 0.0;
uniform float seed = 0.0;
varying vec2 sample_uv;
varying vec2 ring;
varying float opacity;

void vertex() {
	vec2 axis = vec2(cos(seed), sin(seed));
	sample_uv = mat2(axis, vec2(-axis.y, axis.x)) * (UV - 0.5) + 0.5;
	float spread = 1.0 - (1.0 - progress) * (1.0 - progress);
	ring = vec2(mix(0.20, 0.85, spread), 1.0 / mix(0.10, 0.046, spread));
	opacity = COLOR.a * 0.86 * (1.0 - smoothstep(0.4, 1.0, progress));
}

void fragment() {
	float edge = (texture(polar_field, sample_uv).b - ring.x) * ring.y;
	float lip = clamp(1.0 - abs(edge + 0.32) * 2.3, 0.0, 1.0);
	vec3 smoke = mix(vec3(0.055, 0.027, 0.061), vec3(0.87, 0.32, 0.08), lip);
	COLOR = vec4(smoke, clamp((1.0 - abs(edge)) * 3.0, 0.0, 1.0) * opacity);
}
