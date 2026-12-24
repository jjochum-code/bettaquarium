extends Node3D
## Builds the whole scene in code: the tank, environment, lights, light shafts,
## drifting particles, the fish and the camera.
## Keys: V view, F food, C next palette, 2 random look, Cmd+F / F11 fullscreen, Esc quit (asks first).
## Clicking the fish startles it; holding the button down in front of it is a
## finger on the glass, which it flares at. H shows the keys again, P the
## plants, I the frame rate.

const Betta := preload("res://betta.gd")
const Decor := preload("res://decor.gd")
const Bubbles := preload("res://bubbles.gd")
const Food := preload("res://food.gd")
const Rock := preload("res://rock.gd")
const Pebbles := preload("res://pebbles.gd")
const Snails := preload("res://snails.gd")
const Room := preload("res://room.gd")
const Tank := preload("res://tank.gd")
const PLAIN_SHADER := preload("res://shaders/plain.gdshader")
const WaterSurface := preload("res://water_surface.gd")
const MOTES_SHADER := preload("res://shaders/motes.gdshader")
const LENS_SHADER := preload("res://shaders/lens.gdshader")

## CLOSE: the fish life-size, seen through the front pane just below the
## surface. TANK: the whole aquarium in the dark room.
enum View { CLOSE, TANK }

const FOV := 36.0
const VIEW_TRANSITION_TIME := 1.5

# In the close view the fish is drawn life-size: the camera distance follows
# the window size and the screen's pixel density, so a bigger window shows
# more water, not a bigger fish.
const FISH_LENGTH_CM := 4.3
const FISH_LENGTH_UNITS := 1.7
const FALLBACK_DPI := 160.0
## Height of the water surface in the close view, at the fish's depth, as a
## fraction of the half height above the centre.
const SURFACE_IN_VIEW := 0.36
## The close view keeps the fish in a slab this far behind the front pane.
const CLOSE_DEPTH_BEHIND_GLASS := 2.2
const CLOSE_HALF_DEPTH := 1.3
## Room the fins need around the fish's centre.
const FIN_ROOM_TOP := 0.45
const FIN_ROOM_BOTTOM := 0.6
const FIN_ROOM_SIDE := 1.1

## Above this many pixels the 3D scene renders at a lower resolution and is
## upscaled. At this budget a fullscreen Retina display renders in about 13 ms
## on an M3 MacBook Air, safely inside 60 fps.
const PIXEL_BUDGET := 2_600_000.0
const MIN_RENDER_SCALE := 0.6

## The tank view fits the front pane into the window, from just above the sand
## line to the top edge, so the tank fills the screen.
const TANK_FRAME_BOTTOM := 0.6
const TANK_FRAME_TOP := Tank.SIZE.y + 0.2
## Eye height below the water line, about mid-tank as one looks at an
## aquarium: the surface shows as a mirror band.
const TANK_EYE_BELOW_SURFACE := 4.0

## At the start the title and the keys fade in over the live tank, stay a
## while, then fade out; H brings the keys back.
const HELP_TIME := 9.0
const TITLE := "Bettaquarium"
const RIM_COLOR := Color(0.5, 0.8, 1.0)
const AMBIENT := Color(0.05, 0.25, 0.35)
const APARTMENT_RIM_COLOR := Color(0.7, 0.5, 1.0)
const APARTMENT_AMBIENT := Color(0.05, 0.12, 0.26)

## A press held this long is a finger on the glass, not a tap.
const HOLD_TIME := 0.35
const HELP_FADE := 1.5
const FADE_IN := 1.2
const HELP := [
	["V", "Close-up / whole tank"],
	["F", "Drop food"],
	["Click", "Startle the fish or a snail"],
	["Hold click", "Finger on the glass"],
	["C", "Next colour"],
	["2", "Random look"],
	["Cmd+F", "Fullscreen on / off"],
	["B", "Plain room / neon apartment"],
	["P", "Plants on / off"],
	["R", "Refraction at the glass on / off"],
	["I", "Frame rate on / off"],
	["H", "Show these keys"],
	["Esc", "Quit (asks first)"],
]

