shader_type canvas_item;
render_mode blend_mix;

// STYXBORN flickering brazier flame: cel-shaded teardrop in three painted layers with a dark
// ink outline and a soft warm halo. UV.y = 1 is the base of the flame.

uniform vec4 outer_color : source_color = vec4(1.0, 0.28, 0.04, 1.0);
uniform vec4 mid_color : source_color = vec4(1.0, 0.62, 0.1, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.95, 0.62, 1.0);
uniform float flicker_speed : hint_range(0.2, 6.0) = 2.4;
uniform float flame_height : hint_range(0.4, 1.0) = 0.86;
uniform float sway_amount : hint_range(0.0, 0.3) = 0.1;
uniform float hdr_core : hint_range(1.0, 2.5) = 1.45;
uniform float halo_alpha : hint_range(0.0, 0.6) = 0.22;
uniform float seed : hint_range(0.0, 64.0) = 0.0;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// returns signed "inside-ness": > 0 inside a flame layer of the given width scale
float flame_mask(vec2 uv, float h, float wscale, float hscale, float t) {
	float hh = h / max(hscale, 0.05);
	if (hh > 1.0 || hh < 0.0) {
		return -1.0;
	}
	float turb = (vnoise(vec2(hh * 3.5 - t, seed + 2.0)) - 0.5) * 0.22 * hh;
	float sway = sin(t * 1.3 + hh * 4.0 + seed) * sway_amount * hh + turb;
	float profile = 0.34 * wscale * pow(1.0 - hh, 0.85) * smoothstep(0.0, 0.22, hh + 0.04);
	return profile - abs(uv.x - 0.5 - sway);
}

void fragment() {
	vec4 m = COLOR;
	float t = TIME * flicker_speed;
	float h = clamp(1.0 - UV.y, 0.0, 1.0);
	float pulse = 0.94 + 0.06 * sin(t * 3.1 + seed) + 0.04 * (vnoise(vec2(t * 2.0, seed)) - 0.5);
	float hs = flame_height * pulse;

	float d_out = flame_mask(UV, h, 1.0, hs, t);
	float d_mid = flame_mask(UV, h, 0.66, hs * 0.74, t * 1.07);
	float d_core = flame_mask(UV, h, 0.36, hs * 0.46, t * 1.15);

	float a_out = smoothstep(0.0, 0.01, d_out);
	float a_mid = smoothstep(0.0, 0.01, d_mid);
	float a_core = smoothstep(0.0, 0.01, d_core);
	float outline = smoothstep(-0.026, -0.004, d_out) * (1.0 - a_out);

	vec3 col = outer_color.rgb;
	col = mix(col, mid_color.rgb, a_mid);
	col = mix(col, core_color.rgb * hdr_core, a_core);

	// halo behind the flame
	vec2 hp = vec2((UV.x - 0.5) / 0.5, (UV.y - 0.72) / 0.55);
	float halo = (1.0 - smoothstep(0.0, 1.0, length(hp))) * halo_alpha * pulse;

	vec3 ink = vec3(0.03, 0.0, 0.02);
	float a_flame = a_out;
	float a_ink = outline * 0.85;
	vec3 acc = outer_color.rgb * halo;
	float acc_a = halo;
	acc = ink * a_ink + acc * (1.0 - a_ink);
	acc_a = a_ink + acc_a * (1.0 - a_ink);
	acc = col * a_flame + acc * (1.0 - a_flame);
	acc_a = a_flame + acc_a * (1.0 - a_flame);
	COLOR = vec4(max(acc / max(acc_a, 0.0001), vec3(0.0)), clamp(acc_a, 0.0, 1.0) * m.a);
}
