extends Node3D
## Plants and hardscape: a clump of Vallisneria behind the stone, rosettes of
## Cryptocoryne in front, Anubias tied onto the stone, Amazon frogbit floating
## at the surface with long roots hanging down, and a piece of driftwood.
##
## Everything is built here from two parts: leaves (a grid along a curved
## midrib, with an outline per species) and tubes (roots, rhizome, wood).
## Meshes are in world space; the plants' shader sways them in the current
## and lets them give way to the fish (shaders/plant_motion.gdshaderinc).
## Kept out of the reflection probe like the stone: close to the panes, its
## box projection smears things, and the plants move.

const Rock := preload("res://rock.gd")
const Tank := preload("res://tank.gd")
const LEAF_SHADER := preload("res://shaders/leaf.gdshader")
const ROOT_SHADER := preload("res://shaders/root.gdshader")
const WOOD_SHADER := preload("res://shaders/wood.gdshader")

## Set before the node enters the tree: the stone the Anubias grows on.
var rock: Rock
## Solid parts the fish swims around, as ellipsoids, without the room its fins
## need.
var obstacle_centers := PackedVector3Array()
var obstacle_radii := PackedVector3Array()

var _rng := RandomNumberGenerator.new()
var _count := 0


func _ready() -> void:
	_rng.seed = 5
	_add_driftwood()
	_add_vallisneria(Vector3(-6.2, 0.0, -3.3))
	_add_crypts(Vector3(4.7, 0.0, 2.7), 14, 1.0)
	_add_crypts(Vector3(-0.6, 0.0, 3.2), 10, 0.7)
	_add_anubias()
	for spot: Vector2 in [Vector2(-5.2, -1.8), Vector2(-2.4, -2.6), Vector2(4.4, -2.4), Vector2(6.2, 0.3)]:
		_add_frogbit(spot)


# --- Plants -----------------------------------------------------------------

## Long ribbon leaves from one spot, reaching up to the surface, where the
## longest ones lie along it.
func _add_vallisneria(at: Vector3) -> void:
	var st := _begin()
	for i in 38:
		var base := at + Vector3(_rng.randf_range(-0.9, 0.9), 0.0, _rng.randf_range(-0.6, 0.6))
		base.y = Tank.sand_height(base.x, base.z) - 0.05
		_leaf(st, base, _rng.randf() * TAU, _rng.randf_range(1.3, 1.52), {
			"length": _rng.randf_range(3.5, 9.0), "width": _rng.randf_range(0.07, 0.11),
			"stalk": 0.0, "outline": "strap", "bend": _rng.randf_range(0.1, 0.5),
			"fold": 0.15, "twist": _rng.randf_range(-1.5, 1.5), "segments": 30,
		})
	_finish(st, _leaf_material({
		"base_color": Color(0.22, 0.32, 0.1), "tip_color": Color(0.15, 0.24, 0.07),
		"under_color": Color(0.2, 0.3, 0.1), "vein_color": Color(0.26, 0.36, 0.12),
		"roughness": 0.55, "translucency": 0.8, "vein_count": 0.0, "vein_strength": 0.0,
		"stripes": 1.0, "blemish": 0.15, "sway": 0.35, "sway_speed": 0.5, "current": 0.35,
	}))
	_obstacle(at + Vector3(0.0, 3.0, 0.0), Vector3(1.1, 3.5, 0.8))


## A rosette of wavy, olive-brown leaves on stalks, arching outward.
func _add_crypts(at: Vector3, leaves: int, size: float) -> void:
	var st := _begin()
	at.y = Tank.sand_height(at.x, at.z) - 0.05
	for i in leaves:
		var heading := TAU * i / leaves + _rng.randf_range(-0.3, 0.3)
		_leaf(st, at + Vector3(cos(heading), 0.0, sin(heading)) * 0.08, heading, _rng.randf_range(0.95, 1.3), {
			"length": _rng.randf_range(1.5, 2.2) * size, "width": _rng.randf_range(0.26, 0.34) * size,
			"stalk": _rng.randf_range(0.4, 0.75) * size, "outline": "lance",
			"bend": _rng.randf_range(1.0, 1.6), "fold": 0.18, "wave": 0.05 * size, "waves": 7.0,
			"twist": _rng.randf_range(-0.3, 0.3), "segments": 18,
		})
	_finish(st, _leaf_material({
		"base_color": Color(0.18, 0.26, 0.09), "tip_color": Color(0.24, 0.2, 0.08),
		"under_color": Color(0.36, 0.12, 0.1), "vein_color": Color(0.3, 0.28, 0.12),
		"stalk_color": Color(0.3, 0.14, 0.1), "roughness": 0.5, "translucency": 0.45,
		"vein_count": 5.0, "vein_slant": 1.2, "vein_strength": 0.25, "blemish": 0.25,
		"sway": 0.06, "sway_speed": 0.7, "current": 0.04,
	}))
	_obstacle(at + Vector3(0.0, 1.0 * size, 0.0), Vector3(1.6, 1.3, 1.6) * size)


