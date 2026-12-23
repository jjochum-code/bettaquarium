shader_type spatial;
// plain.gdshader, see-through.
render_mode blend_mix, depth_draw_never;

#include "res://shaders/refraction.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness = 0.5;

void vertex() {
	APPLY_REFRACTION;
}

void fragment() {
	ALBEDO = albedo.rgb;
	ALPHA = albedo.a;
	ROUGHNESS = roughness;
}
