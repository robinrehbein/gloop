shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

// Light without a surface: bright in the middle and gone at the rim, or with "shell" the other way round.
uniform float shell : hint_range(0.0, 1.0) = 0.0;
uniform float heat = 1.5;
uniform float strength : hint_range(0.0, 1.0) = 1.0;
// Where a shield was hit, in the space of the model; w is how strongly.
uniform vec4 struck = vec4(0.0);

varying vec3 spot;

void vertex() {
	spot = normalize(VERTEX);
}

void fragment() {
	float face = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float glow = pow(face, 2.2);
	float core = pow(face, 7.0) * COLOR.a;
	float rim = pow(1.0 - face, 2.4) * smoothstep(0.0, 0.22, face) * 1.7;
	float near = struck.w * smoothstep(0.35, 1.0, dot(spot, struck.xyz));
	// Vertex colors arrive as they are written, the light is counted linear.
	vec3 light = mix(pow(COLOR.rgb, vec3(2.2)), vec3(1.0), core * 0.55 * (1.0 - shell));
	ALBEDO = light * heat;
	ALPHA = clamp((mix(glow, rim, shell) + near) * COLOR.a * strength, 0.0, 1.0);
}
