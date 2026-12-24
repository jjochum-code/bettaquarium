shader_type spatial;
// Foot, head and tentacles of a nerite. All motion is done here: the head
// sweeps and dips while grazing, the tentacles sway, and the whole body draws
// back into the shell. Waves of muscle run forward along the sole; seen from
// below through the front pane they are dark bands, and the mouth on the
// underside of the snout opens and closes as the radula rasps.

#include "res://shaders/refraction.gdshaderinc"
#include "res://shaders/caustics.gdshaderinc"

instance uniform float extension = 1.0;
instance uniform float feelers = 1.0;
instance uniform float head_turn = 0.0;
instance uniform float head_dip = 0.0;
instance uniform float crawl = 0.0;
instance uniform float moving = 0.0;
instance uniform float rasp = 0.0;
// Tentacle bend: left xy, right xy.
instance uniform vec4 sway = vec4(0.0);

uniform vec3 skin : source_color = vec3(0.52, 0.38, 0.31);
uniform vec3 sole_colour : source_color = vec3(0.6, 0.48, 0.4);
uniform vec3 tentacle_colour : source_color = vec3(0.56, 0.46, 0.4);

varying vec3 v_world;
varying vec3 v_world_normal;
varying vec3 v_rest;
varying float v_sole;
varying float v_tentacle;
varying float v_eye;
varying float v_along;

vec3 turn_y(vec3 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(c * v.x + s * v.z, v.y, -s * v.x + c * v.z);
}

