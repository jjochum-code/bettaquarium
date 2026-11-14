shader_type spatial;
// The wall behind the tank. Its only light is what spills from the lamp and
// what the water throws back up, worked out here for the flat wall instead of
// as real lights: those would be checked for every pixel of the tank as well.
render_mode unshaded, shadows_disabled;

uniform vec3 albedo : source_color = vec3(0.26, 0.25, 0.24);
uniform vec3 ambient = vec3(0.015, 0.05, 0.06);
// Point sources: position, and colour times intensity.
uniform vec3 lamp_position;
uniform vec3 lamp_light = vec3(115.0, 128.0, 125.0);
uniform vec3 glow_position;
uniform vec3 glow_light = vec3(8.4, 19.2, 20.4);

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Light from a point source on a wall facing +z, falling off with the square
// of the distance.
vec3 irradiance(vec3 source, vec3 light) {
	vec3 to_source = source - v_world;
	float d2 = max(dot(to_source, to_source), 1.0);
	float facing = max(to_source.z, 0.0) * inversesqrt(d2);
	return light * facing / d2;
}

void fragment() {
	vec3 light = ambient + irradiance(lamp_position, lamp_light) + irradiance(glow_position, glow_light);
	ALBEDO = albedo * light;
}
