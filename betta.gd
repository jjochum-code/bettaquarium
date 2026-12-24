extends Node3D
## A single betta: procedural mesh, shader-driven swimming and a small
## state machine: cruise, hover, dart, feed, come up for air, bolt when
## startled, flare at rivals, rest, yawn, and pick at the sand.

const BettaMesh := preload("res://betta_mesh.gd")
const BettaMorphs := preload("res://betta_morphs.gd")
const Food := preload("res://food.gd")
const BODY_SHADER := preload("res://shaders/betta.gdshader")
const EYE_SHADER := preload("res://shaders/eye.gdshader")

## Emitted when the mouth breaks the surface to take a gulp of air.
signal gulped(at: Vector3)
## Spent air leaving through the gills after a gulp.
signal exhaled(at: Vector3)
## The mouth struck the sand while searching it for crumbs.
signal pecked(at: Vector3)

enum State { CRUISE, HOVER, DART, FEED, BREATHE, FLEE, FLARE, REST, YAWN, FORAGE, INSPECT }
## Approach, pause briefly to aim, lunge with the mouth opening, chew.
enum Feed { APPROACH, AIM, STRIKE, CHEW }
## Up to the surface, gulp air there, then back down.
enum Surfacing { RISE, AT_SURFACE, DIVE }
## Flaring, resting and foraging: get to the spot, then stay there.
enum Act { GO, DO }

## Tip of the snout, in fish space.
const MOUTH := Vector3(0.0, 0.045, -0.5)
## Mouth-to-pellet distance from which a lined-up fish strikes.
const STRIKE_DIST := 0.32
## Roughly the mouth's own width: as far as the suction of an opening mouth reaches.
const CAPTURE_DIST := 0.07
const STRIKE_SPEED := 1.3
const CHEW_TIME := 0.9
## A pellet has to be in the water this long before the fish notices it.
const NOTICE_TIME := 0.3

const EYE_RADIUS := 0.028
## How far an eye can turn away from its resting direction, in radians.
const EYE_RANGE := 0.25

## Bettas breathe air with their labyrinth organ as well as with their gills,
## but a resting fish only comes up every few minutes.
const BREATH_INTERVAL := Vector2(180.0, 360.0)
const GULP_TIME := 0.35
## The mouth stops this far below the surface: the lips just break it.
const LIPS_BELOW_SURFACE := 0.02

const FLEE_SPEED := 3.2
const FLEE_TIME := 1.1

## Bettas flare at their own reflection in the front pane as at a rival, now
## and then, and at a finger held against the glass.
const FLARE_TIME := Vector2(5.0, 9.0)
const MIRROR_COOLDOWN := Vector2(150.0, 300.0)
## Distance kept from the glass while flaring.
const FLARE_DISTANCE := 0.9
const REST_TIME := Vector2(10.0, 25.0)
const NIGHT_REST_TIME := Vector2(25.0, 50.0)
## After resting, flaring, foraging or yawning the fish just swims for a
## while: one special act after another left hardly any ordinary swimming.
const SPECIAL_PAUSE := Vector2(60.0, 120.0)
## Height of the fish's centre above what it lies on.
const BELLY := 0.17
## Swimming, the fish keeps this far above the sand so its fins clear it.
const CLEARANCE := 0.6
const YAWN_TIME := 1.4
## Picking at the sand: hover this high, head down, and strike a few times.
const FORAGE_HEIGHT := 0.45
const FORAGE_PITCH := -0.6
const PECKS := Vector2i(3, 6)
const PECK_EVERY := Vector2(1.0, 2.2)
const PECK_TIME := 0.8
const PECK_REACH := 0.26
## Snails: the fish swims over, looks at one closely with both eyes, its nose
## this far from the shell, and now and then nips at it, which makes it pull in.
const INSPECT_TIME := Vector2(5.0, 11.0)
const INSPECT_NOSE := 0.42
const NIP_TIME := 0.5
const NIP_REACH := 0.32
## For this long after a meal the fish searches the sand for crumbs.
const AFTER_MEAL := 60.0
## Holding a spot, the fish is drawn to it as by a critically damped spring.
const HOLD_STIFFNESS := 2.5
const HOLD_DAMPING := 3.2

const MAX_DELTA := 0.05
## Speed at which the swimming animation reaches full intensity.
const FULL_PACE_SPEED := 1.2
## The body follows the head's path: the tail still points the old way while
## the head swings round, so a turn curls the fish into a C instead of
## pivoting it stiffly. Swimming, the tail runs along the path in the time it
## takes to cover a body length; on the spot it swings round at TAIL_FOLLOW.
const BODY_LENGTH := 1.0
const TAIL_FOLLOW := 1.0
## Body curve per radian between head and tail heading.
const TURN_BEND := 1.1
## A fish turns stroke by stroke: each beat of the tail swings the head
## round, between beats it glides. Share of the turn rate that comes and goes
## with the beat.
const TURN_PULSE := 0.55


## Steering tuning for the current state, see _steering().
class Steering:
	var speed := 0.45
	var accel := 2.0
	var decel := 0.9
	var turn_rate := 0.9
	var turn_gain := 1.5
	## How quickly the turn rate follows its target.
	var turn_ease := 1.6
	## Speed factor during a full about-turn.
	var tight_turn_speed := 0.5
	var pitch_rate := 0.7
	var max_pitch := 0.75
	## Amplitude of the rising and falling path towards the target.
	var wander := 0.3


## Damped spring the fin tips hang on, so they overshoot and swing.
class Spring:
	var value := Vector3.ZERO
	var _velocity := Vector3.ZERO
	var _stiffness: float
	var _damping: float

	func _init(stiffness: float, damping: float) -> void:
		_stiffness = stiffness
		_damping = damping

	func update(target: Vector3, delta: float) -> Vector3:
		_velocity += ((target - value) * _stiffness - _velocity * _damping) * delta
		value += _velocity * delta
		return value


## Set by the scene. Without a surface the fish never comes up for air,
## without a front pane it sees no reflection, and without a floor it never
## rests on the bottom or picks at it.
var surface_y := INF
var glass_z := INF
## The snails in the tank: an array of [shell centre, surface normal].
var snails := func() -> Array: return []
var floor_height := func(_x: float, _z: float) -> float: return -INF

## Where the fish's centre may go, set by the scene.
var _area := AABB(Vector3(-2.6, -1.1, -1.3), Vector3(5.2, 2.2, 2.6))
## Never left, even when bolting: the water, less the room the fins need.
var _bounds := AABB(Vector3(-100.0, -100.0, -100.0), Vector3(200.0, 200.0, 200.0))
## Solid things to swim around: ellipsoids, already widened by the room the
## fins need.
var _obstacle_centers := PackedVector3Array()
var _obstacle_radii := PackedVector3Array()

