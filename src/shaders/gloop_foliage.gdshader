shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx, world_vertex_coords, alpha_to_coverage;

// One shader for every Gloop plant, so a whole plant is a single draw call.
// COLOR.rgb  baked colour (sRGB) with occlusion, COLOR.a glow mask
// UV         leaf: x across (-1..1), y from stalk to tip. Bark and caps: x around, y along
// UV2.x      sway weight, UV2.y surface kind (0 leaf, 1 bark, 2 cap, 3 droplet, 4 atlas card)
uniform float wind_strength = 0.16;
uniform float wind_speed = 1.15;
// 1 for animals built from the same pieces: they never fade and keep their colour as they move.
uniform float animal : hint_range(0.0, 1.0) = 0.0;
uniform vec2 wind_dir = vec2(0.86, 0.51);
// Atlas: R shade, G tint, B thinness, A shape
uniform sampler2D atlas : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D ground_noise : filter_linear_mipmap, repeat_enable;
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform vec3 vein_color : source_color = vec3(0.16, 0.86, 0.76);

// Camera and player position; gloop_focus.w switches the view gap on:
// from 0.5 for a player on the ground, below for a camera looking over a village.
global uniform vec3 gloop_eye;
global uniform vec4 gloop_focus;

varying vec3 v_base;
varying flat float v_kind;
varying float v_seed;
varying float v_gap;
varying vec3 v_at;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y);
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	v_seed = mix(hash21(floor(origin.xz * 7.0)), 0.5, animal);
	v_kind = floor(UV2.y + 0.5);

	// Slow gusts travel over the land, leaves add a small quick tremble.
	float t = TIME * wind_speed;
	float gust = 0.6 + 0.4 * sin(t * 0.43 - dot(origin.xz, wind_dir) * 0.16);
	float lean = sin(t - dot(origin.xz, wind_dir) * 0.31 + v_seed * 2.0) * 0.65 + 0.35;
	float sway = UV2.x * wind_strength * gust;
	VERTEX.xz += wind_dir * lean * sway;
	float is_leaf = 1.0 - step(0.5, v_kind) + step(3.5, v_kind);
	float tremble = sin(t * 3.7 + dot(VERTEX, vec3(2.3, 1.7, 2.9))) * 0.30 * is_leaf * mix(clamp(UV.y, 0.0, 1.0), 0.6, step(3.5, v_kind));
	VERTEX += NORMAL * tremble * sway;

	// Plants between camera and player turn into a thin veil, so no crown hides a fight.
	// Shadows keep their full shape: only the player's own camera sees the veil.
	v_gap = 0.0;
	if (gloop_focus.w > 0.0 && distance(CAMERA_POSITION_WORLD, gloop_eye) < 0.5) {
		// The whole crown fades at once; a hole cut into it looks like damage.
		vec3 line = gloop_focus.xyz - gloop_eye;
		float grown = length(MODEL_MATRIX[1].xyz);
		vec3 crown = origin + vec3(0.0, 2.6 * grown, 0.0);
		float along = dot(crown - gloop_eye, line) / max(dot(line, line), 0.01);
		vec3 off = crown - gloop_eye - line * clamp(along, 0.0, 1.0);
		float reach = 2.3 * grown;
		v_gap = (1.0 - smoothstep(reach * 0.75, reach * 1.35, length(off * vec3(1.0, 0.7, 1.0)))) * (1.0 - smoothstep(0.92, 1.05, along)) * step(0.5, gloop_focus.w) * gloop_focus.w;
		// From above a crown close to the camera would fill half the picture.
		float near = 1.0 - smoothstep(0.62, 0.85, length(crown - gloop_eye) / max(length(line), 0.01));
		v_gap = max(v_gap, near * 0.82 * step(gloop_focus.w, 0.5) * min(gloop_focus.w * 2.5, 1.0));
		// Flowers and grass hide nothing, so only tall plants fade.
		v_gap *= smoothstep(0.9, 1.7, VERTEX.y - origin.y) * (1.0 - animal);
	}

	v_at = VERTEX - origin;
	v_base = pow(COLOR.rgb, vec3(2.2));
	// Neighbouring plants share a mesh, so shift warmth and depth per plant.
	vec3 shift = mix(vec3(1.18, 1.03, 0.80), vec3(0.84, 0.96, 1.10), v_seed) * mix(0.88, 1.10, fract(v_seed * 7.7));
	v_base *= mix(vec3(1.0), shift, is_leaf);
}

