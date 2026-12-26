shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Light around a sun: always turned to the camera, with slow uneven rays.
uniform vec3 inner_color : source_color = vec3(1.0, 0.82, 0.48);
uniform vec3 outer_color : source_color = vec3(1.0, 0.42, 0.14);
// Radius of the sun as a share of half the quad.
uniform float body_share = 0.2;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 at = UV * 2.0 - 1.0;
	float r = length(at);
	float a = atan(at.y, at.x);
	float rays = sin(a * 5.0 + TIME * 0.07) * 0.5 + sin(a * 11.0 - TIME * 0.11) * 0.3 + sin(a * 23.0 + TIME * 0.05) * 0.2;
	float away = clamp((r - body_share) / (1.0 - body_share), 0.0, 1.0);
	float glow = exp(-away * (6.2 - rays * 1.3)) * (1.0 - smoothstep(0.55, 1.0, r));
	ALBEDO = mix(outer_color, inner_color, exp(-away * 7.0));
	ALPHA = glow * 0.85;
}
