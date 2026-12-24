extends Node3D
## A rimless 40 x 25 x 25 cm tank on a dark stand, lit from the upper right,
## with a sand bed. The water is a fog volume, so only the inside of the tank is
## murky and the room around it stays clear. Units: 1 = 2.5 cm.

const WaterSurface := preload("res://water_surface.gd")
const GLASS_SHADER := preload("res://shaders/glass.gdshader")
const SAND_SHADER := preload("res://shaders/sand.gdshader")
const BACKDROP_SHADER := preload("res://shaders/backdrop.gdshader")
const CLEAR_SHADER := preload("res://shaders/plain_clear.gdshader")
const CEILING_SHADER := preload("res://shaders/probe_ceiling.gdshader")

## Outer size; the bottom glass rests on y = 0, centred on x and z.
const SIZE := Vector3(16.0, 10.0, 10.0)
const GLASS := 0.2
## The water stands 1.5 cm below the top edge.
const SURFACE_Y := SIZE.y - 0.6
## Sand depth above the bottom glass, rising from front to back.
const SAND_FRONT := 1.0
const SAND_BACK := 1.7
const SAND_BUMPS := 0.08
const STAND_HEIGHT := 6.0
## Light falls in from the upper right. Refraction bends it towards the
## vertical, so the beams lean less in the water than the lamp in the air.
const LIGHT_ANGLE_IN_WATER := 0.28
const LIGHT_DISTANCE := 16.0
const WATER_IOR := 1.333
## Render layer for things that move. The reflection probe is captured once,
## so they must stay out of it or they would hang frozen in the panes.
const LAYER_DYNAMIC := 1 << 3

var _backdrop: Array[MeshInstance3D] = []
var _probe: ReflectionProbe
var _ceiling := ShaderMaterial.new()


## The water volume inside the glass.
static func interior() -> AABB:
	var lo := Vector3(-SIZE.x * 0.5 + GLASS, GLASS, -SIZE.z * 0.5 + GLASS)
	return AABB(lo, Vector3(SIZE.x - 2.0 * GLASS, SURFACE_Y - GLASS, SIZE.z - 2.0 * GLASS))


static func sand_height(x: float, z: float) -> float:
	var inner := interior()
	var back := clampf((inner.end.z - z) / inner.size.z, 0.0, 1.0)
	var bumps := sin(x * 0.9 + z * 0.4) * 0.6 + sin(x * 2.3 - z * 1.7) * 0.4
	return GLASS + lerpf(SAND_FRONT, SAND_BACK, back * back) + bumps * SAND_BUMPS


## Direction the lamp's light travels in, above the water (Snell's law).
static func light_direction() -> Vector3:
	var in_air := asin(minf(sin(LIGHT_ANGLE_IN_WATER) * WATER_IOR, 1.0))
	return Vector3(-sin(in_air), -cos(in_air), 0.0)


## Where a fish's centre may go, given the room its fins need.
static func swim_area(fin_room_top: float, fin_room_bottom: float, fin_room_side: float) -> AABB:
	var inner := interior()
	var lo := Vector3(inner.position.x + fin_room_side, GLASS + SAND_BACK + SAND_BUMPS + fin_room_bottom,
			inner.position.z + fin_room_side)
	var hi := Vector3(inner.end.x - fin_room_side, SURFACE_Y - fin_room_top, inner.end.z - fin_room_side)
	return AABB(lo, hi - lo)


func _ready() -> void:
	var water := interior()
	RenderingServer.global_shader_parameter_set("water_box_min", water.position)
	RenderingServer.global_shader_parameter_set("water_box_max", water.end)
	_add_glass()
	_add_seams()
	_add_background()
	_add_lamp()
	_add_stand()
	_add_sand()
	_add_water()
	_add_probe_ceiling()
	_add_reflections()


