shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Toy animals on a planet: every one hops on the spot now and then, in its own time.
void vertex() {
	float own = float(INSTANCE_ID) * 1.7;
	float pause = smoothstep(0.1, 0.5, sin(TIME * 0.7 + own * 2.3));
	VERTEX.y += abs(sin(TIME * 5.0 + own)) * 0.22 * pause;
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb * 0.10;
	ROUGHNESS = 0.75;
	SPECULAR = 0.2;
}
