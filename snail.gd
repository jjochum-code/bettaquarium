extends Node3D
## One zebra nerite: shell, foot, head and tentacles, crawling over the
## inside of the tank. See snails.gd.

const Tank := preload("res://tank.gd")
const Rock := preload("res://rock.gd")
const SHELL_SHADER := preload("res://shaders/snail_shell.gdshader")
const BODY_SHADER := preload("res://shaders/snail_body.gdshader")

enum Mode { CRAWL, GRAZE, REST, SHUT }

## Radius of the fillets where sand and panes meet.
const CORNER := 0.45
## Stay this far below the water surface.
const TOP_MARGIN := 1.0
## About 4 cm a minute.
const CRAWL_SPEED := 0.027
## A fish body this close makes a snail pull in: a nip, or a brush past.
const STARTLE_DISTANCE := 0.34

## Shell, in shell lengths: half width and half length of its outline, dome
## height, and the apex at the rear margin, a little to the right.
const SHELL_HALF_WIDTH := 0.41
const SHELL_HALF_LENGTH := 0.5
const SHELL_HEIGHT := 0.5
const SHELL_APEX := Vector3(0.07, 0.0, 0.43)
## Height of the shell's rim above the ground, in shell lengths.
const SHELL_LIFT := 0.02

static var _body_mesh: ArrayMesh

var group: Node
var length := 0.32
var look: Array = []
var rng := RandomNumberGenerator.new()

var _forward := Vector3.FORWARD
var _normal := Vector3.UP
var _mode := Mode.CRAWL
var _mode_time := 0.0
var _mode_length := 30.0
## 0: pulled into the shell, 1: fully out.
var _extension := 1.0
## 0: tentacles drawn in, 1: out. Resting, a snail stays on its foot and
## only pulls these in.
var _feelers := 1.0
var _speed := 0.0
var _time := 0.0
var _crawl_phase := 0.0
var _turn := 0.0
var _head_turn := 0.0
var _body: MeshInstance3D
var _shell: MeshInstance3D
var _lid: MeshInstance3D
var _shell_rest := Transform3D()
var _lid_rest := Transform3D()

func _ready() -> void:
	_body = MeshInstance3D.new()
	if _body_mesh == null:
		_body_mesh = body_mesh()
	_body.mesh = _body_mesh
	var body_mat := ShaderMaterial.new()
	body_mat.shader = BODY_SHADER
	_body.material_override = body_mat
	_body.scale = Vector3.ONE * length
	_body.layers = Tank.LAYER_DYNAMIC
	add_child(_body)

	_shell = MeshInstance3D.new()
	_shell.mesh = shell_mesh(rng)
	var shell_mat := ShaderMaterial.new()
	shell_mat.shader = SHELL_SHADER
	_shell.material_override = shell_mat
	_shell.layers = Tank.LAYER_DYNAMIC
	_shell.set_instance_shader_parameter("base_colour", look[0])
	_shell.set_instance_shader_parameter("stripe_colour", look[1])
	_shell.set_instance_shader_parameter("pattern", look[2])
	_shell.set_instance_shader_parameter("seed", rng.randf() * 100.0)
	add_child(_shell)
	_shell_rest = _fit_shell(_shell.mesh)
	_shell.transform = _shell_rest

	_lid = MeshInstance3D.new()
	_lid.mesh = operculum_mesh()
	_lid.material_override = shell_mat
	_lid.layers = Tank.LAYER_DYNAMIC
	_lid.set_instance_shader_parameter("pattern", 3.0)
	_lid_rest = _shell_rest
	add_child(_lid)
	_lid.transform = _lid_rest

## The shell mesh is built in the snail's frame; only scale and the rim's
## height above the sole remain.
func _fit_shell(_mesh: ArrayMesh) -> Transform3D:
	return Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * length), Vector3(0.0, length * SHELL_LIFT, 0.0))

func place(at: Vector3, heading: Vector3) -> void:
	var p := project(at)
	_normal = surface_normal(p)
	_forward = (heading - _normal * heading.dot(_normal)).normalized()
	position = p
	_mode_length = rng.randf_range(20.0, 60.0)
	_time = rng.randf() * 100.0
	_orient()

func shell_center() -> Vector3:
	return global_transform * Vector3(0.0, length * 0.3, 0.0)

func withdraw() -> void:
	_mode = Mode.SHUT
	_mode_time = 0.0
	_mode_length = rng.randf_range(10.0, 25.0)

