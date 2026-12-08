shader_type spatial;
// A neon-lit city apartment around the tank, as a camera focused on the fish
// sees it: everything soft. One wall per instance (face):
//   0 back: a panorama window onto a night city in smog, towers with lit
//     windows and billboards, far traffic, rain on the glass; a hanging plant,
//     a pendant lamp, a floor lamp, a framed picture, a pink neon tube, a
//     sideboard under the window, a cyan strip under the ceiling.
//   1 left: a bookcase to the ceiling, an upright neon sign of plain bars, a
//     coat on a hook, a faint holographic panel.
//   2 right: a kitchen counter with bottles under lit cabinets, a doorway in
//     an amber light frame, a poster in a glowing frame, a screen.
//   3 floor: dark polished concrete with the window's light in long blurred
//     streaks, a rug, a cable.
//   4 ceiling: ducts and a row of warm spots.
//   5 front, behind the viewer: dark, a few lights; it is only ever seen in
//     the panes' reflections.
// Everything moves slowly or not at all: blinking and fast motion behind the
// fish made the room restless. No text, no logos. World units on each wall.
render_mode unshaded, cull_disabled, shadows_disabled;

global uniform float water_surface_y;

uniform int face = 0;

varying vec3 v_world;

float hash11(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Rectangle with a soft edge of the given width.
float box(vec2 p, vec2 center, vec2 half_size, float blur) {
	vec2 d = abs(p - center) - half_size;
	float dist = length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0);
	return 1.0 - smoothstep(-blur, blur, dist);
}

// Light scattered around a rectangle, falling off over the given radius.
float halo(vec2 p, vec2 center, vec2 half_size, float radius) {
	vec2 d = max(abs(p - center) - half_size, vec2(0.0));
	return exp(-dot(d, d) / (radius * radius));
}

// An out-of-focus point light: a soft disc.
float bokeh(vec2 p, vec2 center, float radius) {
	return 1.0 - smoothstep(0.6, 1.1, length(p - center) / radius);
}

// A soft ellipse turned by an angle, for leaves.
float leaf(vec2 p, vec2 center, vec2 radii, float angle, float blur) {
	vec2 d = p - center;
	d = vec2(cos(angle) * d.x + sin(angle) * d.y, -sin(angle) * d.x + cos(angle) * d.y);
	return 1.0 - smoothstep(1.0 - blur, 1.0 + blur, length(d / radii));
}

vec3 neon(float k) {
	vec3 colours[4] = vec3[4](vec3(1.0, 0.12, 0.55), vec3(0.1, 0.85, 1.0), vec3(1.0, 0.75, 0.2), vec3(0.6, 0.25, 1.0));
	return colours[int(mod(k, 4.0))];
}

// Dark interior paint, a little lighter higher up where the neon reaches.
vec3 interior(float height) {
	return mix(vec3(0.012, 0.008, 0.025), vec3(0.04, 0.02, 0.07), smoothstep(-6.0, 34.0, height));
}

// One row of tower blocks: their mask, and the light of their windows, so far
// out of focus that the windows run together into patches.
vec2 skyline(vec2 p, float width, float shift, float low, float high, float seed, float density) {
	float x = (p.x + shift) / width;
	float i = floor(x);
	float f = fract(x);
	float top = low + (high - low) * hash11(i + seed);
	float mask = smoothstep(0.0, 0.12, f) * smoothstep(1.0, 0.88, f) * smoothstep(top + 0.7, top - 0.7, p.y);
	vec2 grid = vec2(p.x * 1.3, p.y * 0.9);
	vec2 cell = floor(grid);
	float on = hash21(cell + i * 3.7 + seed);
	float lit = smoothstep(density, density + 0.12, on) * (0.4 + 0.6 * hash21(cell * 1.3 + seed));
	vec2 jitter = vec2(hash21(cell + 17.0), hash21(cell + 29.0)) - 0.5;
	float spot = smoothstep(0.75, 0.0, length(fract(grid) - 0.5 - jitter * 0.3));
	return vec2(mask, mask * lit * spot);
}

const vec2 WINDOW_CENTER = vec2(-2.0, 15.0);
const vec2 WINDOW_HALF = vec2(17.0, 11.0);

