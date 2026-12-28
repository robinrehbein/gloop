shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;

// Danger zone on the ground: whoever stands in it once the disc has grown to the rim gets bitten.
// UV.x runs from the middle (0) to the rim (1).
uniform float fill : hint_range(0.0, 1.0) = 0.0;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform vec3 tone : source_color = vec3(1.0, 0.36, 0.20);

void vertex() {
	// Only the depth moves towards the eye, so that grass does not cover the mark.
	vec4 eye = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION = PROJECTION_MATRIX * eye;
	vec4 near = PROJECTION_MATRIX * vec4(eye.xyz * (1.0 - 0.45 / max(length(eye.xyz), 1.0)), 1.0);
	POSITION.z = near.z / near.w * POSITION.w;
}

void fragment() {
	float d = UV.x;
	float aa = fwidth(d) * 1.5;
	float rim = smoothstep(0.93 - aa, 0.93 + aa, d);
	float inside = 1.0 - smoothstep(fill - aa, fill + aa, d);
	float front = inside * smoothstep(fill - 0.10, fill, d);
	ALBEDO = mix(tone, vec3(1.0, 0.86, 0.62), max(front * 0.7, rim * 0.25));
	ALPHA = fade * clamp(0.08 + inside * (0.16 + 0.22 * d) + front * 0.4 + rim * 0.75, 0.0, 0.92);
}