func update(delta: float, all: Array) -> void:
	_time += delta
	_mode_time += delta
	_think(delta)
	# Grazing, it still creeps on, a little at a time.
	var pace := 1.0 if _mode == Mode.CRAWL else (0.2 if _mode == Mode.GRAZE else 0.0)
	var want_speed := CRAWL_SPEED * pace if _extension > 0.9 else 0.0
	_speed = lerpf(_speed, want_speed, 1.0 - exp(-1.5 * delta))
	if _speed > 0.001:
		_steer(delta, all)
		var p := project(position + _forward * _speed * delta)
		var n := surface_normal(p)
		# Ease the body round corners instead of snapping it.
		_normal = _normal.lerp(n, 1.0 - exp(-4.0 * delta)).normalized()
		_forward = (_forward - _normal * _forward.dot(_normal)).normalized()
		position = p
	_crawl_phase += _speed * delta * 170.0 / length
	_orient()
	_animate(delta)

func _think(delta: float) -> void:
	var target := 0.0 if _mode == Mode.SHUT else 1.0
	var feelers := 0.0 if _mode == Mode.SHUT else (0.3 if _mode == Mode.REST else 1.0)
	_feelers = move_toward(_feelers, feelers, delta * (3.0 if feelers < _feelers else 0.3))
	if group.get("fish") != null and _fish_close():
		if _mode != Mode.SHUT:
			withdraw()
		else:
			_mode_time = minf(_mode_time, 2.0)
	# Pulling in is a quick jerk; coming out is slow and wary.
	if target < _extension:
		_extension = maxf(target, _extension - delta * 3.0)
	else:
		_extension = minf(target, _extension + delta * 0.25)
	if _mode_time < _mode_length:
		return
	_mode_time = 0.0
	var roll := rng.randf()
	if _mode == Mode.CRAWL:
		_mode = Mode.GRAZE if roll < 0.75 else Mode.REST
	else:
		_mode = Mode.CRAWL
	match _mode:
		Mode.CRAWL:
			_mode_length = rng.randf_range(15.0, 60.0)
		Mode.GRAZE:
			_mode_length = rng.randf_range(10.0, 40.0)
		Mode.REST:
			_mode_length = rng.randf_range(40.0, 120.0)

func _fish_close() -> bool:
	var f: Node3D = group.get("fish")
	var nose := f.to_global(Vector3(0.0, 0.0, -0.5))
	var tail := f.to_global(Vector3(0.0, 0.0, 0.5))
	var c := shell_center()
	var along := clampf((c - nose).dot(tail - nose) / maxf((tail - nose).length_squared(), 1e-6), 0.0, 1.0)
	return c.distance_to(nose.lerp(tail, along)) < STARTLE_DISTANCE

func _steer(delta: float, all: Array) -> void:
	var left := _normal.cross(_forward)
	var ahead := position + _forward * length * 1.2
	var push := Vector3.ZERO
	var top := Tank.SURFACE_Y - TOP_MARGIN
	if ahead.y > top - 0.6:
		push += Vector3.DOWN * (ahead.y - top + 0.6) * 3.0
	if Rock.contains(ahead, 0.5):
		push += (ahead - Rock.center()).normalized() * 2.0
	var centers: PackedVector3Array = group.get("obstacle_centers")
	var radii: PackedVector3Array = group.get("obstacle_radii")
	for i in centers.size():
		var local := (ahead - centers[i]) / (radii[i] + Vector3.ONE * 0.3)
		if local.length() < 1.0:
			push += (ahead - centers[i]).normalized() * 1.5
	for other in all:
		if other != self and other.position.distance_to(ahead) < length * 1.6:
			push += (ahead - other.position).normalized()
	# Wander slowly, as if following a trail of algae.
	var wander := sin(_time * 0.11 + rng.seed % 7) * 0.5 + sin(_time * 0.037) * 0.5
	var want := wander * 0.05 + clampf(push.dot(left), -1.0, 1.0) * 0.2
	_turn = lerpf(_turn, want, 1.0 - exp(-0.5 * delta))
	# A snail turns as it crawls, in wide arcs; it does not spin on the spot.
	var moving := clampf(_speed / CRAWL_SPEED, 0.0, 1.0)
	_forward = _forward.rotated(_normal, _turn * delta * (0.2 + 0.8 * moving)).normalized()
	if position.y > top:
		position = project(position + Vector3.DOWN * delta * 0.1)

func _orient() -> void:
	var z := -_forward
	var x := _normal.cross(z).normalized()
	basis = Basis(x, _normal, x.cross(_normal))