func _add_glass() -> void:
	var half := SIZE * 0.5
	var inner_z := SIZE.z - 2.0 * GLASS
	# size, centre, direction into the tank (also the axis of the thickness)
	var panes := [
		[Vector3(SIZE.x, SIZE.y, GLASS), Vector3(0.0, half.y, half.z - GLASS * 0.5), Vector3.FORWARD],
		[Vector3(SIZE.x, SIZE.y, GLASS), Vector3(0.0, half.y, -half.z + GLASS * 0.5), Vector3.BACK],
		[Vector3(GLASS, SIZE.y, inner_z), Vector3(half.x - GLASS * 0.5, half.y, 0.0), Vector3.LEFT],
		[Vector3(GLASS, SIZE.y, inner_z), Vector3(-half.x + GLASS * 0.5, half.y, 0.0), Vector3.RIGHT],
		[Vector3(SIZE.x - 2.0 * GLASS, GLASS, inner_z), Vector3(0.0, GLASS * 0.5, 0.0), Vector3.UP],
	]
	for pane: Array in panes:
		var mesh := BoxMesh.new()
		mesh.size = pane[0]
		_subdivide(mesh)
		var mat := ShaderMaterial.new()
		mat.shader = GLASS_SHADER
		mat.set_shader_parameter("thin_axis", (pane[2] as Vector3).abs())
		mat.set_shader_parameter("inward", pane[2])
		mat.set_shader_parameter("top_y", (pane[1] as Vector3).y + (pane[0] as Vector3).y * 0.5)
		mat.set_shader_parameter("thickness", GLASS)
		var node := _add_box(mesh, mat, pane[1])
		# The water surface mirrors the side panes, which mirror the tank in
		# turn. Without them its left and right ends were black.
		if (pane[2] as Vector3).x != 0.0:
			node.layers |= WaterSurface.LAYER_MIRROR_ONLY


## Clear silicone along the inner edges, where the panes are glued together.
## Black beads stood out as dark stripes beside the side panes.
func _add_seams() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = CLEAR_SHADER
	mat.set_shader_parameter("albedo", Color(0.3, 0.42, 0.42, 0.22))
	mat.set_shader_parameter("roughness", 0.45)
	var inner := interior()
	var bead := 0.12
	var top := SIZE.y - 0.05
	for x: float in [inner.position.x, inner.end.x]:
		for z: float in [inner.position.z, inner.end.z]:
			var mesh := BoxMesh.new()
			mesh.size = Vector3(bead, top - GLASS, bead)
			_subdivide(mesh)
			_add_box(mesh, mat, Vector3(x, (top + GLASS) * 0.5, z))
	for z: float in [inner.position.z, inner.end.z]:
		var mesh := BoxMesh.new()
		mesh.size = Vector3(inner.size.x, bead, bead)
		_subdivide(mesh)
		_add_box(mesh, mat, Vector3(0.0, GLASS, z))
	for x: float in [inner.position.x, inner.end.x]:
		var mesh := BoxMesh.new()
		mesh.size = Vector3(bead, bead, inner.size.z)
		_subdivide(mesh)
		_add_box(mesh, mat, Vector3(x, GLASS, 0.0))


## Frosted film on the outside of the back pane, lit from behind: the water
## glows softly instead of ending in black. Below the water line it shows in
## the mirror images of the surface and the side panes, like everything else
## in the water; the strip above must not.
func _add_background() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = BACKDROP_SHADER
	mat.set_shader_parameter("floor_y", GLASS)
	mat.set_shader_parameter("top_y", SIZE.y)
	var z := -SIZE.z * 0.5 - 0.01
	var below := BoxMesh.new()
	below.size = Vector3(SIZE.x, SURFACE_Y, 0.01)
	_subdivide(below)
	var film := _add_box(below, mat, Vector3(0.0, SURFACE_Y * 0.5, z))
	film.layers = 1
	var above := BoxMesh.new()
	above.size = Vector3(SIZE.x, SIZE.y - SURFACE_Y, 0.01)
	_backdrop = [film, _add_box(above, mat, Vector3(0.0, (SIZE.y + SURFACE_Y) * 0.5, z))]


