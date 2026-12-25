shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

// The title world: one huge drop of Gloop with a small glowing world adrift inside it.
// The mesh is a unit sphere whose +Y pole is drawn out into the signature tip.
uniform float tip_length = 0.46;
uniform float wobble = 0.020;
// xyz: local direction, w: how far the skin reaches out to a merging droplet.
uniform vec4 bumps[4];
// Tap feedback: ring position 0..1 travelling over the skin, negative when idle.
uniform float tap_wave = -1.0;
uniform vec3 tap_dir = vec3(0.0, 0.0, 1.0);
uniform float hover = 0.0;
uniform vec3 deep_color : source_color = vec3(0.02, 0.14, 0.18);
uniform vec3 gel_color : source_color = vec3(0.05, 0.40, 0.44);
uniform vec3 land_color : source_color = vec3(0.10, 0.52, 0.52);
uniform vec3 rim_color : source_color = vec3(0.48, 0.95, 0.93);
uniform vec3 ember_color : source_color = vec3(1.0, 0.70, 0.30);

const float WORLD_R = 0.70;

varying vec3 v_pos;
varying vec3 v_nrm;
varying vec3 v_cam;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash31(i), hash31(i + vec3(1, 0, 0)), f.x), mix(hash31(i + vec3(0, 1, 0)), hash31(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash31(i + vec3(0, 0, 1)), hash31(i + vec3(1, 0, 1)), f.x), mix(hash31(i + vec3(0, 1, 1)), hash31(i + vec3(1, 1, 1)), f.x), f.y),
		f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise3(p);
		p = p * 2.03 + 9.7;
		a *= 0.5;
	}
	return v;
}

vec3 skin(vec3 d) {
	float ang = acos(clamp(d.y, -1.0, 1.0));
	float r = 1.0 + tip_length * exp(-3.1 * sqrt(ang * ang + 0.006));
	r += wobble * (sin(d.x * 2.7 + TIME * 0.9) * sin(d.y * 2.3 - TIME * 0.7) + sin(d.z * 3.1 + d.x * 1.7 - TIME * 1.1) * 0.6);
	for (int i = 0; i < 4; i++) {
		r += bumps[i].w * exp((dot(d, bumps[i].xyz) - 1.0) * 26.0);
	}
	if (tap_wave >= 0.0) {
		float td = acos(clamp(dot(d, tap_dir), -1.0, 1.0)) - tap_wave * PI;
		r += 0.035 * (1.0 - tap_wave) * sin(td * 9.0) * exp(-td * td * 7.0);
	}
	return d * r;
}

