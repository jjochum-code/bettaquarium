extends SceneTree
## Measures render cost per frame in both views: GPU and CPU time of the main
## view and of the water surface's mirror view, plus draw calls.
## Usage: godot --path . -s tools/benchmark.gd [-- fullscreen] [switches]
## Switches turn one part off to see what it costs: nomirror, novolfog,
## nospotshadow, noshafts, nomsaa, noparticles, noglow, norock, nofish.
## Without VSync (a temporary override.cfg) the frame time is the real cost.
## Where VSync cannot be turned off, run it in movie mode
## (--write-movie <file>.avi --fixed-fps 60): frames then come as fast as they
## render, and "wall ms" is the real cost plus a fixed share for encoding.

const WARMUP := 2.0
const MEASURE := 5.0

var _main: Node
var _time := 0.0
var _phase := 0
var _samples: Dictionary = {}
var _last_usec := 0


func _init() -> void:
	_main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child.call_deferred(_main)
	_setup.call_deferred()


func _setup() -> void:
	if OS.get_cmdline_user_args().has("fullscreen"):
		root.mode = Window.MODE_FULLSCREEN
	print("screen scale %.1f" % DisplayServer.screen_get_scale())
	for arg in OS.get_cmdline_user_args():
		_apply_switch(arg)

	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	RenderingServer.viewport_set_measure_render_time(_main._surface._viewport.get_viewport_rid(), true)


func _process(delta: float) -> bool:
	_time += delta
	var now := Time.get_ticks_usec()
	var wall := (now - _last_usec) / 1000.0
	_last_usec = now
	var view_name := "close" if _phase == 0 else "tank"
	if _time > WARMUP:
		_add(view_name + " main gpu", RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		_add(view_name + " main cpu", RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
		var mirror := _main._surface._viewport.get_viewport_rid() as RID
		_add(view_name + " mirror gpu", RenderingServer.viewport_get_measured_render_time_gpu(mirror))
		_add(view_name + " mirror cpu", RenderingServer.viewport_get_measured_render_time_cpu(mirror))
		_add(view_name + " draw calls", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		_add(view_name + " frame ms", delta * 1000.0)
		_add(view_name + " wall ms", wall)
	if _time > WARMUP + MEASURE:
		_time = 0.0
		_phase += 1
		if _phase == 1:
			_main._view = _main.View.TANK
			_main._apply_swim_area()
		else:
			_report()
			return true
	return false


func _apply_switch(switch: String) -> void:
	match switch:
		"nomirror":
			_main._surface._viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		"novolfog":
			_main._env.volumetric_fog_enabled = false
		"nospotshadow":
			for light in _find(_main, "SpotLight3D"):
				light.shadow_enabled = false
		"noshafts":
			for mesh in _find(_main, "MeshInstance3D"):
				if mesh.mesh is QuadMesh:
					mesh.visible = false
		"nomsaa":
			root.msaa_3d = Viewport.MSAA_DISABLED
		"noparticles":
			for p in _find(_main, "GPUParticles3D"):
				p.visible = false
		"noglow":
			_main._env.glow_enabled = false
		"norock":
			for mesh in _find(_main, "MeshInstance3D"):
				if mesh.get_script() == preload("res://rock.gd"):
					mesh.visible = false
		"nofish":
			_main._fish.visible = false


func _find(node: Node, type: String) -> Array[Node]:
	var found: Array[Node] = []
	if node.is_class(type):
		found.append(node)
	for child in node.get_children():
		found.append_array(_find(child, type))
	return found


func _add(key: String, value: float) -> void:
	if not _samples.has(key):
		_samples[key] = []
	_samples[key].append(value)


func _report() -> void:
	var size := root.get_viewport().get_visible_rect().size
	print("window %dx%d, render scale %.2f, mirror %s" % [size.x, size.y,
			root.get_viewport().scaling_3d_scale, _main._surface._viewport.size])
	for key: String in _samples:
		var values: Array = _samples[key]
		values.sort()
		var total := 0.0
		for v: float in values:
			total += v
		print("%-20s avg %6.2f   p95 %6.2f" % [key, total / values.size(), values[int(values.size() * 0.95)]])
