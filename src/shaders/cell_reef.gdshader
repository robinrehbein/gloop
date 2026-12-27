shader_type spatial;
render_mode cull_disabled, shadows_disabled, specular_disabled;

// Plants and stones of the cell world. UV2.x is how far a point swings with the water.

varying vec3 spot;
varying float firm;

void vertex() {
	spot = VERTEX;
	// Only stones neither swing nor glow.
	firm = UV2.x < 0.001 && COLOR.a < 0.001 ? 1.0 : 0.0;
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
	// Richer and a little darker than the swimmers, so the scenery stays behind them.
	float grey = dot(COLOR.rgb, vec3(0.30, 0.59, 0.11));
	vec3 col = max(mix(vec3(grey), COLOR.rgb, 1.35), vec3(0.0)) * mix(0.62, 0.86, clamp(COLOR.a * 4.0, 0.0, 1.0));
	// Flanks fall into shade, tops catch the light; stones carry pores and bands.
	float up = (INV_VIEW_MATRIX * vec4(n, 0.0)).y;
	col *= mix(0.60, 1.10, smoothstep(-0.1, 0.95, up));
	vec3 q = spot * 3.1;
	float grain = sin(q.x + sin(q.z * 1.7 + q.y)) * sin(q.z * 1.3 + sin(q.x * 1.9)) * sin(q.y * 1.6 + q.x * 0.6 + 1.0);
	float pores = smoothstep(0.30, 0.62, sin(q.x * 2.9 + q.y * 2.0 + grain * 2.6) * sin(q.z * 3.3 - q.y * 1.6 - grain * 3.1)) * smoothstep(-0.25, 0.35, grain);
	col *= 1.0 + firm * (grain * 0.42 - pores * 0.24);
	ALBEDO = col;
	ROUGHNESS = 0.7;
	EMISSION = col * (0.08 + COLOR.a * 0.7 + rim * rim * 0.45);
}

void light() {
	// Soft wrapped light, as through a lot of water.
	float w = clamp(dot(NORMAL, LIGHT) * 0.5 + 0.5, 0.0, 1.0);
	DIFFUSE_LIGHT += w * w * LIGHT_COLOR * ATTENUATION * 0.58;
}
