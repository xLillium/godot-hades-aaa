shader_type canvas_item;
render_mode unshaded;

uniform bool molten = false;
uniform bool elysium = false;
uniform vec4 deep_water : source_color = vec4(0.1804, 0.4784, 0.4706, 1.0);
uniform vec4 shoal_water : source_color = vec4(0.3216, 0.6902, 0.6118, 1.0);
uniform vec4 amber : source_color = vec4(0.9098, 0.3529, 0.0784, 1.0);
uniform vec4 gold : source_color = vec4(1.0, 0.6196, 0.2118, 1.0);
uniform vec4 shore_mist : source_color = vec4(0.81, 0.31, 0.16, 1.0);
uniform vec2 shore_extent;
varying vec4 wash;
varying vec2 chamber_position;

void vertex() {
	wash = COLOR;
	chamber_position = VERTEX;
}

void fragment() {
	// Let broad, slow bends break up repetitions in the painted fissures and mist.
	vec2 drift = vec2(sin(UV.y * 3.2 + sin(UV.x * 2.8)),
			sin(UV.x * 3.7 - UV.y * 1.4));
	vec3 stone = texture(TEXTURE, UV + 0.072 * drift).rgb;
	// In the HDR chamber the dark pigment needs reflected skylight to retain its brushwork.
	vec3 glaze = pow(max(stone, vec3(0.0)), vec3(0.62)) + vec3(0.020, 0.027, 0.062);
	if (molten) {
		float flow = 0.5 + 0.5 * sin(UV.y * 3.8 - UV.x * 2.4 + drift.x * 1.2);
		vec3 melt = mix(amber.rgb, gold.rgb, smoothstep(0.12, 0.92, flow));
		glaze = mix(stone, melt, 0.45);
		float shore = dot(abs(chamber_position) / shore_extent, vec2(1.0));
		float haze = smoothstep(0.89, 1.47, shore + 0.06 * drift.y);
		glaze = mix(glaze, shore_mist.rgb, 0.10 + 0.32 * haze);
		// Encode the molten pigment for the LDR painting before it goes to the HDR canvas.
		glaze = max(1.055 * pow(glaze, vec3(1.0 / 2.4)) - 0.055, vec3(0.0));
		glaze *= vec3(0.90, 0.99, 0.94);
	} else if (elysium) {
		vec2 current = UV + 0.08 * drift;
		float shoal = 0.5 + 0.5 * sin(current.x * 5.2 + current.y * 8.0 + drift.x);
		float swell = current.y * 140.0 + 2.3 * sin(current.x * 16.0) + sin(current.x * 35.0 - current.y * 11.0);
		float glint = smoothstep(0.83, 1.0, sin(swell)) * smoothstep(0.15, 0.85, sin(29.0 * current.x + drift.y + swell * 0.21));
		glaze = mix(deep_water.rgb, shoal_water.rgb, shoal) + vec3(0.18, 0.24, 0.15) * glint;
	}
	COLOR = vec4(glaze * wash.rgb, 1.0);
}
