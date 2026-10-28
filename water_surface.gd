extends Node3D
## The water surface seen from below. At the shallow angles the camera looks
## up at it, all light is totally reflected: the surface is a wavy mirror of
## the water beneath. The mirror image comes from a second camera, reflected
## in the surface plane, rendering into a reduced-resolution viewport.

const SHADER := preload("res://shaders/water_surface.gdshader")

## Render layers that must not show up in the reflection: the surface itself
## and anything above the water.
const LAYER_SURFACE := 1 << 1
const LAYER_ABOVE_WATER := 1 << 2
const REFLECTION_SCALE := 0.5
## How far the surface reaches behind the fish; the fog has swallowed it by then.
const BACK_Z := -14.0

var height := 1.0

var _mesh := MeshInstance3D.new()
var _mat := ShaderMaterial.new()
var _viewport := SubViewport.new()
var _mirror_cam := Camera3D.new()


func _ready() -> void:
	_viewport.use_hdr_2d = true
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)
	_mirror_cam.cull_mask &= ~(LAYER_SURFACE | LAYER_ABOVE_WATER)
	_viewport.add_child(_mirror_cam)
	_mirror_cam.make_current()

	_mat.shader = SHADER
	_mat.set_shader_parameter("reflection", _viewport.get_texture())
	_mesh.mesh = PlaneMesh.new()
	_mesh.material_override = _mat
	_mesh.layers = LAYER_SURFACE
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)


## Resizes the mirror image and the surface to the view. The environment is
## copied without tonemapping and glow: the surface shows the mirror image in
## HDR, and the main camera applies both once.
func fit(view_size: Vector2, half_width: float, cam_dist: float, env: Environment) -> void:
	_viewport.size = Vector2i((view_size * REFLECTION_SCALE).round()).maxi(1)
	var mirror_env := env.duplicate() as Environment
	mirror_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	mirror_env.glow_enabled = false
	mirror_env.adjustment_enabled = false
	_mirror_cam.environment = mirror_env
	_mat.set_shader_parameter("fog_density", env.fog_density)

	var front_z := cam_dist + 2.0
	(_mesh.mesh as PlaneMesh).size = Vector2(half_width * 8.0 + 20.0, front_z - BACK_Z)
	_mesh.position = Vector3(0.0, height, (front_z + BACK_Z) * 0.5)


## Places the mirror camera at the main camera's reflection in the surface.
## Its image is the mirror image upside down, which the shader accounts for.
func follow(camera: Camera3D) -> void:
	var eye := camera.global_position
	eye.y = 2.0 * height - eye.y
	var forward := -camera.global_basis.z
	forward.y = -forward.y
	_mirror_cam.global_transform = Transform3D(Basis.looking_at(forward), eye)
	_mirror_cam.fov = camera.fov
	_mirror_cam.near = camera.near
	_mirror_cam.far = camera.far
	_mirror_cam.attributes = camera.attributes