var _fish: Betta
var _surface: WaterSurface
var _bubbles: Bubbles
var _room := Room.new()
var _tank := Tank.new()
var _apartment := false
var _decor := Decor.new()
var _snails := Snails.new()
var _obstacle_timer := 0.0
var _rim: DirectionalLight3D
var _camera: Camera3D
var _env: Environment
var _time := 0.0

var _view := View.CLOSE
## 0 = close view, 1 = tank view; eased in between.
var _view_blend := 0.0
var _cam_focus := Vector3.ZERO

# Close view framing, from _fit_view().
var _close_dist := 4.6
## Seen through the front pane, the water looks shallower (shaders/refraction.gdshaderinc).
var _refraction := true
var _close_half_view := Vector2(3.0, 1.5)
var _close_center := Vector3.ZERO
var _tank_dist := 25.0

var _help: PanelContainer
var _help_time := HELP_TIME
## Time since the keys were (re)shown, for the fade-in.
var _help_age := 0.0
var _title: Label
## The quit question over a dimmed picture; it also keeps clicks off the fish.
var _quit_dialog: Control
var _fps: Label
var _fps_frames := 0
var _fps_time := 0.0
## How long the mouse button has been held, or below zero when it is up.
var _press_time := -1.0
var _press_at := Vector2.ZERO


func _ready() -> void:
	add_child(_room)
	add_child(_tank)
	var rock := Rock.new()
	add_child(rock)
	_decor.rock = rock
	add_child(_decor)
	add_child(Pebbles.new())
	_build_environment()
	_build_lights()
	_build_shafts()
	_build_particles()

	_surface = WaterSurface.new()
	_surface.height = Tank.SURFACE_Y
	add_child(_surface)
	var water := Tank.interior()
	_surface.set_extent(Rect2(water.position.x, water.position.z, water.size.x, water.size.z))
	RenderingServer.global_shader_parameter_set("water_surface_y", Tank.SURFACE_Y)

	_bubbles = Bubbles.new()
	add_child(_bubbles)

	_fish = Betta.new()
	add_child(_fish)
	_set_layers(_fish, Tank.LAYER_DYNAMIC)
	_fish.surface_y = Tank.SURFACE_Y
	# Going up for air takes the fish closer to the surface than it swims.
	# Down to the sand too, which the fish keeps above itself (floor_height).
	var bounds := Tank.swim_area(0.15, FIN_ROOM_BOTTOM, FIN_ROOM_SIDE)
	var bottom := Tank.GLASS + Tank.SAND_FRONT
	bounds = AABB(Vector3(bounds.position.x, bottom, bounds.position.z),
			Vector3(bounds.size.x, bounds.end.y - bottom, bounds.size.z))
	_fish.set_bounds(bounds)
	_fish.glass_z = Tank.interior().end.z
	_fish.floor_height = Callable(Tank, "sand_height")
	_fish.pecked.connect(_sand_puff)
	_snails.fish = _fish
	_fish.snails = _snails.spots
	_snails.obstacle_centers = _decor.obstacle_centers
	_snails.obstacle_radii = _decor.obstacle_radii
	add_child(_snails)
	_update_obstacles()
	_fish.gulped.connect(func(at: Vector3) -> void: _surface.add_ripple(at, 1.0))
	_fish.exhaled.connect(func(at: Vector3) -> void: _bubbles.release(at, 0.022))
	_build_camera()
	_build_lens()
	_build_help()
	_build_title()
	_build_fps()
	_build_quit_dialog()
	get_viewport().size_changed.connect(_fit_view)
	_fit_view()
	_fish.position = _close_center
	_cam_focus = _close_center


