shader_type spatial;
// A leaf, for every plant in the tank; the species differ in their uniforms.
// Lighter at the base, darker towards the tip, a raised midrib and finer
// side veins, slightly darker edges, a different colour underneath, and light
// shining through it from behind. Fine detail fades out before it gets
// smaller than a pixel. Mesh layout (see decor.gd):
//   UV.x across the blade, -1 to 1; UV2.x along the blade, 0 to 1, below 0
//   on the stalk; COLOR.r how free it is to move; COLOR.g per-leaf random.
render_mode cull_disabled;

#include "res://shaders/refraction.gdshaderinc"

#include "res://shaders/plant_motion.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.12, 0.25, 0.08);
uniform vec3 tip_color : source_color = vec3(0.05, 0.14, 0.04);
uniform vec3 under_color : source_color = vec3(0.1, 0.18, 0.08);
uniform vec3 vein_color : source_color = vec3(0.2, 0.32, 0.12);
uniform vec3 stalk_color : source_color = vec3(0.15, 0.22, 0.1);
uniform float roughness = 0.45;
uniform float translucency = 0.5;
// Side veins along the blade, and how steeply they run to the edge.
uniform float vein_count = 8.0;
uniform float vein_slant = 0.6;
uniform float vein_strength = 0.3;
// Fine stripes along the blade (grass-like leaves).
uniform float stripes = 0.0;
// Brown speckles of algae and age.
uniform float blemish = 0.0;
uniform float hue_jitter = 0.15;

varying float v_seed;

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
	v_seed = COLOR.g;
	VERTEX += plant_motion(VERTEX, COLOR.r, COLOR.g, TIME);
	APPLY_REFRACTION;
}

void fragment() {
	float across = UV.x;
	float along = UV2.x;
	vec3 col;
	if (along < 0.0) {
		col = stalk_color;
	} else {
		col = mix(base_color, tip_color, smoothstep(0.0, 1.0, along));
		col *= 1.0 - hue_jitter + 2.0 * hue_jitter * v_seed;
		if (!FRONT_FACING) {
			col = mix(col, under_color, 0.7);
		}
		// Midrib.
		float edge_px = fwidth(across);
		float midrib = 1.0 - smoothstep(0.025, 0.025 + edge_px * 1.5, abs(across));
		col = mix(col, vein_color, midrib * 0.6 * (1.0 - along * 0.5));
		// Side veins, running from the midrib forwards to the edge.
		float lines = along * vein_count - abs(across) * vein_slant;
		float lw = fwidth(lines);
		float resolved = clamp(0.4 / max(lw, 1e-4) - 0.5, 0.0, 1.0);
		float vein = 1.0 - smoothstep(0.06, 0.06 + lw * 1.5, abs(fract(lines) - 0.5));
		vein *= smoothstep(0.05, 0.2, abs(across)) * (1.0 - smoothstep(0.85, 1.0, abs(across)));
		col = mix(col, vein_color, vein * vein_strength * resolved);
		// Fine stripes along grass-like blades.
		float sw = fwidth(across * 18.0);
		col *= 1.0 - stripes * 0.12 * clamp(0.5 / max(sw, 1e-4) - 0.5, 0.0, 1.0) * (0.5 + 0.5 * sin(across * 18.0 * 3.1416));
		// Darker rim.
		col *= 1.0 - 0.3 * smoothstep(0.75, 1.0, abs(across));
		// Speckles.
		float spot = smoothstep(0.62, 0.8, noise2(vec2(across * 4.0, along * 18.0) + v_seed * 40.0));
		col = mix(col, vec3(0.16, 0.11, 0.05), spot * blemish);
	}
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ALBEDO = col;
	ROUGHNESS = roughness;
	SPECULAR = 0.5;
	BACKLIGHT = col * translucency;
}