## Without the film one looks through the back pane into the room.
func show_backdrop(shown: bool) -> void:
	for part in _backdrop:
		part.visible = shown
	# Without the film, the surface mirrors the neon light of the room.
	_ceiling.set_shader_parameter("glow_strength", 0.35 if shown else 0.05)
	_ceiling.set_shader_parameter("deep", Color(0.01, 0.025, 0.04) if shown else Color(0.36, 0.16, 0.42))
	# The panes mirror the inside as the probe saw it: take it again with a
	# new probe, which renders once. Switching the old one to update always
	# needs a smaller reflection atlas than the sharper one in use.
	_probe.queue_free()
	_add_reflections()


## The lamp hangs above the tank to the upper right, out of view. It shines in
## at an angle; see light_direction().
func _add_lamp() -> void:
	var light := SpotLight3D.new()
	var dir := light_direction()
	light.position = interior().get_center() - dir * LIGHT_DISTANCE
	light.basis = Basis.looking_at(dir)
	light.spot_range = LIGHT_DISTANCE * 2.0
	light.spot_angle = 38.0
	light.spot_angle_attenuation = 0.8
	light.light_color = Color(0.8, 1.0, 0.95)
	light.light_energy = 20.0
	light.light_volumetric_fog_energy = 1.0
	light.shadow_enabled = true
	# Full-strength reflections of the lamp glint harshly off the fish's back.
	light.light_specular = 0.25
	add_child(light)


func _add_stand() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.012, 0.011, 0.01)
	mat.roughness = 0.85
	mat.metallic_specular = 0.2
	var mesh := BoxMesh.new()
	mesh.size = Vector3(SIZE.x + 1.5, STAND_HEIGHT, SIZE.z + 1.5)
	_add_box(mesh, mat, Vector3(0.0, -STAND_HEIGHT * 0.5, 0.0))


## Heightfield on top, closed off with walls down to the bottom glass, which
## show as the sand's cross-section through the front pane.
func _add_sand() -> void:
	var inner := interior()
	var nx := 80
	var nz := 50
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := func(i: int, j: int) -> Vector3:
		var x := inner.position.x + inner.size.x * float(i) / nx
		var z := inner.position.z + inner.size.z * float(j) / nz
		return Vector3(x, sand_height(x, z), z)
	for j in nz:
		for i in nx:
			_quad(st, top.call(i, j + 1), top.call(i + 1, j + 1), top.call(i + 1, j), top.call(i, j))
	var floor_y := GLASS
	for i in nx:
		for j: int in [0, nz]:
			var a: Vector3 = top.call(i, j)
			var b: Vector3 = top.call(i + 1, j)
			var wall := [a, b, Vector3(b.x, floor_y, b.z), Vector3(a.x, floor_y, a.z)]
			if j == nz:
				wall.reverse()
			_quad(st, wall[0], wall[1], wall[2], wall[3])
	for j in nz:
		for i: int in [0, nx]:
			var a: Vector3 = top.call(i, j)
			var b: Vector3 = top.call(i, j + 1)
			var wall := [a, b, Vector3(b.x, floor_y, b.z), Vector3(a.x, floor_y, a.z)]
			if i == 0:
				wall.reverse()
			_quad(st, wall[0], wall[1], wall[2], wall[3])
	st.generate_normals()

	var mat := ShaderMaterial.new()
	mat.shader = SAND_SHADER
	var sand := MeshInstance3D.new()
	sand.mesh = st.commit()
	sand.material_override = mat
	add_child(sand)


## Murk inside the tank: light scatters in it, and distance fades to dark.
func _add_water() -> void:
	var inner := interior()
	var mat := FogMaterial.new()
	mat.density = 0.09
	mat.albedo = Color(0.07, 0.16, 0.17)
	mat.edge_fade = 0.02
	var water := FogVolume.new()
	water.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	water.size = inner.size
	water.position = inner.get_center()
	water.material = mat
	add_child(water)


