shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform int shape = 0;
uniform float reach = 128.0;
uniform float half_width = 32.0;
uniform float origin_radius = 26.0;
uniform vec2 source_offset = vec2(0.0);
uniform vec2 source_axis = vec2(1.0, 0.0);
uniform bool mark_origin = true;
uniform bool wave_only = false;
uniform vec2 cone_normal = vec2(-0.5, 0.866);
uniform vec4 pigment : source_color = vec4(0.95, 0.23, 0.19, 1.0);
uniform vec4 leading_color : source_color = vec4(1.0, 0.94, 0.76, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;

varying vec2 ground;

void vertex() {
	ground = VERTEX;
}

void fragment() {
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
	// Broad brush variation breaks up the wash without changing its damage footprint.
	float grain = sin(dot(ground, vec2(0.064, 0.043)) + sin(ground.y * 0.091));
	float mask = 1.0 - smoothstep(-6.0, 3.0, boundary + grain * 0.9);
	float depth = clamp(travel / reach, 0.0, 1.0);
	float swept = travel - progress * reach;
	float fringe = 1.0 - smoothstep(1.4, 4.0, abs(swept));
	float wave = 1.0 - smoothstep(0.0, 14.0, abs(swept + 3.0));
	float commit = smoothstep(0.80, 1.0, progress);
	// A short tapered tongue of light emerges from between the planted feet.
	vec2 source = ground - source_offset;
	float foot = 1.0 - smoothstep(2.0, 5.0, length(source * vec2(0.70, 1.0)));
	if (shape == 1 || shape == 2 || dot(source_offset, source_offset) > 0.01) {
		vec2 local = vec2(dot(source, source_axis), dot(source, vec2(-source_axis.y, source_axis.x)));
		float shaft = abs(local.y) + 0.19 * abs(local.x - 7.0);
		foot = (1.0 - smoothstep(3.2, 5.0, shaft))
				* smoothstep(-8.0, -3.0, local.x) * (1.0 - smoothstep(origin_radius - 4.0, origin_radius, local.x));
	}
	foot *= float(mark_origin);
	float marks = 0.0;
	if (shape == 2) {
		float tooth = mod(ground.x + abs(ground.y) * 0.90 - progress * reach + 29.0, 58.0) - 29.0;
		float wings = 1.0 - smoothstep(half_width * 0.25, half_width * 0.76, abs(ground.y));
		marks = (1.0 - smoothstep(0.0, 8.0, abs(tooth))) * wings;
	}
	float accent = max(foot, fringe * mask);
	vec3 hue = pigment.rgb * (0.86 + 0.035 * grain + 0.22 * wave + 0.15 * marks);
	hue = mix(hue, leading_color.rgb * 1.38, accent);
	float wash = mix(0.18, 0.34, depth) + 0.09 * wave + 0.045 * marks;
	float opacity = max(mask * mix(wash, 0.48, commit), accent * 0.52);
	if (wave_only) {
		opacity = max(wave * 0.42, fringe * 0.52) * mask;
	}
	// FloorWarnings composites every layer at 0.52 opacity, including intersections.
	COLOR = vec4(hue, clamp(opacity / 0.52, 0.0, 1.0) * COLOR.a * pigment.a);
}
