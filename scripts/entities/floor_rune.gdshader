shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform int shape = 0;
uniform float reach = 128.0;
uniform float half_width = 32.0;
uniform float origin_radius = 26.0;
uniform bool wave_only = false;
uniform vec2 cone_normal = vec2(-0.5, 0.866);
uniform vec4 pigment : source_color = vec4(0.95, 0.23, 0.19, 1.0);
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
	float wave = 1.0 - smoothstep(0.0, 13.0 + 2.0 * grain, abs(swept));
	float commit = smoothstep(0.80, 1.0, progress);
	float foot = 1.0 - smoothstep(0.0, origin_radius, radius);
	float marks = 0.0;
	if (shape == 2) {
		float tooth = mod(ground.x + abs(ground.y) * 0.90 - progress * reach + 29.0, 58.0) - 29.0;
		float wings = 1.0 - smoothstep(half_width * 0.25, half_width * 0.76, abs(ground.y));
		marks = (1.0 - smoothstep(0.0, 8.0, abs(tooth))) * wings;
	}
	float light = max(foot, max(wave, 0.62 * marks));
	vec3 hue = mix(pigment.rgb * (0.79 + 0.04 * grain), pigment.rgb * 1.36 + vec3(0.34, 0.21, 0.14), light);
	float wash = mix(0.14, 0.34, depth) + 0.07 * wave + 0.045 * marks;
	float opacity = max(mask * mix(wash, 0.52, commit), foot * 0.35);
	if (wave_only) {
		opacity = wave * 0.52 * mask;
	}
	// FloorWarnings composites every layer at 0.52 opacity, including intersections.
	COLOR = vec4(hue, clamp(opacity / 0.52, 0.0, 1.0) * COLOR.a * pigment.a);
}