var _mat := ShaderMaterial.new()
var _body: MeshInstance3D
var _eyes: Array[MeshInstance3D] = []
var _rng := RandomNumberGenerator.new()
var _palette := 0

var _state := State.CRUISE
var _state_time := 0.0
var _target := Vector3.ZERO
var _feed := Feed.APPROACH
var _feed_time := 0.0
var _aim_time := 0.0
## A fast strike can carry the mouth past the pellet within one frame, so
## capture is tested along the path since the last frame.
var _prev_mouth := Vector3.ZERO
var _surfacing := Surfacing.RISE
var _surfacing_time := 0.0
var _surface_spot := Vector3.ZERO
var _breath_timer := 0.0
var _act := Act.GO
var _act_time := 0.0
var _act_duration := 0.0
## While acting: where to stay, facing which way, at which tilt.
var _hold_point := Vector3.ZERO
var _hold_yaw := 0.0
var _hold_pitch := 0.0
## Offset from _hold_point applied so far (lunges, pecks): the spot itself is
## eased into, the offsets are not.
var _applied_offset := Vector3.ZERO
## Velocity while holding; it starts at the swimming velocity, so the change
## from swimming to holding is seamless.
var _hold_vel := Vector3.ZERO
var _flare_point := Vector3.ZERO
var _inspect_point := Vector3.ZERO
var _inspect_index := 0
var _nip_time := -1.0
var _next_nip := 0.0
var _nips_left := 0
var _mirror_timer := 0.0
var _special_timer := 0.0
## The sand the fish rests on, or far below when it rests in open water.
var _lying_on := -100.0
var _pecks_left := 0
var _next_peck := 0.0
## Time into the current peck, or below zero between pecks.
var _peck_time := -1.0
var _last_meal := -INF
## Eased amounts of display and rest, for the look of fins and colours.
var _flare := 0.0
var _rest := 0.0

var _time := 0.0
var _yaw := PI * 0.5
var _pitch := 0.0
var _yaw_vel := 0.0
## Heading of the tail, lagging behind _yaw and _pitch.
var _tail_yaw := PI * 0.5
var _tail_pitch := 0.0
var _pitch_vel := 0.0
var _speed := 0.0

var _swim_phase := 0.0
var _pect_phase := 0.0
var _pect_turn := 0.0
## From the fin roots out to the tips of long fins, each slower and softer
## than the last: a jolt runs out through the fin as a wave and the tips
## swing on after it, instead of the whole fin shifting at once.
var _fin_drag := Spring.new(30.0, 6.5)
var _fin_drag_mid := Spring.new(14.0, 3.6)
var _fin_drag_slow := Spring.new(7.0, 1.8)
var _fin_drag_tip := Spring.new(3.5, 1.6)
## The body's curve as the long fins feel it: late, and overshooting.
var _bend_trail := Spring.new(6.0, 3.4)
var _mouth_open := 0.0
var _gill_open := 0.0
var _eye_targets: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _eye_next_glance: Array[float] = [0.0, 0.0]


func _ready() -> void:
	_rng.randomize()
	_mat.shader = BODY_SHADER

	_body = MeshInstance3D.new()
	_body.material_override = _mat
	# The vertex shader moves the fins well outside the static bounding box.
	_body.extra_cull_margin = 1.0
	add_child(_body)
	_add_eyes()
	_apply_preset()

	_pick_target()
	_state_time = 6.0
	# The first one comes sooner, so it is not a long wait to see one.
	_breath_timer = _rng.randf_range(BREATH_INTERVAL.x, BREATH_INTERVAL.y) * 0.5
	_mirror_timer = _rng.randf_range(MIRROR_COOLDOWN.x, MIRROR_COOLDOWN.y) * 0.3
	_special_timer = _rng.randf_range(SPECIAL_PAUSE.x, SPECIAL_PAUSE.y) * 0.5


## The fish is not teleported: if it ends up outside, it swims back in.
func set_swim_area(area: AABB) -> void:
	_area = area
	_target = _target.clamp(_area.position, _area.end)
	if _state != State.FEED:
		_pick_target()


func swim_area() -> AABB:
	return _area


func set_bounds(bounds: AABB) -> void:
	_bounds = bounds


func set_obstacles(centers: PackedVector3Array, radii: PackedVector3Array) -> void:
	_obstacle_centers = centers
	_obstacle_radii = radii


## Something touched the glass right by the fish: it bolts away from that
## point, turning sharply first.
func startle(from: Vector3) -> void:
	var away := position - from
	away.y *= 0.3
	if away.length() < 0.2:
		away = basis.x * (1.0 if _rng.randf() < 0.5 else -1.0)
	away = away.normalized()
	var dir := (away + Vector3(0.0, _rng.randf_range(-0.3, 0.3), 0.0)).normalized()
	_target = _flee_target(dir)
	if _target.distance_to(position) < 1.5:
		# Cornered: go along the glass instead.
		_target = _flee_target(Vector3(-dir.x, dir.y, -dir.z).cross(Vector3.UP).normalized())
	_state = State.FLEE
	_state_time = FLEE_TIME


func next_palette() -> void:
	_palette = (_palette + 1) % BettaMorphs.PRESETS.size()
	_apply_preset()


func randomize_look() -> void:
	var look := BettaMorphs.random_look(_rng)
	_apply_look(look.colors, look.fins, look.mesh)


## Eyes are spheres set into the head so a little over half shows. They turn
## in their sockets; the shader draws pupil, iris and cornea.
func _add_eyes() -> void:
	var mesh := SphereMesh.new()
	mesh.radius = EYE_RADIUS
	mesh.height = EYE_RADIUS * 2.0
	mesh.radial_segments = 24
	mesh.rings = 12
	var t := 0.125
	var y := BettaMesh.center_y(t) + 0.022
	var x := BettaMesh.half_width(t) - EYE_RADIUS * 0.45
	for side: float in [1.0, -1.0]:
		var mat := ShaderMaterial.new()
		mat.shader = EYE_SHADER
		mat.set_shader_parameter("side", side)
		var eye := MeshInstance3D.new()
		eye.mesh = mesh
		eye.material_override = mat
		eye.position = Vector3(side * x, y, -0.5 + t)
		_body.add_child(eye)
		_eyes.append(eye)


func _apply_preset() -> void:
	var colors := BettaMorphs.with_defaults(BettaMorphs.PRESETS[_palette])
	_apply_look(colors, BettaMorphs.FIN_DEFAULTS, {})


