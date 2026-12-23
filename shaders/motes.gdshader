shader_type spatial;
// A drifting speck in the water. The turbulence carries some out of the
// water over their lifetime; outside it they are hidden.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://shaders/refraction.gdshaderinc"

uniform vec4 color : source_color = vec4(0.7, 1.0, 0.9, 0.35);
uniform vec3 water_min;
uniform vec3 water_max;

varying float v_inside;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	v_inside = step(water_min.x, center.x) * step(center.x, water_max.x)
			* step(water_min.y, center.y) * step(center.y, water_max.y)
			* step(water_min.z, center.z) * step(center.z, water_max.z);
	// Face the camera, keeping the particle's scale.
	mat4 billboard = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]),
			normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	float scale = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * billboard * mat4(vec4(scale, 0.0, 0.0, 0.0),
			vec4(0.0, scale, 0.0, 0.0), vec4(0.0, 0.0, scale, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	APPLY_REFRACTION;
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	ALBEDO = color.rgb;
	ALPHA = clamp(1.0 - r, 0.0, 1.0) * color.a * v_inside;
}
