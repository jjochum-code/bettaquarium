shader_type spatial;
// One glass pane. Its broad faces are nearly invisible apart from a faint
// reflection at shallow angles; its cut edges are seen through the whole width
// of the pane and show the green of float glass.
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;

// Axis of the pane's thickness, in object space.
uniform vec3 thin_axis = vec3(0.0, 0.0, 1.0);
uniform vec3 tint : source_color = vec3(0.75, 0.88, 0.85);
uniform vec3 edge_color : source_color = vec3(0.16, 0.42, 0.34);

varying float v_broad;

void vertex() {
	v_broad = step(0.5, abs(dot(NORMAL, thin_axis)));
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float grazing = 1.0 - facing;
	float grazing2 = grazing * grazing;
	float fresnel = 0.04 + 0.96 * grazing2 * grazing2 * grazing;
	if (v_broad > 0.5) {
		ALBEDO = tint;
		ALPHA = 0.03 + 0.5 * fresnel;
		ROUGHNESS = 0.04;
		SPECULAR = 0.6;
	} else {
		ALBEDO = edge_color;
		ALPHA = 0.85;
		ROUGHNESS = 0.2;
		EMISSION = edge_color * 0.08;
	}
}
