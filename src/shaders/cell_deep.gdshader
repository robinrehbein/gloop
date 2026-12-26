shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

// The water below the swimming cells: billows of milky water at two depths, a hint of light net and a
// brighter side where the sun comes in. Everything hangs in the world, so it slides past.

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
	float murk = c1 * 0.45 + c2 * 0.55;
	float side = clamp(0.5 - SCREEN_UV.y * 0.55 + (0.5 - SCREEN_UV.x) * 0.35 + 0.18, 0.0, 1.0);
	float light = smoothstep(0.22, 0.95, murk * 0.62 + side * 0.62);
	vec3 col = mix(deep_color.rgb * 1.25, shallow_color.rgb * 1.12, light);
	// Billows: the clouds fold over each other, bright on their crowns and dark in the folds.
	vec2 fold = (vec2(c1, c2) - 0.5) * 9.0;
	float b1 = texture(cloud, (near + fold) * 0.021 + vec2(-t, t * 0.6)).r;
	float b2 = texture(cloud, (near - fold.yx * 1.4) * 0.047 + vec2(t * 1.3, t)).r;
	float crown = smoothstep(0.36, 0.84, b1 * 0.66 + b2 * 0.34);
	float dip = smoothstep(0.52, 0.24, b1 * 0.6 + c2 * 0.4);
	vec3 milk = mix(shallow_color.rgb * 1.5, bokeh_color.rgb, 0.45);
	col = mix(col, milk, crown * (0.22 + 0.30 * light));
	col = mix(col, deep_color.rgb * 0.72, dip * 0.30);
	col += bokeh_color.rgb * pow(side, 3.0) * 0.16;

	vec2 bend = (vec2(c1, c2) - 0.5) * 7.0;
	float web = net(near * 0.78 + bend, TIME * 0.55) * net(near * 0.55 - bend.yx + 4.0, -TIME * 0.4);
	web += 0.5 * net(near * 0.36 + bend.yx, TIME * 0.35) * c2;
	col += caustic_color.rgb * web * (0.01 + 0.07 * light);
	ALBEDO = col;
}
