shader_type spatial;
// Roots hanging from floating plants: thin, pale and translucent near the
// leaves, browner towards the tips, with a soft fuzz of root hairs at the
// rim. COLOR.r: 0 at the leaf, 1 at the tip.
render_mode cull_disabled;

#include "res://shaders/refraction.gdshaderinc"

#include "res://shaders/plant_motion.gdshaderinc"

uniform vec3 young : source_color = vec3(0.55, 0.55, 0.45);
uniform vec3 old : source_color = vec3(0.3, 0.22, 0.12);

varying float v_along;

void vertex() {
	v_along = COLOR.r;
	VERTEX += plant_motion(VERTEX, COLOR.r, COLOR.g, TIME);
	APPLY_REFRACTION;
}

void fragment() {
	float rim = 1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	vec3 col = mix(young, old, smoothstep(0.3, 1.0, v_along));
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = col * (0.8 + 0.4 * rim);
	ROUGHNESS = 0.6;
	BACKLIGHT = col * 0.8;
}
