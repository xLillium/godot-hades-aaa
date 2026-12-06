shader_type canvas_item;
render_mode unshaded;

// The live surface beneath every opening in the floor: Styx caustics, molten convection
// with heat shimmer, or Elysian shallows. Pigment is mixed in sRGB (as it was painted)
// and decoded at the end for the HDR canvas.

uniform bool linear_canvas = true;
uniform bool molten = false;
uniform bool elysium = false;
uniform vec3 deep_water = vec3(0.1098, 0.3569, 0.3647);
uniform vec3 shoal_water = vec3(0.2196, 0.5686, 0.5216);
uniform vec3 amber = vec3(0.86, 0.28, 0.07);
uniform vec3 gold = vec3(0.98, 0.52, 0.15);
uniform vec3 shore_mist = vec3(0.74, 0.25, 0.13);
uniform vec3 abyss_mist = vec3(0.07, 0.27, 0.24);
uniform float mist_amount : hint_range(0.0, 1.0) = 0.55;
uniform vec2 shore_extent;
uniform vec2 slag_offset;
// The one luminous pit of the room, in chamber space.
uniform vec2 hero_pit;
uniform vec2 hero_radius = vec2(300.0, 175.0);
uniform float hero_strength : hint_range(0.0, 1.0) = 0.0;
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

// Interfering ripples make the bright web seen on a shallow bed.
float caustic_web(vec2 p, float t) {
	vec2 q = p + (field(p * 0.7 + t * 0.13) - 0.5) * 1.7;
	float a = field(q + t * vec2(0.23, 0.11));
	float b = field(q * 1.31 - t * vec2(0.17, 0.21) + 5.2);
	float ridge = 1.0 - smoothstep(0.0, 0.17, abs(a - b));
	return ridge * ridge * ridge;
}

