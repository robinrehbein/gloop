shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec4 ray_color : source_color = vec4(0.48, 0.95, 0.92, 0.16);
uniform float intensity : hint_range(0.1, 3.0) = 1.0;
uniform float sway_speed : hint_range(0.0, 3.0) = 0.45;

varying vec2 v_uv;

void vertex() {
	v_uv = UV;
	float t = TIME * sway_speed;
	float w = clamp(UV.y, 0.0, 1.0);
	// Anchor the apex smoothly while allowing gentle bottom drift with zero seam cracking.
	float sway_weight = w * (0.45 + 0.55 * w);
	vec3 base_pos = VERTEX;
	VERTEX.x += sin(t + base_pos.z * 0.25) * 0.30 * sway_weight;
	VERTEX.z += cos(t * 0.8 + base_pos.x * 0.25) * 0.22 * sway_weight;
}

void fragment() {
	vec3 n = NORMAL * inversesqrt(max(dot(NORMAL, NORMAL), 1e-8));
	vec3 vdir = VIEW * inversesqrt(max(dot(VIEW, VIEW), 1e-8));

	// Smooth lateral feathering drives grazing cone/cylinder silhouettes to exact 0.0 (no hard lines).
	// NaN-safe, pow-free multiply chain keeps mobile ALU fast while matching an airy core falloff.
	float ndotv = abs(clamp(dot(n, vdir), -1.0, 1.0));
	float edge_feather = smoothstep(0.04, 0.54, ndotv);
	float radial_fade = edge_feather * ndotv * ndotv;

	// Smooth longitudinal fade at both open cylinder rims (strictly ascending smoothstep edges).
	float v = clamp(v_uv.y, 0.0, 1.0);
	float top_fade = smoothstep(0.0, 0.22, v);
	float bot_fade = 1.0 - smoothstep(0.16, 0.96, v);
	float vert_fade = top_fade * bot_fade;

	// Soft seamless drifting light ribbons (integer multiples of TAU prevent UV wrap seams).
	float t = TIME * sway_speed;
	float phi = v_uv.x * 6.2831853;
	float rib1 = 0.5 + 0.5 * sin(phi * 3.0 + t * 0.75 + v * 0.9);
	float rib2 = 0.5 + 0.5 * sin(phi * 5.0 - t * 0.55 + v * 1.4 + 1.2);
	float rib3 = 0.5 + 0.5 * sin(phi * 2.0 + t * 0.35 - v * 0.6 + 2.4);
	float streak_raw = rib1 * 0.45 + rib2 * 0.30 + rib3 * 0.25;
	float shimmer = mix(0.62, 1.0, smoothstep(0.14, 0.92, streak_raw));
	float caustic_pulse = 0.88 + 0.12 * sin(v * 7.0 - t * 1.15 + phi);
	float pattern = shimmer * caustic_pulse;

	// Subtle cool depth shift on aqua/underwater shafts while keeping warm golden beams pure.
	vec3 base_col = max(ray_color.rgb, vec3(0.0));
	float cool_mask = clamp((base_col.b - base_col.r) * 1.5 + 0.15, 0.0, 1.0);
	vec3 upper_col = base_col * 1.05;
	vec3 lower_col = mix(base_col, base_col * vec3(0.74, 0.90, 1.06), cool_mask * 0.48);
	vec3 ray_col = mix(upper_col, lower_col, v);

	// Soft-knee intensity compression for Forward Mobile ACES (exposure 0.88, glow threshold 1.34).
	float safe_intensity = max(intensity, 0.0);
	float energy = safe_intensity / (0.72 + safe_intensity * 0.48);
	float face_weight = FRONT_FACING ? 1.0 : 0.72;

	ALBEDO = min(ray_col * energy * mix(0.84, 1.0, pattern), vec3(1.08));
	ALPHA = clamp(radial_fade * vert_fade * clamp(ray_color.a, 0.0, 1.0) * pattern * face_weight, 0.0, 0.58);
}
