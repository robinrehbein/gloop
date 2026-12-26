shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled, shadows_disabled;

// Drifting specks and bubbles. Every instance has a place in a box that repeats around the
// camera, so a few hundred of them fill the whole world without any work per frame.
// INSTANCE_CUSTOM: size, look (0 speck, 1 bubble), phase, speed.

uniform vec3 box = vec3(60.0, 17.0, 60.0);
uniform vec3 centre = vec3(0.0);
uniform vec4 tint : source_color = vec4(0.62, 0.92, 0.90, 1.0);
uniform float fine = 1.0;

varying flat vec3 info;
varying float veil;

void vertex() {
	vec3 home = MODEL_MATRIX[3].xyz;
	float ph = INSTANCE_CUSTOM.z * 6.283;
	float sp = INSTANCE_CUSTOM.w;
	vec3 at = home;
	at.x += sin(TIME * 0.23 * sp + ph) * 1.6 + TIME * 0.22 * sp;
	at.z += cos(TIME * 0.19 * sp + ph * 1.7) * 1.6 + TIME * 0.12;
	at.y += INSTANCE_CUSTOM.y > 0.5 ? TIME * 0.55 * sp : sin(TIME * 0.3 + ph) * 0.8;
	vec3 low = centre - box * vec3(0.5, 0.72, 0.5);
	at = low + mod(at - low, box);
	vec3 frac_at = (at - low) / box;
	vec3 edge = smoothstep(vec3(0.0), vec3(0.06), frac_at) * smoothstep(vec3(0.0), vec3(0.06), 1.0 - frac_at);
	veil = edge.x * edge.y * edge.z;
	float depth = abs(at.y - centre.y);
	// Specks far from the swimming plane look out of focus: larger and fainter.
	float blur = clamp(depth / 9.0, 0.0, 1.0);
	float size = INSTANCE_CUSTOM.x * fine * (INSTANCE_CUSTOM.y > 0.5 ? 1.0 : 1.0 + blur * 2.6);
	veil *= INSTANCE_CUSTOM.y > 0.5 ? 1.0 - blur * 0.55 : 1.0 / (1.0 + blur * 3.2);
	float wob = INSTANCE_CUSTOM.y > 0.5 ? 1.0 + 0.05 * sin(TIME * 2.4 * sp + ph) : 1.0;
	vec4 view = VIEW_MATRIX * vec4(at, 1.0);
	view.xy += VERTEX.xy * size * vec2(wob, 2.0 - wob);
	POSITION = PROJECTION_MATRIX * view;
	info = vec3(INSTANCE_CUSTOM.y, blur, INSTANCE_CUSTOM.z);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	vec3 col = mix(tint.rgb, vec3(1.0, 0.95, 0.76), step(0.72, info.z) * 0.6);
	float a;
	if (info.x > 0.5) {
		float ring = smoothstep(0.72, 0.95, r) * (1.0 - smoothstep(0.95, 1.0, r));
		float glint = 1.0 - smoothstep(0.0, 0.20, length((p - vec2(-0.36, -0.42)) * vec2(1.0, 1.5)));
		float low = smoothstep(0.35, 0.95, dot(p, vec2(0.55, 0.70))) * smoothstep(0.4, 0.9, r);
		// Bubbles away from the swimming plane blur into pale discs.
		float soft = (1.0 - smoothstep(0.55, 1.0, r)) * 0.20;
		a = mix(0.07 + ring * 0.46 + glint * 0.85 + low * 0.28, soft + ring * 0.12 + glint * 0.15, info.y);
		col = mix(col, vec3(1.0), glint);
	} else {
		a = (1.0 - smoothstep(mix(0.35, 0.0, info.y), 1.0, r)) * 0.62;
	}
	ALBEDO = col;
	ALPHA = clamp(a * veil, 0.0, 0.9);
}