func _process(delta: float) -> void:
	_time += delta
	# Plants give way to the fish (shaders/plant_motion.gdshaderinc).
	RenderingServer.global_shader_parameter_set("fish_position", _fish.position)
	# The snails move, slowly.
	_obstacle_timer -= delta
	if _obstacle_timer <= 0.0:
		_obstacle_timer = 2.0
		_update_obstacles()
	if _help_time > 0.0:
		_help_time -= delta
		_help_age += delta
		_help.modulate.a = _fade(_help_age, _help_time)
		_help.visible = _help_time > 0.0
	if _title.visible:
		_title.modulate.a = _fade(_time, HELP_TIME - _time)
		_title.visible = _time < HELP_TIME
	if _fps.visible:
		_count_frame(delta)
	if _press_time >= 0.0:
		_press_time += delta
		if _press_time >= HOLD_TIME:
			_hold_finger(_press_at)
	var target_blend := 1.0 if _view == View.TANK else 0.0
	_view_blend = move_toward(_view_blend, target_blend, delta / VIEW_TRANSITION_TIME)
	var w := smoothstep(0.0, 1.0, _view_blend)

	# The close view follows the fish only loosely, so it swims through the frame.
	var close_focus := _close_center + (_fish.position - _close_center) * Vector3(0.4, 0.4, 0.3)
	# Only a slight sway: turned further, the water line on the front pane
	# visibly tilts.
	# Through the glass the fish looks closer and larger than it is: step back
	# by that much, so it still shows life-size.
	var step_back := CLOSE_DEPTH_BEHIND_GLASS * (1.0 - 1.0 / Tank.WATER_IOR) if _refraction else 0.0
	var close_eye := _close_center + Vector3(sin(_time * 0.07) * 0.3,
			0.3 + sin(_time * 0.05) * 0.2, _close_dist + step_back)
	var front := Tank.SIZE.z * 0.5
	var tank_focus := Vector3(0.0, (TANK_FRAME_BOTTOM + TANK_FRAME_TOP) * 0.5, front)
	var tank_eye := Vector3(sin(_time * 0.05) * 0.3, Tank.SURFACE_Y - TANK_EYE_BELOW_SURFACE,
			front + _tank_dist)

	_cam_focus = _cam_focus.lerp(close_focus.lerp(tank_focus, w), 1.0 - exp(-delta * 1.2))
	_camera.position = close_eye.lerp(tank_eye, w)
	_camera.look_at(_cam_focus)
	_surface.follow(_camera)


func _fit_view() -> void:
	var size := get_viewport().get_visible_rect().size
	var tan_half := tan(deg_to_rad(FOV * 0.5))
	var aspect := size.x / maxf(size.y, 1.0)

	var dpi := float(DisplayServer.screen_get_dpi(get_window().current_screen))
	if dpi < 50.0 or dpi > 800.0:
		dpi = FALLBACK_DPI
	var px_per_unit := FISH_LENGTH_CM / 2.54 * dpi / FISH_LENGTH_UNITS
	_close_half_view = size / px_per_unit * 0.5
	_close_dist = _close_half_view.y / tan_half
	_close_center.y = Tank.SURFACE_Y - SURFACE_IN_VIEW * _close_half_view.y
	_close_center.z = Tank.interior().end.z - CLOSE_DEPTH_BEHIND_GLASS

	var frame_half := Vector2(Tank.SIZE.x * 0.5, (TANK_FRAME_TOP - TANK_FRAME_BOTTOM) * 0.5)
	_tank_dist = maxf(frame_half.y / tan_half, frame_half.x / (tan_half * aspect))

	_fit_render_scale(size)
	# Readable at any window size, but never dominating the picture.
	_help.theme.default_font_size = roundi(clampf(size.y / 55.0, 12.0, 30.0))
	_fps.add_theme_font_size_override("font_size", _help.theme.default_font_size)
	_title.add_theme_font_size_override("font_size", roundi(clampf(size.y / 9.0, 40.0, 160.0)))
	_quit_dialog.theme.default_font_size = roundi(_help.theme.default_font_size * 1.5)
	_surface.fit(size, _env)
	_apply_swim_area()


func _fit_render_scale(size: Vector2) -> void:
	var viewport := get_viewport()
	var render_scale := clampf(sqrt(PIXEL_BUDGET / maxf(size.x * size.y, 1.0)), MIN_RENDER_SCALE, 1.0)
	viewport.scaling_3d_scale = render_scale
	if render_scale >= 1.0:
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	elif OS.get_name() == "macOS":
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_SPATIAL
	else:
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR


