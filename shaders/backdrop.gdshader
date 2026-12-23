shader_type spatial;
// Frosted film on the back pane, lit from behind: a soft glow, strongest
// towards the lamp at the upper right, fading to deep blue at the bottom.
// Seen through the water, the murk softens it further.
render_mode unshaded, shadows_disabled;

#include "res://shaders/refraction.gdshaderinc"

uniform vec3 deep : source_color = vec3(0.01, 0.025, 0.04);
uniform vec3 glow : source_color = vec3(0.18, 0.5, 0.6);
uniform float glow_strength = 0.35;
// Centre and size of the glow on the pane, in world x and y.
uniform vec2 glow_center = vec2(3.0, 8.0);
uniform vec2 glow_radius = vec2(9.0, 6.0);
uniform float floor_y = 0.2;
uniform float top_y = 10.0;

varying vec3 v_world;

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

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	APPLY_REFRACTION;
}

void fragment() {
	vec2 p = v_world.xy;
	vec2 off = (p - glow_center) / glow_radius;
	float pool = exp(-dot(off, off) * 1.5);
	float height = clamp((p.y - floor_y) / (top_y - floor_y), 0.0, 1.0);
	// The film is not quite even: broad, faint clouding, much larger than a
	// pixel so it never shimmers.
	float cloud = 0.85 + 0.3 * noise(p * 0.35);
	float light = (0.25 * height * height + pool) * cloud;
	ALBEDO = deep + glow * glow_strength * light;
}
