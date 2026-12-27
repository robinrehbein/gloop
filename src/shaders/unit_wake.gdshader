shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// What a unit leaves behind: foam on water (kind 0), dust on land (1), twin vapour trails in the air (2).
// UV.y runs from the stern (0) to the end of the trail (1).
uniform int kind = 0;
uniform vec3 tint : source_color = vec3(1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float along = UV.y;
	// The pattern runs backwards, as if left lying while the unit moves on.
	float cloud = noise2(vec2(UV.x * 7.0, along * 9.0 - TIME * 5.0));
	float a;
	if (kind == 0) {
		float arm = 1.0 - smoothstep(0.03, 0.20, abs(x - mix(0.22, 0.88, along)));
		float churn = (1.0 - smoothstep(0.10, 0.34, x)) * (1.0 - along);
		a = max(arm * 0.9, churn) * smoothstep(0.22, 0.62, cloud + 0.18 * (1.0 - along));
	} else if (kind == 1) {
		a = (1.0 - smoothstep(0.25 + along * 0.3, 0.55 + along * 0.4, x)) * smoothstep(0.30, 0.75, cloud) * 0.75;
	} else {
		a = (1.0 - smoothstep(0.02, 0.09, abs(x - 0.80))) * 0.75;
	}
	ALBEDO = tint;
	ALPHA = a * smoothstep(0.0, 0.06, along) * pow(1.0 - along, 1.3);
}