## Tied onto the stone: a creeping rhizome with dark, glossy, leathery leaves
## on short stalks.
func _add_anubias() -> void:
	# Along the stone's front top edge, where it is seen, the rhizome lying
	# on the stone's surface.
	var st := _begin()
	var rhizome := PackedVector3Array()
	var radii := PackedFloat32Array()
	for i in 7:
		var on_stone := rock.highest_point_near(-3.4 + i * 0.22, 0.1 + i * 0.05, 0.35)
		# Beyond the stone's edge there is nothing to lie on.
		if is_finite(on_stone.y):
			rhizome.append(on_stone + Vector3(0.0, 0.04, 0.0))
			radii.append(0.055)
	_tube(st, rhizome, radii, 7, 0.0, 0.0, null, true)
	# Leaves rise steeply from the rhizome and arch over, so none reach back
	# into the stone.
	for i in 14:
		var base := rhizome[_rng.randi_range(0, rhizome.size() - 1)] + Vector3(0.0, 0.04, 0.0)
		_leaf(st, base, TAU * i / 14.0 + _rng.randf_range(-0.3, 0.3), _rng.randf_range(1.15, 1.45), {
			"length": _rng.randf_range(0.7, 1.0), "width": _rng.randf_range(0.27, 0.35),
			"stalk": _rng.randf_range(0.25, 0.45), "outline": "ovate", "bend": _rng.randf_range(0.6, 1.0),
			"fold": 0.12, "twist": _rng.randf_range(-0.4, 0.4), "segments": 14,
		})
	_finish(st, _leaf_material({
		"base_color": Color(0.09, 0.22, 0.06), "tip_color": Color(0.05, 0.15, 0.04),
		"under_color": Color(0.14, 0.24, 0.09), "vein_color": Color(0.14, 0.28, 0.09),
		"stalk_color": Color(0.12, 0.2, 0.07), "roughness": 0.4, "translucency": 0.2,
		"vein_count": 9.0, "vein_slant": 1.0, "vein_strength": 0.35, "blemish": 0.12,
		"sway": 0.03, "sway_speed": 0.8, "current": 0.02,
	}))


## A raft of round floating leaves, spongy pale underneath, with a bunch of
## long roots hanging into the water.
func _add_frogbit(at: Vector2) -> void:
	var st := _begin()
	var level := Tank.SURFACE_Y - 0.045
	var centre := Vector3(at.x, level, at.y)
	for i in _rng.randi_range(5, 8):
		var heading := _rng.randf() * TAU
		var size := _rng.randf_range(0.75, 1.15)
		var base := centre + Vector3(cos(heading), 0.0, sin(heading)) * _rng.randf_range(0.1, 0.5)
		_leaf(st, base, heading, 0.0, {
			"length": size, "width": size * 0.5, "stalk": 0.12, "outline": "round",
			"bend": 0.0, "fold": 0.06, "segments": 12,
		}, 0.25)
	_finish(st, _leaf_material({
		"base_color": Color(0.16, 0.32, 0.08), "tip_color": Color(0.14, 0.28, 0.07),
		"under_color": Color(0.15, 0.2, 0.08), "vein_color": Color(0.22, 0.38, 0.12),
		"roughness": 0.35, "translucency": 0.45, "vein_count": 4.0, "vein_slant": 0.4,
		"vein_strength": 0.15, "blemish": 0.1, "sway": 0.04, "sway_speed": 0.3, "current": 0.12,
	}))

	var roots := _begin()
	for i in _rng.randi_range(10, 16):
		var start := centre + Vector3(_rng.randf_range(-0.3, 0.3), -0.03, _rng.randf_range(-0.3, 0.3))
		var length := _rng.randf_range(2.0, 4.2)
		var drift := Vector3(_rng.randf_range(-0.4, 0.4), 0.0, _rng.randf_range(-0.4, 0.4))
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		var steps := 16
		for k in steps + 1:
			var f := float(k) / steps
			path.append(start + Vector3.DOWN * length * f + drift * f * f
					+ Vector3(sin(f * 5.0 + i), 0.0, cos(f * 4.0 + i)) * 0.06 * f)
			radii.append(lerpf(0.018, 0.008, f))
		_tube(roots, path, radii, 5, 0.0, 1.0, null)
	var root_mat := ShaderMaterial.new()
	root_mat.shader = ROOT_SHADER
	root_mat.set_shader_parameter("sway", 0.25)
	root_mat.set_shader_parameter("sway_speed", 0.35)
	root_mat.set_shader_parameter("current", 0.3)
	_finish(roots, root_mat)


