shader_type canvas_item;
render_mode blend_mix;

// STYXBORN doom-drop impact blade: a crisp, localised crimson-and-ink sword that stabs straight down
// onto the target, flashes white-hot on contact and then dissolves. Strictly confined to its own small
// quad (about 150 x 300 px in the game) - never a screen-height beam.
// UV.y = 1 is the impact point (blade tip lands there); the blade hovers above it first.

uniform float progress : hint_range(0.0, 1.0) = 0.3;
uniform vec4 tint : source_color = vec4(0.95, 0.1, 0.16, 1.0);
uniform float seed : hint_range(0.0, 64.0) = 1.0;

float hash11(float p) {
	float q = fract(p * 0.1031);
	q *= q + 33.33;
	q *= q + q;
	return fract(q);
}

void fragment() {
	vec4 m = COLOR;
	vec2 p = vec2((UV.x - 0.5) * 2.0, UV.y * 2.0 - 1.0);
	float prog = clamp(progress, 0.0, 1.0);
	float drop = 1.0 - pow(1.0 - clamp(prog / 0.32, 0.0, 1.0), 3.0);
	float landed = smoothstep(0.3, 0.38, prog);
	float life = 1.0 - smoothstep(0.62, 1.0, prog);

	// blade geometry: tip at ty (descends to y = 0.92), blade rises 1.15 above it
	float ty = mix(-0.55, 0.92, drop);
	float t = (ty - p.y) / 1.15;
	float half_w = 0.2 * pow(clamp(t, 0.0, 1.0), 0.65);
	float guard_t = 0.86;
	float on_blade = step(0.0, t) * step(t, 1.0);
	float sd_blade = (abs(p.x) - half_w) * on_blade + (1.0 - on_blade) * 1.0;
	float guard = step(abs(t - guard_t), 0.035) * step(abs(p.x), 0.46) * on_blade;
	float blade = (1.0 - smoothstep(-0.004, 0.008, sd_blade)) * on_blade;
	float shape_a = max(blade, guard);
	float outline = (1.0 - smoothstep(0.0, 0.016, sd_blade - 0.028)) * on_blade;
	outline = max(outline, (1.0 - smoothstep(0.0, 0.012, abs(t - guard_t) - 0.05)) * step(abs(p.x), 0.5) * on_blade);

	// cel shading: crimson body, darker fuller on the right, white-hot spine
	vec3 crimson = mix(vec3(0.85, 0.06, 0.1), tint.rgb, 0.5);
	float right = smoothstep(0.0, 0.08, p.x);
	vec3 body = mix(crimson * 1.1, crimson * 0.55, right);
	float spine = 1.0 - smoothstep(0.0, 0.035, abs(p.x + 0.02));
	body = mix(body, vec3(1.0, 0.92, 0.88) * 1.45, spine * smoothstep(0.1, 0.4, t));
	body = mix(body, vec3(1.0, 0.72, 0.42) * 1.1, guard);

	// dark-ink speed lines streaking above the descending blade
	float lane = floor((p.x + 1.0) * 5.5);
	float lh = hash11(lane + seed * 3.0);
	float lf = fract((p.x + 1.0) * 5.5);
	float line_x = 1.0 - smoothstep(0.05, 0.1, abs(lf - 0.5));
	float line_y = smoothstep(ty - 1.15 - 0.55 * lh, ty - 1.15, p.y) * (1.0 - smoothstep(ty - 1.15, ty - 0.9, p.y)) * step(p.y, ty);
	float speed = line_x * step(0.45, lh) * line_y * (1.0 - landed) * 0.85;

	vec3 ink = vec3(0.04, 0.0, 0.03);
	float a_shape = shape_a * life;
	float a_out = outline * (1.0 - shape_a) * life * 0.95;
	float a_speed = speed * (1.0 - a_shape);
	vec3 acc = body * a_shape + ink * (a_out + a_speed) * (1.0 - a_shape);
	float acc_a = a_shape + (a_out + a_speed) * (1.0 - a_shape);

	// impact flash on the floor at the tip once it lands
	float flash_r = length(vec2(p.x * 1.0, (p.y - 0.92) * 2.6));
	float flash = (1.0 - smoothstep(0.0, 0.34, flash_r)) * landed * (1.0 - smoothstep(0.38, 0.7, prog));
	acc = mix(acc, vec3(1.0, 0.9, 0.82) * 1.45, flash);
	acc_a = max(acc_a, flash);

	// bound to the quad and feather the top edge to zero
	float feather = smoothstep(-1.0, -0.82, p.y) * (1.0 - smoothstep(0.88, 1.0, abs(p.x)));
	COLOR = vec4(max(acc, vec3(0.0)), clamp(acc_a, 0.0, 1.0) * feather * m.a);
}
