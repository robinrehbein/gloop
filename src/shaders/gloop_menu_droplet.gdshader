shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// Small rising droplets of Gloop: clear body, bright rim, light pooled at the bottom.
uniform float tip_length = 0.62;
uniform vec3 body_color : source_color = vec3(0.10, 0.52, 0.56);
uniform vec3 rim_color : source_color = vec3(0.55, 0.96, 0.94);
uniform vec3 pool_color : source_color = vec3(1.0, 0.72, 0.34);
uniform float opacity = 1.0;
uniform float phase = 0.0;

vec3 skin(vec3 d) {
	float ang = acos(clamp(d.y, -1.0, 1.0));
	float r = 1.0 + tip_length * exp(-2.9 * sqrt(ang * ang + 0.008));
	r += 0.045 * sin(d.y * 3.0 - TIME * 2.4 + phase) * sin(d.x * 2.4 + TIME * 1.7 + phase);
	return d * r;
}

void vertex() {
	vec3 d = normalize(VERTEX);
	vec3 ref = abs(d.y) < 0.92 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 ta = normalize(cross(ref, d));
	vec3 tb = cross(d, ta);
	vec3 p0 = skin(d);
	vec3 n = cross(skin(normalize(d + ta * 0.05)) - p0, skin(normalize(d + tb * 0.05)) - p0);
	NORMAL = normalize(n) * (dot(n, d) < 0.0 ? -1.0 : 1.0);
	VERTEX = p0;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float omv = 1.0 - clamp(dot(n, normalize(VIEW)), 0.0, 1.0);
	float rim = omv * omv;
	float pool = smoothstep(0.35, 1.0, clamp(dot(n, normalize(vec3(0.25, -0.80, 0.50))), 0.0, 1.0));
	float key = smoothstep(0.93, 0.985, clamp(dot(n, normalize(vec3(-0.45, 0.55, 0.70))), 0.0, 1.0));
	ALBEDO = body_color * 0.95 + rim_color * rim * 0.70 + pool_color * pool * 0.45 + vec3(key * 0.45);
	ALPHA = clamp(0.42 + rim * 0.50 + pool * 0.40 + key * 0.7, 0.0, 0.96) * opacity;
}