vec3 city(vec2 p, float t) {
	vec3 col = mix(vec3(0.34, 0.07, 0.24), vec3(0.025, 0.03, 0.1), smoothstep(4.0, 27.0, p.y));
	vec2 far = skyline(p, 2.6, 0.0, 8.0, 17.0, 3.0, 0.72);
	col = mix(col, vec3(0.07, 0.05, 0.13), far.x * 0.85);
	col += mix(vec3(1.0, 0.6, 0.3), vec3(0.3, 0.9, 1.0), hash21(floor(p * 0.5))) * far.y * 0.25;
	vec2 near = skyline(p, 5.5, 1.7, 5.0, 16.0, 11.0, 0.8);
	col = mix(col, vec3(0.015, 0.012, 0.03), near.x);
	col += vec3(1.0, 0.75, 0.45) * near.y * 0.3;
	// Billboards on the towers. Their colours drift over half a minute; they
	// do not blink.
	for (int i = 0; i < 4; i++) {
		float k = float(i);
		vec2 c = vec2(-17.0 + k * 9.0 + hash11(k) * 2.5, 9.0 + hash11(k + 7.0) * 9.0);
		vec2 s = vec2(1.2 + hash11(k + 3.0) * 1.8, 0.8 + hash11(k + 5.0) * 2.0);
		float phase = t * 0.03 + k * 0.37;
		vec3 tint = mix(neon(k + floor(phase)), neon(k + 1.0 + floor(phase)), smoothstep(0.6, 1.0, fract(phase)));
		float breathe = 0.9 + 0.1 * sin(t * 0.4 + k * 2.0);
		col += tint * (box(p, c, s, 0.6) * 1.2 + halo(p, c, s, 3.5) * 0.4) * breathe;
	}
	// Far traffic: dim lights drifting slowly between the towers.
	for (int i = 0; i < 5; i++) {
		float k = float(i);
		float dir = hash11(k + 20.0) < 0.5 ? -1.0 : 1.0;
		float x = mod(t * (0.08 + hash11(k + 30.0) * 0.12) * dir + hash11(k + 40.0) * 40.0, 40.0) - 22.0;
		vec2 c = vec2(x, 14.0 + hash11(k + 50.0) * 9.0);
		vec3 light = mix(vec3(1.0, 0.35, 0.25), vec3(1.0, 0.8, 0.55), step(0.5, hash11(k + 60.0)));
		col += light * (bokeh(p, c, 0.6) * 0.15 + halo(p, c, vec2(0.0), 1.0) * 0.12);
	}
	// Rain on the glass: drops running down, catching the city's light. Out
	// of focus like everything else, so broad and faint, not fine lines.
	float lane = floor(p.x * 1.2);
	float run = fract(p.y * 0.06 + t * (0.12 + hash11(lane) * 0.15) + hash11(lane + 9.0));
	float across = fract(p.x * 1.2);
	float streak = smoothstep(0.1, 0.5, across) * smoothstep(0.9, 0.5, across);
	col *= 1.0 + streak * smoothstep(0.6, 1.0, run) * step(0.55, hash11(lane + 4.0)) * 0.2;
	return col;
}

