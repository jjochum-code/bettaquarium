// Refraction at the front pane. Seen from the room, everything in the water
// shows up where the bent ray through the glass points: the tank looks
// shallower than it is, and the fish larger and closer. The glass itself is
// thin and parallel, so only water and air count.
//
// Use at the end of vertex(): apply_refraction(VERTEX, ...) moves only the
// point on screen (POSITION). Lighting, shadows and textures keep the real
// position. Only the main camera and its mirror image in the surface see the
// tank through the front pane; the shadow map and the reflection probe must
// stay true.

global uniform vec3 water_box_min;
global uniform vec3 water_box_max;
global uniform vec3 refraction_eye;
global uniform vec3 refraction_mirror_eye;
global uniform float refraction;

const float WATER_IOR = 1.333;
// Edges lying exactly at the water line count as under water. Without the
// margin, rounding decided, differently from frame to frame as the camera
// sways, and the top of the tank and its mirror image flickered.
const float LINE_MARGIN = 0.005;

// Where p shows up for an eye in front of the tank: on the ray from the eye
// through the point where the bent path crosses the front pane, at the
// optical distance, so things further back still draw behind.
vec3 apparent_position(vec3 p, vec3 eye) {
	float front = water_box_max.z;
	float h = eye.z - front;
	float depth = front - p.z;
	if (h <= 0.01 || depth <= 0.0 || p.y > water_box_max.y + LINE_MARGIN) {
		return p;
	}
	float water = min(depth, water_box_max.z - water_box_min.z);
	float air = depth - water;
	vec2 lateral = p.xy - eye.xy;
	float l = length(lateral);
	// Lateral distance as a function of the slope in air t:
	// l = (h + air) t + water tw, with sin(water angle) = sin(air angle) / n.
	float t = l / (h + air + water / WATER_IOR);
	float tw = t / WATER_IOR;
	for (int i = 0; i < 4; i++) {
		float c = inversesqrt(1.0 + t * t);
		float sw = t * c / WATER_IOR;
		float cw2 = max(1.0 - sw * sw, 1e-4);
		tw = sw * inversesqrt(cw2);
		float dtw = c * c * c / WATER_IOR * inversesqrt(cw2 * cw2 * cw2);
		float f = (h + air) * t + water * tw - l;
		t = max(t - f / (h + air + water * dtw), 0.0);
	}
	vec2 dir = l > 1e-5 ? lateral / l : vec2(0.0);
	vec3 cross_at = vec3(eye.xy + dir * (h * t), front);
	// Rays through the side panes or the surface bend differently: leave
	// those alone. The mirror eye sees the pane mirrored in the surface.
	float top = 2.0 * water_box_max.y - water_box_min.y;
	if (cross_at.x < water_box_min.x || cross_at.x > water_box_max.x
			|| cross_at.y < water_box_min.y || cross_at.y > top) {
		return p;
	}
	float path = sqrt(h * h * (1.0 + t * t)) + water * sqrt(1.0 + tw * tw) / WATER_IOR
			+ air * sqrt(1.0 + t * t);
	return eye + normalize(cross_at - eye) * path;
}

bool sees_through_front(vec3 camera) {
	return refraction > 0.5 && (distance(camera, refraction_eye) < 0.01
			|| distance(camera, refraction_mirror_eye) < 0.01);
}

// vertex: VERTEX after all deformation, in model space.
vec4 refracted_position(vec3 vertex, mat4 modelview, mat4 inv_view, mat4 view, mat4 projection, vec3 camera) {
	vec4 view_pos = modelview * vec4(vertex, 1.0);
	if (!sees_through_front(camera)) {
		return projection * view_pos;
	}
	vec3 world = (inv_view * view_pos).xyz;
	return projection * (view * vec4(apparent_position(world, camera), 1.0));
}

#define APPLY_REFRACTION POSITION = refracted_position(VERTEX, MODELVIEW_MATRIX, INV_VIEW_MATRIX, VIEW_MATRIX, PROJECTION_MATRIX, CAMERA_POSITION_WORLD)
