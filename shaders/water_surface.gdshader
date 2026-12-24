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
// Multiplies the physical wave speeds. Real ones are far too fast at this
// scale: short ripples swing many times a second, which flickers on screen.
uniform float wave_speed = 0.1;
// Slope of the longest wave; shorter ones are flatter, the filter's outlet
// only rocks the surface gently.
uniform float steepness = 0.008;
// Slow current from the filter, in units per second.
uniform vec2 drift = vec2(0.02, 0.008);
// Light scattered in the top layer of water where the lamp shines through.
uniform vec3 sheen_color : source_color = vec3(0.45, 0.8, 0.9);
uniform float sheen_strength = 0.12;
uniform vec2 light_center = vec2(0.0, 0.0);
uniform float light_radius = 8.0;

// Fish-space units: the fish is 1.7 units = 4.3 cm, so 1 unit = 2.5 cm.
const float GRAVITY = 392.0;  // 9.81 m/s^2
const float TENSION = 4.7;  // surface tension / density, 7.3e-5 m^3/s^2
const int WAVE_COUNT = 6;
// A wave fades in from this many pixels per wavelength to twice that.
const float WAVE_MIN_PIXELS = 7.0;
// Seen at a flat angle, one pixel covers a long strip of the surface. The
// mirror image is averaged over this many points along it: a single one
// flickers as the waves pass through.
const int TAPS = 4;
// What the caustics average out to where they are too fine to see.
const float CAUSTICS_MEAN = 0.12;
const int MAX_RIPPLES = 4;
// Ripple rings: speed of the ring, wavelength and width of the wave train.
const float RIPPLE_SPEED = 2.2;
const float RIPPLE_WAVELENGTH = 0.3;
const float RIPPLE_MIN_PIXELS = 14.0;

// x, z, age in seconds, strength (0 for an unused slot).
uniform vec4 ripples[MAX_RIPPLES];

varying vec3 v_world;

// Deep-water dispersion with capillary term: short ripples run faster than
// gravity alone would make them.
float angular_frequency(float k) {
	return sqrt(GRAVITY * k + TENSION * k * k * k);
}

// Gradient of the height field, summed over wave components that spread out
// in direction (golden angle) and shrink in wavelength from 4 units to ~0.7.
// dx and dy: how far p moves from one pixel to the next.
vec2 surface_gradient(vec2 p, float t, vec2 dx, vec2 dy) {
	vec2 grad = vec2(0.0);
	float wavelength = 4.0;
	for (int i = 0; i < WAVE_COUNT; i++) {
		float angle = float(i) * 2.39996 + 0.5;
		vec2 dir = vec2(cos(angle), sin(angle));
		float k = TAU / wavelength;
		// Waves squeezed into a few pixels only shimmer. Across the line of
		// sight they stay visible much further out than along it.
		float pixel = max(abs(dot(dir, dx)) + abs(dot(dir, dy)), 1e-5);
		float detail = clamp(wavelength / (WAVE_MIN_PIXELS * pixel) - 1.0, 0.0, 1.0);
		float phase = k * dot(dir, p) - angular_frequency(k) * t * wave_speed + float(i) * 1.7;
		grad += dir * (steepness * sqrt(wavelength * 0.25) * cos(phase) * detail);
		wavelength *= 0.7;
	}
	return grad;
}

// Slope of the rings spreading from where something touched the surface: a
// short wave train on an expanding circle, flattening as it spreads and dies.
vec2 ripple_gradient(vec2 p, float pixel) {
	vec2 grad = vec2(0.0);
	float detail = clamp(RIPPLE_WAVELENGTH / (RIPPLE_MIN_PIXELS * pixel) - 1.0, 0.0, 1.0);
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

// Where on screen the mirror image shows what a ray going down from the
// surface at p hits: the panes or the bottom. Always inside the tank: rays
// that a wave tipped past the water line used to end in the void, and black
// patches flashed up along the edges.
vec2 mirror_at(vec3 p, vec3 r, mat4 view_projection) {
	r.y = min(r.y, -0.002);
	vec3 wall = mix(water_box_min, water_box_max, step(vec3(0.0), r));
	vec3 t = max(wall - p, vec3(0.0)) * step(vec3(0.0), r) + max(p - wall, vec3(0.0)) * step(r, vec3(0.0));
	t /= max(abs(r), vec3(1e-4));
	vec3 hit = p + r * min(t.x, min(t.y, t.z));
	hit.y = 2.0 * p.y - hit.y;
	vec4 clip = view_projection * vec4(hit, 1.0);
	return clip.xy / max(clip.w, 1e-3) * 0.5;
}

void fragment() {
	vec2 dx = dFdx(v_world.xz);
	vec2 dy = dFdy(v_world.xz);
	float pixel = max(length(abs(dx) + abs(dy)), 1e-5);
	vec3 ray = normalize(v_world - CAMERA_POSITION_WORLD);
	mat4 view_projection = PROJECTION_MATRIX * VIEW_MATRIX;
	// Measured from where the flat surface would send the ray, not from this
	// pixel: refraction at the front pane moves the pixel, and the mirror
	// image moves with it.
	vec2 flat_at = mirror_at(v_world, vec3(ray.x, -ray.y, ray.z), view_projection);

	vec3 mirror = vec3(0.0);
	for (int i = 0; i < TAPS; i++) {
		float s = (float(i) + 0.5) / float(TAPS) - 0.5;
		vec2 at = v_world.xz + dy * s;
		vec2 grad = surface_gradient(at - drift * TIME, TIME, dx, dy) + ripple_gradient(at, pixel);
		vec3 down = reflect(ray, normalize(vec3(-grad.x, 1.0, -grad.y)));
		vec2 uv = SCREEN_UV + mirror_at(v_world, down, view_projection) - flat_at;
		uv = vec2((uv.x - mirror_rect.x) / (mirror_rect.z - mirror_rect.x),
				(mirror_rect.w - uv.y) / (mirror_rect.w - mirror_rect.y));
		mirror += texture(reflection, clamp(uv, vec2(0.001), vec2(0.999))).rgb;
	}
	mirror /= float(TAPS);

	// Faint glow of the lit water layer, brightest where the ripples focus the
	// light. The fine lines blur into an even glow where they get thinner than
	// a pixel, instead of flashing as streaks.
	vec2 off = (v_world.xz - light_center) / light_radius;
	float pool = exp(-dot(off, off));
	float focus = caustics((v_world.xz - drift * TIME) * 0.35, TIME * 0.35);
	focus = mix(focus, CAUSTICS_MEAN, smoothstep(0.012, 0.045, pixel));
	vec3 sheen = sheen_color * sheen_strength * pool * (0.2 + focus);

	ALBEDO = mirror + sheen;
}
