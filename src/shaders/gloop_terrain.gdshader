shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Meadow, sand, rock and sea bed, blended by height, slope and noise instead of per triangle.
// With a ground map the meadow colour is shared with the grass that grows on it; without one
// (cut-scenes) vertex colour tints the painted texture.
#include "res://src/shaders/include/world_sky.gdshaderinc"
#include "res://src/shaders/include/world_ground.gdshaderinc"

global uniform vec4 gloop_focus;

uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D caustics : filter_linear_mipmap, repeat_enable;
// Large lands only: slopes, open sky and gullies per place, and how much of each harsh biome
// lies there (R snow, G canyon, B ash, A crystal highland).
uniform sampler2D light_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D kinds_map : filter_linear, repeat_disable;
uniform float grass_scale = 0.14;
uniform float water_level = 0.0;
uniform float sand_top = 0.80;
uniform float blend_width = 0.55;
uniform vec3 sand_color : source_color = vec3(0.80, 0.70, 0.54);
uniform vec3 earth_color : source_color = vec3(0.42, 0.33, 0.23);
uniform vec3 rock_color : source_color = vec3(0.43, 0.40, 0.35);
uniform vec3 glow_color : source_color = vec3(0.10, 0.80, 0.72);
uniform float glow_strength = 0.10;

varying vec3 v_pos;
varying vec3 v_nrm;

