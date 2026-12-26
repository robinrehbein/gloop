shader_type spatial;
render_mode cull_back, diffuse_burley, specular_disabled, shadows_disabled;

// Distant island: jungle canopy, bare cliffs and a thin beach. Haze comes from the fog.
uniform sampler2D ground_noise : filter_linear_mipmap, repeat_enable;
uniform float water_level = 0.0;

varying vec3 v_pos;
varying vec3 v_nrm;

void vertex() {
	v_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = v_pos.xz + v_pos.y * vec2(0.4, 0.3);
	float crowns = texture(ground_noise, p * 0.0065).a;
	float broad = texture(ground_noise, p * 0.0016).r;
	float h = v_pos.y - water_level;
	vec3 jungle = mix(vec3(0.020, 0.050, 0.016), vec3(0.085, 0.140, 0.032), crowns * 0.75 + broad * 0.35);
	vec3 cliff = mix(vec3(0.13, 0.11, 0.09), vec3(0.30, 0.26, 0.21), texture(ground_noise, vec2(p.x * 0.02, v_pos.y * 0.05)).r);
	float steep = smoothstep(0.42, 0.62, 1.0 - v_nrm.y + (crowns - 0.5) * 0.22);
	vec3 col = mix(jungle, cliff, steep);
	ALBEDO = mix(vec3(0.62, 0.52, 0.36), col, smoothstep(1.4, 2.6, h + (broad - 0.5) * 1.5));
	// Crown tops catch the light, the gaps between them fall dark.
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(0.0, (crowns - 0.5) * 0.8, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
}
