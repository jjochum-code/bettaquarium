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
## Seen only by the mirror camera: stand-ins for things it needs to see
## differently.
const LAYER_MIRROR_ONLY := 1 << 4
## Seen only by the reflection probe.
const LAYER_PROBE_ONLY := 1 << 5
const REFLECTION_SCALE := 0.75
## The mirror camera renders only the band of the screen where the surface
## shows, widened by this much on every side (in screen fractions): waves bend
## reflected rays past the band's edges. Rendering the whole screen wasted
## most of the pixels, and the thin surface band came out coarse and streaky.
const BAND_MARGIN := Vector2(0.06, 0.07)
## The mirror image's height as a share of the screen's, at REFLECTION_SCALE:
## room for the band in either view.
const BAND_SHARE := 0.55
## Where a reflected ray leaves everything the mirror camera can see, it runs
## off into murky water, not into black.
## About the colour just below the frosted film's top edge.
const DEEP_WATER := Color(0.012, 0.085, 0.125)
## The ripples blur the mirror image, so it needs no more pixels than this,
## however large the window.
const MAX_MIRROR_PIXELS := 720_000.0
## Rings spreading from where something touched the surface. The shader has
## room for this many at once; a new one replaces the oldest.
const MAX_RIPPLES := 4
const RIPPLE_LIFETIME := 3.0

var height := 1.0

var _area := Rect2()

var _mesh := MeshInstance3D.new()
var _mat := ShaderMaterial.new()
var _viewport := SubViewport.new()
var _mirror_cam := Camera3D.new()
## x, z, age in seconds, strength.
var _ripples := PackedVector4Array()


func _ready() -> void:
	_viewport.use_hdr_2d = true
	# Thin roots and leaf edges crawl in the mirror image without it.
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# The ripples blur the mirror image far more than shadows or depth of
	# field would show, so it is rendered without either.
	_viewport.positional_shadow_atlas_size = 0
	add_child(_viewport)
	_mirror_cam.cull_mask &= ~(LAYER_SURFACE | LAYER_NOT_REFLECTED | LAYER_PROBE_ONLY)
	_viewport.add_child(_mirror_cam)
	_mirror_cam.make_current()

	_mat.shader = SHADER
	_mat.set_shader_parameter("reflection", _viewport.get_texture())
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
	_area = area
	var plane := _mesh.mesh as PlaneMesh
	plane.size = area.size
	# Refraction at the front pane bends the surface's far edge into a curve.
	plane.subdivide_width = ceili(area.size.x / 0.8)
	plane.subdivide_depth = ceili(area.size.y / 0.8)
	_mesh.position = Vector3(area.get_center().x, height, area.get_center().y)


## Resizes the mirror image to the view. The environment is copied without
## tonemapping and glow: the surface shows the mirror image in HDR, and the
## main camera applies both once.
func fit(view_size: Vector2, env: Environment) -> void:
	var size := view_size * REFLECTION_SCALE * Vector2(1.0 + 2.0 * BAND_MARGIN.x, BAND_SHARE)
	size *= minf(1.0, sqrt(MAX_MIRROR_PIXELS / maxf(size.x * size.y, 1.0)))
	_viewport.size = Vector2i(size.round()).maxi(1)
	var mirror_env := env.duplicate() as Environment
	mirror_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	mirror_env.glow_enabled = false
	mirror_env.adjustment_enabled = false
	mirror_env.background_mode = Environment.BG_COLOR
	mirror_env.background_color = DEEP_WATER.linear_to_srgb()
	_mirror_cam.environment = mirror_env


## Places the mirror camera at the main camera's reflection in the surface.
## Its image is the mirror image upside down, which the shader accounts for.
func follow(camera: Camera3D) -> void:
	var eye := camera.global_position
	eye.y = 2.0 * height - eye.y
	var forward := -camera.global_basis.z
	forward.y = -forward.y
	_mirror_cam.global_transform = Transform3D(Basis.looking_at(forward), eye)
	# Both see the tank through the front pane (shaders/refraction.gdshaderinc).
	RenderingServer.global_shader_parameter_set("refraction_eye", camera.global_position)
	RenderingServer.global_shader_parameter_set("refraction_mirror_eye", eye)
	_mirror_cam.near = camera.near
	_mirror_cam.far = camera.far
	_frame_band(camera)


## Points the mirror camera's view at the band of the screen the surface
## covers, through an off-centre frustum, and tells the shader which part of
## the screen the mirror image spans. Screen fractions run 0 to 1, top down.
func _frame_band(camera: Camera3D) -> void:
	var view := camera.get_viewport().get_visible_rect().size
	var band := Rect2(0.0, 0.0, 1.0, 1.0)
	var corners: Array[Vector3] = []
	for x: float in [_area.position.x, _area.end.x]:
		for z: float in [_area.position.y, _area.end.y]:
			corners.append(Vector3(x, height, z))
	var visible := corners.all(func(c: Vector3) -> bool: return not camera.is_position_behind(c))
	if visible and view.x > 0.0 and view.y > 0.0:
		var lo := Vector2(INF, INF)
		var hi := -lo
		for c in corners:
			var at := camera.unproject_position(c) / view
			lo = lo.min(at)
			hi = hi.max(at)
		# The front corners lie far off screen in the close-up; only the part
		# on screen needs mirror pixels.
		var on_screen := Rect2(lo, hi - lo).intersection(Rect2(0.0, 0.0, 1.0, 1.0))
		if on_screen.has_area():
			band = on_screen
	band = band.grow_individual(BAND_MARGIN.x, BAND_MARGIN.y, BAND_MARGIN.x, BAND_MARGIN.y)

	# On the near plane, in the mirror camera's frame: x as on screen, y up,
	# and the mirror image upside down, so screen fraction v sits at (2v - 1).
	var half_h := camera.near * tan(deg_to_rad(camera.fov * 0.5))
	var half_w := half_h * view.x / maxf(view.y, 1.0)
	var x0 := (2.0 * band.position.x - 1.0) * half_w
	var x1 := (2.0 * band.end.x - 1.0) * half_w
	var y0 := (2.0 * band.position.y - 1.0) * half_h
	var y1 := (2.0 * band.end.y - 1.0) * half_h
	# The frustum takes its shape from the mirror image's fixed size: tall
	# enough for the band, and wide enough.
	var image := Vector2(_viewport.size)
	var aspect := image.x / maxf(image.y, 1.0)
	var height_near := maxf(y1 - y0, (x1 - x0) / aspect)
	var center := Vector2((x0 + x1) * 0.5, (y0 + y1) * 0.5)
	_mirror_cam.projection = Camera3D.PROJECTION_FRUSTUM
	_mirror_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_mirror_cam.size = height_near
	_mirror_cam.frustum_offset = center
	var covered := Rect2(center - Vector2(height_near * aspect, height_near) * 0.5,
			Vector2(height_near * aspect, height_near))
	var u0 := (covered.position.x / half_w + 1.0) * 0.5
	var u1 := (covered.end.x / half_w + 1.0) * 0.5
	var v0 := (covered.position.y / half_h + 1.0) * 0.5
	var v1 := (covered.end.y / half_h + 1.0) * 0.5
	_mat.set_shader_parameter("mirror_rect", Vector4(u0, v0, u1, v1))
