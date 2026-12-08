// Shared by everything that grows in the tank: it sways in the slow current
// from the filter, gives way to the fish swimming through, and lies along the
// water surface instead of passing through it. Plant meshes are built in
// world space, so VERTEX is a world position.
// weight: 0 where the plant is anchored, 1 at its free end.

global uniform float water_surface_y;
global uniform vec3 fish_position;

uniform float sway = 0.15;
uniform float sway_speed = 0.6;
// Steady lean along +x, where the filter pushes the water.
uniform float current = 0.1;
uniform float fish_reach = 0.7;

vec3 plant_motion(vec3 w, float weight, float seed, float t) {
	float k = weight * weight;
	float phase = dot(w.xz, vec2(0.7, 0.4)) + w.y * 0.5 + seed * 6.283;
	vec3 offset = vec3(sin(t * sway_speed + phase), 0.0, cos(t * sway_speed * 0.8 + phase * 1.3) * 0.6) * sway * k;
	offset.x += current * k;
	// Pushed aside by the fish, more the further from the anchor.
	vec3 from_fish = w - fish_position;
	float d = length(from_fish);
	if (d > 1e-3) {
		offset += from_fish / d * smoothstep(fish_reach, 0.0, d) * weight * 0.35;
	}
	// Whatever would rise above the water lies along it.
	float over = w.y + offset.y - (water_surface_y - 0.03);
	if (over > 0.0) {
		offset.y -= over;
		offset.x += over * 0.8;
	}
	return offset;
}
