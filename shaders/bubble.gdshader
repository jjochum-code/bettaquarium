shader_type spatial;
// An air bubble seen from under water. Light from above cannot get through its
// lower wall (total internal reflection, as at the surface), so the wall
// shines like quicksilver towards the rim, while the middle lets some of the
// darker water behind show through. A sharp glint of the lamp sits on top.
// Opaque and unlit: a see-through ball with a bright rim reads as a glass
// marble, not as air.
render_mode unshaded, cull_back, shadows_disabled;

#include "res://shaders/refraction.gdshaderinc"

uniform vec3 silver : source_color = vec3(0.78, 0.9, 0.95);
uniform vec3 core : source_color = vec3(0.08, 0.2, 0.25);
// Direction the lamp's light travels, in world space.
uniform vec3 light_direction = vec3(-0.37, -0.93, 0.0);

void vertex() {
	APPLY_REFRACTION;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = 1.0 - facing;
	vec3 col = mix(core, silver, smoothstep(0.1, 0.85, rim));
	// The upper half catches the light falling through the surface.
	vec3 n_world = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	col *= 0.75 + 0.35 * clamp(n_world.y, 0.0, 1.0);
	vec3 to_light = normalize((VIEW_MATRIX * vec4(-light_direction, 0.0)).xyz);
	float glint = max(dot(reflect(-VIEW, NORMAL), to_light), 0.0);
	glint *= glint;
	glint *= glint;
	glint *= glint;
	glint *= glint;
	ALBEDO = col + vec3(glint * 1.5);
}
