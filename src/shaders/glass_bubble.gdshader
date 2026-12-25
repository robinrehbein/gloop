shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;

uniform vec4 tint_color : source_color = vec4(0.55, 0.92, 1.0, 1.0);
uniform vec4 rim_color : source_color = vec4(0.84, 0.98, 1.0, 1.0);
uniform float alpha_base : hint_range(0.02, 0.6) = 0.12;

varying vec3 v_local_norm;

void vertex() {
	v_local_norm = NORMAL;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	vec3 ln = normalize(v_local_norm);

	// NaN-safe, mobile-fast Fresnel via multiply chain (no pow/sqrt)
	float ndotv = clamp(dot(n, v), 0.0, 1.0);
	float omv = 1.0 - ndotv;
	float omv2 = omv * omv;
	float rim_edge = omv2 * omv;
	float rim_body = smoothstep(0.24, 0.82, omv);

	// Curated aqua-cyan-pearl soap-film iridescence (avoids muddy red/grey rainbow hues)
	float swirl = sin(ln.x * 2.6 - ln.z * 2.1 + TIME * 0.44) * 0.45;
	float film_phase = omv * 4.4 + ln.y * 2.2 + swirl + TIME * 0.52;
	float band_a = 0.5 + 0.5 * sin(film_phase);
	float band_b = 0.5 + 0.5 * sin(film_phase * 0.74 + 2.0 + ln.x * 1.4);

	vec3 irid_aqua = mix(tint_color.rgb, vec3(0.20, 0.84, 0.86), 0.42);
	vec3 irid_pearl = mix(rim_color.rgb, vec3(0.78, 0.94, 1.00), 0.44);
	vec3 irid_opal = vec3(0.56, 0.68, 1.00);
	vec3 irid_col = mix(irid_aqua, irid_pearl, band_a);
	irid_col = mix(irid_col, irid_opal, smoothstep(0.35, 0.95, band_b) * 0.30);

	// Crisp upper-right pearl dome glint (replaces stacked GGX + emissive white-out blob)
	vec3 key_dir = vec3(0.420, 0.720, 0.552);
	vec3 half_k = normalize(key_dir + v);
	float ndoth = clamp(dot(n, half_k), 0.0, 1.0);
	float glint_halo = smoothstep(0.935, 0.992, ndoth);
	float glint_pin = smoothstep(0.976, 0.997, ndoth);

	// Subtle lower-left seafloor caustic bounce crescent tucked along the inner rim
	vec3 bounce_dir = vec3(-0.620, -0.770, 0.150);
	vec3 half_b = normalize(bounce_dir + v);
	float ndoth_b = clamp(dot(n, half_b), 0.0, 1.0);
	float bounce_arc = smoothstep(0.84, 0.985, ndoth_b) * rim_body;

	// Compose delicate soap-film sheen calibrated for ACES (exposure 0.88, glow_hdr_threshold 1.34)
	vec3 col = mix(tint_color.rgb * 0.90, irid_col, clamp(rim_body * 0.82 + 0.18, 0.0, 1.0));
	col = mix(col, mix(rim_color.rgb, vec3(0.84, 0.96, 1.00), 0.35), rim_edge * 0.58);
	col = mix(col, vec3(0.32, 0.88, 0.92), bounce_arc * 0.55);

	vec3 glint_col = mix(vec3(0.72, 0.93, 1.00), vec3(0.98, 1.02, 1.04), glint_pin);
	col = mix(col, glint_col, clamp(glint_halo * 0.58 + glint_pin * 0.86, 0.0, 0.94));
	ALBEDO = min(col, vec3(1.06));

	// Transparent airy interior with silky iridescent rim and crisp specular catchlights
	float core_alpha = alpha_base * 0.22;
	float edge_alpha = rim_body * (0.34 + alpha_base * 1.10) + rim_edge * 0.30;
	float glint_alpha = glint_halo * 0.18 + glint_pin * 0.44 + bounce_arc * 0.18;
	ALPHA = clamp(core_alpha + edge_alpha + glint_alpha, 0.0, 0.78);
}
