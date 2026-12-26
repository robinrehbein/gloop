shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled, shadows_disabled;

instance uniform float spin = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float turn = spin * (log(r + 0.08) * 5.0 + TIME * 1.3);
	float line = pow(0.5 + 0.5 * sin(a * 5.0 - turn * 2.2), 5.0) * 0.6;
	line += pow(0.5 + 0.5 * sin(a * 9.0 - turn * 3.1 + 1.7), 7.0) * (0.4 + 0.4 * sin(r * 11.0 + a));
	float body = smoothstep(1.0, 0.55, r) * smoothstep(0.04, 0.30, r);
	ALBEDO = vec3(0.62, 0.92, 0.94);
	ALPHA = clamp(line, 0.0, 1.0) * body * body * 0.13 + body * 0.03;
}
