shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

// The glow thread: a soft cone of light with rings that run the way the freight goes.
uniform vec4 tint : source_color = vec4(0.30, 1.0, 0.84, 1.0);
uniform float power = 1.0;
uniform float run = 0.0;
varying float v_high;

void vertex() {
	v_high = VERTEX.y + 0.5;
}

void fragment() {
	float core = pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6);
	float at = fract(v_high * 4.0 - run);
	float ring = smoothstep(0.55, 0.95, at) * (1.0 - smoothstep(0.95, 1.0, at));
	float ends = smoothstep(0.0, 0.10, v_high);
	ALBEDO = mix(tint.rgb, vec3(1.0), 0.25 + 0.45 * ring);
	ALPHA = (core * 0.42 + ring * 0.40 * (0.35 + core)) * ends * power;
}
