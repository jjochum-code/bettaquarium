extends Node3D
## The room around the tank: a wall behind it, lit only by spill from the
## lamp and the glow of the water. It shows above the water line, where one
## looks through the glass over the water, and keeps the tank from ending
## against black.

const Tank := preload("res://tank.gd")
const WaterSurface := preload("res://water_surface.gd")
const WALL_SHADER := preload("res://shaders/wall.gdshader")

## The wall stands 10 cm behind the tank.
const WALL_GAP := 4.0


func _ready() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = WALL_SHADER
	mat.set_shader_parameter("lamp_position",
			Tank.interior().get_center() - Tank.light_direction() * Tank.LIGHT_DISTANCE)
	# Light thrown back up by the water and the sand leaves through the open top.
	mat.set_shader_parameter("glow_position", Vector3(0.0, Tank.SURFACE_Y + 0.5, 0.0))
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(120.0, 80.0)
	mesh.orientation = PlaneMesh.FACE_Z
	var wall := MeshInstance3D.new()
	wall.mesh = mesh
	wall.material_override = mat
	wall.position = Vector3(0.0, 20.0, -Tank.SIZE.z * 0.5 - WALL_GAP)
	wall.layers = WaterSurface.LAYER_NOT_REFLECTED
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wall)
