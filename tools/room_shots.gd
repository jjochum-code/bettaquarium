extends SceneTree
## Screenshots of the room: the close view at 9 s, the tank view at 13 s.
## Usage: godot --path . -s tools/room_shots.gd -- <out_dir> [apartment]

var _main: Node
var _out := ""
var _apartment := false
var _time := 0.0
var _step := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "."
	_apartment = args.has("apartment")
	_main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child.call_deferred(_main)


func _process(delta: float) -> bool:
	_time += delta
	if not _main.is_inside_tree():
		return false
	match _step:
		0:
			if _time > 1.0:
				if _apartment:
					_main._set_apartment(true)
				_step = 1
		1:
			if _time > 9.0:
				_save.call_deferred("close")
				_step = 2
		2:
			if _time > 9.5:
				_main._view = _main.View.TANK
				_main._apply_swim_area()
				_step = 3
		3:
			if _time > 13.0:
				_save.call_deferred("tank")
				_step = 4
		4:
			return _time > 13.5
	return false


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_out, name])