func _apply_look(colors: Dictionary, fins: Dictionary, shape: Dictionary) -> void:
	for params: Dictionary in [colors, fins]:
		for key: String in params:
			_mat.set_shader_parameter(key, params[key])
	_body.mesh = BettaMesh.new(shape).build()

	# The iris picks up a hint of the body's sheen, and the socket blends into
	# the head instead of forming a black ring.
	var iris := Color(0.62, 0.45, 0.2).lerp(colors.iri_a, 0.25)
	var rim: Color = colors.body_dark * 0.5
	for eye in _eyes:
		var mat := eye.material_override as ShaderMaterial
		mat.set_shader_parameter("iris_light", iris)
		mat.set_shader_parameter("iris_sheen", colors.iri_a)
		mat.set_shader_parameter("rim_color", rim)


func _process(delta: float) -> void:
	delta = minf(delta, MAX_DELTA)
	if delta <= 0.0:
		return
	_time += delta
	_state_time -= delta

	_breath_timer -= delta
	_mirror_timer -= delta
	_special_timer -= delta
	var food := _nearest_food()
	if food != null and _state != State.FEED and _state != State.FLEE:
		_state = State.FEED
		_set_feed(Feed.APPROACH)
	var remaining := _update_target(food, delta)
	_steer(_steering(remaining), delta)
	_animate_swimming(delta)
	_update_mouth(remaining, delta)
	_update_eyes(food, delta)


## Updates the state machine and the target. Returns the distance still to
## cover, measured from the mouth while going for a pellet.
func _update_target(food: Food, delta: float) -> float:
	if _state == State.FEED:
		_update_feeding(food, delta)
		if _state == State.FEED and _feed != Feed.CHEW:
			var mouth := to_global(MOUTH)
			_target = food.position
			if _feed == Feed.STRIKE:
				# Lead the strike: aim where the sinking pellet will be on arrival.
				_target += food.velocity * food.position.distance_to(mouth) / STRIKE_SPEED
			return _target.distance_to(mouth)
	elif _state == State.BREATHE:
		return _update_surfacing(delta)
	elif _state == State.FLEE:
		if _state_time <= 0.0 or position.distance_to(_target) < 0.4:
			_hover(_rng.randf_range(1.0, 2.5))
	elif _state == State.FLARE or _state == State.REST or _state == State.FORAGE or _state == State.INSPECT:
		_update_act(delta)
	elif _state == State.YAWN:
		if _state_time <= 0.0:
			_end_act()
	elif _state_time <= 0.0 or (_state != State.HOVER and position.distance_to(_target) < 0.7):
		_next_state()
	return position.distance_to(_target)


func _steering(remaining: float) -> Steering:
	var s := Steering.new()
	match _state:
		State.HOVER:
			s.speed = 0.02
		State.DART:
			s.speed = 1.5
			s.turn_rate = 1.4
		State.FLEE:
			s.speed = minf(FLEE_SPEED, 0.6 + remaining * 2.5)
			s.accel = 14.0
			s.decel = 6.0
			s.turn_rate = 6.0
			s.turn_gain = 8.0
			s.turn_ease = 14.0
			s.tight_turn_speed = 0.6
			s.pitch_rate = 2.5
			s.wander = 0.0
		State.BREATHE:
			s.turn_rate = 1.6
			s.turn_gain = 2.5
			s.turn_ease = 3.0
			s.tight_turn_speed = 0.2
			s.max_pitch = 1.15
			s.pitch_rate = 1.2
			s.wander = 0.0
			s.decel = 2.5
			match _surfacing:
				Surfacing.RISE:
					s.speed = clampf((remaining - 0.05) * 1.2, 0.1, 0.8)
				Surfacing.AT_SURFACE:
					s.speed = 0.0
				Surfacing.DIVE:
					# Tip the head down first; swimming on nose-up would only
					# push the mouth out of the water.
					s.speed = 1.0 * clampf(1.0 - _pitch / 0.4, 0.05, 1.0)
					s.accel = 4.0
					s.max_pitch = 1.0
					s.pitch_rate = 2.2
		State.FLARE, State.REST, State.FORAGE, State.INSPECT:
			s.wander = 0.0
			s.decel = 2.0
			s.speed = 0.0 if _act == Act.DO else clampf(position.distance_to(_hold_point) * 0.8, 0.15, 1.0)
			s.max_pitch = 1.1
			s.pitch_rate = 1.2
			if _state == State.FLARE and _act == Act.GO:
				# A rival in sight: straight there.
				s.speed = clampf(position.distance_to(_hold_point), 0.3, 1.2)
				s.turn_rate = 2.0
			if _state == State.INSPECT and _act == Act.GO:
				# Curious, but careful: a slow approach.
				s.speed = clampf(position.distance_to(_hold_point) * 0.6, 0.12, 0.6)
		State.YAWN:
			s.speed = 0.0
		State.FEED:
			s.turn_rate = 2.2
			s.turn_gain = 3.0
			s.turn_ease = 4.0
			s.tight_turn_speed = 0.15
			s.max_pitch = 1.35
			s.pitch_rate = 1.2
			s.wander = 0.0
			s.decel = 2.5
			match _feed:
				Feed.APPROACH:
					# Brake into striking range rather than swimming into the pellet,
					# but never so slowly that a sinking pellet gets away.
					s.speed = clampf((remaining - 0.22) * 1.2, 0.15, 1.0)
				Feed.AIM:
					s.speed = 0.04
				Feed.STRIKE:
					s.speed = STRIKE_SPEED
					s.accel = 9.0
					s.pitch_rate = 2.0
				Feed.CHEW:
					s.speed = 0.0
	return s


