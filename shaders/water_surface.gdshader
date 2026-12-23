shader_type spatial;
// Underside of the water surface: a mirror of the water below (total internal
// reflection), distorted by ripples. The mirror image carries the murk from
// the surface to what it shows; the murk between viewer and surface is the
// fog applied to this surface itself.
render_mode unshaded, cull_disabled, shadows_disabled;

#include "res://shaders/refraction.gdshaderinc"

#include "res://shaders/caustics.gdshaderinc"

// The scene seen by the mirror camera, upside down, in linear HDR.
uniform sampler2D reflection : filter_linear, repeat_disable;
// The part of the screen the mirror image spans (u0, v0, u1, v1; screen
// fractions, top down): only the band where the surface shows. The image is
// upside down, so v1 is its top row.
uniform vec4 mirror_rect = vec4(0.0, 0.0, 1.0, 1.0);
// Multiplies the physical wave speeds. Real ones read as nervous at this scale.
uniform float wave_speed = 0.35;
// Slope of each wave component.
uniform float steepness = 0.007;
// Slow current from the filter, in units per second.
uniform vec2 drift = vec2(0.02, 0.008);
// How many pixels apart neighbouring pixels may sample the mirror image.
// Beyond that the image breaks up into flicker, so the distortion is damped.
uniform float max_jump = 0.8;
// Light scattered in the top layer of water where the lamp shines through.
uniform vec3 sheen_color : source_color = vec3(0.45, 0.8, 0.9);
uniform float sheen_strength = 0.12;
uniform vec2 light_center = vec2(0.0, 0.0);
uniform float light_radius = 8.0;

// Fish-space units: the fish is 1.7 units = 4.3 cm, so 1 unit = 2.5 cm.
const float GRAVITY = 392.0;  // 9.81 m/s^2
const float TENSION = 4.7;  // surface tension / density, 7.3e-5 m^3/s^2
const int WAVE_COUNT = 8;
// A wave fades in from this many pixels per wavelength to twice that.
const float WAVE_MIN_PIXELS = 28.0;
const int MAX_RIPPLES = 4;
// Ripple rings: speed of the ring, wavelength and width of the wave train.
const float RIPPLE_SPEED = 2.2;
const float RIPPLE_WAVELENGTH = 0.3;

// x, z, age in seconds, strength (0 for an unused slot).
uniform vec4 ripples[MAX_RIPPLES];

varying vec3 v_world;

// Deep-water dispersion with capillary term: short ripples run faster than
// gravity alone would make them.
float angular_frequency(float k) {
	return sqrt(GRAVITY * k + TENSION * k * k * k);
}

// Gradient of the height field, summed over wave components that spread out
// in direction (golden angle) and shrink in wavelength from 4 units to ~0.3.
vec2 surface_gradient(vec2 p, float t, float pixel) {
	vec2 grad = vec2(0.0);
	float wavelength = 4.0;
	for (int i = 0; i < WAVE_COUNT; i++) {
		float angle = float(i) * 2.39996 + 0.5;
		vec2 dir = vec2(cos(angle), sin(angle));
		float k = TAU / wavelength;
		// Ripples squeezed into a few pixels shift the mirror image row by
		// row into zigzags and shimmer: seen at a flat angle from below, the
		// surface is foreshortened hard, so they go early.
		float detail = clamp(wavelength / (WAVE_MIN_PIXELS * pixel) - 1.0, 0.0, 1.0);
		float phase = k * dot(dir, p) - angular_frequency(k) * t * wave_speed + float(i) * 1.7;
		grad += dir * (steepness * cos(phase) * detail);
		wavelength *= 0.7;
	}
	return grad;
}

// Slope of the rings spreading from where something touched the surface: a
// short wave train on an expanding circle, flattening as it spreads and dies.
vec2 ripple_gradient(vec2 p, float pixel) {
	vec2 grad = vec2(0.0);
	float detail = clamp(RIPPLE_WAVELENGTH / (WAVE_MIN_PIXELS * pixel) - 1.0, 0.0, 1.0);
	for (int i = 0; i < MAX_RIPPLES; i++) {
		vec4 rp = ripples[i];
		if (rp.w <= 0.0) {
			continue;
		}
		vec2 d = p - rp.xy;
		float r = length(d);
		if (r < 1e-3) {
			continue;
		}
		float age = rp.z;
		float x = r - RIPPLE_SPEED * age;
		float width = 0.15 + 0.25 * age;
		float train = exp(-x * x / (width * width));
		float fade = exp(-age * 1.3) / sqrt(1.0 + r * 3.0);
		float slope = -sin(x * TAU / RIPPLE_WAVELENGTH) * train * fade * 0.06 * rp.w;
		grad += d / r * slope * detail;
	}
	return grad;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	APPLY_REFRACTION;
}

void fragment() {
	vec2 p = v_world.xz - drift * TIME;
	float pixel = max(length(fwidth(v_world.xz)), 1e-5);
	vec2 grad = surface_gradient(p, TIME, pixel) + ripple_gradient(v_world.xz, pixel);
	vec3 n = normalize(vec3(-grad.x, 1.0, -grad.y));

	// Reflect the view ray off the rippled surface, then mirror it back across
	// the flat one: the direction in which the flat mirror image shows what
	// this ray hits. Projected, that is where to sample the mirror image.
	vec3 to_surface = v_world - CAMERA_POSITION_WORLD;
	float dist = length(to_surface);
	vec3 r = reflect(to_surface / max(dist, 1e-4), n);
	vec3 m = vec3(r.x, -r.y, r.z);
	vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(m, 0.0);
	// Measured from where the flat surface would send the ray, not from this
	// pixel: refraction at the front pane moves the pixel, and the mirror
	// image moves with it.
	vec4 flat_clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(to_surface, 0.0);
	vec2 offset = vec2(0.0);
	if (clip.w > 1e-4 && flat_clip.w > 1e-4) {
		offset = clip.xy / clip.w - flat_clip.xy / flat_clip.w;
		offset *= 0.5;
	}
	float jump = length(fwidth(offset)) / max(length(fwidth(SCREEN_UV)), 1e-6);
	offset *= clamp(max_jump / max(jump, 1e-4), 0.0, 1.0);
	vec2 uv = SCREEN_UV + offset;
	uv = vec2((uv.x - mirror_rect.x) / (mirror_rect.z - mirror_rect.x),
			(mirror_rect.w - uv.y) / (mirror_rect.w - mirror_rect.y));
	uv = clamp(uv, vec2(0.001), vec2(0.999));
	vec3 mirror = texture(reflection, uv).rgb;

	// Faint glow of the lit water layer, brightest where the ripples focus the light.
	vec2 off = (v_world.xz - light_center) / light_radius;
	float pool = exp(-dot(off, off));
	float focus = caustics(p * 0.35, TIME * 0.35);
	vec3 sheen = sheen_color * sheen_strength * pool * (0.2 + focus);

	ALBEDO = mirror + sheen;
}