// Positive a tips the front (-z) down.
vec3 tip_down(vec3 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(v.x, c * v.y + s * v.z, -s * v.y + c * v.z);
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

// The inside of the tank as the snails crawl on it: sand and panes with
// rounded corners, as in snail.gd (surface_distance) and Tank.sand_height().
const float CORNER = 0.45;

float smin(float a, float b, float k) {
	float h = max(k - abs(a - b), 0.0) / k;
	return min(a, b) - h * h * k * 0.25;
}

float tank_distance(vec3 p) {
	float back = clamp((water_box_max.z - p.z) / (water_box_max.z - water_box_min.z), 0.0, 1.0);
	float bumps = sin(p.x * 0.9 + p.z * 0.4) * 0.6 + sin(p.x * 2.3 - p.z * 1.7) * 0.4;
	float d = p.y - (water_box_min.y + mix(1.0, 1.7, back * back) + bumps * 0.08);
	d = smin(d, p.x - water_box_min.x, CORNER);
	d = smin(d, water_box_max.x - p.x, CORNER);
	d = smin(d, p.z - water_box_min.z, CORNER);
	d = smin(d, water_box_max.z - p.z, CORNER);
	return d;
}

void vertex() {
	v_rest = VERTEX;
	v_sole = COLOR.r;
	v_tentacle = COLOR.g;
	v_eye = COLOR.b;
	v_along = UV.x;
	vec3 p = VERTEX;
	vec3 n = NORMAL;
	if (COLOR.g > 0.5) {
		// Tentacles: bend towards the tip, and shorten first when pulling in.
		float t = UV2.x;
		vec2 s = UV2.y < 0.0 ? sway.xy : sway.zw;
		p += vec3(s.x, s.y, 0.0) * t * t * 0.5;
		float out_ = feelers;
		p = CUSTOM0.xyz + (p - CUSTOM0.xyz) * mix(0.08, 1.0, out_);
	}
	float head = smoothstep(0.55, 0.95, UV.x);
	vec3 pivot = vec3(0.0, 0.06, -0.36);
	p = pivot + tip_down(turn_y(p - pivot, head_turn * head), head_dip * head);
	n = tip_down(turn_y(n, head_turn * head), head_dip * head);
	if (COLOR.g < 0.5) {
		// The sole stays on the surface it grips.
		p.y = max(p.y, 0.0);
	}
	// Drawing back into the shell.
	vec3 home = vec3(0.0, 0.07, 0.02);
	p = mix(home, p, mix(0.15, 1.0, extension));
	// Over a corner the foot wraps round it, sticking to both faces,
	// instead of standing off as a flat plate.
	if (COLOR.g < 0.5) {
		vec3 w = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
		float d = tank_distance(w);
		float skin_gap = 0.004;
		if (d < skin_gap) {
			float e = 0.01;
			vec3 g = vec3(
				tank_distance(w + vec3(e, 0, 0)) - tank_distance(w - vec3(e, 0, 0)),
				tank_distance(w + vec3(0, e, 0)) - tank_distance(w - vec3(0, e, 0)),
				tank_distance(w + vec3(0, 0, e)) - tank_distance(w - vec3(0, 0, e)));
			if (dot(g, g) > 1e-12) {
				w += normalize(g) * (skin_gap - d);
				p = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
			}
		}
	}
	VERTEX = p;
	NORMAL = n;
	v_world = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
	v_world_normal = (MODEL_MATRIX * vec4(n, 0.0)).xyz;
	APPLY_REFRACTION;
}

void fragment() {
	vec3 col = skin;
	// Mottled grey skin with pale specks, finer detail fading out below a
	// pixel.
	float detail = clamp(0.5 / max(length(fwidth(v_rest * 60.0)), 1e-4) - 0.5, 0.0, 1.0);
	float mottle = noise3(v_rest * 22.0) * 0.6 + noise3(v_rest * 60.0) * 0.4;
	col *= mix(0.92, 0.8 + 0.35 * mottle, 0.3 + 0.7 * detail);
	float speck = smoothstep(0.88, 0.94, noise3(v_rest * 380.0 + 7.0)) * detail;
	// Fine glittering specks of pigment in the translucent skin, and darker
	// patches where the organs show through.
	col = mix(col, vec3(0.85, 0.72, 0.5), speck * 0.25 * (1.0 - v_tentacle));
	col *= 1.0 - 0.25 * smoothstep(0.45, 0.75, noise3(v_rest * 9.0 + 3.0)) * (1.0 - v_tentacle);
	// The pale sole, with waves of muscle running forward along it.
	float wave_q = v_rest.z * 42.0 + crawl;
	float wave_detail = clamp(0.5 / max(fwidth(wave_q), 1e-4) - 0.5, 0.0, 1.0);
	float wave = smoothstep(0.2, 0.9, sin(wave_q)) * wave_detail;
	vec3 sole = sole_colour * (1.0 - 0.07 * wave * moving) * (0.92 + 0.16 * mottle);
	col = mix(col, sole, v_sole);
	// Mouth on the underside of the snout; the radula rasps in it.
	vec2 m = (v_rest.xz - vec2(0.0, -0.7)) / vec2(0.05, 0.028);
	float mouth_r = length(m) / mix(0.35, 1.0, rasp);
	float mouth = (1.0 - smoothstep(0.8, 1.0, mouth_r)) * v_sole * step(v_tentacle, 0.5);
	col = mix(col, vec3(0.08, 0.05, 0.04), mouth * 0.85);
	col = mix(col, vec3(0.55, 0.42, 0.3), mouth * (1.0 - smoothstep(0.0, 0.35, abs(m.y))) * rasp * 0.5);
	// Tentacles: dark, paler and more translucent towards the tips.
	col = mix(col, tentacle_colour, v_tentacle);
	// Moist but not glassy: slime gives a soft sheen, no mirror.
	// Wet, gelatinous: a soft sheen.
	float rough = 0.38;
	float spec = 0.4;
	if (v_eye > 0.5) {
		col = vec3(0.04, 0.03, 0.025);
		rough = 0.5;
		spec = 0.3;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	// Thin, wet tissue: light from behind shines through.
	// Translucent tissue: light from behind shines through it, and the
	// tentacles are nearly clear.
	BACKLIGHT = col * mix(0.8, 1.0, v_tentacle);
	EMISSION = col * speck * 0.15;
	float up = clamp(normalize(v_world_normal).y, 0.0, 1.0);
	EMISSION += col * caustics(v_world.xz * 0.3, TIME * 0.35) * 0.35 * up * up;
}