func _steer(s: Steering, delta: float) -> void:
	var to_target := _target - position
	var want_speed := s.speed
	var want_yaw_vel := sin(_time * 0.5) * 0.12
	var want_pitch := sin(_time * 0.4) * 0.12
	var chewing := _state == State.FEED and _feed == Feed.CHEW
	var at_surface := _state == State.BREATHE and _surfacing == Surfacing.AT_SURFACE
	if at_surface:
		# Hold still, head up, the lips at the surface.
		want_pitch = _pitch
		want_yaw_vel = 0.0
		var mouth := to_global(MOUTH)
		position.y += (_surface_spot.y - mouth.y) * _damp(6.0, delta)
	elif _holding():
		var yaw_err := wrapf(_hold_yaw - _yaw, -PI, PI)
		want_yaw_vel = clampf(yaw_err * 2.5, -1.8, 1.8)
		want_pitch = _hold_pitch
		var offset := _hold_offset()
		var base := position - _applied_offset
		_hold_vel += ((_hold_point - base) * HOLD_STIFFNESS - _hold_vel * HOLD_DAMPING) * delta
		position = base + _hold_vel * delta + offset
		_applied_offset = offset
	elif _state != State.HOVER and not chewing and to_target.length() > 0.01:
		var dir := _around_obstacle(to_target.normalized())
		var yaw_err := wrapf(atan2(-dir.x, -dir.z) - _yaw, -PI, PI)
		want_yaw_vel = clampf(yaw_err * s.turn_gain, -s.turn_rate, s.turn_rate)
		# Ease off through tight turns instead of pivoting at full speed.
		want_speed *= lerpf(1.0, s.tight_turn_speed, clampf(absf(yaw_err) / 2.0, 0.0, 1.0))
		var wander := sin(_time * 0.55) * s.wander
		want_pitch = clampf(asin(clampf(dir.y, -1.0, 1.0)) + wander, -s.max_pitch, s.max_pitch)

		if _state == State.FEED and _feed == Feed.APPROACH:
			var from_mouth := _target - to_global(MOUTH)
			var lined_up := absf(yaw_err) < 0.5 and absf(want_pitch - _pitch) < 0.4
			if (-basis.z).angle_to(from_mouth) > 1.0 and to_target.length() < 0.6:
				# Overshot, the pellet is beside the head. Back off on the pectorals.
				want_speed = -0.2
			elif not lined_up:
				# Turn almost on the spot so the mouth does not circle the pellet.
				want_speed = 0.12

	# Turn rates are eased too, so a new target never snaps the body round.
	_yaw_vel = lerpf(_yaw_vel, want_yaw_vel, _damp(s.turn_ease, delta))
	_yaw += _yaw_vel * delta * (1.0 + TURN_PULSE * sin(_swim_phase - 1.2))
	var want_pitch_vel := clampf((want_pitch - _pitch) * 2.0, -s.pitch_rate, s.pitch_rate)
	_pitch_vel = lerpf(_pitch_vel, want_pitch_vel, _damp(2.0, delta))
	_pitch += _pitch_vel * delta
	var follow := exp(-(TAIL_FOLLOW + absf(_speed) / BODY_LENGTH) * delta)
	_tail_yaw = _yaw - wrapf(_yaw - _tail_yaw, -PI, PI) * follow
	_tail_pitch = _pitch - (_pitch - _tail_pitch) * follow

	var accel := s.accel if want_speed > _speed else s.decel
	_speed = lerpf(_speed, want_speed, _damp(accel, delta))
	# Brake before the glass instead of stopping dead against it.
	_speed = minf(_speed, maxf(_room_ahead() * 2.0, 0.05))

	var roll := clampf(_yaw_vel * 0.12, -0.25, 0.25)
	basis = Basis.from_euler(Vector3(_pitch, _yaw, roll))
	if not _holding():
		position += -basis.z * _speed * delta
	if not at_surface and not _holding():
		position.y += sin(_time * 0.9) * 0.12 * delta
	# A nip at a snail on a pane reaches past the room the fins otherwise
	# keep from the glass: only the resting position is kept inside.
	var jab := _applied_offset if _state == State.INSPECT and _holding() else Vector3.ZERO
	position = _push_out_of_obstacle(position - jab).clamp(_bounds.position, _bounds.end) + jab
	# Never into the sand; back up to swimming height gently, or the fish
	# jumps when it leaves the bottom.
	var ground: float = floor_height.call(position.x, position.z)
	# The hard limit sits a little below lying height, so gliding over the
	# bumps of the sand stays smooth.
	position.y = maxf(position.y, ground + BELLY * 0.7)
	var down_low := _state == State.REST or _state == State.FORAGE or _state == State.INSPECT
	if not down_low and position.y < ground + CLEARANCE:
		position.y = lerpf(position.y, ground + CLEARANCE, _damp(1.5, delta))


## Feeds the body wave, fin motion and head sway to the shader.
func _animate_swimming(delta: float) -> void:
	var pace := clampf(_speed / FULL_PACE_SPEED, 0.0, 1.0)
	# Bolting: the tail beats faster and harder than in any normal swimming.
	var burst := clampf((_speed - FULL_PACE_SPEED) / (FLEE_SPEED - FULL_PACE_SPEED), 0.0, 1.0)
	_swim_phase += delta * (lerpf(2.5, 13.0, pace) + burst * 9.0)
	_pect_phase += delta * lerpf(9.0, 4.0, pace)

	var displaying := 1.0 if _state == State.FLARE and _act == Act.DO else 0.0
	var resting := 1.0 if _state == State.REST and _act == Act.DO else 0.0
	_flare = lerpf(_flare, displaying, _damp(4.0, delta))
	_rest = lerpf(_rest, resting, _damp(1.0, delta))
	var yawn := _yawn_amount()

	# Resting fins hang down.
	var drag_target := Vector3(-_yaw_vel * 0.1, _pitch_vel * 0.1 - 0.05 * (1.0 - pace) - 0.08 * _rest, _speed * 0.05)
	_mat.set_shader_parameter("drag", _fin_drag.update(drag_target, delta))
	_mat.set_shader_parameter("drag_mid", _fin_drag_mid.update(drag_target * 1.2, delta))
	_mat.set_shader_parameter("drag_slow", _fin_drag_slow.update(drag_target * 1.4, delta))
	_mat.set_shader_parameter("drag_tip", _fin_drag_tip.update(drag_target * 1.6, delta))

	# At rest the trunk keeps flexing slowly from side to side.
	var idle_flex := (sin(_time * 0.9) * 0.05 + sin(_time * 0.37) * 0.03) * (1.0 - pace)
	_mat.set_shader_parameter("swim_phase", _swim_phase)
	_mat.set_shader_parameter("swim_amp", lerpf(0.02, 0.075, pace) + burst * 0.03 + absf(_yaw_vel) * 0.012)
	# A shiver runs through the body at the end of a yawn.
	var shiver := sin(_time * 18.0) * 0.04 * smoothstep(0.55, 0.7, yawn) * (1.0 - smoothstep(0.85, 1.0, yawn))
	var turn_lag := wrapf(_yaw - _tail_yaw, -PI, PI)
	var bend := clampf(-turn_lag * TURN_BEND + idle_flex * (1.0 - 0.6 * _rest) + shiver, -0.8, 0.8)
	var bend_v := clampf((_pitch - _tail_pitch) * TURN_BEND, -0.5, 0.5)
	_mat.set_shader_parameter("bend", bend)
	_mat.set_shader_parameter("bend_v", bend_v)
	var trail := _bend_trail.update(Vector3(bend, bend_v, 0.0), delta)
	# Bounded: in a bolt the tail fin otherwise wraps round the body like a cape.
	_mat.set_shader_parameter("bend_trail", Vector2(clampf(trail.x, -0.7, 0.7), clampf(trail.y, -0.45, 0.45)))
	_mat.set_shader_parameter("pect_phase", _pect_phase)
	_mat.set_shader_parameter("pect_amp", lerpf(1.0, 0.35, pace) * (1.0 - 0.3 * _rest))
	_pect_turn = lerpf(_pect_turn, clampf(_yaw_vel * 0.6, -1.0, 1.0), _damp(4.0, delta))
	_mat.set_shader_parameter("pect_turn", _pect_turn)
	# Fins fold and pull taut at speed, and open up and billow when idling.
	# Flaring, every fin stands out stiff; resting, they fold a little.
	var spread := lerpf(1.0, 0.8, pace) + 0.3 * _flare - 0.15 * _rest + 0.15 * sin(clampf(yawn, 0.0, 1.0) * PI)
	_mat.set_shader_parameter("fin_spread", spread)
	_mat.set_shader_parameter("fin_wave", lerpf(lerpf(0.095, 0.06, pace), 0.03, _flare) - 0.025 * _rest)
	_mat.set_shader_parameter("flare", _flare)
	_mat.set_shader_parameter("vividness", _flare - 0.6 * _rest)
	# Always set: the fins give way softly near the sand, so there is nothing
	# to switch on and off, which made them snap into another shape.
	_mat.set_shader_parameter("floor_y", floor_height.call(position.x, position.z))

	# The head swings against the tail beat, continuing the body wave forwards.
	var sway := lerpf(0.015, 0.07, pace) + absf(_yaw_vel) * 0.01
	_body.rotation.y = -sin(_swim_phase + 2.5) * sway
	_body.position.x = sin(_swim_phase + 0.8) * sway * 0.25


