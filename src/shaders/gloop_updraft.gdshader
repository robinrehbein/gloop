shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

// A warm column of air: thin streaks that wind upwards and fade at both ends.
uniform vec3 warm : source_color = vec3(1.0, 0.80, 0.46);
uniform vec3 cool : source_color = vec3(0.42, 0.96, 0.86);

void fragment() {
	float h = 1.0 - UV.y * 2.0;
	// The side of a cylinder only uses the upper half of the texture space.
	h = clamp(h, 0.0, 1.0);
	float turn = UV.x + h * 0.22;
	float lane = floor(turn * 14.0);
	float seed = fract(sin(lane * 91.7) * 4375.5);
	float across = abs(fract(turn * 14.0) - 0.5) * 2.0;
	float rise = fract(h * 1.4 - TIME * (0.16 + seed * 0.16) + seed);
	float streak = smoothstep(0.0, 0.55, rise) * (1.0 - smoothstep(0.72, 1.0, rise));
	streak *= 1.0 - smoothstep(0.10, 0.34, across);
	float ends = smoothstep(0.0, 0.10, h) * (1.0 - smoothstep(0.55, 1.0, h));
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 2.0);
	ALBEDO = mix(warm, cool, h);
	ALPHA = ends * (streak * 0.42 + rim * 0.05);
}
