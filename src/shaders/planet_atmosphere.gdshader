shader_type spatial;
render_mode blend_add, cull_front, unshaded, depth_draw_never;

uniform vec4 atmosphere_color : source_color = vec4(0.30, 0.74, 1.0, 1.0);
uniform float intensity : hint_range(0.1, 3.0) = 1.25;
uniform float power : hint_range(1.0, 8.0) = 3.2;
// Radius of the planet inside, as a share of this shell. Then the air is densest at the
// horizon and thins out from there. 0 keeps the plain glow for suns and halos.
uniform float body_share : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	// Abs dot works reliably with cull_front regardless of backface normal flipping.
	// On a cull_front shell, nv = 0 is the outer mesh silhouette and increases toward the planet limb.
	float nv = abs(clamp(dot(NORMAL, VIEW), -1.0, 1.0));

	// Smooth outer feathering drives emission to exact 0.0 at the outer shell boundary (no hard ring).
	float optical = smoothstep(0.0, 0.46, nv);
	float feather = smoothstep(0.0, 0.22, nv);

	// NaN-safe Rayleigh limb falloff respecting `power` (1.0..8.0) with a soft exosphere veil.
	float exp_inner = mix(1.35, 3.0, clamp((power - 1.0) / 7.0, 0.0, 1.0));
	float limb = pow(max(optical, 1e-4), exp_inner);
	float scatter = clamp((limb * 0.84 + optical * 0.24) * feather, 0.0, 1.0);

	if (body_share > 0.0) {
		float height = clamp((sqrt(max(1.0 - nv * nv, 0.0)) - body_share) / (1.0 - body_share), 0.0, 1.0);
		scatter = exp(-height * 4.2) * (1.0 - smoothstep(0.55, 1.0, height));
		optical = 1.0 - height;
	}

	// Subtle aqua-cerulean horizon wrap on cool/terrestrial atmospheres while preserving warm worlds.
	vec3 base_col = max(atmosphere_color.rgb, vec3(0.0));
	float cool_mask = clamp((base_col.b - base_col.r) * 1.8 + 0.25, 0.0, 1.0);
	vec3 outer_tint = mix(base_col, base_col * vec3(0.68, 0.84, 1.0), cool_mask * 0.50);
	vec3 horizon_aqua = mix(base_col, vec3(0.20, 0.76, 1.0), cool_mask * 0.36);
	vec3 scatter_col = mix(outer_tint, horizon_aqua, optical * optical);

	// Soft-knee intensity compression for Forward Mobile ACES (exposure 0.88, glow threshold 1.34).
	float safe_intensity = max(intensity, 0.0);
	float energy = safe_intensity / (0.72 + safe_intensity * 0.58);

	ALBEDO = min(scatter_col * energy, vec3(1.18));
	ALPHA = clamp(scatter * clamp(atmosphere_color.a, 0.0, 1.0), 0.0, 0.78);
}
