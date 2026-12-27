shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_lambert_wrap, specular_schlick_ggx;

#include "res://src/shaders/include/coat_patterns.gdshaderinc"

uniform vec4 base_color : source_color = vec4(0.18, 0.85, 0.72, 1.0);
uniform vec4 coat_color : source_color = vec4(0.95, 0.50, 0.33, 1.0);
uniform vec4 detail_color : source_color = vec4(1.0, 0.88, 0.48, 1.0);
uniform int pattern_type = 1;
uniform float rim_strength : hint_range(0.0, 2.5) = 1.15;
uniform float membrane_alpha : hint_range(0.2, 0.98) = 0.62;
uniform float pulse_speed : hint_range(0.2, 6.0) = 2.2;
uniform float pattern_scale : hint_range(1.0, 16.0) = 4.5;
uniform vec4 part_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float part_tint_amount : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_local_pos;
varying vec3 v_local_norm;

// Artifact-free 3D hash (Dave Hoskins) for mobile GPU precision
float hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

// Gently tame overly bright pigments (linear Rec.709 luma) so ACES + bloom keeps silky hue
vec3 balance_pigment(vec3 c) {
	float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
	float scale = (lum > 0.72) ? mix(1.0, 0.72 / lum, 0.55) : 1.0;
	return c * scale;
}

float value_noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash3(i + vec3(0.0, 0.0, 0.0)), hash3(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(hash3(i + vec3(0.0, 1.0, 0.0)), hash3(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0.0, 0.0, 1.0)), hash3(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(hash3(i + vec3(0.0, 1.0, 1.0)), hash3(i + vec3(1.0, 1.0, 1.0)), f.x), f.y),
		f.z
	);
}

void vertex() {
	v_local_pos = VERTEX;
	v_local_norm = NORMAL;
	// Subtle organic membrane breathing
	float breathe = sin(TIME * pulse_speed + VERTEX.z * 3.5 + VERTEX.x * 2.5) * 0.016;
	VERTEX += NORMAL * breathe;
}

void fragment() {
	float pulse = 0.5 + 0.5 * sin(TIME * pulse_speed);
	vec3 ln = normalize(v_local_norm);
	vec3 base_rgb = balance_pigment(base_color.rgb);
	vec3 coat_rgb = balance_pigment(coat_color.rgb);
	vec3 detail_rgb = balance_pigment(detail_color.rgb);
	vec3 col = base_rgb;
	vec3 p = v_local_pos * pattern_scale;

	if (pattern_type == 1) {
		float n = value_noise(p * 1.3 + vec3(0.0, 0.0, TIME * 0.2));
		col = mix(col, coat_rgb, smoothstep(0.46, 0.68, n) * 0.62);
	} else if (pattern_type == 2) {
		float wave = sin(p.z * 2.2 + value_noise(p) * 1.8);
		col = mix(col, coat_rgb, smoothstep(0.18, 0.56, wave) * 0.58);
	} else if (pattern_type == 3) {
		float g = smoothstep(-0.38, 0.56, ln.y);
		col = mix(detail_rgb, base_rgb, g);
	} else if (pattern_type > 3) {
		col = mix(col, coat_rgb, coat_cover(pattern_type, p, value_noise(p), ln.y, 1.0) * 0.62);
	}

	// Per-part paint override tint
	col = mix(col, balance_pigment(part_tint.rgb), part_tint_amount);

	// Soft inner nucleus halo & drifting organelles (kept delicate so 3D nucleus reads crisply)
	float nuc_dist = length(v_local_pos - vec3(0.0, 0.0, 0.12));
	float nucleus_glow = (1.0 - smoothstep(0.10, 0.56, nuc_dist)) * (0.42 + 0.24 * pulse);

	vec3 org_p = v_local_pos * 5.2 + vec3(sin(TIME * 0.6) * 0.35, cos(TIME * 0.5) * 0.35, TIME * 0.25);
	float org_n = value_noise(org_p);
	float organelles = smoothstep(0.68, 0.86, org_n) * 0.44;

	// Dual-lobe jelly Fresnel (x^1.5 subsurface wrap, x^3.0 crisp outer rim; NaN-safe, single sqrt)
	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float omv = max(1.0 - ndotv, 0.0);
	float sss_wrap = omv * sqrt(omv);
	float rim_tight = sss_wrap * sss_wrap;

	// Soft iridescent aqua-cyan rim wrapping cleanly around the silhouette
	float irid_wave = 0.5 + 0.5 * sin(TIME * 1.15 + v_local_pos.y * 3.2 + v_local_pos.z * 1.8);
	vec3 aqua_rim = mix(vec3(0.28, 0.88, 0.96), vec3(0.56, 0.98, 0.92), irid_wave);
	vec3 irid_col = mix(col, aqua_rim, 0.42 + 0.22 * sss_wrap);

	// Gentle cool subsurface jelly depth in the core so warm internal organs pop cleanly
	vec3 core_col = mix(col, col * vec3(0.76, 0.90, 0.98), (1.0 - sss_wrap) * 0.28);
	vec3 final_col = mix(core_col, detail_rgb, nucleus_glow * 0.36 + organelles * 0.32);
	final_col = mix(final_col, irid_col, rim_tight * 0.46 + sss_wrap * 0.14);

	ALBEDO = final_col;
	ROUGHNESS = mix(0.32, 0.22, rim_tight);
	METALLIC = 0.0;
	SPECULAR = 0.36;
	BACKLIGHT = mix(col, aqua_rim, 0.35) * 0.24;
	ALPHA = clamp(membrane_alpha * 0.84 + sss_wrap * 0.22 + rim_tight * 0.20 + organelles * 0.08 + part_tint_amount * 0.14, 0.20, 0.96);

	// Bloom-safe bioluminescence calibrated for ACES (exposure 0.88, glow_hdr_threshold 1.34)
	vec3 rim_emit = irid_col * (rim_tight * 0.54 + sss_wrap * 0.09) * rim_strength;
	vec3 inner_emit = (final_col * 0.09) + (detail_rgb * (nucleus_glow * 0.34 + organelles * 0.26));
	EMISSION = min(rim_emit + inner_emit, vec3(0.95));
}
