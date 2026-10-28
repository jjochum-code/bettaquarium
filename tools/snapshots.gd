extends SceneTree
## Saves screenshots at fixed times, for looking at changes without watching.
## Usage: godot --path . -s tools/snapshots.gd -- <out_dir> [near_surface]
## With near_surface the fish is steered up to just below the water surface.

const TIMES := [2.0, 4.0, 6.0, 8.0]

var _main: Node
var _out := ""
var _near_surface := false
var _time := 0.0
var _shots := TIMES.duplicate()


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "."
	_near_surface = args.size() > 1 and args[1] == "near_surface"
	_main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child.call_deferred(_main)


func _process(delta: float) -> bool:
	_time += delta
	if _time > TIMES[-1] + 0.5:
		return true
	if _near_surface and _main.is_inside_tree():
		var fish: Node3D = _main._fish
		fish._target = Vector3(-fish._bounds.x if fish.position.x > 0.0 else fish._bounds.x,
				fish._bounds.y, 0.0)
		fish._state_time = 10.0
	if not _shots.is_empty() and _time >= _shots[0]:
		_shots.pop_front()
		_save.call_deferred(_time)
	return false


func _save(time: float) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/t%04.1f.png" % [_out, time])
