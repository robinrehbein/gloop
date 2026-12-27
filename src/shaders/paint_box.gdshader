shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
// Not diffuse_burley: together with RIM and a varying METALLIC it lost the sunlight (Godot 4.8, mobile renderer).

// Many plain colours in one surface: UV2.x says which pot of the paint box a vertex uses.
// Looks like the plain standard materials it stands in for.
uniform vec4 tint[16] : source_color; // colour, roughness
uniform vec4 glow[16] : source_color; // emission, its strength
uniform vec4 gloss[16]; // metallic, specular, rim, rim tint

varying flat vec4 v_tint;
varying flat vec4 v_gloss;
varying flat vec3 v_glow;

void vertex() {
	int pot = int(UV2.x + 0.5);
	v_tint = tint[pot];
	v_gloss = gloss[pot];
	v_glow = glow[pot].rgb * glow[pot].a;
}

void fragment() {
	ALBEDO = v_tint.rgb;
	ROUGHNESS = v_tint.a;
	METALLIC = v_gloss.x;
	SPECULAR = v_gloss.y;
	RIM = v_gloss.z;
	RIM_TINT = v_gloss.w;
	EMISSION = v_glow;
}
