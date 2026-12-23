shader_type spatial;

#include "res://shaders/refraction.gdshaderinc"
// A small stone in the sand: the instance colour, a fine speckle of mineral
// grains, darker where it sits in the sand, and the caustics on its top.

#include "res://shaders/caustics.gdshaderinc"

varying vec3 v_world;
varying vec3 v_local;
varying vec3 v_world_normal;
varying vec3 v_tint;

float hash31(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

void vertex() {
	v_local = VERTEX;
	// Instance colours arrive as written (sRGB); squared is close enough to linear.
	v_tint = COLOR.rgb * COLOR.rgb;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	APPLY_REFRACTION;
}

void fragment() {
	vec3 cell = floor(v_local * 9.0);
	float resolved = clamp(0.5 / max(length(fwidth(v_local * 9.0)), 1e-4) - 0.5, 0.0, 1.0);
	float speckle = mix(0.5, hash31(cell), resolved);
	vec3 col = v_tint * (0.85 + 0.3 * speckle);
	// Darker low down, where sand and mulm cling to it.
	col *= mix(0.55, 1.0, smoothstep(-0.6, 0.3, v_local.y));
	float up = clamp(normalize(v_world_normal).y, 0.0, 1.0);
	ALBEDO = col;
	ROUGHNESS = 0.5;
	SPECULAR = 0.45;
	float c = caustics(v_world.xz * 0.3, TIME * 0.35);
	EMISSION = col * c * 0.4 * up * up;
}
