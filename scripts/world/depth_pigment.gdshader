shader_type canvas_item;
render_mode unshaded;

uniform bool molten = false;
uniform bool elysium = false;
uniform vec4 deep_water : source_color = vec4(0.1804, 0.4784, 0.4706, 1.0);
uniform vec4 shoal_water : source_color = vec4(0.3216, 0.6902, 0.6118, 1.0);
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
	vec3 glaze = pow(max(stone, vec3(0.0)), vec3(0.62)) + vec3(0.020, 0.027, 0.062);
	if (molten) {
		glaze = stone;
	} else if (elysium) {
		vec2 current = UV + 0.08 * drift;
		float shoal = 0.5 + 0.5 * sin(current.x * 5.2 + current.y * 8.0 + drift.x);
		float swell = current.y * 140.0 + 2.3 * sin(current.x * 16.0) + sin(current.x * 35.0 - current.y * 11.0);
		float glint = smoothstep(0.83, 1.0, sin(swell)) * smoothstep(0.15, 0.85, sin(29.0 * current.x + drift.y + swell * 0.21));
		glaze = mix(deep_water.rgb, shoal_water.rgb, shoal) + vec3(0.18, 0.24, 0.15) * glint;
	}
	COLOR = vec4(glaze * wash.rgb, 1.0);
}
