shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// A path around the sun. Never thinner than a pixel on screen, so it does not break into dashes.
// The planet sits at the local x axis and pulls a bright trail behind itself.
uniform vec3 line_color : source_color = vec3(0.42, 0.82, 0.96);
uniform float radius = 5.0;

varying vec3 v_at;

void vertex() {
	v_at = VERTEX;
}

void fragment() {
	float r = length(v_at.xz);
	float px = fwidth(r);
	float off = abs(r - radius);
	float line = 1.0 - smoothstep(0.015 + px * 0.4, 0.02 + px * 1.0, off);
	float haze = exp(-off * off * 60.0) * (1.0 - smoothstep(0.20, 0.34, off));
	float behind = fract(-atan(v_at.z, v_at.x) / TAU);
	float trail = pow(1.0 - behind, 3.0) * smoothstep(0.0, 0.012, behind);
	ALBEDO = line_color;
	ALPHA = line * mix(0.02, 0.11, trail) + haze * mix(0.006, 0.05, trail);
}
