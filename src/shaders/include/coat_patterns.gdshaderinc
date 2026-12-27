// Coat patterns 4 and up, shared by skin and cell membrane. 0–3 live in the shaders themselves.
// 4 = rosettes, 5 = plates, 6 = saddle, 7 = rings, 8 = dots

vec3 coat_hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// Distance to the nearest and second nearest of loosely scattered points.
// The points stay near the middle of their cells, so looking at eight cells is enough.
vec2 coat_cells(vec3 x) {
	vec3 corner = floor(x - 0.5);
	vec2 near = vec2(9.0);
	for (int i = 0; i < 8; i++) {
		vec3 c = corner + vec3(float(i & 1), float((i >> 1) & 1), float(i >> 2));
		float d = length(c + 0.5 + (coat_hash(c) - 0.5) * 0.62 - x);
		near = d < near.x ? vec2(d, near.x) : vec2(near.x, min(near.y, d));
	}
	return near;
}

// How much coat colour covers a place. `rough` is noise around 0.5, `up` the height of the surface
// normal, `body` 1 on the trunk and 0 on the limbs.
float coat_cover(int kind, vec3 p, float rough, float up, float body) {
	if (kind == 4) {
		float d = coat_cells(p * 1.25).x + (rough - 0.5) * 0.30;
		float ring = smoothstep(0.17, 0.24, d) * (1.0 - smoothstep(0.35, 0.43, d));
		return max(ring, 0.38 * (1.0 - smoothstep(0.24, 0.34, d)));
	}
	if (kind == 5) {
		vec2 d = coat_cells(p * 0.85 + vec3(rough * 0.35));
		return smoothstep(0.07, 0.15, d.y - d.x);
	}
	if (kind == 6) {
		return smoothstep(0.12, 0.30, up + (rough - 0.5) * 0.9) * mix(0.0, 1.0, body);
	}
	if (kind == 7) {
		float wave = sin((p.z + (1.0 - body) * p.y) * 2.6 + (rough - 0.5) * 0.7);
		return smoothstep(0.52, 0.64, wave) + 0.55 * (1.0 - smoothstep(-0.90, -0.80, wave));
	}
	float d = coat_cells(p * 1.9).x;
	return 1.0 - smoothstep(0.24, 0.31, d);
}
