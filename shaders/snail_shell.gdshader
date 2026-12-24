shader_type spatial;
render_mode cull_disabled;
// Nerite shell (snail.gd, shell_mesh), in the snail's frame, length 1, head
// towards -z. Growth adds shell at the lip, so growth lines, and the stripes
// laid down along them, fan out from the apex at the rear: the pattern runs
// on the angle round the apex, the stripes zigzagging along their length.
// The apex is worn chalky, as on nearly every nerite in a tank, and a thin
// film of algae sits on top. Inside: dark, with a porcelain lip. The
// operculum shares this shader (pattern 3; UV.x: centre to edge).

#include "res://shaders/refraction.gdshaderinc"
#include "res://shaders/caustics.gdshaderinc"

instance uniform vec3 base_colour : source_color = vec3(0.62, 0.48, 0.16);
instance uniform vec3 stripe_colour : source_color = vec3(0.03, 0.025, 0.02);
// 0 zebra, 1 tiger, 2 olive, 3 operculum.
instance uniform float pattern = 0.0;
instance uniform float seed = 0.0;

varying vec3 v_world;
varying vec3 v_world_normal;
varying vec3 v_local;

const vec2 APEX = vec2(0.07, 0.43);

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float hash31(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash31(i), hash31(i + vec3(1, 0, 0)), f.x),
			mix(hash31(i + vec3(0, 1, 0)), hash31(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash31(i + vec3(0, 0, 1)), hash31(i + vec3(1, 0, 1)), f.x),
			mix(hash31(i + vec3(0, 1, 1)), hash31(i + vec3(1, 1, 1)), f.x), f.y),
		f.z);
}

float noise2(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x),
		mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}

// A band of width w (0..1 of the period) at each integer of q, filtered.
float bands(float q, float w) {
	float aa = max(fwidth(q), 1e-4);
	float d = abs(fract(q) - 0.5);
	float sharp = smoothstep(0.5 * w - aa, 0.5 * w + aa, 0.5 - d);
	// Below about two pixels a band only shows as its average.
	return mix(sharp, w, smoothstep(0.25, 0.6, aa));
}

void vertex() {
	v_local = VERTEX;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	APPLY_REFRACTION;
}

void fragment() {
	float s = UV.x;
	float around = UV.y;
	vec3 col;
	float rough = 0.38;
	float spec = 0.5;
	if (pattern > 2.5) {
		// Operculum: horny-calcareous, orange-grey, with fine growth rings.
		col = vec3(0.32, 0.24, 0.16) * (0.9 + 0.1 * bands(s * 9.0, 0.4));
		rough = 0.3;
	} else if (!FRONT_FACING) {
		// Inside: in shadow, only the lip at the aperture shows its pale
		// porcelain.
		col = mix(vec3(0.05, 0.045, 0.035), vec3(0.3, 0.27, 0.22), smoothstep(0.93, 0.99, s));
		rough = 0.55;
		spec = 0.3;
	} else {
		vec2 from_apex = v_local.xz - APEX;
		float dist = length(from_apex);
		// Angle round the apex, 0 straight ahead; the seam lies behind it,
		// where the lip meets the early whorls.
		float angle = atan(from_apex.x, -from_apex.y);
		vec2 ring = vec2(cos(angle), sin(angle));
		// Zigzags along each stripe, sharp-cornered, their size and phase
		// drifting from stripe to stripe.
		float kink = noise3(vec3(ring * 1.3, dist * 2.0) + seed);
		// A zigzag with slightly rounded corners: a triangle wave bent
		// through a smooth clamp.
		float tri = abs(fract(dist * mix(4.0, 9.0, kink) + kink * 3.0) - 0.5) * 4.0 - 1.0;
		tri = tri * (1.5 - 0.5 * tri * tri);
		float zig = tri * 0.03 * smoothstep(0.45, 0.8, kink) + 0.03 * (noise3(vec3(ring * 2.0, dist * 3.0) + seed * 5.0) - 0.5);
		float q = (angle / PI + zig) * 24.0;
		float stripe = bands(q, mix(0.3, 0.5, noise3(vec3(ring * 3.0, dist * 4.0) + seed * 2.0)));
		// Near the apex the stripes crowd together and blur into the worn
		// spire.
		stripe *= smoothstep(0.05, 0.2, dist);
		if (pattern > 1.5) {
			// Olive: plain, with a few darker growth pauses.
			stripe = bands(angle / PI * 3.0 + zig, 0.1) * 0.5;
		} else if (pattern > 0.5) {
			// Tiger: the stripes break up into flames.
			float n = noise3(vec3(ring * 2.2, dist * 6.0) + seed) * 0.65 + noise3(vec3(ring * 5.0, dist * 14.0) + seed) * 0.35;
			stripe *= smoothstep(0.38, 0.6, n);
		}
		// Golden on the young shell at the lip, more olive-brown on the
		// older dome, never quite even.
		float tone = noise3(vec3(v_local * 6.0) + seed * 3.0);
		vec3 ground = base_colour * mix(0.7, 1.1, smoothstep(0.15, 0.75, dist)) * (0.85 + 0.3 * tone);
		col = mix(ground, stripe_colour, stripe * 0.95);
		// Fine growth lines along the stripes.
		col *= 1.0 - 0.06 * bands(angle / PI * 160.0 + zig * 10.0, 0.4);
		// Worn apex: the dark outer layer rubbed off down to chalky shell.
		float worn = 1.0 - smoothstep(0.03, 0.075, dist);
		float pits = noise3(v_local * 50.0 + seed);
		col = mix(col, vec3(0.3, 0.28, 0.24) * (0.75 + 0.35 * pits), worn);
		// The lip: the newest shell, a thin pale edge.
		float lip = smoothstep(0.96, 1.0, UV.x);
		col = mix(col, base_colour * 0.6, lip);
		// The periostracum has a satin sheen, not a lacquer gloss.
		rough = mix(0.6, 0.85, worn);
		spec = 0.3;
		// A thin film of algae on top.
		float up = clamp(normalize(v_world_normal).y, 0.0, 1.0);
		float film = smoothstep(0.35, 0.95, up) * (0.4 + 0.6 * noise2(v_world.xz * 18.0 + seed));
		col = mix(col, vec3(0.1, 0.12, 0.05), film * 0.35);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	float up = clamp(normalize(v_world_normal).y, 0.0, 1.0);
	EMISSION = col * caustics(v_world.xz * 0.3, TIME * 0.35) * 0.4 * up * up;
}
