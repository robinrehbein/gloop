shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Gloop eye: ink-dark ball, luminous iris and a droplet pupil. Looks along local +Z.
uniform vec3 ink_color : source_color = vec3(0.020, 0.055, 0.075);
uniform vec3 iris_color : source_color = vec3(0.20, 0.92, 0.80);
uniform vec3 iris_edge : source_color = vec3(0.98, 0.66, 0.26);
uniform float iris_size = 0.66;
uniform float glow = 0.75;

varying vec3 v_dir;

void vertex() {
	v_dir = normalize(VERTEX);
}

void fragment() {
	vec3 d = normalize(v_dir);
	vec2 p = d.xy;
	float r = length(p);
	float front = smoothstep(0.0, 0.10, d.z);

	float fibre = 0.5 + 0.5 * sin(atan(p.y, p.x) * 22.0 + sin(r * 26.0) * 0.9);
	float iris = (1.0 - smoothstep(iris_size - 0.06, iris_size, r)) * front;
	vec3 iris_rgb = mix(iris_edge, iris_color, smoothstep(0.20, iris_size, r));
	iris_rgb *= mix(0.68, 1.12, fibre) * mix(1.15, 0.45, smoothstep(iris_size * 0.70, iris_size, r));

	// Droplet pupil: round below, drawn to a tip above.
	vec2 q = p - vec2(0.0, -0.05);
	float width = 0.24 * (1.0 - smoothstep(0.02, 0.44, q.y));
	float pupil = 1.0 - smoothstep(0.82, 1.0, length(vec2(q.x / max(width, 0.004), min(q.y, 0.0) / 0.24)));
	pupil *= (1.0 - smoothstep(0.38, 0.42, q.y)) * front;

	vec3 col = mix(ink_color, iris_rgb, iris);
	col = mix(col, vec3(0.004, 0.010, 0.016), pupil);

	ALBEDO = col;
	// Wet highlights sit in view space, so every eye catches the same light.
	vec3 n = normalize(NORMAL);
	float glint = smoothstep(0.978, 0.988, dot(n, normalize(vec3(-0.30, 0.42, 0.86))));
	glint += 0.55 * smoothstep(0.994, 0.997, dot(n, normalize(vec3(0.24, -0.20, 0.95))));

	EMISSION = iris_rgb * iris * (1.0 - pupil) * glow * 0.45 + vec3(0.92, 1.0, 0.98) * glint * 0.9;
	ROUGHNESS = 0.08;
	SPECULAR = 0.62;
}
