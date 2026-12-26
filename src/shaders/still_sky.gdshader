shader_type sky;

// The light that reflects in wet and shiny things. Unlike the built-in sky it does not read the
// sun, which moves all the time, so the reflections are worked out once and not in every frame.

uniform vec4 top_color : source_color = vec4(0.14, 0.36, 0.68, 1.0);
uniform vec4 horizon_color : source_color = vec4(0.56, 0.78, 0.88, 1.0);
uniform vec4 ground_horizon : source_color = vec4(0.30, 0.60, 0.70, 1.0);
uniform vec4 ground_bottom : source_color = vec4(0.08, 0.28, 0.46, 1.0);

void sky() {
	float up = clamp(1.0 - acos(clamp(EYEDIR.y, -1.0, 1.0)) / (PI * 0.5), -1.0, 1.0);
	vec3 above = mix(horizon_color.rgb, top_color.rgb, clamp(1.0 - pow(1.0 - max(up, 0.0), 1.0 / 0.15), 0.0, 1.0));
	vec3 below = mix(ground_horizon.rgb, ground_bottom.rgb, clamp(1.0 - pow(1.0 + min(up, 0.0), 1.0 / 0.02), 0.0, 1.0));
	COLOR = up >= 0.0 ? above : below;
}
