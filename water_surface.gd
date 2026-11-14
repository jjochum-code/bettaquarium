extends Node3D
## The water surface seen from below. At the shallow angles the camera looks
## up at it, all light is totally reflected: the surface is a wavy mirror of
## the water beneath. The mirror image comes from a second camera, reflected
## in the surface plane, rendering into a reduced-resolution viewport.

const SHADER := preload("res://shaders/water_surface.gdshader")

## Render layers that must not show up in the reflection: the surface itself,
## and things above the water or outside it (the tank, falling food).
const LAYER_SURFACE := 1 << 1
const LAYER_NOT_REFLECTED := 1 << 2
const REFLECTION_SCALE := 0.5
## The mirror camera sees this much more than the main camera: waves bend
## reflected rays past the edges of the main view.
const MIRROR_OVERSCAN := 1.35
## The ripples blur the mirror image, so it needs no more pixels than this,
## however large the window.
const MAX_MIRROR_PIXELS := 720_000.0
## Rings spreading from where something touched the surface. The shader has
## room for this many at once; a new one replaces the oldest.
const MAX_RIPPLES := 4
const RIPPLE_LIFETIME := 3.0

var height := 1.0

var _mesh := MeshInstance3D.new()
var _mat := ShaderMaterial.new()
var _viewport := SubViewport.new()
var _mirror_cam := Camera3D.new()
## x, z, age in seconds, strength.
var _ripples := PackedVector4Array()


func _ready() -> void:
	_viewport.use_hdr_2d = true
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# The ripples blur the mirror image far more than shadows or depth of
	# field would show, so it is rendered without either.
	_viewport.positional_shadow_atlas_size = 0
	add_child(_viewport)
	_mirror_cam.cull_mask &= ~(LAYER_SURFACE | LAYER_NOT_REFLECTED)
	_viewport.add_child(_mirror_cam)
	_mirror_cam.make_current()

	_mat.shader = SHADER
	_mat.set_shader_parameter("reflection", _viewport.get_texture())
	_mat.set_shader_parameter("overscan", MIRROR_OVERSCAN)
	_mesh.mesh = PlaneMesh.new()
	_mesh.material_override = _mat
	_mesh.layers = LAYER_SURFACE
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)


func _process(delta: float) -> void:
	for i in range(_ripples.size() - 1, -1, -1):
		_ripples[i].z += delta
		if _ripples[i].z > RIPPLE_LIFETIME:
			_ripples.remove_at(i)
	var padded := _ripples.duplicate()
	padded.resize(MAX_RIPPLES)
	_mat.set_shader_parameter("ripples", padded)


## Starts a ring of ripples where something touched the surface. Strength 1
## is a fish taking a gulp of air.
func add_ripple(at: Vector3, strength := 1.0) -> void:
	if _ripples.size() >= MAX_RIPPLES:
		_ripples.remove_at(0)
	_ripples.append(Vector4(at.x, at.z, 0.0, strength))


## Spans the surface over the water, given as an xz rectangle.
func set_extent(area: Rect2) -> void:
	(_mesh.mesh as PlaneMesh).size = area.size
	_mesh.position = Vector3(area.get_center().x, height, area.get_center().y)


## Resizes the mirror image to the view. The environment is copied without
## tonemapping and glow: the surface shows the mirror image in HDR, and the
## main camera applies both once.
func fit(view_size: Vector2, env: Environment) -> void:
	var size := view_size * REFLECTION_SCALE * MIRROR_OVERSCAN
	size *= minf(1.0, sqrt(MAX_MIRROR_PIXELS / maxf(size.x * size.y, 1.0)))
	_viewport.size = Vector2i(size.round()).maxi(1)
	var mirror_env := env.duplicate() as Environment
	mirror_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	mirror_env.glow_enabled = false
	mirror_env.adjustment_enabled = false
	_mirror_cam.environment = mirror_env


## Places the mirror camera at the main camera's reflection in the surface.
## Its image is the mirror image upside down, which the shader accounts for.
func follow(camera: Camera3D) -> void:
	var eye := camera.global_position
	eye.y = 2.0 * height - eye.y
	var forward := -camera.global_basis.z
	forward.y = -forward.y
	_mirror_cam.global_transform = Transform3D(Basis.looking_at(forward), eye)
	var half_fov := deg_to_rad(camera.fov * 0.5)
	_mirror_cam.fov = rad_to_deg(2.0 * atan(tan(half_fov) * MIRROR_OVERSCAN))
	_mirror_cam.near = camera.near
	_mirror_cam.far = camera.far
