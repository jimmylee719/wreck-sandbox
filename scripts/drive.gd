class_name Drive
extends RefCounted
## Driving (C39): four springs with a tyre at the end of each, on any body. What it weighs comes from matter.gd, so a bus
## leans and takes its time, a scooter darts about, and all of them jump over a bump that is high enough.

## top speed m/s, push m/s2, how far the front wheels turn, grip, where one sits (INF: inside, out of sight), sound
const KINDS := {
	"sedan": [31.0, 9.0, 0.60, 1.25, Vector3.INF, 1.5], "suv": [28.0, 8.0, 0.58, 1.2, Vector3.INF, 1.35], "van": [25.0, 7.0, 0.56, 1.1, Vector3.INF, 1.2], "post": [24.0, 7.0, 0.56, 1.1, Vector3.INF, 1.2],
	"parcel": [23.0, 6.5, 0.55, 1.1, Vector3.INF, 1.1], "armored": [24.0, 6.5, 0.50, 1.1, Vector3.INF, 1.0], "garbage": [18.0, 5.5, 0.52, 1.0, Vector3.INF, 0.9], "bus": [21.0, 6.0, 0.55, 1.0, Vector3.INF, 0.85], "semi": [23.0, 5.5, 0.60, 1.0, Vector3.INF, 0.75],
	"moto": [33.0, 12.0, 0.50, 1.35, Vector3(0, 0.88, 0.30), 1.9], "scooter": [18.0, 8.0, 0.60, 1.2, Vector3(0, 0.96, 0.26), 2.2], "bicycle": [11.0, 6.0, 0.65, 1.2, Vector3(0, 0.98, 0.22), 0.0], "ebike": [14.0, 7.0, 0.62, 1.2, Vector3(0, 0.98, 0.22), 0.0],
	"flatbed": [24.0, 7.5, 0.60, 1.15, Vector3.INF, 0.8], "fire": [25.0, 7.5, 0.55, 1.1, Vector3.INF, 0.9], "police": [35.0, 11.0, 0.60, 1.3, Vector3.INF, 1.6], "ambulance": [28.0, 8.5, 0.56, 1.15, Vector3.INF, 1.2],
	"flyer": [30.0, 9.0, 0.6, 1.0, Vector3.INF, 0.0], "tractor": [12.0, 5.0, 0.75, 1.1, Vector3.INF, 0.95], "combine": [8.0, 3.5, 0.70, 1.1, Vector3.INF, 0.75],
	"digger": [6.5, 4.5, 1.0, 1.3, Vector3.INF, 0.7], "dozer": [7.0, 5.0, 1.0, 1.5, Vector3.INF, 0.65], "roller": [6.0, 3.5, 0.6, 1.2, Vector3.INF, 0.7]}
const SAG := 0.10                # how far the springs give when it stands
const REACH := 0.28              # and how far they stretch
const HUB := 0.55

var body: RigidBody3D
var kind := "sedan"
var row: Array
var gas := 0.0                   # -1 .. 1
var steer := 0.0                 # -1 left .. 1 right
var hand := false                # the handbrake: the tail comes round
var speed := 0.0                 # forwards
var ground := 0                  # wheels on it
var air := 0.0                   # seconds since they all were
var angle := 0.0
var two := false                 # on two wheels: leans
var tracks := false              # turns on the spot
var _at: Array[Vector3] = []
var _belt: PhysicsMaterial        # tracks: the belt runs along the whole underside, so what it rests on drives it and does not hold it back
var _ray := PhysicsRayQueryParameters3D.new()
var _nose := 0.0
var turned := 0.0                # metres the wheels have run

func _init(b: RigidBody3D, k: String) -> void:
	body = b
	kind = k if KINDS.has(k) else "van"
	row = KINDS[kind]
	two = kind in ["moto", "scooter", "bicycle", "ebike"]
	tracks = kind in ["digger", "dozer"]
	var box := AABB()
	for c in b.get_children():
		if c is CollisionShape3D:
			var s := Matter.size_of(c.shape)
			var a: AABB = c.transform * AABB(-s * 0.5, s)
			box = a if box.size == Vector3.ZERO else box.merge(a)
	var x := maxf(box.size.x * 0.42, 0.34)
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_at.append(Vector3(s.x * x, HUB, box.get_center().z + s.y * box.size.z * 0.34))
	if tracks:
		for side: float in [-1.0, 1.0]: _at.append(Vector3(side * x, HUB, box.get_center().z))
		_nose = box.size.z * 0.5
		_belt = PhysicsMaterial.new()
		_belt.friction = 0.9
		b.physics_material_override = _belt
	b.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	b.center_of_mass = Vector3(0, minf(box.get_center().y * 0.55, 0.7), box.get_center().z)
	b.freeze = false
	b.can_sleep = false
	b.sleeping = false
	b.continuous_cd = true
	_ray.exclude = [b.get_rid()]