func _update_feeding(food: Food, delta: float) -> void:
	_feed_time += delta
	if _feed == Feed.CHEW:
		if _feed_time > CHEW_TIME:
			_set_feed(Feed.APPROACH)
			if food == null:
				_hover(_rng.randf_range(1.5, 3.0))
		return
	if food == null:
		_hover(_rng.randf_range(1.5, 3.0))
		return

	var mouth := to_global(MOUTH)
	var from_mouth := food.position - mouth
	var dist := from_mouth.length()
	var off_axis := (-basis.z).angle_to(from_mouth)
	var swept := Geometry3D.get_closest_point_to_segment(food.position, _prev_mouth, mouth)
	_prev_mouth = mouth

	match _feed:
		Feed.APPROACH, Feed.AIM:
			if dist < 0.1 and off_axis < 1.0:
				# Right in front of the mouth: snap without a run-up.
				_set_feed(Feed.STRIKE)
			elif _feed == Feed.APPROACH and dist < STRIKE_DIST and off_axis < 0.45:
				_set_feed(Feed.AIM)
				_aim_time = _rng.randf_range(0.15, 0.5)
			elif _feed == Feed.AIM and off_axis > 0.6:
				_set_feed(Feed.APPROACH)
			elif _feed == Feed.AIM and _feed_time > _aim_time:
				_set_feed(Feed.STRIKE)
		Feed.STRIKE:
			if swept.distance_to(food.position) < CAPTURE_DIST:
				food.engulf(self, MOUTH)
				_set_feed(Feed.CHEW)
				_last_meal = _time
				return
			if off_axis > 1.5 or _feed_time > 0.6:
				_set_feed(Feed.APPROACH)

	if _feed != Feed.STRIKE and dist < 0.2:
		# The bow wave pushes the pellet away, which is why bettas strike
		# instead of just swimming onto their food.
		food.nudge(-basis.z * _speed * 0.35 * delta)


func _set_feed(phase: Feed) -> void:
	_feed = phase
	_feed_time = 0.0


## Independent saccades around the fish while idle; both eyes on the pellet
## while feeding.
func _update_eyes(food: Food, delta: float) -> void:
	for i in _eyes.size():
		var eye := _eyes[i]
		var side := 1.0 if i == 0 else -1.0
		if food != null and _state == State.FEED:
			_eye_targets[i] = food.position
		elif _state == State.FLARE:
			_eye_targets[i] = _flare_point
		elif _state == State.INSPECT and _act == Act.DO:
			_eye_targets[i] = _inspect_point
		else:
			_eye_next_glance[i] -= delta
			if _eye_next_glance[i] <= 0.0:
				_eye_next_glance[i] = _rng.randf_range(0.6, 2.5)
				var glance := Vector3(side * _rng.randf_range(0.2, 1.2), _rng.randf_range(-0.4, 0.4),
						_rng.randf_range(-1.5, -0.3))
				_eye_targets[i] = to_global(glance)

		var rest := Vector3(side, 0.0, 0.0)
		var look := (_body.to_local(_eye_targets[i]) - eye.position).normalized()
		var angle := rest.angle_to(look)
		if angle > EYE_RANGE:
			look = rest.slerp(look, EYE_RANGE / angle)
		var want := Quaternion(rest, look) if angle > 0.001 else Quaternion.IDENTITY
		eye.quaternion = eye.quaternion.slerp(want, _damp(8.0, delta))


## Slow breathing, a wide-open mouth at the end of a strike, and a few quick
## chewing movements with flared gills after it.
func _update_mouth(remaining: float, delta: float) -> void:
	var breath := 0.5 + 0.5 * sin(_time * 5.0)
	var want_mouth := 0.06 * breath
	var want_gill := 0.15 * breath
	if _state == State.FEED:
		match _feed:
			Feed.STRIKE:
				want_mouth = 1.0 if remaining < 0.15 else 0.3
			Feed.CHEW:
				var chomp := maxf(sin(_feed_time / CHEW_TIME * 3.0 * TAU), 0.0)
				want_mouth = 0.3 * chomp
				want_gill = 0.3 + 0.4 * chomp
	elif _state == State.BREATHE and _surfacing == Surfacing.AT_SURFACE:
		# One wide gulp, then the gills flare as the old air goes out.
		want_mouth = 1.0 if _surfacing_time < GULP_TIME * 0.6 else 0.1
		want_gill = 0.2 if _surfacing_time < GULP_TIME * 0.6 else 0.7
	elif _state == State.YAWN:
		var wide := sin(clampf(_yawn_amount() / 0.75, 0.0, 1.0) * PI)
		want_mouth = wide
		want_gill = wide * 1.2
	elif _state == State.FORAGE and _peck_time >= 0.0:
		want_mouth = 0.9 if _peck_time > PECK_TIME * 0.3 and _peck_time < PECK_TIME * 0.6 else 0.15
	elif _state == State.INSPECT and _nip_time >= 0.0:
		want_mouth = 0.8 if _nip_time > NIP_TIME * 0.3 and _nip_time < NIP_TIME * 0.6 else 0.1
	elif _state == State.FLARE:
		want_mouth = 0.15 * _flare
	elif _state == State.REST:
		# Slow, shallow breathing.
		var slow := 0.5 + 0.5 * sin(_time * 2.0)
		want_mouth = 0.03 * slow
		want_gill = 0.08 * slow
	_mouth_open = lerpf(_mouth_open, want_mouth, _damp(25.0, delta))
	_gill_open = lerpf(_gill_open, want_gill, _damp(12.0, delta))
	_mat.set_shader_parameter("mouth_open", _mouth_open)
	_mat.set_shader_parameter("gill_open", _gill_open)


