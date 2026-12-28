shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Planet surface shaded from its own height, so coasts and biomes stay smooth.
uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_enable;
// Painted from what stands on the land: red = shade under trees, green = scree around rocks.
uniform sampler2D ground_map : filter_linear, repeat_enable, hint_default_black;
uniform float globe_radius = 10.5;
uniform float height_scale = 0.62;
uniform vec3 sand_color : source_color = vec3(0.86, 0.74, 0.52);
uniform vec3 meadow_color : source_color = vec3(0.30, 0.52, 0.24);
uniform vec3 forest_color : source_color = vec3(0.10, 0.32, 0.22);
uniform vec3 rock_color : source_color = vec3(0.46, 0.42, 0.44);
uniform vec3 snow_color : source_color = vec3(0.90, 0.95, 1.0);
uniform vec3 glow_color : source_color = vec3(0.10, 0.86, 0.74);
// Towns light up the land around them once the sun is gone. xyz direction, w reach (0 = no town).
uniform vec4 towns[8];
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
uniform vec3 lamp_color : source_color = vec3(1.0, 0.62, 0.26);

varying vec3 v_obj;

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

void vertex() {
	v_obj = VERTEX;
}

void fragment() {
	vec3 dir = normalize(v_obj);
	float h = (length(v_obj) - globe_radius) / height_scale;
	float broad = noise3(v_obj * 0.55 + 20.0);
	float mid = noise3(v_obj * 1.9 + 40.0);
	float fine = noise3(v_obj * 6.5 + 60.0);
	float hn = h + (mid - 0.5) * 0.14 + (fine - 0.5) * 0.06;

	vec3 w = pow(abs(dir), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 tex = texture(grass_tex, v_obj.yz * 0.30).rgb * w.x
		+ texture(grass_tex, v_obj.xz * 0.30).rgb * w.y
		+ texture(grass_tex, v_obj.xy * 0.30).rgb * w.z;
	float detail = mix(0.78, 1.20, clamp(dot(tex, vec3(0.34)) * 1.7, 0.0, 1.0));

	vec3 dry = vec3(0.58, 0.50, 0.26);
	vec3 meadow = mix(meadow_color, dry, smoothstep(0.55, 0.80, broad) * 0.65);
	vec3 col = mix(sand_color, meadow, smoothstep(0.01, 0.09, hn));
	col = mix(col, forest_color, smoothstep(0.26, 0.42, hn + (broad - 0.5) * 0.35) * 0.88);
	col = mix(col, rock_color, smoothstep(0.52, 0.66, hn));
	col = mix(col, snow_color, smoothstep(0.72, 0.84, hn));
	col = mix(col, snow_color, smoothstep(0.80, 0.90, abs(dir.y) + (mid - 0.5) * 0.12));
	vec2 ground = textureLod(ground_map, vec2(atan(dir.z, dir.x) / TAU + 0.5, acos(clamp(dir.y, -1.0, 1.0)) / PI), 0.0).rg;
	col = mix(col, rock_color, smoothstep(0.25, 0.75, ground.g + (fine - 0.5) * 0.5));
	col *= detail * mix(0.86, 1.10, fine);
	col *= mix(vec3(1.0), vec3(0.30, 0.42, 0.40), ground.r);

	float vein = 1.0 - smoothstep(0.0, 0.022, abs(noise3(v_obj * 1.15 + 90.0) - 0.5));
	float green = smoothstep(0.12, 0.20, hn) * (1.0 - smoothstep(0.46, 0.56, hn));

	ALBEDO = col;
	EMISSION = glow_color * vein * green * 0.30;
	float night = smoothstep(0.12, -0.22, dot(dir, to_sun));
	if (night > 0.0) {
		float town = 0.0;
		for (int i = 0; i < 8; i++) {
			if (towns[i].w > 0.0) {
				float away = distance(dir, towns[i].xyz) / towns[i].w;
				town = max(town, 1.0 - smoothstep(0.0, 1.0, away));
			}
		}
		// Hamlets thin out with distance, streets of light run between them.
		float specks = smoothstep(0.80 - town * 0.16, 0.90, noise3(v_obj * 17.0 + 11.0));
		float street = 1.0 - smoothstep(0.0, 0.022, abs(noise3(v_obj * 1.9 + 70.0) - 0.5));
		float dry_land = smoothstep(0.02, 0.10, h);
		EMISSION += lamp_color * night * dry_land * (town * town * 0.10 + town * (specks * 1.5 + street * 0.28));
	}
	ROUGHNESS = 0.88;
	SPECULAR = 0.25;
}
