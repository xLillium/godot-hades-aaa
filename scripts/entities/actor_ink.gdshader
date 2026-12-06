shader_type canvas_item;

instance uniform vec4 rim_color : source_color = vec4(1.0);
instance uniform float rim_strength = 0.45;
instance uniform float rim_px = 2.0;
instance uniform float flash_amount = 0.0;
instance uniform bool enemy_flash = false;
instance uniform float rim_floor = 0.0;
// Banish dissolve: 0 = whole, 1 = fully burnt away along a texel-locked noise front.
instance uniform float dissolve_amount = 0.0;
instance uniform vec4 dissolve_color : source_color = vec4(1.0, 0.62, 0.30, 1.0);
// Horizontal UV span of the strip cell being drawn (AtlasTexture frames). Every
// kernel tap outside it reads as empty, so neighbouring frames never bleed in.
instance uniform vec2 atlas_u_range = vec2(0.0, 1.0);
// Hades-style black ink contour around the silhouette, in source texels
// (the rig converts a 2px screen width through the actor's draw scale).
instance uniform float outline_px = 3.0;
// Biome ambient multiplier on the painted body (seats a figure in the room light).
instance uniform vec4 ambient_tint : source_color = vec4(1.0);
// Optional luminous halo beyond the ink contour (alpha = strength).
instance uniform vec4 halo_color : source_color = vec4(1.0, 0.86, 0.52, 0.0);
// Ground bounce multiplied into the lower body (alpha = strength): seats a
// hovering figure in the chamber's shadowed floor light.
instance uniform vec4 floor_bounce : source_color = vec4(1.0, 1.0, 1.0, 0.0);
// Hades figure-ground key rim (alpha = strength): a crisp bright ink-edge band
// lit from a world-fixed key up-left of the room, independent of facing, so dark
// armour peels off dark basalt and overlapping melee bodies stay separate.
instance uniform vec4 key_rim : source_color = vec4(1.0, 0.94, 0.82, 0.0);

const vec3 INK_LINE = vec3(0.035, 0.027, 0.055);

varying vec4 body_value;

