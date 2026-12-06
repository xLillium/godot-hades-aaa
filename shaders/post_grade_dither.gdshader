shader_type canvas_item;
render_mode unshaded, blend_disabled;

// STYXBORN camera finish, applied to the tonemapped world beneath the HUD:
// warm halation, biome grade, vignette, anti-banding dither, plus two combat accents that are
// exactly zero in normal play (crit chromatic aberration and an inked impact frame).

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap, repeat_disable;
// True when the viewport renders HDR 2D, which hands the shader linear colour.
uniform bool linear_canvas = true;
uniform vec3 shadow_lift = vec3(0.0);
uniform vec3 highlight_gain = vec3(1.0);
uniform float saturation : hint_range(0.0, 2.0) = 1.0;
uniform float contrast : hint_range(-1.0, 1.0) = 0.06;
uniform float vignette : hint_range(0.0, 1.0) = 0.22;
uniform float halation : hint_range(0.0, 1.0) = 0.16;
// Peak amplitude in 8-bit steps.
uniform float dither_lsb : hint_range(0.0, 2.0) = 0.9;
uniform float ca_pixels : hint_range(0.0, 12.0) = 0.0;
uniform float impact : hint_range(0.0, 1.0) = 0.0;
uniform vec3 impact_tint : source_color = vec3(1.0);

vec3 encode(vec3 c) {
	return mix(c * 12.92, 1.055 * pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

vec3 decode(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void fragment() {
	vec2 centred = SCREEN_UV - 0.5;
	vec3 col = textureLod(screen_texture, SCREEN_UV, 0.0).rgb;
	if (ca_pixels > 0.0) {
		// Radial split: none at the hero in the centre, strongest in the corners.
		vec2 split = centred * 2.0 * SCREEN_PIXEL_SIZE * ca_pixels;
		col.r = textureLod(screen_texture, SCREEN_UV + split, 0.0).r;
		col.b = textureLod(screen_texture, SCREEN_UV - split, 0.0).b;
	}
	if (halation > 0.0) {
		// Film-like red-orange bleed around fires and boons. Screen-blended, so it cannot clip.
		vec3 near_blur = textureLod(screen_texture, SCREEN_UV, 3.0).rgb;
		vec3 wide_blur = textureLod(screen_texture, SCREEN_UV, 5.0).rgb;
		vec3 blur = near_blur * 0.55 + wide_blur * 0.45;
		float heat = max(blur.r - 0.20, 0.0) * clamp((blur.r - blur.b) * 2.4, 0.0, 1.0);
		col += vec3(1.0, 0.34, 0.09) * heat * halation * max(vec3(0.0), 1.0 - col);
	}

	vec3 tone = clamp(linear_canvas ? encode(col) : col, 0.0, 1.0);
	float luma = dot(tone, vec3(0.2126, 0.7152, 0.0722));
	tone = mix(vec3(luma), tone, saturation);
	float dark = 1.0 - luma;
	tone += shadow_lift * dark * dark * dark;
	tone *= mix(vec3(1.0), highlight_gain, smoothstep(0.28, 0.92, luma));
	tone = mix(tone, tone * tone * (3.0 - 2.0 * tone), contrast);
	float edge = length(centred * vec2(1.0, 0.86)) * 1.55;
	tone *= 1.0 - vignette * smoothstep(0.52, 1.12, edge);

	if (impact > 0.0) {
		// One or two inked frames: shadows crush to ink and lights hold below white.
		float value = dot(tone, vec3(0.2126, 0.7152, 0.0722));
		vec3 inked = mix(vec3(0.035, 0.015, 0.055), impact_tint * 0.88, smoothstep(0.24, 0.66, value));
		tone = mix(tone, inked, impact * 0.62);
	}

	// Interleaved gradient noise breaks up 8-bit banding in the dark corners.
	float noise = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	tone = clamp(tone + (noise - 0.5) * 2.0 * dither_lsb / 255.0, 0.0, 1.0);
	COLOR = vec4(linear_canvas ? decode(tone) : tone, 1.0);
}
