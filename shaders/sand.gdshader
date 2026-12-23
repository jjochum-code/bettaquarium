shader_type spatial;

#include "res://shaders/refraction.gdshaderinc"
// Fine aquarium sand. Grains are mapped along the axis the surface faces, so
// the top and the cross-section behind the front pane both look right. Dark
// mulm settles in the hollows; the pebbles are real stones (pebbles.gd). The
// top catches the caustics of the rippling surface.

#include "res://shaders/caustics.gdshaderinc"

uniform vec3 dark : source_color = vec3(0.22, 0.19, 0.15);
uniform vec3 light : source_color = vec3(0.62, 0.56, 0.46);
uniform float caustic_strength = 0.9;

// The stone on the sand: its foot is in its own shadow and blocks the light
// scattered in from the sides.
global uniform vec3 rock_center;
global uniform vec3 rock_extents;

varying vec3 v_world;
varying vec3 v_world_normal;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Noise octave that fades to its average where it gets finer than a pixel.
float octave(vec2 p, float scale) {
	float detail = clamp(0.5 / max(length(fwidth(p * scale)), 1e-4) - 0.5, 0.0, 1.0);
	return mix(0.5, noise(p * scale), detail);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	APPLY_REFRACTION;
}

void fragment() {
	vec3 an = abs(v_world_normal);
	bool is_top = an.y > max(an.x, an.z);
	vec2 p = is_top ? v_world.xz : (an.z > an.x ? v_world.xy : v_world.zy);
	float grain = octave(p, 1.3) * 0.45 + octave(p, 9.0) * 0.3 + octave(p, 60.0) * 0.25;
	vec3 col = mix(dark, light, grain);

	// Mulm (fine debris) in the hollows of the sand. The bumps are those of
	// Tank.sand_height().
	if (is_top) {
		float bumps = sin(v_world.x * 0.9 + v_world.z * 0.4) * 0.6 + sin(v_world.x * 2.3 - v_world.z * 1.7) * 0.4;
		float hollow = smoothstep(-0.25, -0.75, bumps);
		float flakes = octave(p, 5.0);
		col = mix(col, vec3(0.11, 0.08, 0.05) * (0.7 + 0.6 * octave(p, 25.0)), hollow * flakes * 0.7);
	}

	if (!is_top) {
		// The cross-section is packed tighter and lies in the shade.
		col *= 0.6;
	}
	vec2 around = (v_world.xz - rock_center.xz) / rock_extents.xz;
	float contact = smoothstep(0.85, 1.45, length(around));
	col *= mix(0.4, 1.0, contact);
	ALBEDO = col;
	ROUGHNESS = 0.92;
	if (is_top) {
		float c = caustics(v_world.xz * 0.3, TIME * 0.35);
		EMISSION = col * c * caustic_strength * contact;
	}
}
