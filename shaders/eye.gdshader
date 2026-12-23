shader_type spatial;

#include "res://shaders/refraction.gdshaderinc"

// Fish eye on a sphere looking out along its local (side, 0, 0) axis; rotating
// the node turns the eye. Pupil and iris sit behind a bulging cornea, so they
// shift against the surface with the view angle like behind a real lens.

uniform float side = 1.0;
uniform vec3 iris_light : source_color = vec3(0.5, 0.38, 0.18);
uniform vec3 iris_dark : source_color = vec3(0.05, 0.035, 0.02);
// The iridescent sheen of the body, which the outer iris picks up.
uniform vec3 iris_sheen : source_color = vec3(0.2, 0.5, 0.6);
uniform vec3 rim_color : source_color = vec3(0.015, 0.02, 0.04);
uniform float pupil_size = 0.56;  // radius as a fraction of the iris
uniform float iris_angle = 1.0;  // angular radius of the iris, radians
uniform float lens_depth = 0.35;
// Direction the lamp's light travels in the water, in world space.
uniform vec3 light_dir = vec3(-0.276, -0.961, 0.0);

varying vec3 v_local;

float hash(float n) {
	return fract(sin(n * 91.345) * 47453.1);
}

void vertex() {
	v_local = VERTEX;
	APPLY_REFRACTION;
}

void fragment() {
	vec3 d = normalize(v_local);
	vec3 axis = vec3(side, 0.0, 0.0);

	// Refraction through the cornea: look at the iris from slightly inside.
	vec3 view_obj = normalize((inverse(MODEL_MATRIX) * (INV_VIEW_MATRIX * vec4(VIEW, 0.0))).xyz);
	vec3 di = normalize(d - view_obj * lens_depth * (1.0 - dot(d, axis) * 0.5));

	float ang = acos(clamp(dot(di, axis), -1.0, 1.0));
	float rr = ang / iris_angle;  // 0 at the centre of the pupil, 1 at the edge of the iris
	// The offset keeps atan(0, 0) defined at the centre of the pupil.
	float around = atan(di.z, di.y + 1e-6);
	float px = max(fwidth(rr), 1e-4);

	// Iris: fine radial fibres. At life size the eye is only ~15 px wide, so
	// the fibres fade out before they turn into sparkle; that also hides the
	// seam where the angle wraps.
	float fibre_detail = clamp(0.5 / max(fwidth(around) * 46.0, 1e-4), 0.0, 1.0);
	float fibres = 1.0 + (0.25 * sin(around * 46.0 + sin(around * 7.0) * 2.0)
			+ 0.25 * (hash(floor(around * 30.0)) - 0.5)) * fibre_detail;
	// From the pupil out: a bright golden ring at the pupil's margin, the iris
	// proper with a sheen of the body's colour, darkening to the limbus.
	float out_iris = smoothstep(pupil_size, 1.0, rr);
	vec3 iris = mix(iris_light, mix(iris_light, iris_sheen, 0.55) * 0.6, smoothstep(0.1, 0.6, out_iris)) * 0.8;
	iris *= fibres;
	float ring = 1.0 - smoothstep(0.0, max(0.16, px * 1.5), rr - pupil_size);
	iris = mix(iris, vec3(0.62, 0.4, 0.18), ring * 0.45);
	iris = mix(iris, iris_dark, smoothstep(0.7, 1.0, rr));
	// The upper iris lies in the shadow of the brow.
	iris *= 1.0 - 0.3 * smoothstep(-0.2, 0.9, di.y);

	float pupil = 1.0 - smoothstep(pupil_size - max(0.03, px), pupil_size + max(0.01, px * 0.5), rr);
	vec3 col = mix(iris, vec3(0.002), pupil);
	// Beyond the iris the eyeball disappears into the dark socket.
	float socket = smoothstep(1.0, 1.1, rr);
	col = mix(col, rim_color, socket);

	// Edge-on normals at the rim make single pixels blow up to white. Tilt them
	// towards the viewer.
	vec3 n = NORMAL;
	float ndv = dot(n, VIEW);
	if (ndv < 0.1) {
		n = normalize(n + VIEW * (0.1 - ndv));
	}
	NORMAL = n;

	ALBEDO = col;
	ROUGHNESS = 0.3;
	SPECULAR = 0.6;
	// The wet cornea mirrors two things: the bright water surface above, as a
	// broad faint sheen, and the lamp, as a small sharp catch-light. It never
	// gets smaller than about a pixel, only fainter, so it cannot flash.
	vec3 r_view = reflect(-VIEW, NORMAL);
	vec3 sky = normalize((VIEW_MATRIX * vec4(0.2, 1.0, 0.4, 0.0)).xyz);
	// facing^12 by multiplication: pow() returns garbage on rim pixels on Metal.
	float facing = clamp(dot(r_view, sky), 0.0, 1.0);
	float f2 = facing * facing;
	float f4 = f2 * f2;
	float glint = f4 * f4 * f4;
	vec3 to_lamp = normalize((VIEW_MATRIX * vec4(-light_dir, 0.0)).xyz);
	float c = dot(r_view, to_lamp);
	float pixel_angle = max(length(fwidth(NORMAL)), 1e-4);
	float radius = max(0.12, pixel_angle * 1.2);
	float edge = max(fwidth(c), 1e-4);
	float catch_light = smoothstep(cos(radius) - edge, cos(radius) + edge, c);
	// The cornea covers the dark rim too; only the hidden back of the ball has none.
	catch_light *= (0.12 * 0.12) / (radius * radius) * (1.0 - smoothstep(1.4, 1.6, rr));
	EMISSION = vec3(0.6, 0.7, 0.75) * glint * 0.3 + vec3(1.0, 0.97, 0.9) * catch_light * 2.2;
}

// Plain diffuse plus a broad, faint highlight, both capped: on a sphere this
// small, the patch facing the lamp above is a single pixel that would flash.
void light() {
	DIFFUSE_LIGHT += min(clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI, vec3(1.0));
	vec3 half_sum = VIEW + LIGHT;
	if (dot(half_sum, half_sum) > 1e-6) {
		float spec = pow(max(dot(NORMAL, normalize(half_sum)), 0.0), 30.0);
		SPECULAR_LIGHT += min(ATTENUATION * LIGHT_COLOR * spec * 0.02, vec3(0.08));
	}
}