func _animate(delta: float) -> void:
	var e := _extension
	var grazing := _mode == Mode.GRAZE and e > 0.9
	# The head sweeps from side to side while grazing, the radula
	# rasping a strip of film off with each pass.
	var want_head := sin(_time * 0.7) * 0.2 if grazing else sin(_time * 0.3) * 0.06
	_head_turn = lerpf(_head_turn, want_head, 1.0 - exp(-2.0 * delta))
	var rasp := (0.5 + 0.5 * sin(_time * 9.0)) if grazing else 0.0
	var sway_l := Vector2(sin(_time * 0.9) * 0.12 + sin(_time * 2.3) * 0.04, sin(_time * 0.7 + 1.0) * 0.1)
	var sway_r := Vector2(sin(_time * 0.8 + 2.0) * 0.12 + sin(_time * 2.1) * 0.04, sin(_time * 0.6) * 0.1)
	_body.set_instance_shader_parameter("extension", e)
	_body.set_instance_shader_parameter("feelers", minf(_feelers, e))
	_body.set_instance_shader_parameter("head_turn", _head_turn)
	_body.set_instance_shader_parameter("head_dip", 0.12 if grazing else 0.0)
	_body.set_instance_shader_parameter("crawl", _crawl_phase)
	_body.set_instance_shader_parameter("moving", clampf(_speed / CRAWL_SPEED, 0.0, 1.0))
	_body.set_instance_shader_parameter("rasp", rasp)
	_body.set_instance_shader_parameter("sway", Vector4(sway_l.x, sway_l.y, sway_r.x, sway_r.y))
	_body.visible = e > 0.04
	# The shell rocks a little as the foot pulls it along, and clamps
	# down onto the surface when the snail pulls in.
	var moving := clampf(_speed / CRAWL_SPEED, 0.0, 1.0)
	var rock := sin(_crawl_phase * 0.02) * 0.03 * moving
	var lower := (1.0 - e) * length * SHELL_LIFT
	var t := Transform3D(Basis(Vector3.FORWARD, rock), Vector3(0.0, -lower, 0.0))
	# Out and about, the front of the shell is lifted off the head, pivoting
	# on the rear rim; pulled in, it settles flat.
	var carry := SHELL_CARRY * smoothstep(0.3, 1.0, e) * lerpf(0.85, 1.0, _feelers)
	var rear := Vector3(0.0, 0.0, length * SHELL_HALF_LENGTH)
	t = Transform3D(Basis.IDENTITY, rear) * Transform3D(Basis(Vector3.RIGHT, carry), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -rear) * t
	# On a pane the shell hangs a little towards the ground.
	var down := basis.inverse() * Vector3.DOWN
	var slope := Vector3(down.x, 0.0, down.z)
	if slope.length() > 0.05:
		var pivot := Vector3(0.0, length * 0.08, 0.0)
		var sag := Basis(Vector3.UP.cross(slope).normalized(), slope.length() * 0.18)
		t = Transform3D(Basis.IDENTITY, pivot) * Transform3D(sag, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -pivot) * t
	_shell.transform = t * _shell_rest
	_lid.transform = t * _lid_rest
	_lid.visible = e < 0.35


# --- The surface they crawl on ---------------------------------------------

static func _smin(a: float, b: float, k: float) -> float:
	var h := maxf(k - absf(a - b), 0.0) / k
	return minf(a, b) - h * h * k * 0.25


## Signed distance into the water from sand and panes, with rounded corners.
static func surface_distance(p: Vector3) -> float:
	var w := Tank.interior()
	var d := p.y - Tank.sand_height(p.x, p.z)
	d = _smin(d, p.x - w.position.x, CORNER)
	d = _smin(d, w.end.x - p.x, CORNER)
	d = _smin(d, p.z - w.position.z, CORNER)
	d = _smin(d, w.end.z - p.z, CORNER)
	return d


static func surface_normal(p: Vector3) -> Vector3:
	var e := 0.01
	var n := Vector3(
		surface_distance(p + Vector3(e, 0, 0)) - surface_distance(p - Vector3(e, 0, 0)),
		surface_distance(p + Vector3(0, e, 0)) - surface_distance(p - Vector3(0, e, 0)),
		surface_distance(p + Vector3(0, 0, e)) - surface_distance(p - Vector3(0, 0, e)))
	return n.normalized() if n.length_squared() > 1e-12 else Vector3.UP


static func project(p: Vector3) -> Vector3:
	for i in 4:
		p -= surface_normal(p) * surface_distance(p)
	return p


# --- Meshes ------------------------------------------------------------------

