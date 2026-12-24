shader_type spatial;
// One glass pane. Seen from the room, its broad faces are nearly invisible.
// Seen from inside the water at a shallow angle, light cannot leave through
// the glass (total internal reflection, as at the water surface): the pane is
// a mirror of the tank's inside, which comes from the tank's reflection probe.
// The cut edges are seen through the whole width of the pane and show the
// green of float glass, and so does a thin line along the top, where the top
// edge shows through the face. Where the water meets the glass, the meniscus
// curls up the pane and catches the light as a bright line; above it sit a
// rim of limescale and drops of condensation, and the outside carries a few
// faint wiping streaks.
// Premultiplied alpha: reflections are not dimmed by the pane's low opacity.
render_mode blend_premul_alpha, depth_draw_never, cull_back, shadows_disabled;

#include "res://shaders/refraction.gdshaderinc"

// Axis of the pane's thickness, and the direction from the pane into the
// tank, in object space (the panes are not rotated).
uniform vec3 thin_axis = vec3(0.0, 0.0, 1.0);
uniform vec3 inward = vec3(0.0, 0.0, -1.0);
uniform vec3 tint : source_color = vec3(0.1, 0.15, 0.14);
uniform vec3 edge_color : source_color = vec3(0.16, 0.42, 0.34);
// World height of the pane's top edge, and the pane's thickness.
uniform float top_y = 10.0;
uniform float thickness = 0.2;
uniform vec3 meniscus_color : source_color = vec3(0.7, 0.88, 0.9);
// The mirrored light crosses the murky water once more on its way back. The
// probe's image has none of that murk, so it is added here; without it the
// side panes read as clear, dark walls with a smeared picture on them.
uniform vec3 murk : source_color = vec3(0.03, 0.08, 0.09);
uniform float mirror_strength = 0.55;

global uniform float water_surface_y;

// The meniscus climbs about 1 mm up the glass; the top edge shows as a
// line about 1 mm wide.
const float MENISCUS_HEIGHT = 0.035;
const float TOP_LINE = 0.03;

// Water to air, through parallel glass: beyond this angle nothing gets out.
const float CRITICAL_COS = 0.661;

varying float v_broad;
varying float v_inner;
varying vec3 v_world;

void vertex() {
	v_broad = step(0.5, abs(dot(NORMAL, thin_axis)));
	v_inner = step(0.5, dot(NORMAL, inward));
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	APPLY_REFRACTION;
}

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

// Fraction of a pixel, spanning heights y - pixel/2 to y + pixel/2, that lies
// in the band from lo to hi. Keeps thin lines from flickering when they get
// thinner than a pixel.
float band(float y, float pixel, float lo, float hi) {
	return clamp((min(y + 0.5 * pixel, hi) - max(y - 0.5 * pixel, lo)) / pixel, 0.0, 1.0);
}