## The whole tank in the tank view. Close up, the part of it in view: centred
## on where the fish is now, so it does not have to cross the tank first.
func _apply_swim_area() -> void:
	var tank_area := Tank.swim_area(FIN_ROOM_TOP, FIN_ROOM_BOTTOM, FIN_ROOM_SIDE)
	if _view == View.TANK:
		_fish.set_swim_area(tank_area)
		return

	var reach := maxf(Tank.interior().size.x * 0.5 - _close_half_view.x, 0.0)
	_close_center.x = clampf(_fish.position.x, -reach, reach)
	var half_x := maxf(_close_half_view.x - FIN_ROOM_SIDE, 0.3)
	var lo := Vector3(_close_center.x - half_x, _close_center.y - _close_half_view.y + FIN_ROOM_BOTTOM,
			_close_center.z - CLOSE_HALF_DEPTH)
	var hi := Vector3(_close_center.x + half_x, Tank.SURFACE_Y - FIN_ROOM_TOP, _close_center.z + CLOSE_HALF_DEPTH)
	# A tiny window leaves no room for the fish at all.
	var close_area := tank_area
	if hi.x > lo.x and hi.y > lo.y and hi.z > lo.z:
		close_area = tank_area.intersection(AABB(lo, hi - lo))
	_fish.set_swim_area(close_area if close_area.has_volume() else tank_area)


func _unhandled_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.button_index == MOUSE_BUTTON_LEFT:
		if click.pressed:
			_press_time = 0.0
			_press_at = click.position
		else:
			if _press_time >= 0.0 and _press_time < HOLD_TIME:
				_poke(click.position)
			_press_time = -1.0
		return
	var motion := event as InputEventMouseMotion
	if motion != null:
		_press_at = motion.position
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if _quit_dialog.visible:
		match key.keycode:
			KEY_ESCAPE, KEY_N:
				_quit_dialog.visible = false
			KEY_Y, KEY_J, KEY_ENTER, KEY_KP_ENTER:
				get_tree().quit()
		get_viewport().set_input_as_handled()
		return
	var modified := key.meta_pressed or key.ctrl_pressed
	match key.keycode:
		KEY_F11:
			_toggle_fullscreen()
		KEY_F:
			if modified:
				_toggle_fullscreen()
			else:
				_drop_food()
		KEY_V:
			_view = View.TANK if _view == View.CLOSE else View.CLOSE
			_apply_swim_area()
		KEY_C:
			_fish.next_palette()
		KEY_2:
			_fish.randomize_look()
		KEY_H:
			if _help_time <= 0.0:
				_help_age = 0.0
			_help_time = HELP_TIME
		KEY_B:
			_set_apartment(not _apartment)
		KEY_R:
			_refraction = not _refraction
			RenderingServer.global_shader_parameter_set("refraction", 1.0 if _refraction else 0.0)
		KEY_P:
			_decor.visible = not _decor.visible
			_update_obstacles()
		KEY_I:
			_fps.visible = not _fps.visible
			_fps_frames = 0
			_fps_time = 0.0
		KEY_ESCAPE:
			_quit_dialog.visible = true
			(_quit_dialog.find_child("Yes", true, false) as Button).grab_focus()


## A click on the fish is a finger tapping the glass in front of it.
func _poke(at: Vector2) -> void:
	if _snails.poke(func(p: Vector3, radius: float) -> bool: return _hits(at, p, radius)):
		return
	# Where the fish shows up, bent at the front pane.
	var seen := _fish.position
	if _refraction:
		seen = Tank.apparent_position(seen, _camera.global_position)
	if _camera.is_position_behind(seen):
		return
	var dist := _camera.global_position.distance_to(seen)
	var px_per_unit := get_viewport().get_visible_rect().size.y / (2.0 * dist * tan(deg_to_rad(FOV * 0.5)))
	# About the fish's half length, fins included.
	if at.distance_to(_camera.unproject_position(seen)) > 0.9 * px_per_unit:
		return
	_fish.startle(_camera.project_position(at, dist))


## Whether a click lands within radius of a point in the water, as seen
## through the front pane.
func _hits(at: Vector2, p: Vector3, radius: float) -> bool:
	if _refraction:
		p = Tank.apparent_position(p, _camera.global_position)
	if _camera.is_position_behind(p):
		return false
	var dist := _camera.global_position.distance_to(p)
	var px_per_unit := get_viewport().get_visible_rect().size.y / (2.0 * dist * tan(deg_to_rad(FOV * 0.5)))
	return at.distance_to(_camera.unproject_position(p)) < maxf(radius * px_per_unit, 12.0)


