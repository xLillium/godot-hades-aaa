shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform int shape = 0;
uniform float reach = 128.0;
uniform float occlusion_reach[49];
uniform float half_width = 32.0;
uniform bool clip_floor = false;
uniform sampler2D terrain : filter_nearest, repeat_disable;
uniform vec2 cell_x;
uniform vec2 cell_y;
uniform vec2 cell_origin;
uniform float plinth_half = 0.275;
uniform vec2 floor_axis = vec2(1.0, 0.0);
uniform vec2 source_offset = vec2(0.0);
uniform bool mark_origin = true;
uniform bool wave_only = false;
uniform bool impacting = false;
uniform vec2 cone_normal = vec2(-0.5, 0.866);
uniform vec4 pigment : source_color = vec4(0.95, 0.23, 0.19, 1.0);
uniform vec4 leading_color : source_color = vec4(1.0, 0.94, 0.76, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;

varying vec2 ground;
varying vec2 cell;

void vertex() {
	ground = VERTEX;
	vec2 world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	cell = world.x * cell_x + world.y * cell_y + cell_origin;
}

void fragment() {
	if (clip_floor) {
		ivec2 tile = ivec2(floor(cell + 0.5));
		ivec2 dimensions = textureSize(terrain, 0);
		if (any(lessThan(tile, ivec2(0))) || any(greaterThanEqual(tile, dimensions))) {
			discard;
		}
		float surface = texelFetch(terrain, tile, 0).r;
		vec2 local = abs(cell - vec2(tile));
		if (surface < 0.25 || (surface < 0.75 && max(local.x, local.y) < plinth_half)) {
			discard;
		}
	}
	float radius = length(ground);
	float travel = radius;
	float boundary = radius - reach;
	if (shape == 1) {
		boundary = max(boundary, dot(vec2(ground.x, abs(ground.y)), cone_normal));
	} else if (shape == 2) {
		travel = ground.x;
		boundary = max(max(-ground.x, ground.x - reach), abs(ground.y) - half_width);
	} else if (shape == 3) {
		vec2 planes = vec2(1.0 / reach, 1.0 / half_width);
		float depth = dot(abs(ground), planes);
		boundary = (depth - 1.0) / length(planes);
		travel = depth * reach;
	}
	if (shape == 1 || shape == 2) {
		float across = shape == 1
			? atan(ground.y, max(ground.x, 0.001)) / max(asin(-cone_normal.x), 0.001)
			: ground.y / max(half_width, 1.0);
		float sample_at = clamp(across * 0.5 + 0.5, 0.0, 1.0) * 48.0;
		int left = int(floor(sample_at));
		float limit = min(occlusion_reach[left], occlusion_reach[min(left + 1, 48)]);
		boundary = max(boundary, travel - limit);
	}
	float pixel = max(length(vec2(dFdx(boundary), dFdy(boundary))), 0.35);
	vec2 brush = ground;
	if (shape == 1 || shape == 2) {
		brush = vec2(dot(ground, vec2(floor_axis.x, -floor_axis.y)),
				dot(ground, floor_axis.yx) * 2.0);
	}
	float grain = sin(dot(brush, vec2(0.13, 0.046)) + 1.8 * sin(brush.y * 0.17));
	float coarse = sin(brush.x * 0.066 + brush.y * 0.047);
	float edge = (boundary + grain * 0.22 + coarse * 0.28) / pixel;
	float body = 1.0 - smoothstep(-0.5, 0.5, edge);
	float ink = smoothstep(-2.7, -1.7, edge);
	float perimeter = 1.0 - smoothstep(0.45, 1.35, abs(edge + 3.1));
	float sweep = progress;
	if (shape == 4) {
		sweep = progress < 0.36 ? 1.0 - progress / 0.36 : (progress - 0.36) / 0.64;
	}
	float front = travel - sweep * (reach + 4.0);
	float charged = 1.0 - smoothstep(-4.0, 3.0, front);
	float wave = 1.0 - smoothstep(0.0, 12.0, abs(front + grain));
	float crest = 1.0 - smoothstep(0.6, 2.8, abs(front + grain));
	float wake = 1.0 - smoothstep(0.5, 2.0, abs(front + 17.0));
	float peak = smoothstep(0.88, 0.98, progress);
	float units = max(reach, 1.0);
	// Repeated hooked glyphs distinguish the planted sigil from a flat disc.
	float sector = fract(atan(ground.y, ground.x + 0.001) * (12.0 / TAU) + 0.5) - 0.5;
	float ring = abs(radius - units * 0.70);
	float hook = abs(radius - units * 0.74 - abs(sector) * units * 0.30);
	float glyph = (1.0 - smoothstep(0.8, 2.8, min(hook, ring)))
			* (1.0 - smoothstep(0.28, 0.42, abs(sector)));
	if (shape == 1 || shape == 2) {
		float rune = abs(mod(ground.x - abs(ground.y) * 0.85 - 26.0 * sweep + 18.0, 36.0) - 18.0);
		glyph = (1.0 - smoothstep(1.1, 3.2, rune)) * (1.0 - smoothstep(7.0, 17.0, abs(ground.y)));
	}
	if (shape == 4) {
		// Nested hexagram, twelve cut diamonds and two counter-running charge rings.
		float theta = atan(ground.y, ground.x + 0.001);
		float tri_a = radius * cos(mod(theta + PI / 3.0, TAU / 3.0) - PI / 3.0);
		float tri_b = radius * cos(mod(theta, TAU / 3.0) - PI / 3.0);
		float star = min(abs(tri_a - units * 0.40), abs(tri_b - units * 0.40));
		float diamond = abs(abs(radius - units * 0.86) + abs(sector) * units * 0.40 - units * 0.055);
		float etch = min(min(star, diamond), abs(radius - units * 0.92));
		glyph = max(glyph, 1.0 - smoothstep(1.0, 2.8, etch));
	}
	float source = length((ground - source_offset) * vec2(0.74, 1.0));
	float foot = float(mark_origin && shape != 4) * (1.0 - smoothstep(2.5, 6.0, source));
	vec3 wash = pigment.rgb * (0.72 + charged * 0.34 + grain * 0.04);
	vec3 hue = mix(wash, vec3(0.028, 0.012, 0.045), ink);
	float line = max(glyph * (0.60 + 0.32 * charged), max(wake * 0.52, wave * 0.65));
	float light = max(max(perimeter, crest), line * (1.0 - ink));
	hue = mix(hue, leading_color.rgb * 1.35, light);
	hue = mix(hue, vec3(1.75, 1.48, 1.04), crest * 0.84);
	float wash_alpha = 0.20 + 0.22 * charged + 0.12 * peak;
	if (shape == 4) {
		wash_alpha = 0.34 + 0.16 * charged + 0.06 * peak;
		line *= 0.72;
	}
	if (wave_only) {
		wash_alpha *= wave;
		line *= wave;
	}
	if (impacting) {
		wash_alpha *= 0.30;
		line *= 0.55;
	}
	float alpha = body * max(max(wash_alpha, line), max(ink * 0.70, max(perimeter * 0.95, crest)));
	COLOR = vec4(mix(hue, leading_color.rgb, foot), max(alpha, foot) * COLOR.a * pigment.a);
}
