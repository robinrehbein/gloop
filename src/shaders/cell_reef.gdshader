shader_type spatial;
render_mode cull_disabled, shadows_disabled, specular_disabled;

// Plants and stones of the cell world. UV2.x is how far a point swings with the water.

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float phase = MODEL_MATRIX[3].x * 0.31 + MODEL_MATRIX[3].z * 0.23;
	float swing = UV2.x;
	at.x += (sin(TIME * 0.9 + phase + at.y * 0.42) + 0.4 * sin(TIME * 1.7 + phase * 2.0 + at.y * 0.8)) * swing;
	at.z += cos(TIME * 0.75 + phase * 1.3 + at.y * 0.38) * swing * 0.8;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	COLOR.rgb *= mix(vec3(0.82), vec3(1.16), fract(phase * 1.7));
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float rim = 1.0 - abs(dot(n, normalize(VIEW)));
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.7;
	EMISSION = COLOR.rgb * (COLOR.a * 0.9 + rim * rim * 0.34);
}

void light() {
	// Soft wrapped light, as through a lot of water.
	float w = clamp(dot(NORMAL, LIGHT) * 0.5 + 0.5, 0.0, 1.0);
	DIFFUSE_LIGHT += w * w * LIGHT_COLOR * ATTENUATION * 0.42;
}