## Driftwood: a gnarled trunk rising from the sand at the back right, with a
## few branches.
func _add_driftwood() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 9
	noise.frequency = 1.6
	var st := _begin()
	var trunk := _branch_path(Vector3(1.4, 1.2, -3.1), Vector3(6.3, 5.6, -3.7), 0.6)
	var radii := PackedFloat32Array()
	for k in trunk.size():
		radii.append(lerpf(0.6, 0.14, float(k) / (trunk.size() - 1)))
	_tube(st, trunk, radii, 10, 0.0, 0.0, noise)
	for f: float in [0.35, 0.55, 0.78]:
		var k := int(f * (trunk.size() - 1))
		var from := trunk[k]
		var dir := Vector3(_rng.randf_range(-0.6, 0.4), _rng.randf_range(0.6, 1.0), _rng.randf_range(-0.2, 0.5)).normalized()
		var branch := _branch_path(from, from + dir * _rng.randf_range(1.4, 2.4), 0.3)
		var branch_radii := PackedFloat32Array()
		for j in branch.size():
			branch_radii.append(lerpf(radii[k] * 0.6, 0.04, float(j) / (branch.size() - 1)))
		_tube(st, branch, branch_radii, 8, 0.0, 0.0, noise)
	var mat := ShaderMaterial.new()
	mat.shader = WOOD_SHADER
	_finish(st, mat)
	for f: float in [0.15, 0.4, 0.65, 0.9]:
		var k := int(f * (trunk.size() - 1))
		_obstacle(trunk[k], Vector3.ONE * (radii[k] + 0.25))


# --- Builders ---------------------------------------------------------------

func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_count = 0
	return st


func _finish(st: SurfaceTool, mat: Material) -> void:
	st.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = mat
	node.layers = Tank.LAYER_DYNAMIC
	add_child(node)


