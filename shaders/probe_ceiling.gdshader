shader_type spatial;
// The water surface as the reflection probe sees it from below: a mirror of
// the back pane's lit film. Without it the side panes mirror the dark room
// above the tank as a black wedge under the water line.
render_mode unshaded, cull_disabled, shadows_disabled;

// Same light as shaders/backdrop.gdshader.
uniform vec3 deep : source_color = vec3(0.01, 0.025, 0.04);
uniform vec3 glow : source_color = vec3(0.18, 0.5, 0.6);
uniform float glow_strength = 0.35;
uniform vec2 glow_center = vec2(3.0, 8.0);
uniform vec2 glow_radius = vec2(9.0, 6.0);
uniform float back_z = -5.0;
uniform float top_y = 10.0;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// The panes are seen at a flat angle, so what they show of the surface
	// mirrors the back pane not far below the water line.
	vec2 hit = vec2(v_world.x, v_world.y - (v_world.z - back_z) * 0.25);
	vec2 off = (hit - glow_center) / glow_radius;
	float height = clamp(hit.y / top_y, 0.0, 1.0);
	float light = 0.25 * height * height + exp(-dot(off, off) * 1.5);
	ALBEDO = deep + glow * glow_strength * light;
}