vec3 back_wall(vec2 p, float t) {
	vec3 col = interior(p.y);
	float window = box(p, WINDOW_CENTER, WINDOW_HALF, 1.2);
	col = mix(col, city(p, t), window);
	float frame = max(box(p, vec2(-7.7, 15.0), vec2(0.35, 11.0), 0.5), box(p, vec2(3.7, 15.0), vec2(0.35, 11.0), 0.5));
	frame = max(frame, box(p, WINDOW_CENTER + vec2(0.0, 4.0), vec2(17.0, 0.3), 0.5));
	col = mix(col, vec3(0.01, 0.008, 0.02), frame * window);
	// Light from the window on the wall around it.
	col += vec3(0.25, 0.08, 0.2) * halo(p, WINDOW_CENTER, WINDOW_HALF, 6.0) * (1.0 - window) * 0.5;

	// A hanging plant in the window's upper corner, dark, its leaves edged
	// with the city's pink.
	float leaves = 0.0;
	float rim = 0.0;
	for (int i = 0; i < 9; i++) {
		float k = float(i);
		vec2 c = vec2(-17.5 + hash11(k + 1.0) * 6.0 - 3.0, 23.0 - k * 1.3 - hash11(k + 2.0) * 1.5);
		float a = (hash11(k + 3.0) - 0.5) * 2.0;
		float l = leaf(p, c, vec2(1.6, 0.6), a, 0.35);
		leaves = max(leaves, l);
		rim = max(rim, leaf(p, c + vec2(0.25, 0.15), vec2(1.6, 0.6), a, 0.35) - l);
	}
	col = mix(col, vec3(0.008, 0.012, 0.01), leaves);
	col += vec3(0.9, 0.2, 0.6) * max(rim, 0.0) * 0.25;
	// A pendant lamp over the sideboard: a cord, a dark shade, warm light below.
	col = mix(col, vec3(0.01), box(p, vec2(-12.0, 32.0), vec2(0.05, 2.0), 0.15));
	col = mix(col, vec3(0.015, 0.012, 0.02), leaf(p, vec2(-12.0, 29.6), vec2(1.5, 0.7), 0.0, 0.3));
	col += vec3(1.0, 0.65, 0.35) * (bokeh(p, vec2(-12.0, 29.0), 0.8) * 0.5 + halo(p, vec2(-12.0, 28.0), vec2(0.5, 0.1), 3.0) * 0.18);
	// A floor lamp to the right: a thin pole, a glowing shade, a pool of
	// light on the wall.
	col = mix(col, vec3(0.012), box(p, vec2(25.5, 3.0), vec2(0.08, 9.0), 0.2));
	col += vec3(1.0, 0.6, 0.3) * (leaf(p, vec2(25.5, 13.5), vec2(1.6, 1.3), 0.0, 0.4) * 0.6
			+ halo(p, vec2(25.5, 14.5), vec2(1.0, 1.0), 5.0) * 0.18);
	// A framed picture on the left, its frame lit faintly cyan.
	float inner = box(p, vec2(-25.0, 13.0), vec2(3.0, 4.0), 0.4);
	float outer = box(p, vec2(-25.0, 13.0), vec2(3.4, 4.4), 0.4);
	col = mix(col, mix(vec3(0.05, 0.02, 0.08), vec3(0.15, 0.05, 0.12), smoothstep(9.0, 17.0, p.y)), inner);
	col += vec3(0.1, 0.8, 1.0) * (outer - inner) * 0.25;
	// Pink neon tube right of the window.
	col += vec3(1.0, 0.15, 0.6) * (halo(p, vec2(19.5, 14.0), vec2(0.15, 8.0), 0.7) * 1.8
			+ halo(p, vec2(19.5, 14.0), vec2(0.15, 8.0), 5.0) * 0.3);
	// Cyan strip under the ceiling.
	col += vec3(0.1, 0.8, 1.0) * (halo(p, vec2(0.0, 31.0), vec2(30.0, 0.1), 0.6) * 0.9
			+ halo(p, vec2(0.0, 31.0), vec2(30.0, 0.1), 3.5) * 0.18);
	// A low sideboard under the window, its top catching the light, a few
	// things on it.
	col = mix(col, vec3(0.025, 0.018, 0.04), box(p, vec2(-2.0, -2.5), vec2(19.0, 3.5), 2.0));
	col += vec3(0.6, 0.25, 0.5) * halo(p, vec2(-2.0, 1.0), vec2(18.0, 0.05), 1.5) * 0.2;
	col += vec3(0.6, 0.25, 1.0) * bokeh(p, vec2(-10.0, 2.2), 0.7) * 0.25;
	col += vec3(1.0, 0.75, 0.3) * bokeh(p, vec2(8.0, 2.0), 0.5) * 0.3;
	return col;
}