## A nerite shell, length 1, in the snail's frame (head towards -z): a low,
## broad dome over an oval rim, the apex at the rear margin, where the tiny
## early whorls sit. Nerites grow so fast (each whorl 20 to 40 times the one
## before) that from above the shell is nearly all last whorl, and its growth
## lines, and with them the zebra stripes, fan out from the apex; the shader
## draws them from the position. The rim is a thickened lip that curls
## under.
static func shell_mesh(rng: RandomNumberGenerator) -> ArrayMesh:
	var around := 72
	var rings := 28
	var peak := Vector3(0.03, 0.0, 0.12)
	var bulge := rng.randf_range(-0.03, 0.03)
	var lumps := Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Rings from the top of the dome out to the rim, then two more for the
	# lip: its outer roll and its underside.
	for i in rings + 3:
		for j in around + 1:
			var u := TAU * j / around
			var rim := _shell_outline(u, bulge)
			var v := minf(float(i) / rings, 1.0)
			var p := peak + (rim - peak) * v
			# Highest towards the rear, falling steeply under the apex and in
			# a long curve to the lip in front.
			var front := 0.5 + 0.5 * cos(u)
			var h := SHELL_HEIGHT * pow(maxf(1.0 - v * v, 0.0), lerpf(0.6, 0.95, front))
			# No shell is a perfect dome: shallow swellings from uneven growth.
			h *= 1.0 + v * (0.035 * sin(u * 3.0 + lumps.x) * sin(v * 4.0 + lumps.y) + 0.02 * sin(u * 7.0 + v * 5.0 + lumps.z))
			if i == rings + 1:
				# Outer roll of the lip, just below and outside the dome's foot.
				p = peak + (rim - peak) * 1.012
				h = 0.012
			elif i == rings + 2:
				# Its underside, turning back in under the shell.
				p = peak + (rim - peak) * 0.965
				h = 0.0
			st.set_uv(Vector2(v, float(j) / around))
			st.add_vertex(Vector3(p.x, h + 0.012 * float(i <= rings), p.z))
	for i in rings + 2:
		for j in around:
			var a := i * (around + 1) + j
			var b := a + around + 1
			st.add_index(a)
			st.add_index(b)
			st.add_index(a + 1)
			st.add_index(b)
			st.add_index(b + 1)
			st.add_index(a + 1)
	st.generate_normals()
	return st.commit()


## The rim's outline from above at angle u (0 straight ahead): an oval,
## narrower towards the rear.
static func _shell_outline(u: float, bulge: float) -> Vector3:
	var rear := 0.5 - 0.5 * cos(u)
	var x := sin(u) * SHELL_HALF_WIDTH * (1.0 - 0.14 * rear * rear + bulge * sin(u))
	return Vector3(x, 0.0, -cos(u) * SHELL_HALF_LENGTH)


## The operculum: an oval lid in the aperture, under the front of the shell.
static func operculum_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 32
	var centre := Vector3(0.0, 0.016, -0.06)
	st.set_uv(Vector2(0.0, 0.0))
	st.set_normal(Vector3.DOWN)
	st.add_vertex(centre)
	for j in n + 1:
		var u := TAU * j / n
		st.set_uv(Vector2(1.0, float(j) / n))
		st.set_normal(Vector3.DOWN)
		st.add_vertex(centre + Vector3(sin(u) * 0.27, 0.0, -cos(u) * 0.33))
	for j in n:
		st.add_index(0)
		st.add_index(j + 1)
		st.add_index(j + 2)
	return st.commit()


## How far the head and neck rise above the foot, in shell lengths.
const HEAD_HEIGHT := 0.1
## When crawling, the shell's front is carried this high (radians) so the
## head and neck can come out under the lip.
const SHELL_CARRY := 0.15

