shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.14, 0.72, 0.84, 0.84);
uniform vec4 deep_color : source_color = vec4(0.04, 0.34, 0.62, 0.94);
uniform vec4 foam_color : source_color = vec4(0.88, 0.97, 1.0, 0.92);
uniform float wave_speed = 0.85;
uniform float wave_scale = 0.24;
uniform float wave_height = 0.08;

varying vec3 v_world_pos;

// Precision-safe 2D hash (mobile-friendly, avoids high-coord striping)
float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * wave_speed;
	float wx = wp.x * wave_scale;
	float wz = wp.z * wave_scale;
	float a1 = wx + t;
	float a2 = wz * 0.85 - t * 0.7;
	float a3 = (wx + wz) * 1.7 - t * 1.25;
	float w1 = sin(a1) * cos(a2);
	float w2 = sin(a3) * 0.5;
	VERTEX.y += (w1 + w2) * wave_height;

	// Analytical swell normal keeps sunlight gliding smoothly across waves
	float dhdx = (cos(a1) * cos(a2) + cos(a3) * 0.85) * wave_scale * wave_height;
	float dhdz = (-sin(a1) * sin(a2) * 0.85 + cos(a3) * 0.85) * wave_scale * wave_height;
	NORMAL = normalize(vec3(-dhdx, 1.0, -dhdz));
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * wave_speed;
	vec2 p1 = (v_world_pos.xz * 0.16 + vec2(t * 0.055, t * 0.032)) * 3.0;
	vec2 p2 = (v_world_pos.xz * 0.28 - vec2(t * 0.044, -t * 0.062)) * 4.5;
	float n1 = vnoise(p1);
	float n2 = vnoise(p2);
	float ripple = n1 * 0.56 + n2 * 0.44;

	// Dual-layer micro-normal perturbation (isotropic noise-space step, softened for serene gloss)
	float eps = 0.16;
	float nx1 = vnoise(p1 + vec2(eps, 0.0)) - n1;
	float nz1 = vnoise(p1 + vec2(0.0, eps)) - n1;
	float nx2 = vnoise(p2 + vec2(eps, 0.0)) - n2;
	float nz2 = vnoise(p2 + vec2(0.0, eps)) - n2;
	vec3 w_pert = vec3(-(nx1 * 0.20 + nx2 * 0.14), 0.0, -(nz1 * 0.20 + nz2 * 0.14));
	vec3 n_surf = normalize(NORMAL + (VIEW_MATRIX * vec4(w_pert, 0.0)).xyz);
	NORMAL = n_surf;

	// Safe Fresnel (avoids pow(0.0, y) on mobile GPUs) & radial lagoon-to-sea depth blend
	float ndotv = clamp(dot(n_surf, VIEW), 0.0, 1.0);
	float fresnel = pow(max(1.0 - ndotv, 0.0001), 3.2);
	float dist_f = clamp(length(v_world_pos.xz) / 58.0, 0.0, 1.0);

	// 3-stop aqua -> cerulean -> deep sapphire ramp (uniform-driven so day/night stays cohesive)
	vec3 lagoon_aqua = mix(shallow_color.rgb, foam_color.rgb, 0.14);
	vec3 mid_cerulean = mix(shallow_color.rgb, deep_color.rgb, 0.48);
	vec3 deep_sapphire = deep_color.rgb * vec3(0.72, 0.82, 0.96);
	float shelf_t = smoothstep(0.08, 0.62, dist_f);
	float abyss_t = smoothstep(0.45, 1.0, dist_f);
	vec3 water_rgb = mix(lagoon_aqua, mid_cerulean, clamp(shelf_t + (ripple - 0.5) * 0.16, 0.0, 1.0));
	water_rgb = mix(water_rgb, deep_sapphire, clamp(abyss_t * 0.82 + (1.0 - ripple) * 0.08, 0.0, 1.0));

	// Soft drifting caustic whispers from dual-layer noise interference (zero extra taps)
	float caustic_field = 1.0 - abs(n1 - n2) * 2.4;
	float caustic_whisper = smoothstep(0.68, 0.96, caustic_field) * smoothstep(0.32, 0.78, ripple);
	float shallow_mask = 1.0 - smoothstep(0.14, 0.68, dist_f);
	vec3 caustic_tint = mix(shallow_color.rgb, foam_color.rgb, 0.42);
	water_rgb = mix(water_rgb, caustic_tint, caustic_whisper * (0.20 * shallow_mask + 0.04));

	// Soft sky-reflection sheen across grazing water (replaces chalky white fresnel wash)
	vec3 sky_sheen = mix(shallow_color.rgb, foam_color.rgb, 0.54);
	water_rgb = mix(water_rgb, sky_sheen, fresnel * 0.30);

	// Delicate shoreline / crest foam lace breakup (all smoothstep edges strictly e0 < e1)
	float foam_lace = smoothstep(0.62, 0.86, ripple) * smoothstep(0.38, 0.78, n2);
	float shore_zone = 1.0 - smoothstep(0.18, 0.42, dist_f);
	float shore_crest = shore_zone * smoothstep(0.52, 0.76, ripple + caustic_whisper * 0.14);
	float drift_foam = smoothstep(0.68, 0.90, n1) * smoothstep(0.56, 0.84, n2);
	float foam_mask = clamp(foam_lace * 0.28 + shore_crest * 0.30 + drift_foam * 0.14, 0.0, 0.58);
	water_rgb = mix(water_rgb, foam_color.rgb, foam_mask);

	// Tamed specular & silky roughness calibrated for Forward Mobile / ACES (exposure 0.88, bloom 1.34)
	ALBEDO = water_rgb;
	ALPHA = clamp(mix(shallow_color.a * 0.90, deep_color.a, smoothstep(0.06, 0.78, dist_f)) + fresnel * 0.09 + foam_mask * 0.10, 0.0, 0.98);
	ROUGHNESS = clamp(0.24 + (0.5 - ripple) * 0.09 + foam_mask * 0.24 - fresnel * 0.04, 0.20, 0.54);
	METALLIC = 0.02;
	SPECULAR = clamp(0.42 + fresnel * 0.07 - foam_mask * 0.12, 0.28, 0.49);
}