void vertex() {
	v_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = v_pos.xz;
	vec4 n_mid = texture(ground_noise, p * 0.045);
	vec4 n_near = texture(ground_noise, p * 0.31 + 0.27);
	float broad = texture(ground_noise, p * 0.012 + 0.4).r;
	float above = v_pos.y - water_level;
	float eye = length(CAMERA_POSITION_WORLD - v_pos);

	bool wide = surf_map > 0.5;
	vec4 kind = vec4(0.0);
	vec4 relief = vec4(0.5, 0.5, 0.8, 0.5);
	vec3 nrm = normalize(v_nrm);
	if (wide) {
		kind = texture(kinds_map, map_uv(p + (n_mid.rg - 0.5) * 14.0));
		relief = texture(light_map, map_uv(p));
		// Far tiles are coarse, but their light still shows every gully.
		vec2 flat_n = relief.rg * 2.0 - 1.0;
		vec3 fine = vec3(flat_n.x, sqrt(max(1.0 - dot(flat_n, flat_n), 0.02)), flat_n.y);
		nrm = normalize(mix(nrm, fine, smoothstep(30.0, 110.0, eye)));
	}
	float harsh = max(max(kind.r, kind.g), kind.b);

	// --- Meadow
	vec3 painted = mix(texture(grass_tex, p * grass_scale).rgb, texture(grass_tex, p.yx * grass_scale * 0.37).rgb, 0.42);
	vec3 grass;
	vec3 tint = earth_color;
	float trodden = 0.0;
	if (map_half > 0.0) {
		vec4 g = texture(ground_map, map_uv(p));
		float detail = dot(painted, vec3(0.30, 0.59, 0.11)) / 0.31;
		grass = meadow_color(p, g.rgb) * mix(0.62, 1.02, clamp(detail * 0.8 + (n_near.g - 0.5) * 0.4, 0.0, 1.0));
		// Between the tufts one looks down into shade; further away their lit tips take over.
		grass *= mix(0.66, 1.16, smoothstep(4.0, 34.0, eye));
		// Where feet keep the grass down, soil shows.
		trodden = smoothstep(0.42, 0.06, g.a + (n_mid.a - 0.5) * 0.35);
		if (wide) {
			// Woods seen from afar: crowns catch light, gaps between them fall dark.
			float crowns = texture(ground_noise, p * 0.021).a;
			float woods = smoothstep(150.0, 420.0, eye) * smoothstep(0.35, 0.8, g.a) * smoothstep(0.02, 0.16, g.g - g.r);
			grass *= mix(1.0, mix(0.34, 0.92, crowns), woods);
			tint = g.rgb;
		}
	} else {
		grass = painted * COLOR.rgb * vec3(0.80, 0.84, 0.72) * mix(0.78, 1.12, n_near.r);
	}
	vec3 earth = mix(earth_color, tint, smoothstep(0.15, 0.6, max(harsh, kind.a))) * mix(0.80, 1.12, n_near.r) * mix(0.86, 1.14, n_near.g);
	float bare = bare_spots(p) * (map_half > 0.0 ? 1.0 : 0.0) * (1.0 - harsh);
	vec3 col = mix(grass, earth, max(smoothstep(0.15, 0.95, bare + (n_near.r - 0.5) * 0.6) * 0.62, trodden * 0.90));

	// --- Beach: pale dry sand, wind ripples, a line of dried weed at the high-water mark
	float edge = (broad - 0.5) * 0.9 + (n_mid.r - 0.5) * 0.34 + (n_near.r - 0.5) * 0.12;
	float meadow_w = smoothstep(sand_top - blend_width * 0.45, sand_top + blend_width * 0.55, v_pos.y + edge);
	float grain = n_near.g * 0.6 + texture(ground_noise, p * 1.9).g * 0.4;
	float ripple = texture(ground_noise, p * 0.115).b;
	float close = exp(-eye * 0.035);
	vec3 sand = sand_color * mix(0.90, 1.07, n_mid.r) * mix(1.0, mix(0.86, 1.12, grain), close);
	sand *= mix(1.0, mix(0.90, 1.05, ripple), 0.75 * exp(-eye * 0.018));
	sand = mix(sand, sand * vec3(0.94, 0.88, 0.78), smoothstep(0.45, 0.75, broad));
	// Low ground of the highland map channel is the swamp: mud instead of sand.
	sand = mix(sand, mix(vec3(0.075, 0.062, 0.036), vec3(0.15, 0.15, 0.070), n_mid.r) * mix(0.8, 1.2, grain), kind.a);
	sand = mix(sand, vec3(0.055, 0.050, 0.052) * mix(0.7, 1.4, grain), kind.b);
	float wrack = smoothstep(0.035, 0.0, abs(above - 0.30 - (n_mid.r - 0.5) * 0.16)) * smoothstep(0.55, 0.80, texture(ground_noise, p * 0.83).a * 0.75 + n_near.r * 0.45);
	sand = mix(sand, vec3(0.17, 0.12, 0.07), wrack * 0.42);
	// The first turf above the beach is thin and dry.
	col = mix(mix(col, sand * vec3(0.62, 0.66, 0.36), 0.75), col, smoothstep(0.35, 1.0, meadow_w));
	col = mix(sand, col, meadow_w);

	// --- Rock on slopes, with darker cracks
	float slope = 1.0 - clamp(nrm.y, 0.0, 1.0);
	float rock_w = smoothstep(0.19, 0.36, slope + (n_near.a - 0.5) * 0.12) * meadow_w;
	vec3 rock = rock_color * mix(0.62, 1.20, n_near.a) * mix(0.85, 1.12, n_mid.r);
	if (wide) {
		// Layers of old sea beds show in every steep face.
		float bed = texture(ground_noise, vec2(v_pos.y * 0.055 + (n_mid.r - 0.5) * 0.10, broad * 0.35)).r;
		rock *= mix(0.72, 1.22, bed);
		rock = mix(rock, tint * mix(0.46, 1.36, smoothstep(0.25, 0.75, bed)) * mix(0.75, 1.15, n_near.a), kind.g);
		rock = mix(rock, vec3(0.055, 0.050, 0.052) * mix(0.6, 1.7, n_near.a), kind.b);
		rock = mix(rock, rock * vec3(0.70, 0.86, 1.10), kind.a);
	}
	col = mix(col, rock, rock_w);
	float snow = 0.0;
	if (wide) {
		snow = smoothstep(0.30, 0.62, kind.r * 1.25 - slope * 1.15 + (n_mid.r - 0.5) * 0.45 + (relief.a - 0.5) * 0.5) * smoothstep(0.05, 0.3, kind.r);
		// Wind-packed drifts: blue in the hollows, warm white on the crowns.
		float drift = texture(ground_noise, p * vec2(0.016, 0.034)).r * 0.65 + n_mid.g * 0.35;
		vec3 white = mix(vec3(0.28, 0.42, 0.66), vec3(0.50, 0.57, 0.68), smoothstep(0.32, 0.62, drift)) * mix(0.96, 1.03, n_near.g);
		col = mix(col, white, snow);
		// Gullies are damp and dark, places under cliffs see less sky.
		col *= mix(1.0, mix(1.12, 0.72, smoothstep(0.40, 0.75, relief.a)), 0.75 * (1.0 - snow * 0.7));
		col *= mix(0.50, 1.06, smoothstep(0.35, 0.82, relief.b));
	}

	// --- Wet sand: the last swells darken it and it dries slowly from above
	float run_up = map_half > 0.0 ? max(max(swash(p, TIME), swash(p, TIME - 1.3) - 0.006), max(swash(p, TIME - 2.8) - 0.014, swash(p, TIME - 4.6) - 0.024)) : 0.0;
	float wet = 1.0 - smoothstep(0.0, 0.055, above - run_up - 0.012);
	float damp = 1.0 - smoothstep(0.02, 0.26, above + (n_mid.r - 0.5) * 0.12);
	col *= mix(1.0, 0.80, damp * 0.7);
	col = mix(col, col * vec3(0.62, 0.60, 0.60), wet);

	// The player stands on the ground, not above it.
	float foot = (1.0 - smoothstep(0.10, 1.0, length(p - gloop_focus.xz))) * step(0.5, gloop_focus.w) * (1.0 - smoothstep(0.3, 1.8, abs(gloop_focus.y - 0.9 - v_pos.y)));
	col *= 1.0 - 0.50 * foot;

	float under = max(-above, 0.0);
	vec3 emit = vec3(0.0);
	if (above < 0.05) {
		// Sea bed: weed and coral heads on the shelf, light nets, red swallowed first.
		float reef = smoothstep(0.52, 0.66, broad * 0.60 + n_mid.a * 0.40) * smoothstep(0.35, 1.0, under);
		vec3 reef_col = mix(vec3(0.055, 0.115, 0.075), vec3(0.20, 0.15, 0.10), n_near.r) * mix(0.6, 1.3, n_near.a);
		col = mix(col, reef_col, reef * 0.88);
		float c1 = texture(caustics, p * 0.21 + vec2(0.021, 0.013) * TIME).r;
		float c2 = texture(caustics, p.yx * 0.25 - vec2(0.017, 0.022) * TIME).r;
		float net = min(c1, c2) * 3.2 + c1 * c2 * 1.5;
		float lit = smoothstep(0.02, 0.35, under) * exp(-under * 0.35) * exp(-eye * 0.012);
		col *= 1.0 + net * lit * 1.35 * smoothstep(0.0, 0.25, gloop_sun_dir.y) - 0.10 * lit;
		col *= exp(-under * vec3(0.95, 0.10, 0.13));
	}

	// Faint living veins of Gloop, only awake in the dark.
	float vein_at = texture(ground_noise, p * 0.021 + 0.17).r + (n_mid.r - 0.5) * 0.10;
	float vein = (1.0 - smoothstep(0.0, 0.010, abs(vein_at - 0.5))) * smoothstep(0.42, 0.62, n_mid.a);
	emit += glow_color * vein * meadow_w * (1.0 - rock_w) * glow_strength * (0.10 + 2.2 * gloop_night);

	if (wide) {
		// Glowing cracks around the volcano, crystal veins on the highland.
		float crack = 1.0 - smoothstep(0.0, 0.028, abs(texture(ground_noise, p * 0.030).r + (n_near.r - 0.5) * 0.05 - 0.5));
		float heat = smoothstep(18.0, 62.0, v_pos.y) * kind.b * smoothstep(0.35, 0.6, n_mid.a);
		emit += vec3(2.6, 0.52, 0.06) * crack * heat * (1.0 - smoothstep(50.0, 260.0, eye)) * (0.75 + 0.25 * sin(TIME * 0.8 + broad * 30.0));
		emit += glow_color * vein * kind.a * (0.25 + 1.4 * gloop_night) * 0.45;
		NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);
	}
	ALBEDO = col;
	EMISSION = emit;
	ROUGHNESS = mix(0.94, mix(0.26, 0.46, gloop_night), wet * (1.0 - smoothstep(0.0, 0.1, under)));
	ROUGHNESS = mix(ROUGHNESS, 0.62, snow);
	SPECULAR = mix(0.12, mix(0.50, 0.22, gloop_night), wet);
}
