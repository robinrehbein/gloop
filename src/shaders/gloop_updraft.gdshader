shader_type spatial;
render_mode unshaded, cull_back, blend_add, depth_draw_never, shadows_disabled;

// Rising warm air: soft wisps that wind upwards at their own pace and dissolve.
global uniform float gloop_night;
uniform vec3 warm : source_color = vec3(1.0, 0.80, 0.46);
uniform vec3 cool : source_color = vec3(0.60, 0.95, 0.90);
uniform sampler2D ground_noise : filter_linear_mipmap, repeat_enable;

void fragment() {
	// The side of a cylinder only uses the upper half of the texture space.
	float h = clamp(1.0 - UV.y * 2.0, 0.0, 1.0);
	float turn = UV.x + h * 0.30;
	float a = texture(ground_noise, vec2(turn, h * 0.22 - TIME * 0.045)).r;
	float b = texture(ground_noise, vec2(turn * 2.0 + 0.31, h * 0.34 - TIME * 0.085)).r;
	float wisp = smoothstep(0.52, 0.80, a * 0.55 + b * 0.55);
	float ends = smoothstep(0.0, 0.16, h) * (1.0 - smoothstep(0.35, 0.95, h));
	// Fades where the tube is seen edge-on, so no outline gives it away.
	float facing = abs(dot(normalize(NORMAL), VIEW));
	ALBEDO = mix(warm, cool, h);
	ALPHA = ends * wisp * smoothstep(0.05, 0.60, facing) * 0.16 * mix(1.0, 0.25, gloop_night) * smoothstep(9.0, 24.0, distance(CAMERA_POSITION_WORLD, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz));
}
