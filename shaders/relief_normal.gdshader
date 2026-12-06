shader_type canvas_item;
render_mode blend_disabled, unshaded;

// STYXBORN one-shot relief bake. Reads the painted chamber and writes its tangent-space normal map,
// so every painted seam, crack, rune and masonry joint is matched exactly.
// R/G = normal (OpenGL convention), B = material: 1.0 flagstone, 0.5 masonry / props, 0.0 open void.
// The canvas renderer rebuilds Z from R/G, which leaves B free for the floor shader.

uniform sampler2D albedo : filter_linear, repeat_disable;
// 11 x 11 cells, red = walkable flag.
uniform sampler2D cell_map : filter_nearest, repeat_disable;
// Chamber-space size covered by the bake, centred on the chamber origin.
uniform vec2 world_size = vec2(2539.52, 1587.2);
uniform vec2 half_tile = vec2(82.0, 43.0);
uniform float bevel_width = 12.0;
uniform float bevel_strength = 0.62;
uniform float carve_strength = 1.5;
// Broken planar facets across a slab (charred basalt).
uniform float facet_strength = 0.0;
// Woven area without stone bevels, in grid units: centre.xy, half extent.zw.
uniform vec4 soft_rect = vec4(-100.0, -100.0, 0.0, 0.0);

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float height_at(vec2 uv) {
	return dot(textureLod(albedo, uv, 0.0).rgb, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	float cover = textureLod(albedo, UV, 0.0).a;
	vec2 p = (UV - 0.5) * world_size;
	float sum = p.y / half_tile.y + 10.0;
	float diff = p.x / half_tile.x;
	vec2 cell = vec2(sum + diff, sum - diff) * 0.5;
	vec2 id = floor(cell + 0.5);
	float walk = 0.0;
	if (all(greaterThanEqual(id, vec2(0.0))) && all(lessThanEqual(id, vec2(10.0)))) {
		walk = textureLod(cell_map, (id + 0.5) / 11.0, 0.0).r;
	}

	// Carved detail: painted value is read as height at two scales.
	vec2 px = 1.0 / vec2(textureSize(albedo, 0));
	vec2 fine = vec2(height_at(UV + vec2(px.x * 1.5, 0.0)) - height_at(UV - vec2(px.x * 1.5, 0.0)),
			height_at(UV + vec2(0.0, px.y * 1.5)) - height_at(UV - vec2(0.0, px.y * 1.5)));
	vec2 broad = vec2(height_at(UV + vec2(px.x * 4.5, 0.0)) - height_at(UV - vec2(px.x * 4.5, 0.0)),
			height_at(UV + vec2(0.0, px.y * 4.5)) - height_at(UV - vec2(0.0, px.y * 4.5)));
	// Screen-space tilt: +x right, +y down. A surface faces away from its rising side.
	vec2 tilt = -(fine * 0.7 + broad * 0.45) * carve_strength;

	if (walk > 0.5) {
		bool woven = all(lessThan(abs(cell - soft_rect.xy), soft_rect.zw));
		vec2 f = cell - id;
		// Perpendicular distance in pixels to the two nearest flag edges.
		float span = 2.0 * half_tile.x * half_tile.y / length(half_tile);
		vec2 edge = (0.5 - abs(f)) * span;
		vec2 out_x = normalize(vec2(half_tile.y, half_tile.x));
		vec2 out_y = vec2(-out_x.x, out_x.y);
		vec2 lip = vec2(1.0) - smoothstep(vec2(1.5), vec2(bevel_width), edge);
		float strength = woven ? 0.0 : bevel_strength;
		tilt += (out_x * sign(f.x) * lip.x + out_y * sign(f.y) * lip.y) * strength;
		if (facet_strength > 0.0 && !woven) {
			vec2 q = p * vec2(1.0, 1.85) / 74.0;
			vec2 base = floor(q);
			float near1 = 8.0;
			float near2 = 8.0;
			vec2 plane = vec2(0.0);
			for (int y = -1; y <= 1; y++) {
				for (int x = -1; x <= 1; x++) {
					vec2 n = base + vec2(float(x), float(y));
					float d = distance(q, n + hash22(n));
					if (d < near1) {
						near2 = near1;
						near1 = d;
						plane = hash22(n + 41.0) - 0.5;
					} else if (d < near2) {
						near2 = d;
					}
				}
			}
			float groove = 1.0 - smoothstep(0.02, 0.11, near2 - near1);
			tilt += plane * facet_strength + normalize(plane + vec2(0.001)) * groove * facet_strength * 0.8;
		}
	}

	float len = length(tilt);
	if (len > 0.82) {
		tilt *= 0.82 / len;
	}
	float material = walk > 0.5 ? 1.0 : 0.5;
	// Open void keeps a flat normal and receives no relief lighting.
	float solid = smoothstep(0.45, 0.8, cover);
	COLOR = vec4(0.5 + 0.5 * tilt.x * solid, 0.5 - 0.5 * tilt.y * solid, material * solid, 1.0);
}
