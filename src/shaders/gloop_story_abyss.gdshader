shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

// Everything below the waterline: petrol fading to ink, with soft shafts from the point of impact.
uniform vec3 near_color : source_color = vec3(0.030, 0.200, 0.235);
uniform vec3 deep_color : source_color = vec3(0.004, 0.026, 0.038);
uniform vec3 shaft_color : source_color = vec3(0.42, 0.80, 0.70);
uniform float light = 0.0;

varying vec3 v_dir;

void vertex() {
	v_dir = VERTEX;
}

void fragment() {
	vec3 dir = normalize(v_dir);
	vec3 col = mix(near_color, deep_color, smoothstep(0.02, 0.60, -dir.y));
	// Shafts fan out from above, straight ahead (-Z).
	float x = dir.x / max(1.0 - dir.y * 0.4, 0.2);
	float fan = x / (0.35 + 0.9 * max(0.35 - dir.y, 0.0));
	float beams = 0.5 + 0.5 * sin(fan * 17.0 + TIME * 0.35) * sin(fan * 9.0 - TIME * 0.22 + 1.3);
	float mask = exp(-fan * fan * 3.2) * step(dir.z, 0.0) * exp(dir.y * 2.2) * smoothstep(0.0, 0.32, -dir.y);
	col += shaft_color * beams * mask * 0.34 * light;
	ALBEDO = col;
}
