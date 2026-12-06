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
	float aa = max(fwidth(boundary), 0.8);
	float inside = 1.0 - smoothstep(-aa, aa, boundary);
	float charged = reach * progress;
	// Thin pigment gathers in the grooves. Short incisions echo the stone's carved border.
	float grain = sin(ground.y * 0.29 + sin(ground.x * 0.13)) * sin(ground.x * 0.17);
	float wash = 0.11 + 0.022 * grain + 0.06 * (1.0 - smoothstep(charged - 4.0, charged, travel));
	float edge = 1.0 - smoothstep(0.0, 4.0 + aa, abs(boundary + 1.4));
	float chisel = smoothstep(0.71, 0.97, cos(ground.x * 0.19 + ground.y * 0.23));
	wash += 0.055 * chisel * (1.0 - smoothstep(0.0, 2.2, abs(boundary + 8.0)));
	float pulse = 0.5 + 0.5 * sin(progress * 13.0 - 1.0);
	float wave = (1.0 - smoothstep(0.0, 5.0 + aa, abs(travel - charged))) * inside;
	float density = max(wash * inside, max((0.39 + 0.16 * pulse) * edge, 0.57 * wave));
	vec3 hue = pigment.rgb * mix(0.79, 1.06, max(edge, wave));
	COLOR = vec4(hue, min(density, 0.58) * COLOR.a * pigment.a);
}
