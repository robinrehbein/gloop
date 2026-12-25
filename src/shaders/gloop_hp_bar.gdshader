shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, shadows_disabled, blend_mix;

// Small life bar over a wounded opponent: a rounded gel strip that always faces the camera.
uniform float fill : hint_range(0.0, 1.0) = 1.0;
uniform vec3 life_color : source_color = vec3(1.0, 0.42, 0.34);

void vertex() {
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), 1.0);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX.xy *= sc.xy;
}

float pill(vec2 p, vec2 half_size) {
	vec2 q = abs(p) - half_size + half_size.y;
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - half_size.y;
}

void fragment() {
	const float ASPECT = 7.0;
	vec2 p = (UV - 0.5) * vec2(ASPECT, 1.0);
	float aa = fwidth(p.y);
	float outer = pill(p, vec2(ASPECT * 0.5, 0.5));
	float inner = pill(p, vec2(ASPECT * 0.5 - 0.16, 0.34));
	float edge = (fill - 0.5) * (ASPECT - 0.32);
	float life = (1.0 - smoothstep(-aa, aa, inner)) * (1.0 - smoothstep(-aa, aa, p.x - edge));
	vec3 body = life_color * mix(1.15, 0.72, UV.y) + vec3(0.25) * smoothstep(0.42, 0.26, UV.y) * smoothstep(0.18, 0.26, UV.y);
	ALBEDO = mix(vec3(0.008, 0.036, 0.043), body, life);
	ALPHA = (1.0 - smoothstep(-aa, aa, outer)) * mix(0.82, 1.0, life);
}