func _nearest_food() -> Food:
	var best: Food = null
	var best_dist := INF
	var mouth := to_global(MOUTH)
	for pellet: Food in get_tree().get_nodes_in_group(Food.GROUP):
		if not pellet.is_edible() or pellet.age < NOTICE_TIME:
			continue
		var dist := mouth.distance_to(pellet.position)
		if dist < best_dist:
			best = pellet
			best_dist = dist
	return best


func _next_state() -> void:
	if surface_y < INF and _breath_timer <= 0.0:
		_come_up_for_air()
		return
	if _special_timer <= 0.0 and _start_special():
		_special_timer = _rng.randf_range(SPECIAL_PAUSE.x, SPECIAL_PAUSE.y)
		return
	var r := _rng.randf()
	if _state != State.HOVER and r < 0.35:
		_hover(_rng.randf_range(1.5, 4.5))
	elif r < 0.47:
		_state = State.DART
		_state_time = _rng.randf_range(0.6, 1.2)
		# Roughly straight ahead; a dart never starts with a spin.
		var ahead := (-basis.z * _rng.randf_range(1.5, 2.5)).rotated(Vector3.UP, _rng.randf_range(-0.5, 0.5))
		_target = (position + ahead).clamp(_area.position, _area.end)
	else:
		_state = State.CRUISE
		_state_time = _rng.randf_range(5.0, 10.0)
		_pick_target()


## Up to the surface, a little ahead of where the fish is now.
func _come_up_for_air() -> void:
	_state = State.BREATHE
	_surfacing = Surfacing.RISE
	_surfacing_time = 0.0
	var spot := position - basis.z * 0.8
	spot.x = clampf(spot.x, _area.position.x, _area.end.x)
	spot.z = clampf(spot.z, _area.position.z, _area.end.z)
	spot.y = surface_y - LIPS_BELOW_SURFACE
	_surface_spot = spot


## Returns the distance still to cover, from the mouth while rising.
func _update_surfacing(delta: float) -> float:
	_surfacing_time += delta
	var mouth := to_global(MOUTH)
	match _surfacing:
		Surfacing.RISE:
			_target = _surface_spot
			var near := Vector2(mouth.x - _surface_spot.x, mouth.z - _surface_spot.z).length() < 0.35
			if mouth.y > _surface_spot.y - 0.04 and near:
				_surfacing = Surfacing.AT_SURFACE
				_surfacing_time = 0.0
				_surface_spot = Vector3(mouth.x, _surface_spot.y, mouth.z)
				gulped.emit(mouth)
			elif _surfacing_time > 30.0:
				# Kept from the surface: try again before long, not at once.
				_breath_timer = 20.0
				_dive()
			return _target.distance_to(mouth)
		Surfacing.AT_SURFACE:
			if _surfacing_time > GULP_TIME:
				for side: float in [-1.0, 1.0]:
					exhaled.emit(to_global(Vector3(side * 0.08, 0.0, -0.28)))
				_breath_timer = _rng.randf_range(BREATH_INTERVAL.x, BREATH_INTERVAL.y)
				_dive()
		Surfacing.DIVE:
			if _surfacing_time > 2.5 or position.distance_to(_target) < 0.4:
				_state = State.CRUISE
				_state_time = _rng.randf_range(4.0, 8.0)
				_pick_target()
	return position.distance_to(_target)


## Head down and away from the surface.
func _dive() -> void:
	_surfacing = Surfacing.DIVE
	_surfacing_time = 0.0
	var ahead := -basis.z
	ahead.y = 0.0
	ahead = ahead.normalized() if ahead.length() > 0.01 else Vector3.FORWARD
	_target = (position + ahead * 1.0 + Vector3.DOWN * _rng.randf_range(1.5, 2.2)).clamp(
			_area.position, _area.end)


func _flee_target(dir: Vector3) -> Vector3:
	return (position + dir * 3.5).clamp(_bounds.position, _bounds.end)


## Bends the heading around obstacles that lie ahead and close.
func _around_obstacle(dir: Vector3) -> Vector3:
	for i in _obstacle_centers.size():
		var q := (position - _obstacle_centers[i]) / _obstacle_radii[i]
		var dist := q.length()
		if dist > 1.6 or dist < 1e-3:
			continue
		var away := (q / _obstacle_radii[i]).normalized()
		if dir.dot(away) > 0.3:
			continue
		var push := clampf((1.6 - dist) / 0.6, 0.0, 1.0)
		dir = (dir + away * push * 1.5).normalized()
	return dir


## How far the fish can swim straight ahead before it leaves its bounds.
func _room_ahead() -> float:
	var ahead := -basis.z
	var room := INF
	for axis in 3:
		if ahead[axis] > 1e-3:
			room = minf(room, (_bounds.end[axis] - position[axis]) / ahead[axis])
		elif ahead[axis] < -1e-3:
			room = minf(room, (position[axis] - _bounds.position[axis]) / -ahead[axis])
	return maxf(room, 0.0)


## Somewhere on the sand in the front half of the area, x and z, where the
## fish can be seen: lying behind the stone it was hidden.
func _sand_spot() -> Vector2:
	return Vector2(_rng.randf_range(_area.position.x, _area.end.x),
			_rng.randf_range(_area.get_center().z, _area.end.z))


## Within an obstacle's footprint, grown a little, at any height.
func _near_obstacle(p: Vector3) -> bool:
	for i in _obstacle_centers.size():
		var d := Vector2(p.x - _obstacle_centers[i].x, p.z - _obstacle_centers[i].z)
		if (d / Vector2(_obstacle_radii[i].x + 0.8, _obstacle_radii[i].z + 0.8)).length() < 1.0:
			return true
	return false