void fragment() {
	// In the surface's mirror image the panes run on above the water line,
	// plain: a wave may bend a ray a little past the edge.
	bool mirrored = distance(CAMERA_POSITION_WORLD, refraction_mirror_eye) < 0.01;
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	if (v_broad > 0.5) {
		float grazing = 1.0 - facing;
		float grazing2 = grazing * grazing;
		float fresnel = 0.04 + 0.96 * grazing2 * grazing2 * grazing;
		float mirror = v_inner * smoothstep(CRITICAL_COS + 0.05, CRITICAL_COS - 0.05, facing);
		if (!mirrored) {
			// Above the water there is air on both sides, and one simply
			// looks through; as mirrors those corners were black.
			mirror *= clamp((water_surface_y - v_world.y) / max(fwidth(v_world.y), 1e-4) + 0.5, 0.0, 1.0);
		}
		ALPHA = mix(0.03 + 0.3 * fresnel, 1.0, mirror);
		ALBEDO = mix(tint * ALPHA, vec3(mirror_strength), mirror);
		METALLIC = mirror;
		EMISSION = murk * mirror;
		ROUGHNESS = 0.04;
		SPECULAR = 0.6;

		if (abs(thin_axis.y) < 0.5 && !mirrored) {
			// The water line is on the inner face. Seen through the outer
			// face, it shows where the view ray reaches the inner one.
			vec3 ray = normalize(v_world - CAMERA_POSITION_WORLD);
			float into = dot(ray, inward);
			float depth = (1.0 - v_inner) * thickness / max(into, 0.05);
			float inner_height = v_world.y + ray.y * depth;
			float pixel = max(fwidth(inner_height), 1e-4);
			float above = inner_height - water_surface_y;
			// Brightest at the water line, fading up the curl. From inside the
			// water, the far panes' water line is only the faint end of the
			// surface's mirror image.
			float fade = clamp(1.0 - above / MENISCUS_HEIGHT, 0.0, 1.0);
			float meniscus = band(above, pixel, -0.01, MENISCUS_HEIGHT) * fade * fade;
			meniscus *= mix(1.0, 0.2, v_inner);
			float top = band(v_world.y, max(fwidth(v_world.y), 1e-4), top_y - TOP_LINE, top_y);
			EMISSION += meniscus_color * meniscus * 0.6 + mix(edge_color, vec3(0.8, 1.0, 0.95), 0.3) * top * 0.8;
			ALPHA = max(ALPHA, 0.25 * max(meniscus, top));

			// Along the pane, and the size of a pixel there.
			float along = abs(thin_axis.x) > 0.5 ? v_world.z : v_world.x;
			// Limescale: water evaporating at the edge leaves an uneven,
			// whitish rim a few millimetres above the water line.
			float rim_top = 0.1 + 0.08 * noise2(vec2(along * 2.5, 0.0));
			float lime = band(above, pixel, MENISCUS_HEIGHT, rim_top);
			lime *= 0.4 + 0.6 * noise2(vec2(along * 9.0, above * 25.0));
			ALBEDO += vec3(0.8, 0.8, 0.75) * lime * 0.12;
			ALPHA = max(ALPHA, lime * 0.22);

			// Condensation on the inside above the water: a faint mist,
			// densest near the water, and here and there a larger drop that
			// only shows as a soft glint where it catches the light. Drawn
			// as rings they looked like bubbles.
			float dry = smoothstep(0.05, top_y - water_surface_y, above);
			float humid = step(MENISCUS_HEIGHT + 0.06, above) * (1.0 - 0.8 * dry);
			ALBEDO += vec3(0.7, 0.78, 0.8) * humid * 0.02;
			ALPHA += humid * 0.03;
			vec2 g = vec2(along, inner_height) * 12.0;
			vec2 cell = floor(g);
			vec2 jitter = vec2(hash21(cell + 3.1), hash21(cell + 7.7)) - 0.5;
			vec2 in_cell = fract(g) - 0.5 - jitter * 0.4;
			float radius = 0.08 + 0.12 * hash21(cell + 1.3);
			float present = step(hash21(cell), 0.25) * humid;
			float resolved = clamp(0.5 / max(length(fwidth(g)), 1e-4) - 0.5, 0.0, 1.0);
			float glint = 1.0 - smoothstep(0.0, radius * 0.45, length(in_cell - vec2(0.3, 0.35) * radius));
			EMISSION += vec3(0.7, 0.8, 0.85) * glint * present * resolved * 0.25;

			// Faint wiping streaks on the outside, seen where light catches
			// them at an angle.
			float streak = smoothstep(0.6, 0.85, noise2(vec2(along * 0.9 + v_world.y * 0.6, v_world.y * 0.25) * 1.6));
			float smudge = streak * (1.0 - v_inner) * (0.4 + fresnel);
			ALBEDO += vec3(0.5, 0.55, 0.55) * smudge * 0.03;
			ALPHA += smudge * 0.025;
		}
	} else {
		ALPHA = 0.85;
		ALBEDO = edge_color * ALPHA;
		ROUGHNESS = 0.2;
		EMISSION = edge_color * 0.2;
	}
}
