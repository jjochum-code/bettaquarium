shader_type spatial;

#include "res://shaders/refraction.gdshaderinc"
// Driftwood that has lain in water for years: dark brown, fine grain along
// the branches, cracks, worn paler where edges stick out, and a film of algae
// on top. UV.x around a branch, UV.y along it in tank units.

#include "res://shaders/caustics.gdshaderinc"

uniform vec3 dark : source_color = vec3(0.13, 0.08, 0.045);
uniform vec3 light : source_color = vec3(0.45, 0.3, 0.17);
uniform vec3 algae : source_color = vec3(0.12, 0.16, 0.06);

varying vec3 v_world;
varying vec3 v_world_normal;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	APPLY_REFRACTION;
}

void fragment() {
	// Grain: long streaks along the branch, a little wavy.
	vec2 g = vec2(UV.x * 14.0 + noise2(UV * vec2(3.0, 0.8)) * 2.0, UV.y * 1.2);
	float gw = fwidth(g.x);
	float grain = mix(0.5, noise2(vec2(g.x, g.y * 0.3)), clamp(0.5 / max(gw, 1e-4) - 0.5, 0.0, 1.0));
	vec3 col = mix(dark, light, grain * 0.7 + 0.15 * noise2(UV * vec2(2.0, 0.5)));
	// Cracks along the grain.
	float crack = smoothstep(0.88, 0.95, noise2(vec2(UV.x * 9.0, UV.y * 0.6) + 17.0));
	col *= 1.0 - crack * 0.6;
	vec3 nw = normalize(v_world_normal);
	float up = clamp(nw.y, 0.0, 1.0);
	col = mix(col, algae, up * up * 0.35 * smoothstep(0.3, 0.7, noise2(v_world.xz * 1.5)));
	ALBEDO = col;
	ROUGHNESS = 0.75;
	SPECULAR = 0.3;
	float c = caustics(v_world.xz * 0.3, TIME * 0.35);
	EMISSION = col * c * 0.6 * up * up;
}
