shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

// The water below the swimming cells: soft billows at two depths, shafts of light, a hint of light net
// and a brighter side where the sun comes in. Everything hangs in the world, so it slides past.

uniform vec4 deep_color : source_color = vec4(0.02, 0.13, 0.26, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.05, 0.32, 0.44, 1.0);
uniform vec4 caustic_color : source_color = vec4(0.20, 0.60, 0.70, 1.0);
uniform vec4 bokeh_color : source_color = vec4(0.36, 0.74, 0.76, 1.0);
uniform sampler2D cloud : filter_linear_mipmap, repeat_enable;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Three crossing waves, bent by the clouds, give a net without straight edges.
float net(vec2 p, float t) {
	float a = sin(p.x + t) + sin(dot(p, vec2(-0.5, 0.866)) - t * 0.7) + sin(dot(p, vec2(-0.5, -0.866)) + t * 0.4);
	float line = 1.0 - clamp(abs(a) * 0.85, 0.0, 1.0);
	return line * line;
}

void fragment() {
	// A second layer lies far deeper: seen through the first, it moves more slowly.
	vec3 ray = normalize(world - CAMERA_POSITION_WORLD);
	vec2 near = world.xz;
	vec2 far = world.xz + ray.xz / max(-ray.y, 0.2) * 26.0;
	float t = TIME * 0.02;
	float c1 = texture(cloud, near * 0.0085 + vec2(t, -t * 0.7)).r;
	float c2 = texture(cloud, far * 0.0050 + vec2(-t * 0.5, t * 0.4) + c1 * 0.06).r;
	float murk = c1 * 0.35 + c2 * 0.65;
	float side = clamp(0.5 - SCREEN_UV.y * 0.55 + (0.5 - SCREEN_UV.x) * 0.35 + 0.18, 0.0, 1.0);
	float light = smoothstep(0.10, 1.0, murk * 0.42 + side * 0.72);
	vec3 col = mix(deep_color.rgb * 1.5, shallow_color.rgb * 1.10, light);
	// Wide, soft billows. They stay quieter than anything that swims, so the eye finds food and foes.
	vec2 fold = (vec2(c1, c2) - 0.5) * 6.0;
	float b1 = texture(cloud, (near + fold) * 0.012 + vec2(-t, t * 0.6), 2.5).r;
	float crown = smoothstep(0.30, 0.85, b1);
	col = mix(col, mix(shallow_color.rgb * 1.3, bokeh_color.rgb, 0.22), crown * (0.10 + 0.22 * light));
	// Shafts of sunlight fall in from the upper left and wander slowly.
	float across = dot(near, vec2(0.80, -0.60)) + c1 * 5.0;
	float shaft = pow(0.5 + 0.5 * sin(across * 0.17 + TIME * 0.05), 3.0) * (0.6 + 0.4 * sin(across * 0.53 - TIME * 0.09));
	col += bokeh_color.rgb * max(shaft, 0.0) * side * side * 0.20;
	col += bokeh_color.rgb * pow(side, 3.0) * 0.14;

	vec2 bend = (vec2(c1, c2) - 0.5) * 7.0;
	float web = net(near * 0.78 + bend, TIME * 0.55) * net(near * 0.55 - bend.yx + 4.0, -TIME * 0.4);
	web += 0.5 * net(near * 0.36 + bend.yx, TIME * 0.35) * c2;
	col += caustic_color.rgb * web * (0.02 + 0.09 * light);
	ALBEDO = col;
}