// Left wall, in (z, height): the back corner is at z = -45.
vec3 left_wall(vec2 q, float t) {
	vec3 col = interior(q.y);
	// Window light reaching round the corner.
	col += vec3(0.2, 0.06, 0.18) * exp(-(q.x + 45.0) / 12.0) * smoothstep(-4.0, 10.0, q.y) * 0.6;
	// A bookcase up to the ceiling: dark uprights and shelves, rows of books
	// in muted colours. Out of focus, the spines run together into soft,
	// uneven bands; drawn sharp they looked like pixels.
	float case_area = box(q, vec2(-36.0, 9.0), vec2(6.0, 15.0), 0.6);
	float row = floor((q.y + 6.0) / 5.0);
	float in_row = fract((q.y + 6.0) / 5.0);
	float tops = 0.62 + 0.06 * sin(q.x * 2.1 + row * 4.0) + 0.04 * sin(q.x * 5.3 + row);
	float books = smoothstep(0.06, 0.16, in_row) * (1.0 - smoothstep(tops - 0.08, tops + 0.08, in_row));
	vec3 cover = mix(vec3(0.12, 0.05, 0.06), vec3(0.05, 0.08, 0.12), 0.5 + 0.5 * sin(q.x * 2.3 + row * 1.7));
	cover = mix(cover, vec3(0.15, 0.11, 0.08), 0.5 + 0.5 * sin(q.x * 1.1 - row * 2.9));
	cover *= 0.75 + 0.25 * sin(q.x * 9.0 + row * 5.0);
	vec3 shelf_col = mix(vec3(0.015, 0.012, 0.02), cover * (0.7 + 0.5 * smoothstep(-6.0, 24.0, q.y)), books);
	col = mix(col, shelf_col, case_area);
	// An upright neon sign: plain bars in two colours, glowing steadily.
	for (int i = 0; i < 4; i++) {
		float k = float(i);
		vec2 c = vec2(-24.0 + k * 1.6, 14.0 + hash11(k + 3.0) * 3.0);
		vec2 s = vec2(0.12, 2.0 + hash11(k) * 2.5);
		vec3 tint = i < 2 ? vec3(1.0, 0.15, 0.55) : vec3(0.15, 0.85, 1.0);
		col += tint * (halo(q, c, s, 0.5) * 1.4 + halo(q, c, s, 3.5) * 0.22);
	}
	// A coat on a hook.
	col = mix(col, vec3(0.008, 0.008, 0.014), leaf(q, vec2(-14.0, 10.0), vec2(1.6, 4.5), 0.05, 0.25));
	col += vec3(0.6, 0.15, 0.45) * max(leaf(q, vec2(-13.7, 10.2), vec2(1.6, 4.5), 0.05, 0.25)
			- leaf(q, vec2(-14.0, 10.0), vec2(1.6, 4.5), 0.05, 0.25), 0.0) * 0.2;
	// A faint holographic panel with slowly drifting lines.
	float panel = box(q, vec2(-4.0, 13.0), vec2(3.5, 2.5), 0.8);
	float scan = 0.85 + 0.15 * sin(q.y * 5.0 - t * 0.4);
	col += vec3(0.2, 0.9, 1.0) * (panel * scan * 0.16 + halo(q, vec2(-4.0, 13.0), vec2(3.5, 2.5), 3.0) * 0.05);
	return col;
}

// Right wall, in (z, height).
vec3 right_wall(vec2 q, float t) {
	vec3 col = interior(q.y);
	col += vec3(0.2, 0.06, 0.18) * exp(-(q.x + 45.0) / 12.0) * smoothstep(-4.0, 10.0, q.y) * 0.6;
	// A kitchen counter with bottles, under wall cabinets lit from below.
	col = mix(col, vec3(0.02, 0.018, 0.03), box(q, vec2(-36.0, -1.5), vec2(7.0, 4.5), 0.6));
	col = mix(col, vec3(0.02, 0.018, 0.03), box(q, vec2(-36.0, 12.0), vec2(7.0, 3.0), 0.6));
	col += vec3(1.0, 0.8, 0.55) * halo(q, vec2(-36.0, 8.8), vec2(6.5, 0.05), 1.0) * 0.45;
	for (int i = 0; i < 5; i++) {
		float k = float(i);
		vec2 c = vec2(-41.0 + k * 2.3 + hash11(k + 11.0), 4.6 + hash11(k + 12.0) * 0.8);
		float bottle = box(q, c, vec2(0.35, 1.0 + hash11(k + 13.0) * 0.5), 0.25);
		vec3 glass = mix(vec3(0.1, 0.35, 0.2), vec3(0.4, 0.2, 0.1), hash11(k + 14.0));
		col = mix(col, glass * 0.8, bottle * 0.8);
		col += vec3(1.0, 0.85, 0.6) * bokeh(q, c + vec2(0.15, 0.6), 0.25) * 0.35;
	}
	// A doorway framed by an amber light strip.
	float door = box(q, vec2(-20.0, 5.0), vec2(3.5, 11.0), 0.6);
	col = mix(col, vec3(0.005, 0.004, 0.01), door);
	float frame = halo(q, vec2(-20.0, 5.0), vec2(3.7, 11.2), 0.35) * (1.0 - door);
	col += vec3(1.0, 0.55, 0.15) * (frame * 1.0 + halo(q, vec2(-20.0, 5.0), vec2(3.7, 11.2), 3.0) * 0.1);
	// A poster in a glowing frame.
	float poster = box(q, vec2(-7.0, 13.0), vec2(2.8, 4.0), 0.4);
	col = mix(col, mix(vec3(0.15, 0.04, 0.12), vec3(0.04, 0.06, 0.15), smoothstep(9.0, 17.0, q.y)), poster);
	col += vec3(1.0, 0.15, 0.55) * (halo(q, vec2(-7.0, 13.0), vec2(3.0, 4.2), 0.3) - poster) * 0.35;
	// A screen showing something violet and slow.
	float screen = box(q, vec2(5.0, 12.0), vec2(4.0, 2.5), 0.5);
	vec3 show = mix(vec3(0.5, 0.15, 0.9), vec3(0.15, 0.5, 1.0), 0.5 + 0.5 * sin(t * 0.05 + q.x * 0.4));
	col += show * (screen * 0.4 + halo(q, vec2(5.0, 12.0), vec2(4.0, 2.5), 3.0) * 0.1);
	return col;
}

