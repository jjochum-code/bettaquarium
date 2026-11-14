shader_type spatial;
// One glass pane. Seen from the room, its broad faces are nearly invisible.
// Seen from inside the water at a shallow angle, light cannot leave through
// the glass (total internal reflection, as at the water surface): the pane is
// a mirror of the tank's inside, which comes from the tank's reflection probe.
// The cut edges are seen through the whole width of the pane and show the
// green of float glass, and so does a thin line along the top, where the top
// edge shows through the face. Where the water meets the glass, the meniscus
// curls up the pane and catches the light as a bright line.
// Premultiplied alpha: reflections are not dimmed by the pane's low opacity.
render_mode blend_premul_alpha, depth_draw_never, cull_back, shadows_disabled;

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
}

// Fraction of a pixel, spanning heights y - pixel/2 to y + pixel/2, that lies
// in the band from lo to hi. Keeps thin lines from flickering when they get
// thinner than a pixel.
float band(float y, float pixel, float lo, float hi) {
	return clamp((min(y + 0.5 * pixel, hi) - max(y - 0.5 * pixel, lo)) / pixel, 0.0, 1.0);
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	if (v_broad > 0.5) {
		float grazing = 1.0 - facing;
		float grazing2 = grazing * grazing;
		float fresnel = 0.04 + 0.96 * grazing2 * grazing2 * grazing;
		float mirror = v_inner * smoothstep(CRITICAL_COS + 0.05, CRITICAL_COS - 0.05, facing);
		ALPHA = mix(0.03 + 0.3 * fresnel, 1.0, mirror);
		ALBEDO = mix(tint * ALPHA, vec3(0.92), mirror);
		METALLIC = mirror;
		ROUGHNESS = 0.04;
		SPECULAR = 0.6;

		if (abs(thin_axis.y) < 0.5) {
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
			EMISSION = meniscus_color * meniscus * 0.6 + mix(edge_color, vec3(0.8, 1.0, 0.95), 0.3) * top * 0.8;
			ALPHA = max(ALPHA, 0.25 * max(meniscus, top));
		}
	} else {
		ALPHA = 0.85;
		ALBEDO = edge_color * ALPHA;
		ROUGHNESS = 0.2;
		EMISSION = edge_color * 0.2;
	}
}
