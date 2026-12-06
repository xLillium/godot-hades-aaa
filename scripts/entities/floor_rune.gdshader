shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform int shape = 0;
uniform float reach = 128.0;
uniform float half_width = 32.0;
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
	}
	float aa = max(fwidth(boundary) * 0.7, 0.65);
	float inside = 1.0 - smoothstep(-aa, aa, boundary);
	float swept = reach * progress - travel;
	float fill = smoothstep(-2.0, 3.0, swept);
	float wave = (1.0 - smoothstep(1.0, 4.5, abs(swept))) * inside;
	float bevel = 1.0 - smoothstep(4.0 - aa, 4.0 + aa, abs(boundary));
	float inlay = 1.0 - smoothstep(1.6 - aa, 1.6 + aa, abs(boundary + 0.8));
	float marks = 0.0;
	if (shape == 2) {
		// The chevron tips and the charging wave both travel toward the landing.
		float tooth = mod(ground.x + abs(ground.y) * 0.82 - progress * 128.0 + 32.0, 64.0) - 32.0;
		float wings = 1.0 - smoothstep(half_width * 0.48, half_width * 0.65, abs(ground.y));
		marks = (1.0 - smoothstep(2.4, 4.8, abs(tooth))) * wings * smoothstep(0.0, 12.0, -boundary);
	}
	float flash = smoothstep(0.87, 0.99, progress);
	float etching = max(inlay, max(marks, wave * 0.78));
	vec3 enamel = mix(pigment.rgb * 1.28, vec3(1.35, 1.22, 1.14), flash);
	vec3 hue = mix(pigment.rgb, vec3(0.028, 0.010, 0.040), bevel);
	hue = mix(hue, enamel, etching);
	float alpha = max(inside * (0.12 + 0.20 * fill + 0.08 * flash), max(bevel * 0.92, etching * 0.94));
	COLOR = vec4(hue, alpha * COLOR.a * pigment.a);
}