func _inside_obstacle(p: Vector3) -> bool:
	for i in _obstacle_centers.size():
		if ((p - _obstacle_centers[i]) / _obstacle_radii[i]).length() < 1.0:
			return true
	return false


func _push_out_of_obstacle(p: Vector3) -> Vector3:
	for i in _obstacle_centers.size():
		var q := (p - _obstacle_centers[i]) / _obstacle_radii[i]
		var dist := q.length()
		if dist < 1.0 and dist > 1e-3:
			p = _obstacle_centers[i] + q / dist * _obstacle_radii[i]
	return p


## Maybe one of the rarer acts. Returns whether one started.
func _start_special() -> bool:
	if glass_z < INF and _mirror_timer <= 0.0 and _rng.randf() < 0.2:
		_mirror_timer = _rng.randf_range(MIRROR_COOLDOWN.x, MIRROR_COOLDOWN.y)
		_start_flare(Vector3(position.x, position.y, glass_z), _rng.randf_range(FLARE_TIME.x, FLARE_TIME.y))
		return true
	if _rng.randf() < 0.18 and _start_inspect():
		return true
	var night := _is_night()
	if _rng.randf() < (0.12 if night else 0.05):
		return _start_rest(night)
	var crumbs := _time - _last_meal < AFTER_MEAL
	if _rng.randf() < (0.3 if crumbs else 0.05):
		return _start_forage()
	if _rng.randf() < 0.03:
		_yawn()
		return true
	return false


## A finger is held against the glass at the given point: the fish comes and
## flares at it for as long as it stays.
func flare_at(point: Vector3) -> void:
	if _state == State.FEED or _state == State.FLEE:
		return
	if _state != State.FLARE:
		_start_flare(point, 0.6)
		return
	_flare_point = point
	_act_duration = maxf(_act_duration, 0.6)
	_state_time = maxf(_state_time, 0.6)
	if _act == Act.GO:
		_hold_point = _flare_spot(point)


func _start_flare(point: Vector3, duration: float) -> void:
	_begin_act(State.FLARE, _flare_spot(point), duration)
	_flare_point = point


## Facing the rival from inside the glass.
func _flare_spot(point: Vector3) -> Vector3:
	var spot := Vector3(point.x, point.y, point.z - FLARE_DISTANCE)
	spot.x = clampf(spot.x, _area.position.x, _area.end.x)
	spot.y = clampf(spot.y, _area.position.y, _area.end.y)
	return spot.clamp(_bounds.position, _bounds.end)


## Lies down on the sand where it is within reach, otherwise rests in
## mid-water. Not on the stone: its top is tilted and uneven, and a fish lying
## level on it had fins floating above it in places and cut off in others.
func _start_rest(night: bool) -> bool:
	var duration := _rng.randf_range(NIGHT_REST_TIME.x, NIGHT_REST_TIME.y) if night \
			else _rng.randf_range(REST_TIME.x, REST_TIME.y)
	var spot := _sand_spot()
	var sand := Vector3(spot.x, floor_height.call(spot.x, spot.y) + BELLY, spot.y)
	# More often in open water than down on the sand.
	if _rng.randf() < 0.35 and _within_reach(sand) and not _near_obstacle(sand):
		_begin_act(State.REST, sand, duration)
		_lying_on = sand.y - BELLY
	else:
		_begin_act(State.REST, position, duration)
	return true


func _start_forage() -> bool:
	for attempt in 6:
		var at := _sand_spot()
		var spot := Vector3(at.x, floor_height.call(at.x, at.y) + FORAGE_HEIGHT, at.y)
		if _within_reach(spot) and not _near_obstacle(spot):
			_begin_act(State.FORAGE, spot, 0.0)
			_pecks_left = _rng.randi_range(PECKS.x, PECKS.y)
			_next_peck = 0.4
			_peck_time = -1.0
			return true
	return false


## Swims over to the nearest snail it can reach.
func _start_inspect() -> bool:
	var best := INF
	var found := false
	var all: Array = snails.call()
	for i in all.size():
		var snail: Array = all[i]
		var shell: Vector3 = snail[0]
		var normal: Vector3 = snail[1]
		# Off the surface the snail sits on, from the open water and a little
		# above, so the fish looks down at it rather than straight along a
		# pane. Tried from a few sides, for plants in the way; pulled in to
		# where the fins have room, as long as the nose still reaches.
		var spot := Vector3.INF
		for k in 4:
			var inward := Vector3(-shell.x, 0.0, -shell.z).normalized().rotated(Vector3.UP, k * PI * 0.5) * 0.3
			var out := (normal + Vector3.UP * 0.3 + inward).normalized()
			var p := (shell + out * (INSPECT_NOSE + 0.5)).clamp(_bounds.position, _bounds.end)
			if p.distance_to(shell) < INSPECT_NOSE + 0.5 + NIP_REACH * 0.8 and _within_reach(p) \
					and not _inside_obstacle(p):
				spot = p
				break
		if spot == Vector3.INF:
			continue
		# Nearer ones first, and those towards the front, where one sees them.
		var d := position.distance_to(spot) + (_bounds.end.z - shell.z) * 0.4 + _rng.randf() * 1.5
		if d < best:
			best = d
			found = true
			_hold_point = spot
			_inspect_point = shell
			_inspect_index = i
	if not found:
		return false
	var spot := _hold_point
	_begin_act(State.INSPECT, spot, _rng.randf_range(INSPECT_TIME.x, INSPECT_TIME.y))
	_nips_left = _rng.randi_range(0, 2)
	_next_nip = _rng.randf_range(1.5, 3.0)
	_nip_time = -1.0
	return true


func _yawn() -> void:
	_hold_vel = -basis.z * _speed if not _holding() else _hold_vel
	_state = State.YAWN
	_state_time = YAWN_TIME
	_hold_point = position
	_applied_offset = Vector3.ZERO
	_hold_yaw = _yaw
	_hold_pitch = 0.15


func _begin_act(kind: State, spot: Vector3, duration: float) -> void:
	_state = kind
	_act = Act.GO
	_act_time = 0.0
	_act_duration = duration
	_hold_point = spot
	_applied_offset = Vector3.ZERO
	_lying_on = -100.0