## Stands in for the water surface in the panes' mirror images.
func _add_probe_ceiling() -> void:
	var inner := interior()
	_ceiling.shader = CEILING_SHADER
	_ceiling.set_shader_parameter("back_z", inner.position.z)
	_ceiling.set_shader_parameter("top_y", SIZE.y)
	var mesh := BoxMesh.new()
	# Out to the film behind the back pane, or a dark line shows between them.
	mesh.size = Vector3(SIZE.x + 0.1, 0.01, SIZE.z + 0.1)
	_add_box(mesh, _ceiling, Vector3(0.0, SURFACE_Y, 0.0)).layers = WaterSurface.LAYER_PROBE_ONLY


## The inside of the tank, seen by the panes where they act as mirrors.
func _add_reflections() -> void:
	var inner := interior()
	var probe := ReflectionProbe.new()
	_probe = probe
	# A little larger than the water, so the panes on its boundary are fully
	# inside, not in the zone where the probe fades out.
	probe.size = inner.size + Vector3.ONE * 2.0 * GLASS
	probe.blend_distance = GLASS
	probe.position = inner.get_center()
	probe.box_projection = true
	probe.interior = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	# By default it only renders what lies within its own size; the room seen
	# through the back pane is further away.
	probe.max_distance = 100.0
	probe.cull_mask &= ~(LAYER_DYNAMIC | WaterSurface.LAYER_SURFACE | WaterSurface.LAYER_NOT_REFLECTED
			| WaterSurface.LAYER_MIRROR_ONLY)
	add_child(probe)


## Tank parts never show in the mirror image of the water surface.
## Refraction at the front pane moves each vertex on screen and bends straight
## lines into curves: long edges need points along them, about every 2 cm.
static func _subdivide(mesh: BoxMesh) -> void:
	mesh.subdivide_width = ceili(mesh.size.x / 0.8)
	mesh.subdivide_height = ceili(mesh.size.y / 0.8)
	mesh.subdivide_depth = ceili(mesh.size.z / 0.8)


## Where a point in the water shows up for an eye in front of the tank,
## bent at the front pane. Twin of apparent_position() in
## shaders/refraction.gdshaderinc, for clicks on the fish.
static func apparent_position(p: Vector3, eye: Vector3) -> Vector3:
	var water := interior()
	var front := water.end.z
	var h := eye.z - front
	var depth := front - p.z
	if h <= 0.01 or depth <= 0.0 or p.y > water.end.y + 0.005:
		return p
	var through_water := minf(depth, water.size.z)
	var air := depth - through_water
	var lateral := Vector2(p.x - eye.x, p.y - eye.y)
	var l := lateral.length()
	var t := l / (h + air + through_water / WATER_IOR)
	var tw := t / WATER_IOR
	for i in 4:
		var c := 1.0 / sqrt(1.0 + t * t)
		var sw := t * c / WATER_IOR
		var cw2 := maxf(1.0 - sw * sw, 1e-4)
		tw = sw / sqrt(cw2)
		var dtw := c * c * c / WATER_IOR / sqrt(cw2 * cw2 * cw2)
		var f := (h + air) * t + through_water * tw - l
		t = maxf(t - f / (h + air + through_water * dtw), 0.0)
	var dir := lateral / l if l > 1e-5 else Vector2.ZERO
	var cross_at := Vector3(eye.x + dir.x * h * t, eye.y + dir.y * h * t, front)
	var path := h * sqrt(1.0 + t * t) + through_water * sqrt(1.0 + tw * tw) / WATER_IOR \
			+ air * sqrt(1.0 + t * t)
	return eye + (cross_at - eye).normalized() * path


func _add_box(mesh: BoxMesh, mat: Material, center: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = center
	node.layers = WaterSurface.LAYER_NOT_REFLECTED
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


## Two triangles for the quad a-b-c-d, listed counter-clockwise as seen from
## the side the face should face (Godot's front faces wind clockwise).
func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v: Vector3 in [a, c, b, a, d, c]:
		st.add_vertex(v)