## Foot, head and tentacles in the snail's frame: sole on y = 0, head
## towards -z, length 1 (scaled by the shell length). COLOR.r: sole,
## COLOR.g: tentacle, COLOR.b: eye. UV.x: tail (0) to snout (1).
## UV2: along the tentacle and its side. CUSTOM0: the tentacle's base.
static func body_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGB_FLOAT)
	var sphere := Rock.icosphere(4)
	var dirs: PackedVector3Array = sphere[0]
	var tris: PackedInt32Array = sphere[1]
	for d in dirs:
		var t := 0.5 - 0.5 * d.z
		# Broad oval foot, spread nearly as wide as the aperture to grip,
		# narrowing to the front.
		var half_width := 0.27 * lerpf(1.0, 0.42, smoothstep(0.5, 1.0, t))
		# A muscular foot with full, rounded sides, thinner at the tail; on
		# it the head and neck rise as a narrower ridge, highest where the
		# tentacles sit, ending in a broad, rounded snout.
		var foot := lerpf(0.03, 0.05, smoothstep(0.0, 0.4, t)) * (1.0 - 0.3 * smoothstep(0.8, 1.0, t))
		# The head is no separate lump: the neck runs forward and down into
		# a low, broad snout.
		var head := HEAD_HEIGHT * smoothstep(0.35, 0.7, t) * (1.0 - 0.8 * smoothstep(0.8, 1.0, t))
		var up := maxf(d.y, 0.0)
		var x := signf(d.x) * pow(absf(d.x), 0.75) * half_width
		# Seen from the front: full, rounded sides on the sole, and above it
		# a narrower neck rising into the aperture.
		x *= lerpf(1.0, lerpf(0.6, 0.85, smoothstep(0.82, 0.97, t)), up * up)
		var y := pow(up, 0.5) * (foot + head * up) if d.y > 0.0 else d.y * 0.012
		var z := lerpf(0.36, -0.68, t)
		st.set_color(Color(clampf(-d.y * 4.0, 0.0, 1.0), 0.0, 0.0))
		st.set_uv(Vector2(t, 0.0))
		st.set_uv2(Vector2.ZERO)
		st.set_custom(0, Color(0, 0, 0))
		st.add_vertex(Vector3(x, y + 0.012, z))
	for k in range(0, tris.size(), 3):
		st.add_index(tris[k])
		st.add_index(tris[k + 2])
		st.add_index(tris[k + 1])
	var count := dirs.size()
	for side: float in [-1.0, 1.0]:
		count = _add_tentacle(st, count, side, sphere)
	st.generate_normals()
	return st.commit()


static func _add_tentacle(st: SurfaceTool, start: int, side: float, sphere: Array) -> int:
	var base := Vector3(0.045 * side, 0.095, -0.56)
	# The tube starts a little inside the head, so it grows out of the skin
	# with no open end.
	var root := -0.03
	# Held forward and out in a V.
	var dir := Vector3(0.6 * side, 0.12, -1.0).normalized()
	var across := dir.cross(Vector3.UP).normalized()
	var up := across.cross(dir).normalized()
	var length := 0.62
	var rings := 12
	var sides := 8
	var count := start
	for i in rings + 1:
		var t := float(i) / rings
		var r := lerpf(0.014, 0.003, sqrt(t))
		# Soft, not stiff rods: they curve out and droop towards the tips.
		var curve := (across * -side * 0.12 + Vector3.DOWN * 0.1) * t * t
		for j in sides:
			var a := TAU * j / sides
			var p := base + dir * (root + (length - root) * t) + curve + (across * cos(a) + up * sin(a)) * r
			st.set_color(Color(0.0, 1.0, 0.0))
			st.set_uv(Vector2(1.0, 0.0))
			st.set_uv2(Vector2(t, side))
			st.set_custom(0, Color(base.x, base.y, base.z))
			st.add_vertex(p)
	for i in rings:
		for j in sides:
			var a := start + i * sides + j
			var b := start + i * sides + (j + 1) % sides
			st.add_index(a)
			st.add_index(b + sides)
			st.add_index(b)
			st.add_index(a)
			st.add_index(a + sides)
			st.add_index(b + sides)
	count += (rings + 1) * sides
	# Rounded tip.
	var tip := count
	st.set_color(Color(0.0, 1.0, 0.0))
	st.set_uv(Vector2(1.0, 0.0))
	st.set_uv2(Vector2(1.0, side))
	st.set_custom(0, Color(base.x, base.y, base.z))
	st.add_vertex(base + dir * (length + 0.005) + (across * -side * 0.12 + Vector3.DOWN * 0.1))
	count += 1
	for j in sides:
		var a := start + rings * sides + j
		var b := start + rings * sides + (j + 1) % sides
		st.add_index(a)
		st.add_index(tip)
		st.add_index(b)
	# The eye sits on a small bulge at the outer side of the base.
	var dirs: PackedVector3Array = Rock.icosphere(1)[0]
	var tris: PackedInt32Array = Rock.icosphere(1)[1]
	# A tiny dark spot, half sunk into the skin at the base: the eyes of a
	# snail are not beads but pin-points.
	var eye := base + Vector3(0.013 * side, -0.01, 0.01)
	for d in dirs:
		st.set_color(Color(0.0, 1.0, 1.0))
		st.set_uv(Vector2(1.0, 0.0))
		st.set_uv2(Vector2(0.0, side))
		st.set_custom(0, Color(base.x, base.y, base.z))
		st.add_vertex(eye + d * 0.006)
	for k in range(0, tris.size(), 3):
		st.add_index(count + tris[k])
		st.add_index(count + tris[k + 2])
		st.add_index(count + tris[k + 1])
	return count + dirs.size()