## The stone, and with the plants shown the driftwood and the denser plants,
## each widened by the room the fins need.
func _update_obstacles() -> void:
	var centers := PackedVector3Array([Rock.center()])
	var radii := PackedVector3Array([Rock.extents()])
	if _decor.visible:
		centers.append_array(_decor.obstacle_centers)
		radii.append_array(_decor.obstacle_radii)
	for i in radii.size():
		radii[i] += Vector3.ONE * FIN_ROOM_SIDE * 0.6
	# Snails only need the fish's body kept off them; its fins may brush past.
	for at in _snails.positions():
		centers.append(at)
		radii.append(Vector3.ONE * 0.45)
	_fish.set_obstacles(centers, radii)


## In the apartment the back light is the window's: city neon, violet and
## pink, and the room around is lit the same way.
func _set_apartment(on: bool) -> void:
	_apartment = on
	_room.set_apartment(on)
	_tank.show_backdrop(not on)
	_rim.light_color = APARTMENT_RIM_COLOR if on else RIM_COLOR
	_env.ambient_light_color = APARTMENT_AMBIENT if on else AMBIENT
	# The mirror image renders with its own copy of the environment.
	_surface.fit(get_viewport().get_visible_rect().size, _env)


## A finger held against the front pane: the fish comes over and flares at it,
## if it is not too far away.
func _hold_finger(at: Vector2) -> void:
	var glass := Plane(Vector3.BACK, Tank.interior().end.z)
	var hit: Variant = glass.intersects_ray(_camera.project_ray_origin(at), _camera.project_ray_normal(at))
	if hit != null and (hit as Vector3).distance_to(_fish.position) < 5.0:
		_fish.flare_at(hit)


## A little cloud of sand where the fish struck it.
func _sand_puff(at: Vector3) -> void:
	var grain := SphereMesh.new()
	grain.radius = 0.006
	grain.height = 0.012
	grain.radial_segments = 4
	grain.rings = 2
	var mat := ShaderMaterial.new()
	mat.shader = PLAIN_SHADER
	mat.set_shader_parameter("albedo", Color(0.55, 0.5, 0.4))
	mat.set_shader_parameter("roughness", 0.9)
	grain.material = mat
	var puff := CPUParticles3D.new()
	puff.mesh = grain
	puff.one_shot = true
	puff.amount = 14
	puff.lifetime = 1.6
	puff.explosiveness = 0.9
	puff.direction = Vector3.UP
	puff.spread = 70.0
	puff.initial_velocity_min = 0.05
	puff.initial_velocity_max = 0.25
	puff.gravity = Vector3(0.0, -0.12, 0.0)
	puff.damping_min = 0.3
	puff.damping_max = 0.6
	puff.position = at
	puff.layers = Tank.LAYER_DYNAMIC
	add_child(puff)
	puff.emitting = true
	get_tree().create_timer(puff.lifetime + 0.2).timeout.connect(puff.queue_free)


func _toggle_fullscreen() -> void:
	var window := get_window()
	if window.mode == Window.MODE_FULLSCREEN:
		window.mode = Window.MODE_WINDOWED
	else:
		window.mode = Window.MODE_FULLSCREEN


## Drops a pellet in from above, somewhere over the fish's swimming area.
func _drop_food() -> void:
	var area := _fish.swim_area()
	var pellet := Food.new()
	pellet.surface_y = Tank.SURFACE_Y
	pellet.bottom_y = Tank.GLASS + Tank.SAND_FRONT
	pellet.position = Vector3(randf_range(area.position.x, area.end.x), Tank.SURFACE_Y + 0.4,
			randf_range(area.position.z, area.end.z))
	pellet.landed.connect(func() -> void: _surface.add_ripple(pellet.position, 0.5))
	add_child(pellet)


func _build_environment() -> void:
	var env := Environment.new()
	_env = env
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = AMBIENT
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0

	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.15
	env.glow_hdr_threshold = 0.8
	# A specular hit can be hundreds of times brighter than its surroundings for
	# a frame. Uncapped, the glow turns it into a white disc.
	env.glow_hdr_luminance_cap = 2.5
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN

	# The murk is a fog volume inside the tank (see tank.gd); the room is clear.
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0
	env.volumetric_fog_emission = Color.BLACK
	env.volumetric_fog_ambient_inject = 0.0
	env.volumetric_fog_anisotropy = 0.6
	env.volumetric_fog_length = 60.0

	env.adjustment_enabled = true
	env.adjustment_saturation = 1.15
	env.adjustment_contrast = 1.08

	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)


