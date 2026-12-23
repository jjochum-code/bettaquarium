shader_type spatial;
// A plain lit surface for small things in the water (silicone, food, sand
// grains), so they bend with the rest at the front pane.

#include "res://shaders/refraction.gdshaderinc"

uniform vec3 albedo : source_color = vec3(0.5);
uniform float roughness = 0.5;
uniform vec3 emission : source_color = vec3(0.0);

void vertex() {
	APPLY_REFRACTION;
}

void fragment() {
	ALBEDO = albedo;
	ROUGHNESS = roughness;
	EMISSION = emission;
}