func tick(dt: float) -> void:
	var x := body.global_transform
	var up := x.basis.y
	var ahead := -x.basis.z
	var v := body.linear_velocity
	speed = v.dot(ahead)
	turned += speed * dt
	var space := body.get_world_3d().direct_space_state
	var m := body.mass
	var share := 1.0 / _at.size()
	var k := m * 9.8 * share / SAG
	var damp := 2.0 * 0.65 * sqrt(k * m * share)
	angle = move_toward(angle, steer * float(row[2]) / (1.0 + maxf(absf(speed) - 4.0, 0.0) * 0.075), dt * 3.2)
	ground = 0
	var com := x * body.center_of_mass
	var normal := Vector3.ZERO
	if _belt: _belt.friction = 0.9 if gas == 0.0 and steer == 0.0 or body.global_basis.y.y < 0.5 else 0.05
	for i in _at.size():
		var from := x * _at[i]
		_ray.from = from
		_ray.to = from - up * (HUB + REACH)
		var h := space.intersect_ray(_ray)
		if h.is_empty() or h.normal.dot(up) < 0.35:
			continue
		ground += 1
		normal += h.normal
		var squeeze := HUB + SAG - from.distance_to(h.position)
		var here := v + body.angular_velocity.cross(from - com)
		var load := clampf(k * squeeze - damp * here.dot(up), 0.0, m * 9.8 * 2.5)
		if squeeze > SAG * 3.0:      # right through: the ground pushes back at once
			load += m * (squeeze - SAG * 3.0) * 60.0
		body.apply_force(h.normal * load, from - x.origin)
		var f := ahead if i > 1 or tracks else ahead.rotated(up, -angle)
		f = (f - h.normal * f.dot(h.normal)).normalized()
		var side := f.cross(h.normal)
		var grip: float = float(row[3]) * maxf(load, m * 1.2)
		if hand and i > 1:
			grip *= 0.32
		if tracks: here = v          # they slip sideways in a turn
		var push := clampf(-here.dot(side) * m * share / dt * 0.55, -grip, grip)
		if tracks:
			push *= 0.6
		var pull := 0.0
		var brake := gas != 0.0 and signf(gas) != signf(speed) and absf(speed) > 0.6
		if brake:
			pull = signf(gas) * m * 14.4 * share
		elif gas != 0.0:
			var top: float = float(row[0]) * (1.0 if gas > 0.0 else 0.35)
			pull = gas * m * float(row[1]) * share * clampf(1.25 - absf(speed) / top, 0.0, 1.0)
		else:
			pull = -clampf(speed * (9.0 if kind in ["roller", "digger", "dozer", "combine", "tractor"] else 1.4), -4.5, 4.5) * m * share      # those do not roll by themselves
		if hand:
			pull = -clampf(speed * 3.0, -7.0, 7.0) * m * share
		pull = clampf(pull, -grip * 1.4, grip * 1.4)
		var hold := from - up * HUB
		hold += up * (com - hold).dot(up) * 0.75      # pushed near its middle, so that it does not roll over in every bend
		body.apply_force(side * push + f * pull, hold - x.origin)
	air = 0.0 if ground > 1 else air + dt
	if tracks and ground > 0 and gas != 0.0: _climb(x, signf(gas))
	if tracks and ground > 0:
		var want := -steer * 1.1 * (1.0 if gas >= 0.0 else -1.0)
		body.angular_velocity.y = move_toward(body.angular_velocity.y, want, dt * 5.0)
	# two wheels lean and stay up; the others only get a little help in the air
	var level := Vector3.UP
	if ground > 0:
		level = normal.normalized()
	var right := up.cross(level)
	var help := (26.0 if two else 1.5) if ground > 0 else (9.0 if two else 3.0)
	body.angular_velocity += right * help * dt
	if two or ground == 0:
		var spin := body.angular_velocity
		var lying := spin - up * spin.dot(up)
		body.angular_velocity -= lying * minf(dt * (7.0 if two else 1.2), 1.0)

## The raised end of a track finds a step or the side of a pit and pulls itself up, as long as it can look over the top.
func _climb(x: Transform3D, way: float) -> void:
	var space := body.get_world_3d().direct_space_state
	for side: float in [-1.0, 1.0]:
		var at := Vector3(side * absf(_at[0].x), 0.5, -way * (_nose - 0.6))
		_ray.from = x * at
		_ray.to = x * (at + Vector3(0, 0, -way * 1.1))
		var h := space.intersect_ray(_ray)
		if h.is_empty() or not h.collider is StaticBody3D: continue
		_ray.from = x * (at + Vector3(0, 1.5, 0))
		_ray.to = x * (at + Vector3(0, 1.5, -way * 1.6))
		if not space.intersect_ray(_ray).is_empty(): continue
		body.apply_force(Vector3.UP * body.mass * 9.8 * 0.45 * absf(gas), _ray.from - x.origin)

func tipped() -> bool:
	return body.global_basis.y.y < 0.35

## Back on its wheels.
func right_it() -> void:
	var f := -body.global_basis.z
	f.y = 0.0
	if f.length() < 0.1: f = body.global_basis.y * Vector3(1, 0, 1)
	body.global_transform = Transform3D(Basis.looking_at(f.normalized()), body.global_position + Vector3(0, 1.3, 0))
	body.linear_velocity = Vector3(0, 1.0, 0)
	body.angular_velocity = Vector3.ZERO
	body.reset_physics_interpolation()
