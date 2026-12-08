extends Node3D
## The room around the tank. By default a wall behind it, lit only by spill
## from the lamp and the glow of the water; it shows above the water line,
## where one looks through the glass over the water, and keeps the tank from
## ending against black. Or a neon-lit city apartment the tank stands in:
## walls all round, a floor the stand rests on, a ceiling, seen out of focus
## through the water once the film on the back pane is gone, and mirrored in
## the side panes.

const Tank := preload("res://tank.gd")
const WaterSurface := preload("res://water_surface.gd")
const WALL_SHADER := preload("res://shaders/wall.gdshader")
const APARTMENT_SHADER := preload("res://shaders/apartment.gdshader")

## The wall stands 10 cm behind the tank.
const WALL_GAP := 4.0
## The apartment: back wall a metre behind the tank, side walls 75 cm to
## either side, near enough to show beside the tank and in its side panes,
## the front wall behind the viewer, the floor under the stand.
const APARTMENT_GAP := 40.0
const APARTMENT_HALF_WIDTH := 30.0
const APARTMENT_FRONT := 55.0
const APARTMENT_CEILING := 34.0

## Which wall the apartment shader draws, see shaders/apartment.gdshader.
enum Face { BACK, LEFT, RIGHT, FLOOR, CEILING, FRONT }

var _wall := MeshInstance3D.new()
var _apartment := Node3D.new()


func _ready() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = WALL_SHADER
	mat.set_shader_parameter("lamp_position",
			Tank.interior().get_center() - Tank.light_direction() * Tank.LIGHT_DISTANCE)
	# Light thrown back up by the water and the sand leaves through the open top.
	mat.set_shader_parameter("glow_position", Vector3(0.0, Tank.SURFACE_Y + 0.5, 0.0))
	_wall.mesh = _quad(Vector2(120.0, 80.0))
	_wall.material_override = mat
	_wall.position = Vector3(0.0, 20.0, -Tank.SIZE.z * 0.5 - WALL_GAP)
	_wall.layers = WaterSurface.LAYER_NOT_REFLECTED
	_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wall)

	_apartment.visible = false
	add_child(_apartment)
	var back := -Tank.SIZE.z * 0.5 - APARTMENT_GAP
	var floor_y := -Tank.STAND_HEIGHT
	var width := APARTMENT_HALF_WIDTH * 2.0
	var height := APARTMENT_CEILING - floor_y
	var depth := APARTMENT_FRONT - back
	var mid_y := (APARTMENT_CEILING + floor_y) * 0.5
	var mid_z := (APARTMENT_FRONT + back) * 0.5
	_add_face(Face.BACK, Vector2(width, height), Vector3(0.0, mid_y, back), Vector3.ZERO)
	_add_face(Face.FRONT, Vector2(width, height), Vector3(0.0, mid_y, APARTMENT_FRONT), Vector3(0.0, 180.0, 0.0))
	_add_face(Face.LEFT, Vector2(depth, height), Vector3(-APARTMENT_HALF_WIDTH, mid_y, mid_z), Vector3(0.0, 90.0, 0.0))
	_add_face(Face.RIGHT, Vector2(depth, height), Vector3(APARTMENT_HALF_WIDTH, mid_y, mid_z), Vector3(0.0, -90.0, 0.0))
	_add_face(Face.FLOOR, Vector2(width, depth), Vector3(0.0, floor_y, mid_z), Vector3(-90.0, 0.0, 0.0))
	_add_face(Face.CEILING, Vector2(width, depth), Vector3(0.0, APARTMENT_CEILING, mid_z), Vector3(90.0, 0.0, 0.0))


func set_apartment(on: bool) -> void:
	_apartment.visible = on
	_wall.visible = not on


## Seen through the water the room belongs in the mirror images of the
## surface and the side panes; its shader keeps the part above the water out
## of the surface's.
func _add_face(face: Face, size: Vector2, center: Vector3, rotation_deg: Vector3) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = APARTMENT_SHADER
	mat.set_shader_parameter("face", face)
	var wall := MeshInstance3D.new()
	wall.mesh = _quad(size)
	wall.material_override = mat
	wall.position = center
	wall.rotation_degrees = rotation_deg
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_apartment.add_child(wall)


func _quad(size: Vector2) -> QuadMesh:
	var mesh := QuadMesh.new()
	mesh.size = size
	return mesh