void vertex() {
	vec3 d = normalize(VERTEX);
	vec3 ref = abs(d.y) < 0.92 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 ta = normalize(cross(ref, d));
	vec3 tb = cross(d, ta);
	vec3 p0 = skin(d);
	vec3 n = cross(skin(normalize(d + ta * 0.025)) - p0, skin(normalize(d + tb * 0.025)) - p0);
	n = normalize(n) * (dot(n, d) < 0.0 ? -1.0 : 1.0);
	VERTEX = p0;
	NORMAL = n;
	v_pos = p0;
	v_nrm = n;
	v_cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

// Sparse points of light; jittered so no grid shows.
float sparks(vec3 p, float keep, float size) {
	vec3 cell = floor(p);
	float pick = hash31(cell + 3.0);
	vec3 off = vec3(hash31(cell + 11.0), hash31(cell + 23.0), hash31(cell + 37.0)) * 0.6 + 0.2;
	float d = length(fract(p) - off);
	float blink = 0.65 + 0.35 * sin(TIME * (0.7 + pick * 2.0) + pick * 80.0);
	return step(keep, pick) * blink * (1.0 - smoothstep(0.0, size, d));
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float omv = 1.0 - clamp(dot(n, v), 0.0, 1.0);
	vec3 rd = normalize(v_pos - v_cam);
	vec3 rr = refract(rd, normalize(v_nrm), 0.84);

	// Gel: lit from below by collected light, with slow ink currents.
	float up = clamp(v_pos.y * 0.5 + 0.5, 0.0, 1.0);
	float swirl = noise3(v_pos * 2.1 + rr * 0.8 + vec3(0.0, -TIME * 0.09, TIME * 0.05));
	vec3 col = mix(gel_color, deep_color, up * 0.75 + 0.15) * (0.55 + 0.75 * swirl);

	// The world inside, found by following the refracted view ray.
	vec3 oc = v_pos - vec3(0.0, -0.05, 0.0);
	float b = dot(oc, rr);
	float miss2 = dot(oc, oc) - b * b;
	float disc = WORLD_R * WORLD_R - miss2;
	float world_mask = smoothstep(0.0, 0.035, disc);
	if (disc > 0.0) {
		vec3 q = (oc + rr * (-b - sqrt(disc))) / WORLD_R;
		float a = TIME * 0.05;
		vec3 s = vec3(q.x * cos(a) + q.z * sin(a), q.y, q.z * cos(a) - q.x * sin(a));
		float h = fbm(s * 2.1 + 4.0);
		float land = smoothstep(0.50, 0.535, h);
		float coast = 1.0 - smoothstep(0.0, 0.016, abs(h - 0.512));
		// Glowing veins instead of green forests: this land is alive, not earthy.
		float vein_n = fbm(s * 4.6 + 21.0);
		float vein = 1.0 - smoothstep(0.0, 0.030, abs(vein_n - 0.47));
		float relief = smoothstep(0.52, 0.72, h);
		float light = clamp(dot(q, normalize(vec3(-0.45, 0.62, 0.64))) * 0.62 + 0.42, 0.06, 1.0);
		vec3 sea = mix(deep_color * 0.55, gel_color * 0.95, light * light);
		vec3 ground = mix(land_color * 0.38, land_color * vec3(1.5, 1.0, 0.80), relief) * (0.22 + light * 0.80);
		ground += mix(rim_color, ember_color, relief) * vein * (0.12 + 0.30 * light);
		vec3 world = mix(sea, ground, land);
		world += rim_color * coast * (0.10 + 0.30 * light);
		float dusk = 1.0 - smoothstep(0.25, 0.75, light);
		world += ember_color * sparks(s * 15.0, 0.70, 0.36) * land * (0.8 + dusk * 3.4);
		world += rim_color * sparks(s * 11.0 + 40.0, 0.88, 0.26) * (1.0 - land) * 0.9;
		float limb = 1.0 - clamp(sqrt(disc) / WORLD_R, 0.0, 1.0);
		world += rim_color * pow(limb, 2.6) * 0.42;
		col = mix(col, world, world_mask);
	}
	// Warm heart shining through sea and gel.
	col += ember_color * exp(-miss2 * 9.0) * (0.10 + 0.03 * sin(TIME * 0.8));
	// Halo that hugs the inner world, so it seems to float in lit gel.
	col += rim_color * exp(-abs(miss2 - WORLD_R * WORLD_R) * 9.0) * 0.10 * (1.0 - world_mask);
	// Motes drifting in the gel.
	col += rim_color * sparks(v_pos * 9.0 + rr * 2.0 + vec3(0.0, -TIME * 0.12, 0.0), 0.86, 0.20) * 0.55;

	// Skin: soft rim, one curved window highlight, a warm caustic where light gathers.
	float rim = omv * omv * omv;
	col += rim_color * (rim * 0.58 + omv * omv * 0.10) * (1.0 + hover * 0.55);
	float key = clamp(dot(n, normalize(vec3(-0.50, 0.62, 0.60))), 0.0, 1.0);
	// A crescent: the lit cap minus a shifted cap.
	float bite = clamp(dot(n, normalize(vec3(-0.36, 0.44, 0.82))), 0.0, 1.0);
	float crescent = smoothstep(0.930, 0.985, key) * (1.0 - smoothstep(0.925, 0.985, bite));
	col += vec3(0.76, 1.0, 0.97) * (crescent * 0.42 + smoothstep(0.74, 1.0, key) * 0.05);
	float pool = clamp(dot(n, normalize(vec3(0.42, -0.72, 0.55))), 0.0, 1.0);
	col = mix(col, ember_color * 0.95, smoothstep(0.72, 1.0, pool) * smoothstep(0.10, 0.55, omv) * 0.55);
	if (tap_wave >= 0.0) {
		float td = acos(clamp(dot(normalize(v_pos), tap_dir), -1.0, 1.0)) - tap_wave * PI;
		col += rim_color * exp(-td * td * 40.0) * (1.0 - tap_wave) * 0.8;
	}
	ALBEDO = col;
}
