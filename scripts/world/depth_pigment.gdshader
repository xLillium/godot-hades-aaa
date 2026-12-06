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
uniform vec2 slag_offset;
varying vec4 wash;
varying vec2 chamber_position;

void vertex() {
	wash = COLOR;
	chamber_position = VERTEX;
}

float hash_cell(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float field(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash_cell(i), hash_cell(i + vec2(1.0, 0.0)), f.x),
			mix(hash_cell(i + vec2(0.0, 1.0)), hash_cell(i + 1.0), f.x), f.y);
}

void fragment() {
	// Let broad, slow bends break up repetitions in the painted fissures and mist.
	vec2 drift = vec2(sin(UV.y * 3.2 + sin(UV.x * 2.8)),
			sin(UV.x * 3.7 - UV.y * 1.4));
	vec3 stone = texture(TEXTURE, UV + 0.072 * drift).rgb;
	float shore = dot(abs(chamber_position) / shore_extent, vec2(1.0));
	float offshore = smoothstep(1.04, 1.50, shore);
	// In the HDR chamber the dark pigment needs reflected skylight to retain its brushwork.
	vec3 glaze = pow(max(stone, vec3(0.0)), vec3(0.62)) + vec3(0.020, 0.027, 0.062);
	if (molten) {
		float flow = 0.5 + 0.5 * sin(UV.y * 3.8 - UV.x * 2.4 + drift.x * 1.2);
		vec3 melt = mix(amber.rgb, gold.rgb, smoothstep(0.12, 0.92, flow));
		glaze = mix(stone, melt, 0.45);
		vec2 basalt = (chamber_position + slag_offset) / vec2(226.0, 122.0);
		float strata = field(basalt * 0.64);
		float fault = field(basalt + 1.8 * strata) + 0.18 * field(basalt * 3.2);
		float slag = smoothstep(0.38, 0.72, fault);
		float fissure = (1.0 - smoothstep(0.008, 0.031, abs(fault - 0.48)))
				* smoothstep(0.53, 0.83, strata);
		glaze = mix(glaze, shore_mist.rgb, 0.16 + 0.28 * offshore);
		// Grade in linear light before encoding for the one-shot LDR viewport.
		glaze *= 1.0 - 0.42 * offshore;
		// Encode the molten pigment for the LDR painting before it goes to the HDR canvas.
		glaze = max(1.055 * pow(glaze, vec3(1.0 / 2.4)) - 0.055, vec3(0.0));
		glaze *= vec3(0.90, 0.99, 0.94);
		glaze = mix(glaze, glaze * vec3(0.74, 0.69, 0.76) + vec3(0.02, 0.018, 0.027),
				(0.12 + 0.60 * offshore) * slag);
		glaze = mix(glaze, vec3(0.96, 0.52, 0.22), fissure * 0.82);
	} else if (elysium) {
		vec2 current = UV + 0.08 * drift;
		float shoal = 0.5 + 0.5 * sin(current.x * 5.2 + current.y * 8.0 + drift.x);
		float swell = current.y * 140.0 + 2.3 * sin(current.x * 16.0) + sin(current.x * 35.0 - current.y * 11.0);
		float glint = smoothstep(0.83, 1.0, sin(swell)) * smoothstep(0.15, 0.85, sin(29.0 * current.x + drift.y + swell * 0.21));
		glaze = mix(deep_water.rgb, shoal_water.rgb, shoal) + vec3(0.18, 0.24, 0.15) * glint * (1.0 - 0.63 * offshore);
	}
	COLOR = vec4(glaze * wash.rgb, 1.0);
}
