shader_type spatial;
// Underside of the water surface: a mirror of the water below (total internal
// reflection), distorted by ripples. The mirror image already carries the fog
// of the whole light path, so this surface gets none of its own.
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

#include "res://shaders/caustics.gdshaderinc"

// The scene seen by the mirror camera, upside down, in linear HDR.
uniform sampler2D reflection : filter_linear, repeat_disable;
uniform float fog_density = 0.07;
// Multiplies the physical wave speeds.
uniform float wave_speed = 1.0;
// Slope of each wave component.
uniform float steepness = 0.012;
// Slow current from the filter, in units per second.
uniform vec2 drift = vec2(0.04, 0.015);
// Light scattered in the top layer of water where the lamp shines through.
uniform vec3 sheen_color : source_color = vec3(0.45, 0.8, 0.9);
uniform float sheen_strength = 0.12;
uniform vec2 light_center = vec2(0.5, -1.0);
uniform float light_radius = 5.0;

// Fish-space units: the fish is 1.7 units = 4.3 cm, so 1 unit = 2.5 cm.
const float GRAVITY = 392.0;  // 9.81 m/s^2
const float TENSION = 4.7;  // surface tension / density, 7.3e-5 m^3/s^2
const int WAVE_COUNT = 12;

varying vec3 v_world;

// Deep-water dispersion with capillary term: short ripples run faster than
// gravity alone would make them.
float angular_frequency(float k) {
	return sqrt(GRAVITY * k + TENSION * k * k * k);
}

// Gradient of the height field, summed over wave components that spread out
// in direction (golden angle) and shrink in wavelength from 4 units to ~0.1.
vec2 surface_gradient(vec2 p, float t, float pixel) {
	vec2 grad = vec2(0.0);
	float wavelength = 4.0;
	for (int i = 0; i < WAVE_COUNT; i++) {
		float angle = float(i) * 2.39996 + 0.5;
		vec2 dir = vec2(cos(angle), sin(angle));
		float k = TAU / wavelength;
		// Ripples shorter than a few pixels would only shimmer.
		float detail = clamp(wavelength / (4.0 * pixel) - 1.0, 0.0, 1.0);
		float phase = k * dot(dir, p) - angular_frequency(k) * t * wave_speed + float(i) * 1.7;
		grad += dir * (steepness * cos(phase) * detail);
		wavelength *= 0.72;
	}
	return grad;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz - drift * TIME;
	float pixel = max(length(fwidth(v_world.xz)), 1e-5);
	vec2 grad = surface_gradient(p, TIME, pixel);
	vec3 n = normalize(vec3(-grad.x, 1.0, -grad.y));

	// Reflect the view ray off the rippled surface, then mirror it back across
	// the flat one: the direction in which the flat mirror image shows what
	// this ray hits. Projected, that is where to sample the mirror image.
	vec3 to_surface = v_world - CAMERA_POSITION_WORLD;
	float dist = length(to_surface);
	vec3 r = reflect(to_surface / max(dist, 1e-4), n);
	vec3 m = vec3(r.x, -r.y, r.z);
	vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(m, 0.0);
	vec2 uv = SCREEN_UV;
	if (clip.w > 1e-4) {
		uv = clip.xy / clip.w * 0.5 + 0.5;
	}
	uv = clamp(vec2(uv.x, 1.0 - uv.y), vec2(0.001), vec2(0.999));
	vec3 mirror = texture(reflection, uv).rgb;

	// Faint glow of the lit water layer, brightest where the ripples focus
	// the light. It is not in the mirror image, so it needs its own fog.
	vec2 off = (v_world.xz - light_center) / light_radius;
	float pool = exp(-dot(off, off));
	float focus = caustics(p * 0.35, TIME * 0.8);
	vec3 sheen = sheen_color * sheen_strength * pool * (0.2 + focus) * exp(-fog_density * dist);

	ALBEDO = mirror + sheen;
}
