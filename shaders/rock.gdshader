shader_type spatial;

#include "res://shaders/refraction.gdshaderinc"
// Blue-grey stone of the kind sold as Seiryu: mottled, with weathered pale
// edges, dark hollows stained a little rusty, a fine net of white calcite
// veins, a faint film of algae where the light falls, and the caustics of the
// rippling surface on the faces turned up. Patterns live in the stone's own
// space so they stay put; octaves fade out before they get finer than a pixel.

#include "res://shaders/caustics.gdshaderinc"

uniform vec3 stone_dark : source_color = vec3(0.24, 0.26, 0.28);
uniform vec3 stone_light : source_color = vec3(0.5, 0.52, 0.53);
uniform vec3 weathered : source_color = vec3(0.72, 0.72, 0.69);
uniform vec3 vein_color : source_color = vec3(0.86, 0.85, 0.8);
uniform vec3 rust : source_color = vec3(0.32, 0.2, 0.12);
uniform vec3 algae_color : source_color = vec3(0.2, 0.26, 0.12);
// Depth of the fine relief, in tank units.
uniform float relief_depth = 0.035;
uniform float caustic_strength = 0.7;

varying vec3 v_obj;
varying vec3 v_world;
varying vec3 v_world_normal;
varying float v_open;
varying float v_worn;

vec3 hash33(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)),
			dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453) * 2.0 - 1.0;
}

// Gradient noise, roughly -0.8 to 0.8. Smoother than value noise, which
// shows its grid as blocky speckles at close range.
float gnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(mix(dot(hash33(i), f),
			dot(hash33(i + vec3(1.0, 0.0, 0.0)), f - vec3(1.0, 0.0, 0.0)), u.x),
			mix(dot(hash33(i + vec3(0.0, 1.0, 0.0)), f - vec3(0.0, 1.0, 0.0)),
			dot(hash33(i + vec3(1.0, 1.0, 0.0)), f - vec3(1.0, 1.0, 0.0)), u.x), u.y),
			mix(mix(dot(hash33(i + vec3(0.0, 0.0, 1.0)), f - vec3(0.0, 0.0, 1.0)),
			dot(hash33(i + vec3(1.0, 0.0, 1.0)), f - vec3(1.0, 0.0, 1.0)), u.x),
			mix(dot(hash33(i + vec3(0.0, 1.0, 1.0)), f - vec3(0.0, 1.0, 1.0)),
			dot(hash33(i + vec3(1.0, 1.0, 1.0)), f - vec3(1.0, 1.0, 1.0)), u.x), u.y), u.z);
}

// 1 while features at this scale are several pixels wide, 0 below a pixel.
float resolved(float scale, float pixel) {
	return clamp(0.5 / (scale * pixel) - 0.5, 0.0, 1.0);
}

float fbm(vec3 p, float scale, int octaves, float pixel) {
	float sum = 0.0;
	float amp = 0.5;
	for (int i = 0; i < octaves; i++) {
		sum += gnoise(p * scale) * amp * resolved(scale, pixel);
		scale *= 2.2;
		amp *= 0.5;
	}
	return sum;
}

// Thin lines where a noise field crosses zero, a pixel wide at least but
// fading instead of getting thinner.
float lines(float field, float half_width) {
	float fw = fwidth(field);
	return (1.0 - smoothstep(half_width, half_width + fw, abs(field))) * half_width / max(half_width, fw);
}

void vertex() {
	v_obj = VERTEX;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	v_open = COLOR.r;
	v_worn = COLOR.g;
	APPLY_REFRACTION;
}

void fragment() {
	vec3 p = v_obj;
	float pixel = max(length(fwidth(p)), 1e-4);
	vec3 nw = normalize(v_world_normal);

	// Pitted, grainy relief, turned into a normal from its screen-space slope
	// (surface gradient bump mapping): one noise evaluation per pixel.
	float h = fbm(p, 2.0, 5, pixel) * relief_depth;
	h -= max(gnoise(p * 9.0) - 0.35, 0.0) * relief_depth * 1.5 * resolved(9.0, pixel);
	vec3 dpdx = dFdx(v_world);
	vec3 dpdy = dFdy(v_world);
	vec3 r1 = cross(dpdy, nw);
	vec3 r2 = cross(nw, dpdx);
	float det = dot(dpdx, r1);
	vec3 surf_grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	vec3 n = abs(det) > 1e-12 ? normalize(abs(det) * nw - surf_grad) : nw;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	float tone = fbm(p, 0.6, 3, pixel) + 0.5;
	vec3 col = mix(stone_dark, stone_light, smoothstep(0.2, 0.8, tone));
	// Bedding: faint bands along the tilted layers the stone formed in.
	float bed = dot(p, normalize(vec3(0.25, 1.0, 0.1))) * 11.0 + gnoise(p * 1.2) * 5.0;
	col *= mix(1.0, 0.9 + 0.16 * (0.5 + 0.5 * sin(bed)), resolved(11.0 / TAU, pixel));
	// Edges rubbed pale by sand and water.
	col = mix(col, weathered, clamp(v_worn * 1.5, 0.0, 1.0) * (0.7 + 0.4 * gnoise(p * 3.0)));
	// Calcite: old cracks filled in, so nearly flat sheets running through the
	// whole stone and crossing at angles. Some fade out partway.
	float vein = 0.0;
	for (int i = 0; i < 5; i++) {
		float k = float(i);
		vec3 axis = normalize(hash33(vec3(k, 2.0, 7.0)) + vec3(0.0, 0.3, 0.0));
		float field = dot(p, axis) - hash33(vec3(k, 5.0, 1.0)).x * 1.2 + gnoise(p * 1.5 + k * 3.0) * 0.06;
		float strength = smoothstep(-0.3, 0.2, gnoise(p * 0.7 + k * 5.0));
		vein += lines(field, mix(0.006, 0.016, hash33(vec3(k)).y * 0.5 + 0.5)) * strength;
	}
	vein = clamp(vein, 0.0, 1.0);
	col = mix(col, vein_color, vein * 0.85);
	// Hollows: dark, with iron stains where water stood.
	float hollow = 1.0 - v_open;
	col = mix(col, rust, hollow * 0.5 * smoothstep(-0.2, 0.4, gnoise(p * 1.7 + 4.0)));
	col *= mix(1.0, 0.35, hollow);
	// Pits hold shadow.
	col *= clamp(1.0 + h / relief_depth * 0.5, 0.6, 1.2);
	// Algae grow where light falls, but not in the hollows.
	float up = clamp(n.y, 0.0, 1.0);
	col = mix(col, algae_color, up * up * v_open * 0.35 * smoothstep(0.0, 0.4, gnoise(p * 1.3 + 9.0)));

	ALBEDO = col;
	ROUGHNESS = 0.8 - 0.25 * vein;
	SPECULAR = 0.35;
	float c = caustics(v_world.xz * 0.3, TIME * 0.35);
	EMISSION = col * c * caustic_strength * up * up * v_open;
}
