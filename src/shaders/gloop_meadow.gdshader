shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, world_vertex_coords;

// Grass carpet. Every patch shares one instance layout; the vertex stage puts each tuft on the
// ground, drops those that must not grow there and lets them sink away with distance.
#include "res://src/shaders/include/world_sky.gdshaderinc"
#include "res://src/shaders/include/world_ground.gdshaderinc"

global uniform vec4 gloop_focus;

uniform float base_level = 0.0;
uniform float sand_top = 0.80;
uniform float far_end = 44.0;
uniform float tallness = 1.0;

varying vec3 v_col;
varying float v_tip;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float seed = fract(sin(dot(floor(at.xz * 23.0), vec2(12.9898, 78.233))) * 43758.5453);
	vec2 uv = map_uv(at.xz);
	vec4 ground = textureLod(ground_map, uv, 0.0);
	float h = textureLod(shore_map, uv, 0.0).r;
	float bare = bare_spots(at.xz);
	float lush = textureLod(ground_noise, at.xz * 0.027 + 0.3, 0.0).r;
	float grows = ground.a * (1.0 - bare * 0.95) * smoothstep(sand_top - 0.08, sand_top + 0.45, h + base_level + (lush - 0.5) * 0.5);
	float eye = distance(CAMERA_POSITION_WORLD, at);
	float keep = 1.0 - smoothstep(far_end * 0.50, far_end, eye + seed * far_end * 0.18);
	float size = step(seed * 0.92 + 0.04, grows) * keep * mix(0.60, 1.0, smoothstep(0.0, 0.7, grows));
	size *= tallness * mix(0.62, 1.30, smoothstep(0.30, 0.72, lush));
	// Far blades grow wider, so the carpet keeps its cover with fewer pixels each.
	float widen = 1.0 + smoothstep(5.0, 34.0, eye) * 1.7;

	vec3 rel = (VERTEX - at) * vec3(mix(1.0, size, 0.35), size, mix(1.0, size, 0.35)) * step(0.02, size);
	float up = UV.y;
	// Gusts roll across the meadow as visible bands, single blades shiver.
	vec2 wind = vec2(0.86, 0.51);
	float gust = textureLod(ground_noise, at.xz * 0.018 - wind * TIME * 0.055, 0.0).r;
	float bend = smoothstep(0.35, 0.80, gust) * 0.30 + 0.05 + sin(TIME * 2.6 + seed * 40.0 + at.x) * 0.035;
	rel.xz += wind * bend * up * up * size;
	rel.y -= bend * bend * up * up * size * 0.6;
	// Tufts lean away from whoever walks through.
	vec2 away = at.xz - gloop_focus.xz;
	float push = (1.0 - smoothstep(0.35, 1.25, length(away))) * step(0.5, gloop_focus.w) * (1.0 - smoothstep(0.8, 2.2, abs(gloop_focus.y - 0.9 - h - base_level)));
	rel.xz += normalize(away + 0.001) * push * up * 0.40;
	rel.y *= 1.0 - push * 0.55;

	rel.xz += UV2 * (widen - 1.0) * step(0.02, size);
	vec3 world = vec3(at.x, base_level + h - 0.03, at.z) + rel;
	vec3 gc = meadow_color(at.xz, ground.rgb);
	vec3 tip = gc * mix(vec3(1.05, 1.15, 0.90), vec3(1.55, 1.42, 0.90), fract(seed * 7.31));
	v_col = mix(gc * 0.45, tip, up * (0.55 + 0.45 * COLOR.r));
	v_col *= 1.0 + smoothstep(0.45, 0.85, gust) * 0.22 * up;
	v_tip = up;
	VERTEX = world;
	// Lit like the slope it stands on, not like single flat blades.
	NORMAL = normalize(vec3(0.0, 1.0, 0.0) + NORMAL * 0.45);
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = v_col;
	BACKLIGHT = v_col * vec3(0.75, 0.70, 0.25) * v_tip;
	ROUGHNESS = 0.70;
	SPECULAR = 0.18;
}
