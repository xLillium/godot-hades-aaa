shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform int shape = 0;
uniform float reach = 128.0;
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
	// The perimeter is a brush of black lacquer. Only broken inlaid strokes
	// catch the light; the leading wave is the brightest mark on the floor.
	float pixel = max(fwidth(boundary), 0.35);
	vec2 brush = ground;
	if (shape == 1 || shape == 2) {
		brush = vec2(dot(ground, vec2(floor_axis.x, -floor_axis.y)),
				dot(ground, floor_axis.yx) * 2.0);
	}
	float grain = sin(dot(brush, vec2(0.13, 0.046)) + 1.8 * sin(brush.y * 0.17));
	float coarse = sin(brush.x * 0.066 + brush.y * 0.047);
	float edge = boundary + grain * 1.15 + coarse * 1.6;
	float body = 1.0 - smoothstep(-pixel, pixel, edge);
	float ink = smoothstep(-7.0 - pixel, -2.0, edge);
	float inlay = (1.0 - smoothstep(0.8, 2.5, abs(edge + 8.5))) * smoothstep(-0.2, 0.6, coarse);
	float front = travel - progress * (reach + 4.0);
	float charged = 1.0 - smoothstep(-4.0, 3.0, front);
	float wave = 1.0 - smoothstep(1.0, 11.0, abs(front + grain * 1.8));
	float crest = 1.0 - smoothstep(0.7, 3.0, abs(front + grain * 1.8));
	float peak = smoothstep(0.88, 0.98, progress);
	float units = max(reach, 1.0);
	// Repeated hooked glyphs distinguish the planted sigil from a flat disc.
	float sector = fract(atan(ground.y, ground.x + 0.001) * (12.0 / TAU) + 0.5) - 0.5;
	float ring = abs(radius - units * 0.70);
	float hook = abs(radius - units * 0.74 - abs(sector) * units * 0.30);
	float glyph = (1.0 - smoothstep(0.8, 2.8, min(hook, ring)))
			* (1.0 - smoothstep(0.28, 0.42, abs(sector)));
	if (shape == 1 || shape == 2) {
		float rune = abs(mod(ground.x - abs(ground.y) * 0.85 + 18.0, 36.0) - 18.0);
		glyph = (1.0 - smoothstep(1.1, 3.2, rune)) * (1.0 - smoothstep(7.0, 17.0, abs(ground.y)));
	}
	float source = length((ground - source_offset) * vec2(0.74, 1.0));
	float foot = float(mark_origin && shape != 4) * (1.0 - smoothstep(2.5, 6.0, source));
	vec3 lacquer = vec3(0.028, 0.012, 0.045);
	vec3 wash = pigment.rgb * (0.32 + charged * 0.53 + grain * 0.047 + peak * 0.30);
	vec3 hue = mix(wash, lacquer, ink);
	float gold = max(inlay * 0.58, glyph * (0.46 + 0.4 * charged));
	gold = max(gold, max(wave * 0.63, crest) * (1.0 - ink * 0.67));
	hue = mix(hue, leading_color.rgb * (1.25 + 0.5 * peak), gold);
	float alpha = body * max(0.34 + 0.34 * charged + 0.14 * peak, max(ink, gold));
	if (wave_only) {
		alpha *= 0.14 + 0.86 * wave;
	}
	COLOR = vec4(mix(hue, leading_color.rgb, foot), max(alpha, foot) * COLOR.a * pigment.a);
}
