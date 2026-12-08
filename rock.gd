extends MeshInstance3D
## A broken stone, about 15 cm across, resting on the bottom glass and half
## buried in the sand at the back left. The shape is an ellipsoid cut by a few
## planes, which gives the flat fracture faces of real stone, with soft-
## rounded edges, runnels and cracks on top. Hollows and worn edges are
## stored in the vertex colour.

const Tank := preload("res://tank.gd")
const SHADER := preload("res://shaders/rock.gdshader")

## Half extents before the cuts.
const RADII := Vector3(3.0, 2.3, 2.0)
const YAW := 0.5
const SUBDIVISIONS := 6
const SEED := 7
## How round the edges between fracture faces are.
const EDGE_SOFTNESS := 0.035


static func center() -> Vector3:
	return Vector3(-3.8, Tank.GLASS + RADII.y, -1.0)


## Rough test against the ellipsoid, shrunk a little because the cuts take
## away from it everywhere.
static func contains(point: Vector3, margin := 0.0) -> bool:
	var local := (point - center()).rotated(Vector3.UP, -YAW)
	var radii := RADII * 0.9 + Vector3.ONE * margin
	return (local / radii).length() < 1.0


## Half extents of an upright, unturned ellipsoid around the stone, for
## things that steer around it.
static func extents() -> Vector3:
	var radii := RADII * 0.9
	var c := cos(YAW)
	var s := sin(YAW)
	return Vector3(Vector2(radii.x * c, radii.z * s).length(), radii.y,
			Vector2(radii.x * s, radii.z * c).length())


func _ready() -> void:
	# The sand darkens around the foot of the stone.
	RenderingServer.global_shader_parameter_set("rock_center", center())
	RenderingServer.global_shader_parameter_set("rock_extents", extents())
	position = center()
	rotation.y = YAW
	mesh = _build()
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	material_override = mat
	# Kept out of the reflection probe: it stands close to the left pane, and
	# the probe's box projection, which assumes everything lies on the box's
	# walls, smeared its mirror image into a blue streak.
	layers = Tank.LAYER_DYNAMIC


## The highest point of the stone's surface within a radius of a spot,
## for something to sit on it. Its height is -INF if the stone is not there.
func highest_point_near(x: float, z: float, radius: float) -> Vector3:
	var best := Vector3(0.0, -INF, 0.0)
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for v in vertices:
		var w := transform * v
		if Vector2(w.x - x, w.z - z).length() < radius and w.y > best.y:
			best = w
	return best