func _update_act(delta: float) -> void:
	_act_time += delta
	if _act == Act.GO:
		# Head for a point above the spot and sink the last bit, gliding (see
		# _steer): a spot right below would be circled, as the fish cannot
		# dive straight down.
		var above := 0.0 if _state == State.FLARE or _state == State.INSPECT else 0.5
		_target = _hold_point + Vector3.UP * above
		if position.distance_to(_target) < 0.35 or _act_time > 12.0:
			_act = Act.DO
			_act_time = 0.0
			_hold_vel = -basis.z * _speed
			_state_time = _act_duration
			_hold_yaw = _yaw
			_hold_pitch = FORAGE_PITCH if _state == State.FORAGE else -0.05
		return
	match _state:
		State.FLARE:
			# Facing the rival, then turning broadside to look bigger, back
			# and forth.
			var to_rival := _flare_point - position
			_hold_yaw = atan2(-to_rival.x, -to_rival.z) + sin(_act_time * 0.9) * 1.1
			_hold_pitch = 0.0
			if _state_time <= 0.0:
				_end_act()
		State.REST:
			if _lying_on < -99.0:
				# Resting in open water, the fish drifts a little.
				_hold_point += Vector3(sin(_time * 0.13), sin(_time * 0.07) * 0.5, cos(_time * 0.11)) * 0.03 * delta
			if _state_time <= 0.0:
				if _rng.randf() < 0.6:
					_yawn()
				else:
					_end_act()
		State.FORAGE:
			_update_pecking(delta)
		State.INSPECT:
			# The snail creeps on; the fish keeps its eyes on it.
			var all: Array = snails.call()
			if _inspect_index < all.size():
				var now: Vector3 = all[_inspect_index][0]
				_hold_point += now - _inspect_point
				_inspect_point = now
			# Nose towards the snail, the head moving a little as it looks.
			var to_snail := _inspect_point - position
			var flat := Vector2(to_snail.x, to_snail.z).length()
			_hold_yaw = atan2(-to_snail.x, -to_snail.z) + sin(_act_time * 0.7) * 0.12
			_hold_pitch = clampf(atan2(to_snail.y, flat), -0.6, 0.6)
			if _nip_time >= 0.0:
				_nip_time += delta
				if _nip_time >= NIP_TIME:
					_nip_time = -1.0
			else:
				_next_nip -= delta
				if _next_nip <= 0.0 and _nips_left > 0:
					_nips_left -= 1
					_nip_time = 0.0
					_next_nip = _rng.randf_range(2.0, 4.0)
			if _state_time <= 0.0 and _nip_time < 0.0:
				_end_act()


func _update_pecking(delta: float) -> void:
	if _peck_time >= 0.0:
		var before := _peck_time
		_peck_time += delta
		if before < PECK_TIME * 0.5 and _peck_time >= PECK_TIME * 0.5:
			pecked.emit(to_global(MOUTH))
		if _peck_time >= PECK_TIME:
			_peck_time = -1.0
			_pecks_left -= 1
			_next_peck = _rng.randf_range(PECK_EVERY.x, PECK_EVERY.y)
			if _pecks_left <= 0:
				_end_act()
				return
			# On to a nearby spot.
			var step := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.2, 0.5)
			var x := clampf(_hold_point.x + step.x, _area.position.x, _area.end.x)
			var z := clampf(_hold_point.z + step.y, _area.position.z, _area.end.z)
			_hold_point = Vector3(x, floor_height.call(x, z) + FORAGE_HEIGHT, z)
			_hold_yaw += _rng.randf_range(-0.6, 0.6)
		return
	_next_peck -= delta
	if _next_peck <= 0.0:
		_peck_time = 0.0


## Lunges while flaring and pecking, and a slow breath while resting.
func _hold_offset() -> Vector3:
	if _state == State.FORAGE and _peck_time >= 0.0:
		# One smooth dip in and out.
		var k := _peck_time / PECK_TIME
		var reach := 0.5 - 0.5 * cos(k * TAU)
		return -basis.z * PECK_REACH * reach
	if _state == State.FLARE and _act == Act.DO:
		# Short jabs towards the rival every second and a half or so.
		var jab := maxf(sin(_act_time * TAU / 1.6), 0.0)
		jab *= jab * jab
		return (_flare_point - position).normalized() * 0.12 * jab
	if _state == State.INSPECT and _nip_time >= 0.0:
		# A quick dart of the head at the snail and back.
		var k := _nip_time / NIP_TIME
		var reach := 0.5 - 0.5 * cos(k * TAU)
		return (_inspect_point - position).normalized() * NIP_REACH * reach
	if _state == State.REST:
		return Vector3.UP * sin(_time * 0.8) * 0.01
	return Vector3.ZERO


func _holding() -> bool:
	if _state == State.YAWN:
		return true
	return (_state == State.FLARE or _state == State.REST or _state == State.FORAGE or _state == State.INSPECT) \
			and _act == Act.DO


## 0 to 1 through a yawn, else 0.
func _yawn_amount() -> float:
	return 1.0 - _state_time / YAWN_TIME if _state == State.YAWN else 0.0


func _end_act() -> void:
	_state = State.CRUISE
	_state_time = _rng.randf_range(4.0, 8.0)
	_lying_on = -100.0
	_pick_target()


## Close enough to the part of the tank the fish swims in. The sand is never
## in the close view, so the fish only goes down to it in the tank view.
func _within_reach(p: Vector3) -> bool:
	return p.x > _area.position.x - 0.3 and p.x < _area.end.x + 0.3 \
			and p.z > _area.position.z - 0.3 and p.z < _area.end.z + 0.3 \
			and p.y > _area.position.y - 1.5 and p.y < _area.end.y


static func _is_night() -> bool:
	var hour: int = Time.get_datetime_dict_from_system().hour
	return hour >= 21 or hour < 7


func _hover(duration: float) -> void:
	_state = State.HOVER
	_state_time = duration


func _pick_target() -> void:
	var center := _area.get_center()
	var half := _area.size * 0.5
	for attempt in 8:
		var y := _rng.randf_range(-half.y, half.y)
		# Usually head for the other half of the water column.
		if _rng.randf() < 0.65:
			y = (-1.0 if position.y > center.y else 1.0) * _rng.randf_range(0.3, 1.0) * half.y
		_target = center + Vector3(_rng.randf_range(-half.x, half.x), y, _rng.randf_range(-half.z, half.z))
		if _inside_obstacle(_target):
			continue
		# Prefer long sideways runs, which show the fish in profile.
		if absf(_target.x - position.x) > minf(1.5, half.x):
			return
	if _inside_obstacle(_target):
		_target = _push_out_of_obstacle(_target)


## Frame-rate independent smoothing factor for lerp().
static func _damp(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta)