void vertex() {
	body_value = COLOR;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
			mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Cell-clamped taps (macros so TEXTURE is sampled inside fragment()):
// anything outside the cell's U span [span.x, span.y] reads as transparent.
#define CELL_TAP(uv) (texture(TEXTURE, (uv)) * (step(span.x, (uv).x) * step((uv).x, span.y)))
#define CELL_A(uv) (texture(TEXTURE, (uv)).a * step(span.x, (uv).x) * step((uv).x, span.y))

void fragment() {
	// Inset half a texel so bilinear filtering never reaches the adjacent cell.
	float half_u = TEXTURE_PIXEL_SIZE.x * 0.5;
	vec2 span = vec2(atlas_u_range.x + half_u, atlas_u_range.y - half_u);
	// Temporal stability: the paintings are drawn at ~0.6x, so a single bilinear tap
	// crawls along the ink as the figure bobs. Average four premultiplied taps inside
	// this pixel's footprint (a cheap box prefilter) to keep the contour still.
	vec2 fx = dFdx(UV) * 0.25;
	vec2 fy = dFdy(UV) * 0.25;
	vec4 t0 = CELL_TAP(UV + fx + fy);
	vec4 t1 = CELL_TAP(UV + fx - fy);
	vec4 t2 = CELL_TAP(UV - fx + fy);
	vec4 t3 = CELL_TAP(UV - fx - fy);
	float coverage = (t0.a + t1.a + t2.a + t3.a) * 0.25;
	vec3 premul = t0.rgb * t0.a + t1.rgb * t1.a + t2.rgb * t2.a + t3.rgb * t3.a;
	// Drop the faint fringe that otherwise flickers in and out between frames.
	float alpha = clamp((coverage - 0.012) / 0.976, 0.0, 1.0);
	// Outer ink contour: dilate the silhouette by outline_px texels (8 taps).
	vec2 o = TEXTURE_PIXEL_SIZE * outline_px;
	vec2 od = o * 0.7071;
	float ring = max(max(max(CELL_A(UV + vec2(o.x, 0.0)), CELL_A(UV - vec2(o.x, 0.0))),
			max(CELL_A(UV + vec2(0.0, o.y)), CELL_A(UV - vec2(0.0, o.y)))),
			max(max(CELL_A(UV + od), CELL_A(UV - od)),
			max(CELL_A(UV + vec2(od.x, -od.y)), CELL_A(UV + vec2(-od.x, od.y)))));
	float contour = smoothstep(0.10, 0.55, ring) * (1.0 - smoothstep(0.0, 0.45, dissolve_amount));
	float halo = 0.0;
	if (halo_color.a > 0.001) {
		vec2 h = o * 2.1;
		float far_ring = max(max(CELL_A(UV + vec2(h.x, 0.0)), CELL_A(UV - vec2(h.x, 0.0))),
				max(CELL_A(UV + vec2(0.0, h.y)), CELL_A(UV - vec2(0.0, h.y))));
		halo = smoothstep(0.08, 0.6, far_ring) * (1.0 - contour) * halo_color.a;
	}
	float outer = max(contour, halo);
	if (alpha < 0.004 && outer < 0.004) {
		discard;
	}
	vec4 art = vec4(premul / max(coverage * 4.0, 0.0001), alpha);
	float facing = dFdx(UV.x) < 0.0 ? -1.0 : 1.0;
	// Graze the painted planes from the upper right, with a cooler bounce on the left.
	// Leave black contour ink intact and keep the original silhouette alpha.
	vec2 px = TEXTURE_PIXEL_SIZE * rim_px;
	px.x *= facing;
	vec2 key = vec2(px.x * 0.72, -px.y);
	float warm = max(0.0, art.a - 0.5 * (CELL_A(UV + key)
			+ CELL_A(UV + key * 0.44)));
	float cool = max(0.0, art.a - CELL_A(UV - px * 0.75));
	float luma = dot(art.rgb, vec3(0.299, 0.587, 0.114));
	float paint = max(rim_floor, smoothstep(0.008, 0.19, luma)) * art.a * rim_strength;
	vec3 ink = art.rgb * body_value.rgb * ambient_tint.rgb;
	if (rim_floor > 0.0) {
		// Lift the painted half-tones on Nyxara's face, wing folds and gauntlet.
		float reflected = 0.30 * rim_floor * smoothstep(0.004, 0.055, luma);
		ink = mix(ink, sqrt(max(ink, vec3(0.0))), reflected);
	}
	if (floor_bounce.a > 0.001) {
		float ground = smoothstep(0.42, 1.0, UV.y) * floor_bounce.a;
		ink *= mix(vec3(1.0), floor_bounce.rgb, ground);
	}
	ink += (rim_color.rgb * warm * (0.42 + rim_floor) + vec3(0.11, 0.20, 0.34) * cool) * paint;
	if (key_rim.a > 0.001) {
		// Screen up-left in this cell's UV space (dFdx sign carries the flip).
		vec2 kd = TEXTURE_PIXEL_SIZE * max(rim_px * 0.75, 1.0) * vec2(-facing, -1.0) * 0.7071;
		float open_side = 0.5 * (CELL_A(UV + kd) + CELL_A(UV + kd * 1.9));
		float lit = smoothstep(0.08, 0.62, art.a - open_side);
		// Even jet-black edge texels catch a dimmer band; painted planes take it fully.
		float body = mix(0.58, 1.0, smoothstep(0.01, 0.12, luma));
		float k = lit * body * key_rim.a * (1.0 - dissolve_amount);
		ink = mix(ink, max(ink, key_rim.rgb), k * 0.55) + key_rim.rgb * k * 0.32;
	}
	if (enemy_flash && flash_amount > 0.0) {
		// Hades-style strike: never wash the body to a flat cream. Lift value
		// along each texel's own hue (saturation and identity preserved), add a
		// crisp white-lilac / gold specular rim and a bright inner edge, and
		// leave the jet-black ink linework untouched.
		float strike = clamp(flash_amount / 0.58, 0.0, 1.0);
		float painted = smoothstep(0.02, 0.12, luma);
		float peak = max(max(ink.r, ink.g), max(ink.b, 0.02));
		ink += (ink / peak) * (0.26 * strike * painted);
		ink *= 1.0 + 0.22 * strike * painted;
		vec2 e = TEXTURE_PIXEL_SIZE * max(rim_px * 0.8, 1.0);
		float inner = art.a - min(min(CELL_A(UV + vec2(e.x, 0.0)), CELL_A(UV - vec2(e.x, 0.0))),
				min(CELL_A(UV + vec2(0.0, e.y)), CELL_A(UV - vec2(0.0, e.y))));
		float edge = clamp(max(inner, 0.0) * 1.4 + warm * 1.2 + cool * 0.6, 0.0, 1.0) * painted;
		vec3 spec_rim = mix(vec3(0.90, 0.84, 1.0), vec3(1.0, 0.88, 0.58), clamp(warm * 2.0 - cool, 0.0, 1.0));
		ink += spec_rim * edge * strike * 0.95;
	} else if (flash_amount > 0.0) {
		float flash = min(0.65, 1.0 - pow(1.0 - flash_amount, 2.2));
		ink = mix(ink, vec3(1.0, 0.83, 0.65) * (0.1 + 0.9 * luma), flash * smoothstep(0.08, 0.22, luma));
	}
	if (dissolve_amount > 0.0) {
		// Texel-locked noise so the burning front never swims as the body scales.
		vec2 texel = UV / TEXTURE_PIXEL_SIZE;
		float n = value_noise(texel * 0.085) * 0.68 + value_noise(texel * 0.29) * 0.32;
		float front = n - dissolve_amount * 1.12 + 0.06;
		if (front < 0.0) {
			discard;
		}
		float ember = 1.0 - smoothstep(0.0, 0.08, front);
		ink = mix(ink, dissolve_color.rgb * 1.5, ember);
	}
	// Composite the painted body over its ink contour (and the halo beyond it).
	vec3 under = mix(halo_color.rgb, INK_LINE, contour / max(outer, 0.0001));
	float under_a = outer * (1.0 - art.a);
	float out_a = art.a + under_a;
	vec3 rgb = (ink * art.a + under * under_a) / max(out_a, 0.0001);
	COLOR = vec4(rgb, out_a * body_value.a);
}