func _build() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var cuts: Array[Plane] = []
	# A broad, slightly tilted top and steep fracture faces around the sides,
	# some of them cutting deep.
	var normals: Array[Vector3] = [Vector3(0.2, 1.0, -0.1).normalized()]
	for i in 11:
		var angle := TAU * i / 11.0 + rng.randf_range(-0.25, 0.25)
		normals.append(Vector3(cos(angle), rng.randf_range(-0.3, 0.8), sin(angle)).normalized())
	for n in normals:
		var support := (n * RADII).length()
		cuts.append(Plane(n, support * rng.randf_range(0.66, 0.9)))
	# Cracks: V-shaped clefts where the stone has started to split.
	var cracks: Array[Plane] = []
	for i in 2:
		var n := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.3, 0.3), rng.randf_range(-1.0, 1.0))
		cracks.append(Plane(n.normalized(), rng.randf_range(-0.8, 0.8)))

	var noise := FastNoiseLite.new()
	noise.seed = SEED
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	noise.frequency = 0.8
	# Water runs down stone like this for ages: steep, narrow runnels.
	var runnels := FastNoiseLite.new()
	runnels.seed = SEED + 2
	runnels.noise_type = FastNoiseLite.TYPE_SIMPLEX
	runnels.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	runnels.fractal_octaves = 3
	runnels.frequency = 0.9
	var bedding := Vector3(0.25, 1.0, 0.1).normalized()

	var sphere := icosphere(SUBDIVISIONS)
	var dirs: PackedVector3Array = sphere[0]
	var tris: PackedInt32Array = sphere[1]
	var points := PackedVector3Array()
	points.resize(dirs.size())
	for i in dirs.size():
		var d := dirs[i]
		var r := 1.0 / (d / RADII).length()
		for cut in cuts:
			var facing := cut.normal.dot(d)
			if facing > 0.05:
				r = _soft_min(r, cut.d / facing, EDGE_SOFTNESS)
		var p := d * r
		r += noise.get_noise_3dv(p) * 0.06
		# Ridged noise stretched upright; only its ridges cut in.
		var runnel := runnels.get_noise_3d(p.x * 1.6, p.y * 0.35, p.z * 1.6) * 0.5 + 0.5
		# Only on the steep sides; the top stays a broad, pitted face.
		var steep := 1.0 - absf(d.y)
		r -= maxf(runnel - 0.6, 0.0) * 0.3 * steep * steep
		r -= absf(sin(p.dot(bedding) * 7.0 + noise.get_noise_3dv(p * 0.5) * 3.0)) * 0.025
		for crack in cracks:
			var across := absf(crack.distance_to(p) + noise.get_noise_3dv(p * 2.0) * 0.15)
			r -= maxf(1.0 - across / 0.12, 0.0) * 0.25
		points[i] = d * r

	var neighbours := _neighbours(tris, points.size())
	# Compared with a smoothed copy, hollows lie below it and edges stand out.
	var smooth := points.duplicate()
	for pass_index in 6:
		var next := PackedVector3Array()
		next.resize(smooth.size())
		for i in smooth.size():
			var sum := Vector3.ZERO
			for j: int in neighbours[i]:
				sum += smooth[j]
			next[i] = smooth[i].lerp(sum / maxi(neighbours[i].size(), 1), 0.7)
		smooth = next

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in points.size():
		var sunken := (smooth[i] - points[i]).dot(dirs[i])
		var open := clampf(1.0 - sunken * 8.0, 0.0, 1.0)
		var worn := clampf(-sunken * 10.0, 0.0, 1.0)
		st.set_color(Color(open, worn, 0.0))
		st.add_vertex(points[i])
	# The icosphere winds counter-clockwise from outside; Godot's front faces
	# wind clockwise.
	for t in range(0, tris.size(), 3):
		st.add_index(tris[t])
		st.add_index(tris[t + 2])
		st.add_index(tris[t + 1])
	st.generate_normals()
	return st.commit()


## Indices of the vertices sharing an edge with each vertex.
static func _neighbours(tris: PackedInt32Array, count: int) -> Array[Array]:
	var result: Array[Array] = []
	result.resize(count)
	for i in count:
		result[i] = []
	for t in range(0, tris.size(), 3):
		for k in 3:
			var a := tris[t + k]
			var b := tris[t + (k + 1) % 3]
			if not result[a].has(b):
				result[a].append(b)
			if not result[b].has(a):
				result[b].append(a)
	return result


static func _soft_min(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)


## Unit directions of a subdivided icosahedron, and its triangles.
static func icosphere(levels: int) -> Array:
	var t := (1.0 + sqrt(5.0)) * 0.5
	var verts := PackedVector3Array([
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1),
	])
	for i in verts.size():
		verts[i] = verts[i].normalized()
	var tris := PackedInt32Array([
		0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11,
		1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9,
		4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1,
	])
	for level in levels:
		var midpoints := {}
		var finer := PackedInt32Array()
		for i in range(0, tris.size(), 3):
			var a := tris[i]
			var b := tris[i + 1]
			var c := tris[i + 2]
			var ab := _midpoint(verts, midpoints, a, b)
			var bc := _midpoint(verts, midpoints, b, c)
			var ca := _midpoint(verts, midpoints, c, a)
			finer.append_array([a, ab, ca, b, bc, ab, c, ca, bc, ab, bc, ca])
		tris = finer
	return [verts, tris]


static func _midpoint(verts: PackedVector3Array, cache: Dictionary, a: int, b: int) -> int:
	var key := Vector2i(mini(a, b), maxi(a, b))
	if cache.has(key):
		return cache[key]
	verts.append((verts[a] + verts[b]).normalized())
	cache[key] = verts.size() - 1
	return verts.size() - 1