void fragment() {
	// Interleaved gradient noise turns the gap into a soft screen-door fade.
	if (v_gap > 0.01 && fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) < v_gap * 1.05) {
		discard;
	}
	// Normals are baked for the visible side (leaves: the volume of their crown), so undo
	// the flip the engine applies to back faces.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec3 col = v_base;
	float shape = 1.0;
	vec3 emit = vec3(0.0);
	float glow = mix(0.55, 1.5, night);
	float fres = pow(1.0 - clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0), 3.0);

	if (v_kind < 0.5) {
		float across = abs(UV.x);
		float rib = 1.0 - smoothstep(0.03, 0.13, across);
		float side = smoothstep(0.55, 1.0, abs(fract(UV.y * 4.0 - across * 1.1) * 2.0 - 1.0));
		col *= mix(0.66, 1.18, smoothstep(0.0, 0.85, UV.y));
		col *= 1.0 - side * 0.13 * (1.0 - rib);
		col = mix(col, col * 1.45 + vec3(0.01, 0.025, 0.02), rib * 0.55);
		emit = vein_color * rib * COLOR.a * glow * 0.45;
		BACKLIGHT = col * vec3(1.05, 0.95, 0.45) * 0.60;
		ROUGHNESS = 0.62;
		SPECULAR = 0.28;
	} else if (v_kind < 1.5) {
		// Long fissures between raised plates, broken up by broad weathering.
		vec2 at = vec2(UV.x * 1.0, UV.y * 0.16);
		float plate = texture(ground_noise, at * vec2(1.0, 0.55) + v_seed).a;
		float fine = texture(ground_noise, at * vec2(3.0, 2.0) + 0.3).a;
		float relief = plate * 0.62 + fine * 0.38;
		float relief_x = texture(ground_noise, (at + vec2(0.012, 0.0)) * vec2(1.0, 0.55) + v_seed).a * 0.62 + texture(ground_noise, (at + vec2(0.012, 0.0)) * vec2(3.0, 2.0) + 0.3).a * 0.38;
		// Pale stems are smooth, dark bark is rough.
		float rough = 1.0 - smoothstep(0.06, 0.22, dot(v_base, vec3(0.30, 0.59, 0.11))) * 0.70;
		col *= mix(1.0, mix(0.42, 1.55, smoothstep(0.32, 0.68, relief)), rough);
		col = mix(col, col * vec3(0.86, 1.08, 0.72), smoothstep(0.46, 0.80, texture(ground_noise, vec2(UV.x, UV.y * 0.45) + 0.61).r) * 0.8);
		NORMAL = normalize(NORMAL - normalize(cross(NORMAL, vec3(0.0, 1.0, 0.001))) * (relief_x - relief) * 2.4);
		// A few teal veins climb out of the ground and fade with height.
		float path = UV.x + (vnoise(vec2(UV.y * 1.7, v_seed * 9.0)) - 0.5) * 0.34 + UV.y * 0.05;
		float vein = 1.0 - smoothstep(0.002, 0.012, abs(fract(path * 2.0) - 0.5) / 2.0);
		vein *= smoothstep(0.35, 0.65, vnoise(vec2(UV.x * 3.0 + v_seed * 5.0, UV.y * 1.4)));
		emit = vein_color * vein * COLOR.a * night * night * 0.8;
		ROUGHNESS = 0.90;
		SPECULAR = 0.16;
	} else if (v_kind < 2.5) {
		float ribs = abs(fract(UV.x + (vnoise(vec2(v_at.x + v_at.z, v_at.y * 2.0) * 1.4) - 0.5) * 0.35) - 0.5);
		float vein = (1.0 - smoothstep(0.015, 0.075, ribs)) * smoothstep(0.98, 0.55, UV.y);
		float mottle = vnoise(vec2(v_at.x * 3.0 + v_at.y * 2.0, v_at.z * 3.0 - v_at.y * 2.0));
		col *= mix(0.78, 1.18, mottle);
		emit = v_base * COLOR.a * glow * 1.1;
		emit += vein_color * vein * glow * 0.16;
		BACKLIGHT = col * 0.5;
		col += col * fres * 0.5;
		ROUGHNESS = 0.52;
		SPECULAR = 0.22;
	} else if (v_kind > 3.5) {
		vec4 card = texture(atlas, UV);
		shape = card.a;
		// Neighbouring leaves differ in shade, warmth and age.
		col *= card.r * card.r * 2.35 + 0.10;
		col *= mix(vec3(0.80, 0.96, 1.10), vec3(1.24, 1.06, 0.72), card.g);
		// Light bounced up from the meadow keeps undersides from going black.
		emit = col * vec3(0.9, 1.0, 0.6) * 0.13 * (1.0 - night);
		BACKLIGHT = col * vec3(1.10, 1.0, 0.40) * (0.16 + 0.40 * card.b);
		ROUGHNESS = 0.72;
		SPECULAR = 0.08;
	} else {
		// Droplet: bright heart, deeper rim, wet highlight.
		emit = v_base * COLOR.a * mix(0.45, 1.5, night) * mix(1.0, 0.80, fres);
		col *= 0.62;
		ROUGHNESS = 0.24;
		SPECULAR = 0.18;
	}
	ALBEDO = col;
	EMISSION = emit;
	ALPHA = shape;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ALPHA_ANTIALIASING_EDGE = 0.32;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(atlas, 0));
}
