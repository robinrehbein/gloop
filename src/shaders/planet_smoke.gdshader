shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_lambert_wrap, specular_disabled, shadows_disabled;

// Puffs that rise from a volcano, spread and fade. COLOR.r is the place in the row.
varying float v_age;

void vertex() {
	v_age = fract(COLOR.r + TIME * 0.16);
	float wide = mix(0.12, 0.36, v_age) * smoothstep(0.0, 0.12, v_age);
	float sway = COLOR.r * 40.0 + TIME * 0.5;
	VERTEX = VERTEX * wide + vec3(sin(sway) * 0.22 * v_age + 0.34 * v_age * v_age, 0.72 + v_age * 1.25, cos(sway) * 0.22 * v_age);
}

void fragment() {
	float edge = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = mix(vec3(0.34, 0.24, 0.22), vec3(0.50, 0.50, 0.54), v_age);
	EMISSION = vec3(1.0, 0.36, 0.08) * 0.7 * (1.0 - smoothstep(0.0, 0.25, v_age));
	ALPHA = edge * 0.72 * (1.0 - v_age);
}
