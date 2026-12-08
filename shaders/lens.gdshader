shader_type canvas_item;
// What a camera adds to the picture: corners a little darker (vignette),
// colour fringes growing towards the edges (lateral chromatic aberration),
// and fine grain, stronger in the shadows. All kept faint.

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float vignette = 0.3;
uniform float fringe = 0.0012;
uniform float grain = 0.02;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 from_centre = uv - 0.5;
	float r2 = dot(from_centre, from_centre);
	vec2 shift = from_centre * fringe * r2 * 4.0;
	vec3 col = vec3(texture(screen, uv + shift).r, texture(screen, uv).g, texture(screen, uv - shift).b);
	col *= 1.0 - vignette * smoothstep(0.05, 0.5, r2);
	// A new pattern every frame, like film or a sensor.
	vec2 seed = FRAGCOORD.xy + fract(TIME * 7.13) * 431.0;
	float noise = fract(sin(dot(seed, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	float luma = dot(col, vec3(0.3, 0.59, 0.11));
	col += noise * grain * (1.2 - luma);
	COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