// Floor, in (x, z).
vec3 floor_plane(vec2 f, float t) {
	vec3 col = vec3(0.01, 0.008, 0.018);
	// A rug in front of the sideboard, its weave barely showing.
	float rug = box(f, vec2(-2.0, -32.0), vec2(14.0, 7.0), 0.6);
	vec3 weave = mix(vec3(0.05, 0.015, 0.03), vec3(0.03, 0.02, 0.05), 0.5 + 0.5 * sin(f.x * 1.5) * sin(f.y * 1.5));
	col = mix(col, weave, rug);
	// The window and the neon tube mirrored in the polish: long soft streaks
	// running towards the viewer, fading with distance from the wall.
	float fade = exp(-(f.y + 45.0) / 18.0) * (1.0 - rug * 0.8);
	float under_window = box(vec2(f.x, 0.0), vec2(WINDOW_CENTER.x, 0.0), vec2(WINDOW_HALF.x, 1.0), 4.0);
	vec3 glow = mix(vec3(0.5, 0.12, 0.4), vec3(0.6, 0.45, 0.3), 0.5 + 0.5 * sin(f.x * 0.35));
	col += glow * under_window * fade * 0.25;
	col += vec3(1.0, 0.15, 0.6) * halo(vec2(f.x, 0.0), vec2(19.5, 0.0), vec2(0.3, 1.0), 1.5) * fade * 0.3;
	col += vec3(1.0, 0.6, 0.3) * halo(f, vec2(25.5, -44.0), vec2(0.0), 6.0) * 0.08;
	// A cable from the floor lamp.
	float cable = 1.0 - smoothstep(0.05, 0.2, abs(f.x - 25.0 + sin(f.y * 0.3) * 1.5));
	col = mix(col, vec3(0.004), cable * step(-44.0, f.y) * step(f.y, -25.0) * 0.8);
	return col;
}

// Ceiling, in (x, z).
vec3 ceiling(vec2 c, float t) {
	vec3 col = vec3(0.012, 0.01, 0.022);
	// Two ducts along the room, their undersides catching the neon.
	for (int i = 0; i < 2; i++) {
		float x = i == 0 ? -14.0 : 13.0;
		float duct = box(c, vec2(x, 0.0), vec2(1.2, 60.0), 0.3);
		col = mix(col, vec3(0.03, 0.025, 0.05), duct);
		col += vec3(0.5, 0.2, 0.6) * halo(c, vec2(x + 0.9, 0.0), vec2(0.05, 60.0), 0.3) * 0.12;
	}
	for (int i = 0; i < 4; i++) {
		vec2 spot = vec2(-18.0 + float(i) * 12.0, -14.0);
		col += vec3(1.0, 0.7, 0.45) * (bokeh(c, spot, 0.8) * 0.5 + halo(c, spot, vec2(0.0), 3.0) * 0.07);
	}
	col += vec3(0.1, 0.8, 1.0) * halo(c, vec2(0.0, -44.0), vec2(30.0, 0.2), 1.5) * 0.3;
	return col;
}

// Front wall, behind the viewer.
vec3 front_wall(vec2 p, float t) {
	vec3 col = interior(p.y) * 0.8;
	col += vec3(1.0, 0.6, 0.3) * bokeh(p, vec2(-14.0, 8.0), 1.5) * 0.25;
	col += vec3(0.1, 0.8, 1.0) * halo(p, vec2(10.0, 20.0), vec2(6.0, 0.1), 1.0) * 0.35;
	return col;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// The mirror camera behind the water surface must not see the room above
	// the water line; the main camera is always below it.
	if (CAMERA_POSITION_WORLD.y > water_surface_y && v_world.y > water_surface_y) {
		discard;
	}
	float t = TIME;
	vec3 col;
	if (face == 0) {
		col = back_wall(v_world.xy, t);
	} else if (face == 1) {
		col = left_wall(v_world.zy, t);
	} else if (face == 2) {
		col = right_wall(v_world.zy, t);
	} else if (face == 3) {
		col = floor_plane(v_world.xz, t);
	} else if (face == 4) {
		col = ceiling(v_world.xz, t);
	} else {
		col = front_wall(v_world.xy, t);
	}
	ALBEDO = col;
}
