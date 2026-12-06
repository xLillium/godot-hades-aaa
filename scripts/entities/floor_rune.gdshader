shader_type canvas_item;
render_mode unshaded, blend_add;

uniform int shape = 0;
uniform float reach = 128.0;
uniform float occlusion_reach[49];
uniform float half_width = 32.0;
uniform bool clip_floor = false;
uniform sampler2D terrain : filter_nearest, repeat_disable;
uniform vec2 cell_x;
uniform vec2 cell_y;
uniform vec2 cell_origin;
uniform vec2 source_offset = vec2(0.0);
uniform bool mark_origin = true;
uniform bool wave_only = false;
uniform bool impacting = false;
uniform vec2 cone_normal = vec2(-0.5, 0.866);
uniform float inverse_half_arc = 1.91;
uniform vec4 pigment : source_color = vec4(0.95, 0.23, 0.19, 1.0);
uniform vec4 leading_color : source_color = vec4(1.0, 0.94, 0.76, 1.0);
uniform vec4 crest_color : source_color = vec4(1.0, 0.97, 0.88, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;

varying vec2 ground;
varying vec2 cell;

void vertex() {
	ground = VERTEX;
	cell = VERTEX.x * cell_x + VERTEX.y * cell_y + cell_origin;
}

void fragment() {
	// All five shapes and detached caster marks pass the same floor test.
	if (clip_floor) {
		vec2 tile = floor(cell + 0.5);
		vec2 local = cell - tile;
		vec2 uv = (tile + 1.5) / vec2(textureSize(terrain, 0));
		vec4 extents = textureLod(terrain, uv, 0.0) * 0.5;
		if (any(greaterThanEqual(vec4(-local, local), extents))) {
			discard;
		}
	}
	bool directional = shape == 1 || shape == 2;
	float travel;
	float boundary;
	float across = 0.0;
	if (shape == 2) {
		travel = ground.x;
		boundary = max(max(-ground.x, ground.x - reach), abs(ground.y) - half_width);
		across = ground.y / half_width;
	} else if (shape == 3) {
		vec2 planes = 1.0 / vec2(reach, half_width);
		float depth = dot(abs(ground), planes);
		travel = depth * reach;
		boundary = (depth - 1.0) / length(planes);
	} else {
		travel = length(ground);
		boundary = travel - reach;
		if (shape == 1) {
			boundary = max(boundary, dot(vec2(ground.x, abs(ground.y)), cone_normal));
			across = atan(ground.y, max(ground.x, 0.001)) * inverse_half_arc;
		}
	}
	if (directional) {
		int i = int(clamp(across * 24.0 + 24.0, 0.0, 48.0));
		boundary = max(boundary, travel - min(occlusion_reach[i], occlusion_reach[min(i + 1, 48)]));
	}
	float pixel = max(fwidth(boundary), 0.45);
	float edge = boundary / pixel;
	float body = 1.0 - smoothstep(-0.5, 0.5, edge);
	float perimeter = 1.0 - smoothstep(0.65, 1.65, abs(edge + 1.7));
	float sweep = progress;
	if (shape == 4) {
		sweep = progress < 0.36 ? 1.0 - progress / 0.36 : (progress - 0.36) / 0.64;
	}
	float front = travel - sweep * (reach + 4.0);
	float charged = 1.0 - smoothstep(-3.0, 3.0, front);
	float wave = 1.0 - smoothstep(1.0, 9.0, abs(front));
	float crest = 1.0 - smoothstep(0.65, 2.4, abs(front));
	float glyph;
	if (directional) {
		float rune = abs(mod(ground.x - abs(ground.y) * 0.85 - 26.0 * sweep + 18.0, 36.0) - 18.0);
		glyph = (1.0 - smoothstep(0.9, 2.4, rune)) * (1.0 - smoothstep(6.0, 16.0, abs(ground.y)));
	} else {
		float theta = atan(ground.y, ground.x + 0.001);
		float sector = abs(fract(theta * (12.0 / TAU) + 0.5) - 0.5);
		float radius = length(ground);
		float ring = abs(radius - reach * 0.70);
		float hook = abs(radius - (0.74 + sector * 0.30) * reach);
		glyph = (1.0 - smoothstep(0.8, 2.5, min(hook, ring))) * (1.0 - smoothstep(0.28, 0.42, sector));
		if (shape == 4) {
			// Opposed equilateral triangles in Cartesian coordinates.
			vec2 sides = vec2(0.8660254 * abs(ground.x), 0.5 * ground.y);
			float tri_a = max(-ground.y, sides.x + sides.y);
			float tri_b = max(ground.y, sides.x - sides.y);
			float star = min(abs(tri_a - reach * 0.40), abs(tri_b - reach * 0.40));
			float diamond = abs(abs(radius - reach * 0.86) + sector * reach * 0.40 - reach * 0.055);
			glyph = max(glyph, 1.0 - smoothstep(1.0, 2.8, min(min(star, diamond), abs(radius - reach * 0.92))));
		}
	}

	float wash = mix(0.13, 0.19, charged);
	float line = max(perimeter, max(wave * 0.54, glyph * 0.62));
	if (wave_only) {
		wash *= wave;
		line = max(perimeter, line * wave);
	}
	if (impacting) {
		wash *= 0.30;
		line *= 0.66;
	}
	float foot = 0.0;
	if (mark_origin && shape != 4) {
		vec2 d = abs(ground - source_offset);
		float diamond = d.x * 0.69 + d.y;
		foot = max(1.0 - smoothstep(1.0, 2.4, abs(diamond - 7.0)),
				1.0 - smoothstep(2.4, 4.0, diamond));
	}
	vec3 hue = mix(pigment.rgb, leading_color.rgb * 1.48, line);
	float hot = max(foot, crest);
	hue = mix(hue, crest_color.rgb * 1.72, hot);
	COLOR = vec4(hue, max(foot, body * max(wash, max(line, crest))) * COLOR.a * pigment.a);
}
