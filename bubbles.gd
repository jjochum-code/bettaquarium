extends MultiMeshInstance3D
## Single bubbles of air that rise through the water, wobbling a little, and
## burst at the surface: the spent air a betta lets out through its gills
## after a gulp.

const Tank := preload("res://tank.gd")
const SHADER := preload("res://shaders/bubble.gdshader")

const MAX_BUBBLES := 24
const RISE_SPEED := 1.1

## Position in xyz, radius in w.
var _rising := PackedVector4Array()


func _ready() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("light_direction", Tank.light_direction())
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 10
	sphere.rings = 5
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = sphere
	multimesh.instance_count = MAX_BUBBLES
	multimesh.visible_instance_count = 0
	material_override = mat
	layers = Tank.LAYER_DYNAMIC
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func release(from: Vector3, radius := 0.02) -> void:
	if _rising.size() < MAX_BUBBLES:
		_rising.append(Vector4(from.x, from.y, from.z, radius))


func _process(delta: float) -> void:
	for i in range(_rising.size() - 1, -1, -1):
		var b := _rising[i]
		b.y += RISE_SPEED * delta
		b.x += sin(b.y * 9.0 + i) * 0.15 * delta
		if b.y + b.w > Tank.SURFACE_Y:
			_rising.remove_at(i)
		else:
			_rising[i] = b
	multimesh.visible_instance_count = _rising.size()
	for i in _rising.size():
		var b := _rising[i]
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * b.w), Vector3(b.x, b.y, b.z)))