vec3 encode(vec3 c) {
	return mix(c * 12.92, 1.055 * pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

vec3 decode(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void fragment() {
	float shore = dot(abs(chamber_position) / shore_extent, vec2(1.0));
	float offshore = smoothstep(1.04, 1.50, shore);
	float t = TIME;
	// Let broad, slow bends break up repetitions in the painted fissures and mist.
	vec2 drift = vec2(sin(UV.y * 3.2 + sin(UV.x * 2.8) + t * 0.13),
			sin(UV.x * 3.7 - UV.y * 1.4 - t * 0.10));
	vec2 sample_uv = UV + 0.072 * drift;
	if (molten) {
		// Rising heat bends the view of the outer lava in tight horizontal ripples.
		float shimmer = sin(chamber_position.y * 0.105 + t * 5.3 + chamber_position.x * 0.021)
				+ 0.6 * sin(chamber_position.y * 0.061 + t * 3.4 - chamber_position.x * 0.037);
		sample_uv += vec2(shimmer * 0.0034, shimmer * 0.0012) * (0.35 + 0.65 * offshore);
		sample_uv += vec2(t * 0.0045, -t * 0.0026);
	}
	vec3 stone = texture(TEXTURE, sample_uv).rgb;
	vec3 tint = wash.rgb;
	if (linear_canvas) {
		stone = encode(stone);
		tint = encode(tint);
	}
	// In the HDR chamber the dark pigment needs reflected skylight to retain its brushwork.
	vec3 glaze = pow(max(stone, vec3(0.0)), vec3(0.62)) + vec3(0.020, 0.027, 0.062);
	float glow = 0.0;
	vec2 iso = chamber_position * vec2(1.0, 1.85);
	if (molten) {
		float flow = 0.5 + 0.5 * sin(UV.y * 3.8 - UV.x * 2.4 + drift.x * 1.2 + t * 0.45);
		vec3 melt = mix(amber, gold, smoothstep(0.12, 0.92, flow));
		glaze = mix(stone, melt, 0.45);
		vec2 basalt = (chamber_position + slag_offset) / vec2(226.0, 122.0) + vec2(t * 0.021, t * 0.009);
		float strata = field(basalt * 0.64);
		float fault = field(basalt + 1.8 * strata) + 0.18 * field(basalt * 3.2 - t * 0.05);
		float slag = smoothstep(0.38, 0.72, fault);
		float fissure = (1.0 - smoothstep(0.008, 0.031, abs(fault - 0.48)))
				* smoothstep(0.53, 0.83, strata);
		glaze = mix(glaze, shore_mist, 0.16 + 0.28 * offshore);
		// Grade in linear light before encoding the pigment.
		glaze *= 1.0 - 0.42 * offshore;
		glaze = max(1.055 * pow(glaze, vec3(1.0 / 2.4)) - 0.055, vec3(0.0));
		glaze *= vec3(0.88, 0.95, 0.90);
		glaze = mix(glaze, glaze * vec3(0.62, 0.55, 0.64) + vec3(0.02, 0.018, 0.027),
				(0.22 + 0.60 * offshore) * slag);
		float breathe = 0.75 + 0.25 * sin(t * 1.7 + strata * 19.0);
		glaze = mix(glaze, vec3(0.94, 0.42, 0.12), fissure * 0.86 * breathe);
		// Convection cells well up between the crust plates.
		float cell = caustic_web(iso / 168.0, t * 0.55) * (1.0 - slag);
		glaze += vec3(0.20, 0.115, 0.02) * cell;
		// The river is backdrop: a deep ember red that never competes with telegraphs or blasts.
		glaze = mix(vec3(dot(glaze, vec3(0.2126, 0.7152, 0.0722))), glaze, 0.92) * vec3(0.97, 0.88, 0.90);
		// Openings inside the arena sit beside the fighters, so they glow a step lower still.
		float inboard = 1.0 - smoothstep(0.88, 1.08, shore);
		glaze *= mix(vec3(1.0), vec3(0.89, 0.76, 0.70), inboard);
		// The near cracks carry the saturated fire; the distant river stays matte.
		glow = fissure * breathe * (0.14 + 0.34 * inboard) + cell * (0.06 + 0.06 * inboard);
	} else if (elysium) {
		vec2 current = UV + 0.08 * drift;
		float shoal = 0.5 + 0.5 * sin(current.x * 5.2 + current.y * 8.0 + drift.x + t * 0.35);
		float swell = current.y * 140.0 + 2.3 * sin(current.x * 16.0 + t * 0.7) + sin(current.x * 35.0 - current.y * 11.0 - t * 1.1) + t * 1.3;
		float glint = smoothstep(0.83, 1.0, sin(swell)) * smoothstep(0.15, 0.85, sin(29.0 * current.x + drift.y + swell * 0.21));
		float web = caustic_web(iso / 150.0, t * 0.8);
		glaze = mix(deep_water, shoal_water, shoal) + vec3(0.16, 0.22, 0.14) * glint * (1.0 - 0.63 * offshore);
		glaze += vec3(0.13, 0.30, 0.25) * web * (0.45 + 0.55 * shoal) * (1.0 - 0.5 * offshore);
		glow = web * shoal * 0.16;
	} else {
		float web = caustic_web(iso / 112.0, t * 0.9);
		float fine = caustic_web(iso / 61.0 + 9.0, t * 1.25);
		vec2 away = (chamber_position - hero_pit) / hero_radius;
		float pit = exp(-dot(away, away) * 1.15) * hero_strength;
		glaze += vec3(0.020, 0.095, 0.085) * web * (1.0 - 0.55 * offshore);
		// The hero pit is a lamp: deep emerald-jade body and a bright caustic net.
		vec3 lamp = mix(vec3(0.010, 0.23, 0.20), vec3(0.11, 0.65, 0.42), clamp(pit * 1.15 - 0.25, 0.0, 1.0));
		lamp += vec3(0.22, 0.38, 0.24) * web + vec3(0.09, 0.20, 0.12) * fine;
		lamp += vec3(0.05, 0.09, 0.0) * smoothstep(0.66, 1.0, pit);
		// A hard ceiling keeps the crests jade: the pit never outshines the fight.
		lamp = min(lamp, vec3(0.43, 0.85, 0.64));
		// Emerald light wells up inside every opening cut into the platform.
		float inboard = 1.0 - smoothstep(0.88, 1.08, shore);
		float upwell = 0.5 + 0.5 * sin(t * 0.9 + chamber_position.x * 0.017 - chamber_position.y * 0.029);
		glaze += vec3(0.006, 0.150, 0.095) * inboard * (0.55 + 0.45 * upwell + 1.4 * web);
		glaze = mix(glaze, lamp, clamp(pit * 1.35, 0.0, 1.0));
		glow = smoothstep(0.3, 1.0, pit) * (0.10 + web * 0.42) + inboard * web * 0.24;
	}
	// Height fog pools over the abyss, well below the walkable platform.
	float bank = field(chamber_position / vec2(310.0, 170.0) + vec2(t * 0.045, -t * 0.016));
	float billow = field(chamber_position / vec2(132.0, 83.0) - vec2(t * 0.031, t * 0.062) + 3.7);
	float fog = smoothstep(0.34, 0.80, bank * 0.66 + billow * 0.34) * mist_amount * offshore;
	glaze = mix(glaze, molten ? shore_mist * 0.62 : abyss_mist, fog);
	vec3 result = clamp(glaze * tint, 0.0, 1.0);
	if (linear_canvas) {
		// Only the hottest crests exceed white, so the bloom stays a thin halo.
		result = decode(result) * (1.0 + glow);
	}
	COLOR = vec4(result, 1.0);
}
