shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform sampler2D polar_field : filter_linear, repeat_disable;
uniform float progress = 0.0;
varying vec2 phase;
varying float opacity;

void vertex() {
	float turn = progress * 12.0;
	phase = vec2(cos(turn), sin(turn));
	opacity = COLOR.a * smoothstep(0.0, 0.07, progress) * (1.0 - smoothstep(0.67, 1.0, progress));
}

void fragment() {
	// cos(arm_angle - turn) rotates all three analytical wisps in one lookup.
	vec4 field = texture(polar_field, UV);
	float ridge = dot(field.rg - 0.5, phase) + 0.5;
	float tip = ridge * ridge;
	COLOR = vec4(mix(vec3(0.34, 0.10, 0.62), vec3(1.42, 0.87, 0.38), tip),
			field.a * (0.16 + 0.84 * tip * tip) * opacity);
}
