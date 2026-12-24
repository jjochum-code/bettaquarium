extends Node3D
## Zebra nerite snails (Neritina), the usual tank mates of a betta: young
## ones of about 8 mm, a low-spired shell with dark zigzag stripes, grazing their way over
## sand and glass at a few centimetres a minute. They crawl over the inside
## of the tank as one rounded surface (sand and panes, corners filleted), so
## they climb the panes and come down again without a seam. On the front
## pane one sees the sole from below, with its muscle waves and the rasping
## mouth. A fish that comes too close makes them pull in and shut the
## operculum.

const Tank := preload("res://tank.gd")
const Snail := preload("res://snail.gd")

const SHELL_LENGTH := Vector2(0.29, 0.35)

## Pattern per snail: base colour, stripe colour, pattern (0 zebra, 1 tiger,
## 2 plain olive with dark bands).
const LOOKS: Array[Array] = [
	[Color(0.5, 0.4, 0.14), Color(0.06, 0.05, 0.025), 0.0],
	[Color(0.46, 0.34, 0.12), Color(0.08, 0.05, 0.025), 1.0],
	[Color(0.27, 0.27, 0.12), Color(0.07, 0.07, 0.035), 2.0],
]

## Set before the node enters the tree.
var fish: Node3D
var obstacle_centers := PackedVector3Array()
var obstacle_radii := PackedVector3Array()

var _snails: Array[Snail] = []


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var water := Tank.interior()
	# One on the front pane, one on the sand in front, one high on the back pane.
	var starts: Array[Array] = [
		[Vector3(-1.6, 3.4, water.end.z), Vector3(0.6, -1.0, 0.0)],
		[Vector3(2.6, 0.0, 2.4), Vector3(-1.0, 0.0, 0.3)],
		[Vector3(-0.8, 5.5, water.position.z), Vector3(1.0, 0.4, 0.0)],
	]
	for i in starts.size():
		var snail := Snail.new()
		snail.group = self
		snail.length = rng.randf_range(SHELL_LENGTH.x, SHELL_LENGTH.y)
		snail.look = LOOKS[i]
		snail.rng.seed = rng.randi()
		add_child(snail)
		snail.place(starts[i][0], starts[i][1])
		_snails.append(snail)


func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	for snail in _snails:
		snail.update(delta, _snails)


## Where the snails are, for the fish to steer around.
func positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for snail in _snails:
		out.append(snail.shell_center())
	return out


## Each snail's shell centre and the normal of the surface it is on.
func spots() -> Array:
	var out := []
	for snail in _snails:
		out.append([snail.shell_center(), snail.global_basis.y])
	return out


## A snail under a screen click pulls in. Returns whether one was hit.
func poke(ray_hit: Callable) -> bool:
	for snail in _snails:
		if ray_hit.call(snail.shell_center(), snail.length * 0.6):
			snail.withdraw()
			return true
	return false