func _leaf_material(params: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = LEAF_SHADER
	for key: String in params:
		mat.set_shader_parameter(key, params[key])
	return mat


func _obstacle(center: Vector3, radii: Vector3) -> void:
	obstacle_centers.append(center)
	obstacle_radii.append(radii)


## Width of a leaf blade along its length (v from base to tip), 0 to 1.
static func _outline(kind: String, v: float) -> float:
	match kind:
		"ovate":
			return pow(sin(PI * pow(v, 0.75)), 0.7)
		"lance":
			return pow(sin(PI * v), 1.1) * (1.0 - 0.25 * v)
		"strap":
			return (1.0 - 0.15 * v) * sqrt(clampf((1.0 - v) / 0.04, 0.0, 1.0))
		"round":
			return sqrt(maxf(1.0 - (2.0 * v - 1.0) * (2.0 * v - 1.0), 0.0))
		"obovate":
			return pow(sin(PI * pow(v, 1.4)), 0.75)
	return 1.0


## One leaf: a stalk, then the blade, along a midrib that starts at `rise`
## above the horizontal and bends down by `bend` over its length. The blade
## folds up along the midrib, may wave at the edge and twist.
## free_from: how free the leaf is to move at its base.
func _leaf(st: SurfaceTool, base: Vector3, heading: float, rise: float, s: Dictionary, free_from := 0.0) -> void:
	var length: float = s.length
	var stalk: float = s.get("stalk", 0.0)
	var width: float = s.width
	var total := length + stalk
	var segments: int = s.get("segments", 16)
	var across := 6
	var fold: float = s.get("fold", 0.0)
	var wave: float = s.get("wave", 0.0)
	var waves: float = s.get("waves", 0.0)
	var twist: float = s.get("twist", 0.0)
	var bend: float = s.get("bend", 0.0)
	var seed := _rng.randf()
	var wave_phase := _rng.randf() * TAU
	var flat := Vector3(cos(heading), 0.0, sin(heading))
	var side0 := Vector3(-sin(heading), 0.0, cos(heading))
	var point := base
	var first := _count
	for i in segments + 1:
		var t := float(i) / segments
		var dist := t * total
		var angle := rise - bend * t
		var forward := flat * cos(angle) + Vector3.UP * sin(angle)
		var up := -flat * sin(angle) + Vector3.UP * cos(angle)
		var spin := twist * t
		var side := side0 * cos(spin) + up * sin(spin)
		up = up * cos(spin) - side0 * sin(spin)
		var v := (dist - stalk) / length
		var w := 0.02 if v < 0.0 else width * _outline(s.outline, v)
		for j in across * 2 + 1:
			var u := float(j - across) / across
			var lift := fold * absf(u) * w
			if v >= 0.0 and wave > 0.0:
				lift += wave * sin(v * waves * PI + wave_phase + u * 2.0) * u * u
			st.set_uv(Vector2(u, t))
			st.set_uv2(Vector2(v if v >= 0.0 else -1.0, 0.0))
			st.set_color(Color(free_from + (1.0 - free_from) * t, seed, 0.0))
			st.add_vertex(point + side * u * w + up * lift)
			_count += 1
		if i < segments:
			point += forward * (total / segments)
	var row := across * 2 + 1
	for i in segments:
		for j in row - 1:
			var a := first + i * row + j
			var b := a + 1
			var c := a + row
			var d := c + 1
			for index: int in [a, c, b, b, c, d]:
				st.add_index(index)


## A tube along a path, with a radius per point. Weight runs from w0 at the
## start to w1 at the end (see plant_motion). With noise the surface is
## gnarled, as wood is. A stalk is coloured as one by the leaf shader.
func _tube(st: SurfaceTool, path: PackedVector3Array, radii: PackedFloat32Array, sides: int,
		w0: float, w1: float, noise: FastNoiseLite, stalk := false) -> void:
	var first := _count
	var seed := _rng.randf()
	var normal := Vector3.UP
	var tangent := Vector3.FORWARD
	var length := 0.0
	for k in path.size():
		# Two points in the same place leave the previous direction.
		var span := path[mini(k + 1, path.size() - 1)] - path[maxi(k - 1, 0)]
		if span.length() > 1e-5:
			tangent = span.normalized()
		# Carry the ring's orientation along the path without twisting.
		normal = (normal - tangent * normal.dot(tangent))
		if normal.length() < 1e-3:
			normal = tangent.cross(Vector3.RIGHT)
		normal = normal.normalized()
		var binormal := tangent.cross(normal)
		if k > 0:
			length += path[k].distance_to(path[k - 1])
		var f := float(k) / (path.size() - 1)
		for j in sides + 1:
			var a := TAU * j / sides
			var out := normal * cos(a) + binormal * sin(a)
			var r := radii[k]
			if noise != null:
				r *= 1.0 + 0.25 * noise.get_noise_3dv(path[k] + out * 0.3)
			st.set_uv(Vector2(float(j) / sides, length))
			st.set_uv2(Vector2(-1.0 if stalk else f, 0.0))
			st.set_color(Color(lerpf(w0, w1, f), seed, 0.0))
			st.add_vertex(path[k] + out * r)
			_count += 1
	var row := sides + 1
	for k in path.size() - 1:
		for j in sides:
			var a := first + k * row + j
			var b := a + 1
			var c := a + row
			var d := c + 1
			# Clockwise seen from outside: Godot's front faces. The other way
			# round the normals pointed inward and the wood stayed black.
			for index: int in [a, c, b, b, c, d]:
				st.add_index(index)


## A wandering path between two points, for wood.
func _branch_path(from: Vector3, to: Vector3, wobble: float) -> PackedVector3Array:
	var path := PackedVector3Array()
	var steps := int(from.distance_to(to) / 0.2) + 2
	var phase := _rng.randf() * TAU
	for k in steps + 1:
		var f := float(k) / steps
		var bend := Vector3(sin(f * 3.0 + phase), sin(f * 2.3 + phase * 1.7) * 0.5, cos(f * 2.7 + phase)) * wobble * sin(f * PI)
		path.append(from.lerp(to, f) + bend)
	return path
