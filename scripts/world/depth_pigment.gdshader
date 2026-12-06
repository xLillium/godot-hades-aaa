shader_type canvas_item;
render_mode unshaded;

uniform bool molten = false;
varying vec4 wash;

void vertex() {
	wash = COLOR;
}

void fragment() {
	// Let broad, slow bends break up repetitions in the painted fissures and mist.
	vec2 drift = vec2(sin(UV.y * 3.2 + sin(UV.x * 2.8)),
			sin(UV.x * 3.7 - UV.y * 1.4));
	vec3 stone = texture(TEXTURE, UV + 0.072 * drift).rgb;
	// In the HDR chamber the dark pigment needs reflected skylight to retain its brushwork.
	vec3 ambient = molten ? vec3(0.026, 0.015, 0.023) : vec3(0.020, 0.027, 0.062);
	vec3 glaze = pow(max(stone, vec3(0.0)), vec3(0.62)) + ambient;
	COLOR = vec4(glaze * wash.rgb, 1.0);
}