## Soft fill from the lamp's direction and a back light; the lamp (tank.gd)
## is the key light.
func _build_lights() -> void:
	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(Tank.light_direction())
	sun.light_color = Color(0.8, 1.0, 0.95)
	sun.light_energy = 0.45
	sun.light_volumetric_fog_energy = 0.0
	sun.light_specular = 0.3
	add_child(sun)

	# Back light towards the camera, so the fins glow through.
	_rim = DirectionalLight3D.new()
	_rim.rotation_degrees = Vector3(-20.0, 180.0, 0.0)
	_rim.light_color = RIM_COLOR
	_rim.light_energy = 1.2
	_rim.light_volumetric_fog_energy = 0.0
	_rim.light_specular = 0.3
	add_child(_rim)


## Light beams: additive sheets hanging from the surface, leaning with the
## light and staggered in depth so the fish swims in front of some and behind others.
func _build_shafts() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/shafts.gdshader")
	var water := Tank.interior()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var count := 14
	for i in count:
		var quad := QuadMesh.new()
		quad.size = Vector2(rng.randf_range(1.5, 3.5), water.size.y + 1.0)
		quad.material = mat
		var sheet := MeshInstance3D.new()
		sheet.mesh = quad
		sheet.rotation.z = -Tank.LIGHT_ANGLE_IN_WATER + rng.randf_range(-0.04, 0.04)
		# Hang the sheet so its lower top corner touches the surface; the shader
		# cuts off what sticks out above.
		var lean := sheet.rotation.z
		var y := Tank.SURFACE_Y - quad.size.y * 0.5 * cos(lean) + quad.size.x * 0.5 * absf(sin(lean))
		var z := lerpf(water.position.z + 0.5, water.end.z - 0.5, float(i) / (count - 1))
		sheet.position = Vector3(rng.randf_range(water.position.x + 1.5, water.end.x - 1.5), y, z)
		sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sheet)


func _build_particles() -> void:
	var water := Tank.interior()
	var mat := ShaderMaterial.new()
	mat.shader = MOTES_SHADER
	mat.set_shader_parameter("water_min", water.position)
	mat.set_shader_parameter("water_max", water.end)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.03, 0.03)
	quad.material = mat

	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = water.size * 0.5 - Vector3.ONE * 0.2
	process.gravity = Vector3(0.0, -0.01, 0.0)
	process.spread = 180.0
	process.initial_velocity_min = 0.02
	process.initial_velocity_max = 0.08
	process.scale_min = 0.4
	process.scale_max = 1.6
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.15
	process.turbulence_noise_scale = 2.0

	var motes := GPUParticles3D.new()
	motes.layers = Tank.LAYER_DYNAMIC
	motes.position = water.get_center()
	motes.amount = 600
	motes.lifetime = 24.0
	motes.preprocess = 24.0
	motes.visibility_aabb = AABB(-water.size * 0.5, water.size)
	motes.process_material = process
	motes.draw_pass_1 = quad
	add_child(motes)


func _set_layers(node: Node, layers: int) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = layers
	for child in node.get_children():
		_set_layers(child, layers)


## Vignette, colour fringes and grain over the finished picture, below the
## key list and the frame rate.
func _build_lens() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	var mat := ShaderMaterial.new()
	mat.shader = LENS_SHADER
	var rect := ColorRect.new()
	rect.material = mat
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(rect)


## Key list in the bottom-left corner. It lets clicks through to the fish.
func _build_help() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.02, 0.03, 0.55)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(14.0)
	_help = PanelContainer.new()
	_help.theme = Theme.new()
	_help.add_theme_stylebox_override("panel", style)
	_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 4)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for entry: Array in HELP:
		for i in 2:
			var label := Label.new()
			label.text = entry[i]
			if OS.get_name() != "macOS":
				label.text = label.text.replace("Cmd+", "Ctrl+")
			label.modulate = Color(0.55, 0.9, 1.0) if i == 0 else Color(0.85, 0.9, 0.92)
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			grid.add_child(label)
	_help.add_child(grid)
	layer.add_child(_help)
	_help.anchor_top = 1.0
	_help.anchor_bottom = 1.0
	_help.offset_left = 20.0
	_help.offset_bottom = -20.0
	_help.grow_vertical = Control.GROW_DIRECTION_BEGIN


