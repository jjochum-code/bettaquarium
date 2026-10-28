shader_type spatial;
// One glass pane. Seen from the room, its broad faces are nearly invisible.
// Seen from inside the water at a shallow angle, light cannot leave through
// the glass (total internal reflection, as at the water surface): the pane is
// a mirror of the tank's inside, which comes from the tank's reflection probe.
// The cut edges are seen through the whole width of the pane and show the
// green of float glass.
// Premultiplied alpha: reflections are not dimmed by the pane's low opacity.
render_mode blend_premul_alpha, depth_draw_never, cull_back, shadows_disabled;

// Axis of the pane's thickness, and the direction from the pane into the
// tank, in object space (the panes are not rotated).
uniform vec3 thin_axis = vec3(0.0, 0.0, 1.0);
uniform vec3 inward = vec3(0.0, 0.0, -1.0);
uniform vec3 tint : source_color = vec3(0.1, 0.15, 0.14);
uniform vec3 edge_color : source_color = vec3(0.16, 0.42, 0.34);

// Water to air, through parallel glass: beyond this angle nothing gets out.
const float CRITICAL_COS = 0.661;

varying float v_broad;
varying float v_inner;

void vertex() {
	v_broad = step(0.5, abs(dot(NORMAL, thin_axis)));
	v_inner = step(0.5, dot(NORMAL, inward));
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
	} else {
		ALPHA = 0.85;
		ALBEDO = edge_color * ALPHA;
		ROUGHNESS = 0.2;
		EMISSION = edge_color * 0.08;
	}
}
