extends Node3D
## Small stones in the sand, 2 to 7 mm, more of them towards the front pane,
## each partly sunk in. Real geometry: painted into the sand they looked flat
## however they were shaded.

const Rock := preload("res://rock.gd")
const Tank := preload("res://tank.gd")
const SHADER := preload("res://shaders/pebble.gdshader")

const COUNT := 280
const SHAPES := 5
const RADIUS := Vector2(0.05, 0.14)
const COLOURS: Array[Color] = [
	Color(0.42, 0.38, 0.33), Color(0.52, 0.48, 0.42), Color(0.33, 0.3, 0.27),
	Color(0.6, 0.55, 0.47), Color(0.25, 0.22, 0.19), Color(0.68, 0.65, 0.6),
]


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	var groups: Array[MultiMeshInstance3D] = []
	for i in SHAPES:
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.mesh = _pebble(rng)
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		instance.material_override = mat
		groups.append(instance)
		add_child(instance)

	var water := Tank.interior()
	var placed: Array[Array] = []
	for i in SHAPES:
		placed.append([])
	for attempt in COUNT * 3:
		if placed.reduce(func(n: int, a: Array) -> int: return n + a.size(), 0) >= COUNT:
			break
		var x := rng.randf_range(water.position.x + 0.2, water.end.x - 0.2)
		# Most of them towards the front, where one looks closely.
		var z := lerpf(water.end.z - 0.15, water.position.z + 0.3, pow(rng.randf(), 1.7))
		var r := rng.randf_range(RADIUS.x, RADIUS.y)
		var at := Vector3(x, Tank.sand_height(x, z) - r * 0.45, z)
		if Rock.contains(at, 0.2):
			continue
		var turn := Basis.from_euler(Vector3(rng.randf_range(-0.25, 0.25), rng.randf() * TAU, rng.randf_range(-0.25, 0.25)))
		var colour := COLOURS[rng.randi() % COLOURS.size()]
		colour = colour.lerp(Color(0.5, 0.45, 0.38), rng.randf() * 0.3)
		placed[rng.randi() % SHAPES].append([Transform3D(turn.scaled(Vector3.ONE * r), at), colour])

	for i in SHAPES:
		var multimesh := groups[i].multimesh
		multimesh.instance_count = placed[i].size()
		for j in placed[i].size():
			multimesh.set_instance_transform(j, placed[i][j][0])
			multimesh.set_instance_color(j, placed[i][j][1])


## A pebble of radius 1: a squashed sphere with a little unevenness.
func _pebble(rng: RandomNumberGenerator) -> ArrayMesh:
	var sphere := Rock.icosphere(2)
	var dirs: PackedVector3Array = sphere[0]
	var tris: PackedInt32Array = sphere[1]
	var radii := Vector3(1.0, rng.randf_range(0.5, 0.75), rng.randf_range(0.7, 1.0))
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 1.2
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for d in dirs:
		var p := d * radii
		st.add_vertex(p * (1.0 + noise.get_noise_3dv(p) * 0.12))
	# The icosphere winds counter-clockwise from outside; Godot's front faces
	# wind clockwise.
	for t in range(0, tris.size(), 3):
		st.add_index(tris[t])
		st.add_index(tris[t + 2])
		st.add_index(tris[t + 1])
	st.generate_normals()
	return st.commit()