## Fades in over FADE_IN from age 0 and out over HELP_FADE as left runs out.
func _fade(age: float, left: float) -> float:
	return smoothstep(0.0, FADE_IN, age) * clampf(left / HELP_FADE, 0.0, 1.0)


## The name over the tank at the start, upper middle, letter-spaced and
## light, so the fish stays the subject.
func _build_title() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_title = Label.new()
	_title.text = TITLE
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_title.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0))
	_title.add_theme_color_override("font_shadow_color", Color(0.0, 0.05, 0.08, 0.6))
	_title.add_theme_constant_override("shadow_offset_x", 0)
	_title.add_theme_constant_override("shadow_offset_y", 2)
	_title.add_theme_constant_override("shadow_outline_size", 12)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Helvetica Neue", "Segoe UI", "Noto Sans", "DejaVu Sans"])
	font.font_weight = 300
	var spaced := FontVariation.new()
	spaced.base_font = font
	spaced.spacing_glyph = 6
	_title.add_theme_font_override("font", spaced)
	layer.add_child(_title)
	_title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_title.anchor_top = 0.1
	_title.anchor_bottom = 0.1


## Esc asks before quitting: Enter or Y quits, Esc or N goes back.
func _build_quit_dialog() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.03, 0.05, 0.85)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(26.0)
	_quit_dialog = ColorRect.new()
	(_quit_dialog as ColorRect).color = Color(0.0, 0.0, 0.0, 0.4)
	_quit_dialog.theme = Theme.new()
	_quit_dialog.visible = false
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_quit_dialog.add_child(centre)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	centre.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	var question := Label.new()
	question.text = "Quit %s?" % TITLE
	question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	question.modulate = Color(0.85, 0.9, 0.92)
	box.add_child(question)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 14)
	for answer: String in ["Yes", "No"]:
		var button := Button.new()
		button.name = answer
		button.text = answer
		button.custom_minimum_size.x = 140.0
		buttons.add_child(button)
	(buttons.get_node("Yes") as Button).pressed.connect(get_tree().quit)
	(buttons.get_node("No") as Button).pressed.connect(func() -> void: _quit_dialog.visible = false)
	box.add_child(buttons)
	panel.add_child(box)
	layer.add_child(_quit_dialog)
	_quit_dialog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Frames per second and the average frame time, top right. With VSync on it
## sits at the display's rate; the frame time shows whether there is room.
func _build_fps() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_fps = Label.new()
	_fps.visible = false
	_fps.modulate = Color(0.55, 0.9, 1.0)
	_fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fps)
	_fps.anchor_left = 1.0
	_fps.anchor_right = 1.0
	_fps.offset_right = -20.0
	_fps.offset_top = 16.0
	_fps.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_fps.text = "…"


## Averaged over half a second, so the numbers can be read.
func _count_frame(delta: float) -> void:
	_fps_frames += 1
	_fps_time += delta
	if _fps_time >= 0.5:
		_fps.text = "%d fps   %.1f ms" % [roundi(_fps_frames / _fps_time), _fps_time / _fps_frames * 1000.0]
		_fps_frames = 0
		_fps_time = 0.0


## No depth of field: at the subtle strength that suits the scene it was
## hardly visible, and it cost a fifth of the frame.
func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.fov = FOV
	_camera.cull_mask &= ~(WaterSurface.LAYER_MIRROR_ONLY | WaterSurface.LAYER_PROBE_ONLY)
	# The renderer looks up lights and the reflection probe per screen tile and
	# depth slice, 32 slices from here to far. Refraction moves things on
	# screen but not in that lookup, and where a slice ended inside the tank,
	# tiles lost the probe: black bars in the side panes. This far, the whole
	# tank lies within the first slice.
	_camera.far = 4000.0
	add_child(_camera)
	_camera.make_current()
