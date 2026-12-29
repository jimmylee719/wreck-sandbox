class_name Park
extends Node3D
## The funfair on the pier in the east of the city (C23). The pier and the frames of the rides are buildings like all
## others (works_park.gd); here is what moves: the big wheel, the roller coaster, the merry-go-round, the pirate ship.
## They run while the fair is open and there is electricity. The wheel hangs in two bearings; without them it falls
## on its rim and rolls, preferably into town.

signal crash(at: Vector3, power: float)      # something big hit something hard
signal freed(what: String, at: Vector3)      # a ride came off
signal shriek(at: Vector3)

const DECK := WorksPark.DECK
const X0 := 346.0                # the pier begins here (+X is out to sea), 6 x 3 sections of 24 m
const MODS := Vector2i(6, 3)
const MOD := 24.0
const Z0 := -36.0
const RAMP := Rect2(328, -9, 18, 18)
const WHEEL := Vector3(382, DECK, 0)
const COASTER := Vector3(449, DECK, 0)
const CAROUSEL := Vector3(368, DECK, -24)
const SHIP := Vector3(374, DECK, 24)
const STALLS := [Vector2(353, -31), Vector2(353, -20), Vector2(353, 20), Vector2(353, 31), Vector2(396, -31), Vector2(396, -20), Vector2(396, 20), Vector2(396, 31)]
const PAINT := [Color(0.93, 0.55, 0.62), Color(0.55, 0.80, 0.78), Color(0.98, 0.80, 0.40), Color(0.62, 0.72, 0.92)]
const TRIM := [Color(0.86, 0.24, 0.20), Color(0.12, 0.58, 0.62), Color(0.90, 0.45, 0.15), Color(0.30, 0.40, 0.75)]

const N := 20                    # cabins of the wheel
const HUB := WorksPark.HUB
const RIM := WorksPark.RIM
const CARS := 5
const GAP := 2.9                 # from car to car
const LONG := 9.6                # from the axle down to the deck of the ship

static var sections := {}        # Vector2i -> City.Building
static var ramp: City.Building
static var frames := {}          # "wheel", "coaster", "carousel", "ship" -> City.Building

var life: CityLife
var buildings: Buildings
var terrain: DigTerrain
var people: People
var traffic: Traffic
var railway: Railway
var scenery: Scenery
var power := true
var running := false
var hurt := false                # a bomb fell here: from now on things may drop into the sea
var loose: Array[RigidBody3D] = []
var clock := 0.0
var _tick := 0
var _bulbs: Array[MeshInstance3D] = []
var _glowing := true
var _lost := {}                  # sections with squares missing -> how many

static func plan() -> void:
	sections = {}
	frames = {}
	var tall := DECK - WorksPark.BED
	var f := Vector3.FORWARD
	for i in MODS.x:
		for k in MODS.y:
			sections[Vector2i(i, k)] = Outskirts._put(Works.PIER, Vector3(X0 + (i + 0.5) * MOD, WorksPark.BED, Z0 + (k + 0.5) * MOD), Vector2i(4, 4), 1, 6.0, tall, f, Color.WHITE, Color.WHITE)
	ramp = Outskirts._put(Works.PIER, Vector3(RAMP.get_center().x, WorksPark.BED, 0), Vector2i(3, 3), 1, 6.0, tall, f, Color.WHITE, Color.WHITE)
	frames.wheel = Outskirts._put(Works.WHEEL, WHEEL, Vector2i(5, 4), 1, 4.5, HUB + 1.2, f, Color.WHITE, Color.WHITE)
	frames.coaster = Outskirts._put(Works.COASTER, COASTER, Vector2i(13, 10), 1, 6.0, 21.0, f, Color(0.20, 0.45, 0.72), Color(0.95, 0.42, 0.16))
	frames.carousel = Outskirts._put(Works.CAROUSEL, CAROUSEL, Vector2i(3, 3), 1, 4.7, 6.0, f, Color.WHITE, Color.WHITE)
	frames.ship = Outskirts._put(Works.GALLEON, SHIP, Vector2i(3, 2), 1, 4.7, 13.6, f, Color(0.95, 0.72, 0.20), Color(0.86, 0.24, 0.20))
	Outskirts._put(Works.GATE, Vector3(X0 + 2.5, DECK, 0), Vector2i(1, 7), 1, 2.9, 11.0, f, Color(0.96, 0.92, 0.82), Color(0.86, 0.24, 0.20))
	for i in STALLS.size():
		Outskirts._put(Works.STALL, Vector3(STALLS[i].x, DECK, STALLS[i].y), Vector2i(3, 2), 1, 1.6, 2.9, Vector3.RIGHT, PAINT[i % 4], TRIM[(i + 1) % 4])
	Outskirts._paint(Vector3(281, 0, -7), Vector3(330, 0, 7), Land.PLAZA)
	City.palms = City.palms.filter(func(p): return p.x < 270.0 or p.x < 324.0 and absf(p.z) > 10.0 or absf(p.z) > 42.0)
	for i in 4:
		for s: float in [-1.0, 1.0]:
			City.palms.append(Vector3(290.0 + i * 9.0, 0, s * 10.5))
	for x: float in [299.0, 317.0]:
		for s: float in [-1.0, 1.0]:
			Outskirts.lamps.append([Vector3(x, 0, s * 8.2), s * PI * 0.5])
	for q: Vector2 in [Vector2(359, -11), Vector2(359, 11), Vector2(391, -13.5), Vector2(391, 13.5), Vector2(406, -14.5), Vector2(406, 14.5), Vector2(406, -33), Vector2(406, 33), Vector2(486, -20), Vector2(486, 20)]:
		Outskirts.lamps.append([Vector3(q.x, DECK, q.y), 0.0 if q.x < 480.0 else PI])
	var e := X0 + MODS.x * MOD
	for i in MODS.x * 6:
		for s: float in [-1.0, 1.0]:
			Outskirts.fences.append([Vector3(X0 + i * 4.0 + 2.0, DECK, s * 35.85), 0.0, 3])
	for i in 18:
		var z := Z0 + i * 4.0 + 2.0
		Outskirts.fences.append([Vector3(e - 0.15, DECK, z), PI * 0.5, 3])
		if absf(z) > 10.0:
			Outskirts.fences.append([Vector3(X0 + 0.15, DECK, z), PI * 0.5, 3])

# ---------------------------------------------------------------- the deck

static func on_deck(x: float, z: float) -> bool:
	return x >= X0 and x < X0 + MODS.x * MOD and absf(z) < -Z0

static func within(x: float, z: float) -> bool:
	return on_deck(x, z) or RAMP.has_point(Vector2(x, z))

static func floor_at(x: float, z: float) -> float:
	if on_deck(x, z):
		return DECK
	if RAMP.has_point(Vector2(x, z)):
		return DECK * (x - RAMP.position.x) / RAMP.size.x
	return City.height(x, z)

## Is the deck still there at `p`? (true for anything just above or below it)
func holds(p: Vector3) -> bool:
	if p.y > DECK + 0.3 or p.y < -3.0 or not within(p.x, p.z):
		return false
	var b := ramp
	var i := 0
	if on_deck(p.x, p.z):
		var m := Vector2i(floori((p.x - X0) / MOD), floori((p.z - Z0) / MOD))
		b = sections[m]
		i = floori((p.x - X0 - m.x * MOD) / 6.0) * 4 + floori((p.z - Z0 - m.y * MOD) / 6.0)
	else:
		i = (floori((p.x - RAMP.position.x) / 6.0) * 3 + floori((p.z - RAMP.position.y) / 6.0)) * 2
	return _there(b, i)

func _there(b: City.Building, part: int) -> bool:
	var s: Structure = buildings.real.get(b)
	if s == null:
		return true
	var p := s.pieces[part if part >= 0 else s.pieces.size() + part]
	return is_instance_valid(p) and not p.released

func solid(p: Vector3) -> bool:
	return terrain.solid_at(p) or holds(p)

## Squares of the deck have gone: what stood on them comes down as well.
func _look_at_deck() -> void:
	for m: Vector2i in sections:
		var s: Structure = buildings.real.get(sections[m])
		if s == null:
			_lost.erase(m)
			continue
		var n := 0
		for i in 16:
			if s.pieces[i].released:
				n += 1
		if n == _lost.get(m, 0):
			continue
		_lost[m] = n
		var c := Vector3(X0 + (m.x + 0.5) * MOD, DECK, Z0 + (m.y + 0.5) * MOD)
		for b in City.buildings_near(c, MOD * 0.5):
			if b.works > Works.PIER:
				buildings.promote(b).undermine(solid, c, MOD * 0.8)
		scenery.ensure(c, MOD * 0.8)
		for i in scenery.near(c, MOD * 0.8):
			if i.standing() and i.body and i.at.y > 0.5 and not holds(i.at + Vector3(0, -0.5, 0)):
				i.body.freeze = false

# ---------------------------------------------------------------- building the parts that move

func setup() -> void:
	_build_wheel()
	_build_train()
	_build_carousel()
	_build_ship()

func _picture(mesh: Mesh, parent: Node3D, bulbs := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	parent.add_child(mi)
	if bulbs:
		_bulbs.append(mi)
	return mi

func _body(mass: float, mesh: Mesh) -> RigidBody3D:
	var b := RigidBody3D.new()
	b.mass = mass
	b.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	b.freeze = true
	b.set_meta("fair", true)
	add_child(b)
	if mesh:
		_picture(mesh, b)
	return b

static func _box(b: Node3D, size: Vector3, at: Vector3, turn := Basis.IDENTITY) -> void:
	Buildings._shape(b, size, Transform3D(turn, at))

## Somebody sitting: seen from far away, so only a few blocks.
static func _sitting(st: SurfaceTool, at: Vector3, k: int, arms_up: bool) -> void:
	var shirt := Color.from_hsv(fposmod(k * 0.37, 1.0), 0.65, 0.85)
	var skin: Color = [Color(0.95, 0.76, 0.62), Color(0.66, 0.46, 0.33), Color(0.85, 0.65, 0.50)][k % 3]
	MeshUtil.add_box(st, at + Vector3(0, 0.3, 0), Vector3(0.42, 0.6, 0.28), shirt)
	MeshUtil.add_box(st, at + Vector3(0, 0.76, 0), Vector3(0.27, 0.3, 0.27), skin)
	MeshUtil.add_box(st, at + Vector3(0, 0.93, 0.02), Vector3(0.3, 0.1, 0.3), [Color(0.12, 0.09, 0.08), Color(0.35, 0.2, 0.1), Color(0.75, 0.58, 0.3)][(k / 2) % 3])
	for x: float in [-1.0, 1.0]:
		MeshUtil.add_box(st, at + Vector3(x * 0.27, 0.85 if arms_up else 0.35, 0), Vector3(0.11, 0.6 if arms_up else 0.45, 0.12), skin if arms_up else shirt)

## An outline in the XY plane, `w` wide to both sides; `w1` at its lowest points.
static func _slab(st: SurfaceTool, pts: Array, w1: float, w: float, col: Color, z0 := 0.0) -> void:
	var lo := INF
	var hi := -INF
	var mid := Vector3.ZERO
	for p: Vector2 in pts:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
		mid += Vector3(p.x, p.y, z0) / pts.size()
	var l := []
	var r := []
	for p: Vector2 in pts:
		var q := lerpf(w1, w, (p.y - lo) / maxf(hi - lo, 0.01))
		l.append(Vector3(p.x, p.y, z0 - q))
		r.append(Vector3(p.x, p.y, z0 + q))
	for i in pts.size():
		var j := (i + 1) % pts.size()
		var out: Vector3 = (l[i] + r[j]) * 0.5 - mid
		BlastFx._face(st, [l[i], l[j], r[j]], out, col)
		BlastFx._face(st, [l[i], r[j], r[i]], out, col)
	for i in range(1, pts.size() - 1):
		BlastFx._face(st, [l[0], l[i], l[i + 1]], Vector3.FORWARD, col)
		BlastFx._face(st, [r[0], r[i], r[i + 1]], Vector3.BACK, col)

# ---------------------------------------------------------------- the big wheel

var wheel: RigidBody3D
var cabins: Array = []           # [picture or null once it has dropped, sway, how fast]
var wheel_loose := false
var wheel_gone := false          # broken up
var head := -1.0                 # which way it rolls
var spin := 0.0
var turned := 0.0
var rolled := 0.0                # seconds since it came off
var stuck := 0.0                 # seconds it has been standing still
var strength := 34.0             # what it takes before it breaks up
var knocks := 0
var top_speed := 0.0
var _was := Vector3.ZERO

static func _pin(i: float) -> Vector3:
	return Vector3(cos(i / N * TAU), sin(i / N * TAU), 0) * RIM

## Some segments of the wheel, seen from its axle.
static func _segments(st: SurfaceTool, from: int, n: int) -> void:
	for i in range(from, from + n):
		var a := _pin(i)
		var b := _pin(i + 1)
		var d := atan2(b.y - a.y, b.x - a.x)
		for z: float in [-1.7, 1.7]:
			var o := Vector3(0, 0, z)
			MeshUtil.add_box(st, (a + b) * 0.5 + o, Vector3(a.distance_to(b) + 0.1, 0.42, 0.34), WorksPark.CREAM, Basis(Vector3.BACK, d))
			var c := a * 0.87
			var e := b * 0.87
			MeshUtil.add_box(st, (c + e) * 0.5 + o, Vector3(c.distance_to(e) + 0.1, 0.24, 0.22), WorksPark.TEAL, Basis(Vector3.BACK, d))
			for q: Array in [[a, e], [c, b]]:
				var v: Vector3 = q[1] - q[0]
				MeshUtil.add_box(st, (q[0] + q[1]) * 0.5 + o, Vector3(v.length(), 0.14, 0.14), WorksPark.TEAL, Basis(Vector3.BACK, atan2(v.y, v.x)))
			var s := a * 0.91
			MeshUtil.add_box(st, s * 0.5 + Vector3(0, 0, z * 0.85), Vector3(s.length(), 0.2, 0.2), WorksPark.RED if i % 2 == 0 else WorksPark.CREAM, Basis(Vector3.BACK, atan2(a.y, a.x)))
			for q in 3:
				MeshUtil.add_box(st, a.lerp(b, (q + 0.5) / 3.0) + Vector3(0, 0, z * 1.12), Vector3(0.3, 0.3, 0.16), WorksPark.BULB)
				if i % 2 == 0:
					MeshUtil.add_box(st, a * (0.3 + q * 0.2) + Vector3(0, 0, z * 0.95), Vector3(0.28, 0.28, 0.16), WorksPark.BULB)
		for q: Vector3 in [a, a * 0.87]:
			MeshUtil.add_box(st, q, Vector3(0.22, 0.22, 3.6), WorksPark.CREAM)

static func _hub(st: SurfaceTool) -> void:
	for q in 3:
		MeshUtil.add_box(st, Vector3.ZERO, Vector3(2.6, 1.5, 3.7), WorksPark.RED, Basis(Vector3.BACK, q * PI / 3.0))
	MeshUtil.add_box(st, Vector3.ZERO, Vector3(0.7, 0.7, 6.6), Works.DARK)

func _cabin_mesh(k: int) -> ArrayMesh:
	return MeshUtil.cached("cabin%d" % (k % 8), func(st: SurfaceTool):
		var col: Color = TRIM[k % 4]
		MeshUtil.add_box(st, Vector3(0, -0.25, 0), Vector3(0.16, 0.6, 3.2), Works.DARK)
		MeshUtil.add_box(st, Vector3(0, -0.62, 0), Vector3(2.2, 0.24, 2.7), col.darkened(0.15))
		MeshUtil.add_box(st, Vector3(0, -2.05, 0), Vector3(2.3, 0.75, 2.7), col)
		MeshUtil.add_box(st, Vector3(0, -2.5, 0), Vector3(1.9, 0.2, 2.3), col.darkened(0.3))
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				MeshUtil.add_box(st, Vector3(x * 1.05, -1.2, z * 1.25), Vector3(0.12, 1.1, 0.12), WorksPark.CREAM)
			MeshUtil.add_box(st, Vector3(x * 1.17, -2.0, 0), Vector3(0.06, 0.26, 2.0), WorksPark.BULB)
			if (k + int(x)) % 3 != 0:
				_sitting(st, Vector3(x * 0.55, -1.9, 0.3 - (k % 2) * 0.6), k * 3 + int(x), false))

func _build_wheel() -> void:
	wheel = _body(170.0, MeshUtil.cached("big_wheel", func(st: SurfaceTool):
		_segments(st, 0, N)
		_hub(st)))
	wheel.position = WHEEL + Vector3(0, HUB, 0)
	for i in N:                  # one can throw a bomb through it as long as it hangs there
		var a := _pin(i)
		var b := _pin(i + 1)
		_box(wheel, Vector3(a.distance_to(b), 0.6, 3.8), (a + b) * 0.5, Basis(Vector3.BACK, atan2(b.y - a.y, b.x - a.x)))
	_box(wheel, Vector3(2.4, 2.4, 3.8), Vector3.ZERO)
	for i in N:
		var mi := _picture(_cabin_mesh(i), self)
		cabins.append([mi, 0.0, 0.0])
	_hang_cabins(0.0, Vector3.ZERO)

## The cabins hang from their pins like pendulums.
func _hang_cabins(dt: float, push: Vector3) -> void:
	for i in N:
		var c: Array = cabins[i]
		if c[0] == null:
			continue
		var x := wheel.transform
		c[2] += (-9.8 / 1.5 * sin(c[1]) - push.x * 0.5 - c[2] * 0.7) * dt
		c[2] = clampf(c[2], -3.0, 3.0)
		c[1] = clampf(c[1] + c[2] * dt, -1.3, 1.3)
		var across := Vector3(x.basis.z.x, 0, x.basis.z.z)
		var yaw := atan2(across.x, across.z) if across.length() > 0.2 else 0.0
		c[0].transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, c[1]), x * _pin(i))

func _drop_cabin(i: int, vel: Vector3) -> void:
	var c: Array = cabins[i]
	if c[0] == null:
		return
	var b := _body(5.0, null)
	b.freeze = false
	_box(b, Vector3(2.2, 2.0, 2.6), Vector3(0, -1.5, 0))
	b.add_collision_exception_with(wheel)      # or it would be stopped by its own cabins, like a lorry by a wedge
	b.transform = c[0].transform
	c[0].reparent(b, false)
	c[0].transform = Transform3D.IDENTITY
	c[0] = null
	b.linear_velocity = vel.limit_length(22.0) + Vector3(0, 1.5, 0)
	b.angular_velocity = Vector3(randf_range(-2, 2), randf_range(-2, 2), randf_range(-3, 3))
	b.reset_physics_interpolation()
	_let_go(b)
	if randf() < 0.6:
		people.toss(b.position + Vector3(0, 0.6, 2.0 * [-1.0, 1.0].pick_random()), vel * 0.5 + Vector3(randf_range(-2, 2), 4, randf_range(-3, 3)))

func _let_go(b: RigidBody3D) -> void:
	b.sleeping = false
	loose.append(b)
	if b.mass > 10.0 and b != wheel:      # the big ones do damage where they land
		b.contact_monitor = true
		b.max_contacts_reported = 6
		b.set_meta("was", b.linear_velocity)
	while loose.size() > 60:
		var old: RigidBody3D = loose.pop_front()
		if is_instance_valid(old) and old != wheel:
			old.queue_free()

## Off its bearings. `push`: what threw it out.
func free_wheel(push: Vector3) -> void:
	if wheel_loose:
		return
	wheel_loose = true
	rolled = 0.0
	for c in wheel.get_children():
		if c is CollisionShape3D:
			c.queue_free()
	var cs := CollisionShape3D.new()
	var round_ := CylinderShape3D.new()
	round_.radius = RIM + 0.2
	round_.height = 3.9
	cs.shape = round_
	cs.rotation.x = PI * 0.5
	wheel.add_child(cs)
	var m := PhysicsMaterial.new()
	m.friction = 1.0
	m.bounce = 0.08
	wheel.physics_material_override = m
	wheel.contact_monitor = true
	wheel.max_contacts_reported = 12
	wheel.continuous_cd = true
	wheel.set_meta("own_air", true)
	wheel.can_sleep = true
	wheel.freeze = false
	wheel.linear_velocity = Vector3(head * maxf(5.0, absf(push.x)), maxf(push.y, 0.0), clampf(push.z, -0.6, 0.6))
	wheel.angular_velocity = Vector3(0, 0, -head * 0.3)
	_was = wheel.linear_velocity
	freed.emit("wheel", wheel.position)
	_let_go(wheel)
	for q in 3:
		shriek.emit(wheel.position + Vector3(randf_range(-9, 9), -10, 0))

func _turn_wheel(dt: float) -> void:
	spin = move_toward(spin, 0.13 if running else 0.0, dt * 0.03)
	turned += spin * dt
	wheel.transform = Transform3D(Basis(Vector3.BACK, turned), WHEEL + Vector3(0, HUB, 0))
	_hang_cabins(dt, Vector3(sin(clock * 0.9) * 0.12, 0, 0))
	if not _there(frames.wheel, -1) or not _there(frames.wheel, -2):
		free_wheel(Vector3(head * 4.0, 0, 0))

func _roll(dt: float) -> void:
	if wheel.sleeping:
		return
	rolled += dt
	var p := wheel.position
	var v := wheel.linear_velocity
	var axis := wheel.basis.z.normalized()
	var up := absf(axis.y)
	var ground := floor_at(p.x, p.z)
	var speed := v.x * head
	top_speed = maxf(top_speed, speed)
	_hang_cabins(dt, (v - _was) / dt * 0.2)
	stuck = stuck + dt if rolled > 6.0 and p.x < 330.0 and absf(speed) < 1.5 else 0.0
	if stuck > 1.0:      # a hoop that stands still falls over
		knocks = 3
	if (knocks >= 3 or rolled > 45.0) and v.length() < 6.0 and up < 0.5:
		wheel.apply_torque(axis.cross(Vector3.UP * (1.0 if axis.y >= 0.0 else -1.0)) * wheel.mass * 45.0)
	if knocks < 3 and rolled < 45.0 and up < 0.5:
		# it keeps its balance as long as it is fast, and steers a little like a hoop does
		var way := Vector3(head, 0, clampf(sin(rolled * 0.55) * 0.045 - p.z * 0.03, -0.15, 0.15)).normalized()
		var want := Vector3.UP.cross(way)
		if want.dot(axis) < 0.0:
			want = -want
		var inertia := wheel.mass * RIM * RIM * 0.25
		var w := wheel.angular_velocity
		wheel.apply_torque((axis.cross(want) * 3.0 - (w - axis * w.dot(axis)) * 2.6) * inertia)
		if p.y < ground + RIM + 2.0:
			wheel.apply_central_force(Vector3(head, 0, 0) * wheel.mass * clampf((15.0 - speed) * 1.2, 0.0, 8.0))
		if within(p.x, p.z) and p.y < DECK + RIM:      # over the hole that the bomb has made it rides on the wreckage
			wheel.apply_central_force(Vector3.UP * wheel.mass * (9.8 + clampf((DECK + RIM - p.y) * 6.0 - v.y * 3.0, -6.0, 14.0)))
	if Land.shore(p.x, p.z) > 4.0 and p.y - RIM * sqrt(1.0 - up * up) < City.SEA_Y - 1.0 and not on_deck(p.x, p.z):
		wheel.linear_damp = 0.7      # in the water
		wheel.angular_damp = 0.7
	else:
		wheel.linear_damp = 0.0
		wheel.angular_damp = 0.0
	for i in N:
		if cabins[i][0]:
			var pin := wheel.transform * _pin(i)
			if pin.y < maxf(floor_at(pin.x, pin.z), City.SEA_Y) + 2.45:
				_drop_cabin(i, (v + wheel.angular_velocity.cross(pin - p)) * 0.6 + Vector3(v.x * 0.35, 1.0, randf_range(3, 6) * [-1.0, 1.0].pick_random()))
	_clear_the_way(p, v)
	if speed > 3.0 and railway.mow(p, axis, RIM + 4.0, 4.8, v) > 0:
		crash.emit(p + Vector3(head * RIM * 0.75, -14, 0), 9.0)
		wheel.apply_central_impulse(-v * wheel.mass * 0.4)
		knocks += 1
		strength -= 9.0
	var jolt := (v - _was).length()
	var lost := (_was - v).x * head      # of its way forward
	_was = v
	var hard := false            # a house or the railway, not just a car
	for b in wheel.get_colliding_bodies():
		_hits(b, v, maxf(jolt, v.length() * 0.35))
		hard = hard or b is Piece or b.has_meta("building") or b.has_meta("rail")
	if jolt > 3.0 and rolled > 0.1:
		if hard and p.x < 330.0:      # the gate and the drop from the axle do not stop it
			knocks += 1
			strength -= jolt
		crash.emit(p + Vector3(head * RIM * 0.6, -RIM * 0.6, 0), jolt)
		if strength <= 0.0 or up > 0.8 or (hard and knocks >= 3):
			_break_wheel()

## Something as heavy as this breaks what it runs into.
func _hits(b: Node, v: Vector3, power: float) -> void:
	if b is Piece:
		if not b.released:
			b.structure.hit(b.global_position, 260.0 + power * 90.0, 3.5, b, v + Vector3(0, 1, 0))
	elif b.has_meta("building"):
		buildings.promote(b.get_meta("building"))
	elif b.has_meta("rail"):
		railway.hit(b, 40.0 + power * 25.0)
	elif b is RigidBody3D and b.freeze and not b.has_meta("fair"):
		b.freeze = false
		b.apply_central_impulse((v + Vector3(0, 3, 0)) * b.mass * 0.6)

## Lamps snap off, cars are knocked aside, people run.
func _clear_the_way(p: Vector3, v: Vector3) -> void:
	if v.length() < 2.0:
		return
	var ground := floor_at(p.x, p.z)
	if traffic.highway and _tick % 5 == 0 and traffic.highway.mow(wheel, RIM + 3.0, 3.5):      # straight through the motorway
		crash.emit(p + Vector3(head * RIM * 0.8, -6, 0), 9.0)
		wheel.apply_central_impulse(-v * wheel.mass * 0.15)
	if _tick % 5 == 0:
		scenery.ensure(Vector3(p.x + head * 16.0, ground, p.z), 20.0)
		for i in scenery.near(Vector3(p.x + head * 9.0, ground, p.z), 15.0):
			if i.standing() and i.body and absf(i.at.z - p.z) < 3.2:
				i.body.freeze = false
				i.body.apply_central_impulse(Vector3(v.x * 0.7, 3.0, randf_range(-4, 4)) * i.body.mass)
	for i in range(traffic.cars.size() - 1, -1, -1):
		var c := traffic.cars[i]
		var dx := (c.pos.x - p.x) * head
		if absf(c.pos.z - p.z) < 3.6 and dx > -4.0 and dx < 11.0 and not c.waiting:
			traffic._wreck(i, Vector3(v.x * 0.9, 5.0, signf(c.pos.z - p.z + 0.01) * 5.0))
			crash.emit(c.pos, 2.0)
		elif absf(c.pos.z - p.z) < 14.0 and dx > 0.0 and dx < 70.0:
			c.shocked = maxf(c.shocked, 1.0)
	if _tick % 15 == 0:
		people.flee(Vector3(p.x, 0, p.z), 60.0)
	for q in people.list:
		if q.on_ground() and absf(q.pos.z - p.z) < 2.6 and absf(q.pos.x - p.x - head * 3.0) < 6.0 and q.state != People.AWAY:
			q.fear = Vector3(p.x, 0, p.z)
			people._throw(q, Vector3(v.x * 0.5, 5.0, signf(q.pos.z - p.z + 0.01) * 7.0))

func _break_wheel() -> void:
	if wheel_gone:
		return
	wheel_gone = true
	var x := wheel.transform
	var v := wheel.linear_velocity
	var w := wheel.angular_velocity
	for i in N:
		var pin := x * _pin(i)
		_drop_cabin(i, (v + w.cross(pin - x.origin)) * 0.6)
	const EACH := 4
	for k in N / EACH:
		var mid := _pin((k + 0.5) * EACH) * 0.75
		var b := _body(26.0, MeshUtil.cached("wheel_part%d" % k, func(st: SurfaceTool):
			var raw := SurfaceTool.new()
			raw.begin(Mesh.PRIMITIVE_TRIANGLES)
			_segments(raw, k * EACH, EACH)
			st.append_from(raw.commit(), 0, Transform3D(Basis.IDENTITY, -mid))))
		for i in EACH:
			var a := _pin(k * EACH + i)
			var e := _pin(k * EACH + i + 1)
			_box(b, Vector3(a.distance_to(e) * 0.96, 3.0, 3.6), (a + e) * 0.5 * 0.935 - mid, Basis(Vector3.BACK, atan2(e.y - a.y, e.x - a.x)))
			_box(b, Vector3(RIM * 0.75, 0.3, 3.0), a * 0.45 - mid, Basis(Vector3.BACK, atan2(a.y, a.x)))
		b.transform = x * Transform3D(Basis.IDENTITY, mid)
		b.freeze = false
		b.linear_velocity = v + w.cross(x.basis * mid) * 0.7 + x.basis * mid.normalized() * 2.0
		b.angular_velocity = w * 0.7
		b.reset_physics_interpolation()
		_let_go(b)
	wheel.collision_layer = 0
	wheel.collision_mask = 0
	wheel.freeze = true
	wheel.visible = false
	crash.emit(x.origin, 14.0)

# ---------------------------------------------------------------- the roller coaster

var cars: Array[RigidBody3D] = []
var at := 0.0                    # metres from the station to the middle of the train
var pace := 0.0
var rest := 0.0                  # seconds until it leaves
var derailed := false
var rounds := 0
const STOP := -1.0

func _build_train() -> void:
	for i in CARS:
		var b := _body(6.0, MeshUtil.cached("coaster_car%d" % i, func(st: SurfaceTool):
			var col := Color(0.90, 0.20, 0.22) if i % 2 == 0 else Color(0.98, 0.78, 0.20)
			MeshUtil.add_box(st, Vector3(0, 0.42, 0), Vector3(1.7, 0.34, 2.5), col)
			for x: float in [-1.0, 1.0]:
				MeshUtil.add_box(st, Vector3(x * 0.82, 0.72, 0.05), Vector3(0.14, 0.4, 2.3), col.darkened(0.12))
				for z: float in [-0.85, 0.85]:
					MeshUtil.add_box(st, Vector3(x * 0.66, 0.14, z), Vector3(0.24, 0.3, 0.5), Works.DARK)
			MeshUtil.add_box(st, Vector3(0, 0.75, -1.12), Vector3(1.5, 0.5, 0.2), col, Basis(Vector3.RIGHT, 0.4))
			if i == 0:
				MeshUtil.add_box(st, Vector3(0, 0.5, -1.45), Vector3(1.2, 0.36, 0.7), Color(0.98, 0.78, 0.20), Basis(Vector3.RIGHT, 0.25))
				for x: float in [-0.4, 0.4]:
					MeshUtil.add_box(st, Vector3(x, 0.6, -1.8), Vector3(0.24, 0.16, 0.08), WorksPark.BULB)
			for r in 2:
				MeshUtil.add_box(st, Vector3(0, 0.98, 0.0 + r * 1.05), Vector3(1.4, 0.75, 0.14), Works.DARK)
				for s in 2:
					_sitting(st, Vector3((s - 0.5) * 0.72, 0.62, -0.3 + r * 1.05), i * 5 + r * 2 + s, (i + r + s) % 3 != 0)))
		_box(b, Vector3(1.6, 0.9, 2.5), Vector3(0, 0.75, 0))
		cars.append(b)
	at = STOP
	rest = 6.0
	_place_train()

func car_at(i: int) -> float:
	return at + ((CARS - 1) * 0.5 - i) * GAP

func _place_train() -> void:
	for i in CARS:
		cars[i].transform = Transform3D(Basis.IDENTITY, COASTER) * WorksPark.on_track(car_at(i))

func _run_train(dt: float) -> void:
	var t := WorksPark.track()
	var all: float = t[2]
	var on := power and running
	if rest > 0.0:
		rest -= dt
		if rest <= 0.0:
			if on:
				pace = 0.5
			else:
				rest = 1.0
		return
	var m := fposmod(at, all)
	var pull := 0.0
	for i in CARS:               # gravity works on every car
		pull += 9.8 * WorksPark.on_track(car_at(i)).basis.z.y / CARS
	if m < t[3][1] or m > all + STOP - 0.05:
		var chain := 4.6 if power else 0.0
		pace = move_toward(maxf(pace, 0.0), chain, dt * (3.0 if m < t[3][0] else 6.0))
	elif m > t[3][2]:            # brakes, then slowly up to the platform
		var left := all + STOP - m
		pace = move_toward(pace, clampf(left * 0.7, 0.0, 4.0), dt * 9.0)
		if left < 0.15:
			pace = 0.0
			at = STOP
			rest = 14.0
			rounds += 1
	else:
		pace = maxf(pace + (pull - 0.0065 * pace * pace - 0.05) * dt, 2.0)
	at = fposmod(at + pace * dt, all) if rest <= 0.0 else at
	_place_train()
	if pull > 4.0 and pace > 7.0 and _tick % 50 == 0:
		shriek.emit(cars[0].position)
	var n := WorksPark.spans()
	var s: Structure = buildings.real.get(frames.coaster)
	if s and s.broken_count > 0:
		for i in CARS:
			for ahead: float in [0.0, 1.5]:
				if not _there(frames.coaster, int(fposmod(car_at(i) + ahead, all) / all * n) % n):
					derail()
					return

func derail(push := Vector3.ZERO) -> void:
	if derailed:
		return
	derailed = true
	for i in CARS:
		var b := cars[i]
		b.freeze = false
		b.linear_velocity = -b.basis.z * pace + push * randf_range(0.6, 1.0)
		b.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * (0.4 + pace * 0.08)
		_let_go(b)
		people.toss(b.position + b.basis.y * 2.0, b.linear_velocity * 0.8 + Vector3(randf_range(-2, 2), 5, randf_range(-2, 2)))
	freed.emit("coaster", cars[0].position)
	shriek.emit(cars[0].position)

# ---------------------------------------------------------------- the merry-go-round

var carousel: RigidBody3D
var horses: Array[MeshInstance3D] = []
var carousel_loose := false
var _whirl := 0.0
var _whirled := 0.0

func _build_carousel() -> void:
	carousel = _body(14.0, MeshUtil.cached("carousel", func(st: SurfaceTool):
		for k in 12:             # a striped tent: one wedge after the other
			var a := k / 12.0 * TAU
			var b := (k + 1) / 12.0 * TAU
			var p := Vector3(cos(a) * 6.9, 4.9, sin(a) * 6.9)
			var q := Vector3(cos(b) * 6.9, 4.9, sin(b) * 6.9)
			var mid := (p + q) * 0.5
			var col := WorksPark.RED if k % 2 == 0 else WorksPark.CREAM
			BlastFx._face(st, [p, q, Vector3(0, 7.4, 0)], Vector3(mid.x, 6.0, mid.z), col)
			BlastFx._face(st, [p, q, Vector3(0, 5.0, 0)], Vector3.DOWN, WorksPark.CREAM.darkened(0.15))
			var turn := Basis(Vector3.UP, -(a + b) * 0.5)
			MeshUtil.add_box(st, mid + Vector3(0, -0.2, 0), Vector3(0.16, 0.7, p.distance_to(q) + 0.06), WorksPark.TEAL if k % 2 == 0 else Works.YELLOW, turn)
			for z: float in [-0.9, 0.9]:
				MeshUtil.add_box(st, mid * Vector3(1.02, 1, 1.02) + turn * Vector3(0, -0.2, z), Vector3(0.12, 0.24, 0.24), WorksPark.BULB, turn)
			var f := Vector3(cos((a + b) * 0.5), 0, sin((a + b) * 0.5))
			MeshUtil.add_box(st, f * 3.4 + Vector3(0, 0.46, 0), Vector3(5.8, 0.16, 3.4 * 0.98), PLANK if k % 2 == 0 else PLANK.darkened(0.1), turn)
			MeshUtil.add_box(st, f * 1.35 + Vector3(0, 2.7, 0), Vector3(0.1, 4.4, 0.66), Works.GLASS if k % 2 == 0 else Works.YELLOW, turn)
		MeshUtil.add_box(st, Vector3(0, 7.7, 0), Vector3(0.4, 0.8, 0.4), Works.YELLOW)))
	carousel.position = CAROUSEL
	_box(carousel, Vector3(11.4, 0.2, 11.4), Vector3(0, 0.5, 0))
	_box(carousel, Vector3(11.4, 1.0, 11.4), Vector3(0, 5.3, 0))
	for k in 14:
		var mi := _picture(MeshUtil.cached("horse%d" % (k % 4), func(st: SurfaceTool): _horse(st, k)), carousel)
		horses.append(mi)
	_ride_horses()

const PLANK := Color(0.72, 0.55, 0.37)

static func _horse(st: SurfaceTool, k: int) -> void:
	var c: Color = [Color(0.95, 0.94, 0.90), Color(0.55, 0.36, 0.24), Color(0.28, 0.24, 0.24), Color(0.86, 0.72, 0.52)][k % 4]
	var t: Color = TRIM[k % 4]
	MeshUtil.add_box(st, Vector3(0, 0.4, 0), Vector3(0.1, 5.4, 0.1), Works.YELLOW)
	MeshUtil.add_box(st, Vector3.ZERO, Vector3(0.44, 0.5, 1.3), c)
	MeshUtil.add_box(st, Vector3(0, 0.42, -0.72), Vector3(0.28, 0.8, 0.36), c, Basis(Vector3.RIGHT, -0.5))
	MeshUtil.add_box(st, Vector3(0, 0.78, -1.05), Vector3(0.26, 0.28, 0.6), c, Basis(Vector3.RIGHT, 0.35))
	MeshUtil.add_box(st, Vector3(0, 0.6, -0.55), Vector3(0.12, 0.8, 0.2), t, Basis(Vector3.RIGHT, -0.5))
	MeshUtil.add_box(st, Vector3(0, 0.0, 0.78), Vector3(0.14, 0.6, 0.16), t, Basis(Vector3.RIGHT, -0.4))
	MeshUtil.add_box(st, Vector3(0, 0.24, 0.05), Vector3(0.5, 0.14, 0.5), t)
	for x: float in [-0.14, 0.14]:
		MeshUtil.add_box(st, Vector3(x, -0.5, -0.5), Vector3(0.13, 0.6, 0.13), c, Basis(Vector3.RIGHT, 0.7))
		MeshUtil.add_box(st, Vector3(x, -0.5, 0.5), Vector3(0.13, 0.6, 0.13), c, Basis(Vector3.RIGHT, -0.6))
	if k % 4 != 2:
		_sitting(st, Vector3(0, 0.3, 0.05), k, false)

func _ride_horses() -> void:
	for k in horses.size():
		var a := k / float(horses.size()) * TAU
		var r := 5.3 if k % 2 == 0 else 3.5
		horses[k].transform = Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * r, 1.75 + 0.32 * sin(_whirled * 3.0 + k * 1.9), sin(a) * r))

func _turn_carousel(dt: float) -> void:
	_whirl = move_toward(_whirl, 0.62 if running and fposmod(clock, 60.0) > 12.0 else 0.0, dt * 0.12)
	_whirled += _whirl * dt
	carousel.transform = Transform3D(Basis(Vector3.UP, _whirled), CAROUSEL)
	if _whirl > 0.01 and people.focus.distance_squared_to(CAROUSEL) < 300.0 * 300.0:
		_ride_horses()
	if not _there(frames.carousel, -1) or not _there(frames.carousel, 0):
		free_carousel(Vector3(0, 6, 0))

func free_carousel(push: Vector3) -> void:
	if carousel_loose:
		return
	carousel_loose = true
	carousel.position.y += 0.3
	carousel.freeze = false
	carousel.linear_velocity = push
	carousel.angular_velocity = Vector3(randf_range(-0.4, 0.4), 4.0 + _whirl * 4.0, randf_range(-0.4, 0.4))
	_let_go(carousel)
	freed.emit("carousel", carousel.position)
	for k in 5:
		var a := randf() * TAU
		people.toss(CAROUSEL + Vector3(cos(a) * 5.0, 2.5, sin(a) * 5.0), push * 0.6 + Vector3(cos(a) * 6.0, 5, sin(a) * 6.0))

# ---------------------------------------------------------------- the pirate ship

var ship: RigidBody3D
var swing := 0.0                 # radians
var swing_v := 0.0
var ship_loose := false

func _build_ship() -> void:
	ship = _body(16.0, MeshUtil.cached("pirate_ship", func(st: SurfaceTool):
		var wood := Color(0.50, 0.30, 0.18)
		var y := -LONG
		# seen from the side: keel, bow and stern curve up
		_slab(st, [Vector2(-3.4, y - 1.5), Vector2(3.4, y - 1.5), Vector2(5.4, y - 0.5), Vector2(6.4, y + 1.5), Vector2(4.6, y + 0.6), Vector2(-4.6, y + 0.6), Vector2(-6.4, y + 1.5), Vector2(-5.4, y - 0.5)], 1.0, 1.75, wood)
		_slab(st, [Vector2(-5.5, y - 0.1), Vector2(5.5, y - 0.1), Vector2(5.9, y + 0.3), Vector2(-5.9, y + 0.3)], 1.8, 1.84, Works.YELLOW)
		for x: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(x * 5.7, y + 1.0, 0), Vector3(1.6, 1.0, 3.2), wood.lightened(0.12))
			MeshUtil.add_box(st, Vector3(x * 5.7, y + 1.6, 0), Vector3(1.9, 0.16, 3.6), WorksPark.RED)
			MeshUtil.add_box(st, Vector3(x * 6.6, y + 2.1, 0), Vector3(0.3, 1.6, 0.3), Works.YELLOW, Basis(Vector3.BACK, -x * 0.6))
			for z: float in [-1.0, 1.0]:      # the arms it hangs from
				var a := Vector3(x * 3.6, y + 0.4, z * 1.7)
				var b := Vector3(x * 0.4, 0, z * 2.0)
				MeshUtil.add_box(st, (a + b) * 0.5, Vector3(0.3, a.distance_to(b), 0.3), WorksPark.CREAM, Basis(Vector3.BACK, atan2(a.x - b.x, b.y - a.y)))
				for q in 5:
					MeshUtil.add_box(st, a.lerp(b, (q + 0.5) / 5.0), Vector3(0.38, 0.22, 0.38), WorksPark.BULB)
				for q in 3:
					MeshUtil.add_box(st, Vector3(x * (1.1 + q * 1.3), y - 0.6, z * 1.62), Vector3(0.5, 0.5, 0.1), Works.DARK)
		MeshUtil.add_box(st, Vector3(0, 0, 0), Vector3(1.2, 1.2, 4.6), WorksPark.RED, Basis(Vector3.BACK, PI * 0.25))
		MeshUtil.add_box(st, Vector3(0, y + 3.6, 0), Vector3(0.3, 6.4, 0.3), wood.darkened(0.2))
		MeshUtil.add_box(st, Vector3(0, y + 4.6, 0), Vector3(0.24, 0.2, 3.2), wood.darkened(0.2))
		for q in 4:
			MeshUtil.add_box(st, Vector3(0.12, y + 2.4 + q * 0.55, 0), Vector3(0.08, 0.55, 2.9), WorksPark.CREAM if q % 2 == 0 else WorksPark.RED)
		for r in 6:
			var x := (r - 2.5) * 1.35
			MeshUtil.add_box(st, Vector3(x + signf(x) * 0.5, y + 1.0, 0), Vector3(0.16, 1.0, 2.8), WorksPark.RED.darkened(0.2))
			for s in 3:
				if (r * 3 + s) % 5 != 0:
					_sitting(st, Vector3(x, y + 0.62, (s - 1) * 0.9), r * 3 + s, (r + s) % 2 == 0)))
	ship.position = SHIP + Vector3(0, WorksPark.SHIP_HUB, 0)
	_box(ship, Vector3(10.0, 2.0, 3.4), Vector3(0, -LONG - 0.5, 0))
	_box(ship, Vector3(1.0, LONG, 3.0), Vector3(0, -LONG * 0.5, 0))

## A pendulum. The motor under the keel pushes it along, then the brake holds it.
func _swing_ship(dt: float) -> void:
	var go := running and fposmod(clock, 48.0) > 14.0 and fposmod(clock, 48.0) < 40.0
	var acc := -9.8 / LONG * sin(swing)
	if go and absf(swing) < 1.1:
		acc += 0.16 * (signf(swing_v) if absf(swing_v) > 0.02 else 1.0)
	swing_v += (acc - swing_v * (0.02 if go else 0.35)) * dt
	swing += swing_v * dt
	if not go and absf(swing) < 0.01 and absf(swing_v) < 0.01:
		swing = 0.0
		swing_v = 0.0
	ship.transform = Transform3D(Basis(Vector3.BACK, swing), SHIP + Vector3(0, WorksPark.SHIP_HUB, 0))
	if not _there(frames.ship, -1):
		free_ship(Vector3.ZERO)

func free_ship(push: Vector3) -> void:
	if ship_loose:
		return
	ship_loose = true
	ship.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	ship.center_of_mass = Vector3(0, -LONG, 0)
	ship.freeze = false
	ship.angular_velocity = Vector3(0, 0, swing_v)
	ship.linear_velocity = ship.basis * Vector3(swing_v * LONG, 0, 0) + push
	_let_go(ship)
	freed.emit("ship", ship.position)
	for k in 5:
		var from := ship.transform * Vector3(randf_range(-4, 4), -LONG + 1.8, randf_range(-1, 1))
		people.toss(from, ship.linear_velocity * 0.7 + Vector3(randf_range(-3, 3), 5, randf_range(-3, 3)))

# ---------------------------------------------------------------- every tick, and bombs

func set_power(on: bool) -> void:
	power = on

func _physics_process(dt: float) -> void:
	clock += dt
	_tick += 1
	running = life.fair() and power
	if not wheel_loose:
		_turn_wheel(dt)
	elif not wheel_gone:
		_roll(dt)
	if not derailed:
		_run_train(dt)
	if not carousel_loose:
		_turn_carousel(dt)
	if not ship_loose:
		_swing_ship(dt)
	for b in loose:
		if is_instance_valid(b) and b.has_meta("was") and not b.sleeping:
			var was: Vector3 = b.get_meta("was")
			var jolt := (b.linear_velocity - was).length()
			b.set_meta("was", b.linear_velocity)
			if jolt > 2.5:
				crash.emit(b.global_position, minf(jolt * 0.6, 7.0))
				for o in b.get_colliding_bodies():
					_hits(o, was, jolt)
	if _tick % 10 == 0:
		_look_at_deck()
		var lit := power and life.lights(ramp.seed - 1) > 0.5
		if lit != _glowing:
			_glowing = lit
			for mi in _bulbs:
				if is_instance_valid(mi):
					mi.material_override = null if lit else MeshUtil.dark_material()

func blast(c: Vector3, r: float) -> void:
	hurt = hurt or near(c, r * 3.0)
	if c.x < 250.0 and not wheel_loose and c.distance_to(WHEEL) > 90.0:
		return
	if not wheel_loose:
		var hub := WHEEL + Vector3(0, HUB, 0)
		var off := hub - c
		var flat := Vector2(off.x, off.y).length()
		var d := Vector2(maxf(flat - RIM - 1.0, 0.0), maxf(absf(off.z) - 2.0, 0.0)).length()
		if minf(d, absf(off.z) + absf(RIM - flat)) < r * 0.8 and r > 5.0:
			head = 1.0 if c.x < hub.x - 9.0 else -1.0      # away from the bomb, or into town
			free_wheel(Vector3(head * 9.0, 4.0 + r * 0.3, off.z * 0.05))
		for i in N:
			if cabins[i][0] and cabins[i][0].position.distance_to(c) < r * 1.3:
				_drop_cabin(i, (cabins[i][0].position - c).normalized() * 9.0)
	if not derailed:
		for b in cars:
			if b.position.distance_to(c) < r * 1.2:
				derail((b.position - c).normalized() * (5.0 + r))
				break
	if not carousel_loose and carousel.position.distance_to(c) < r * 0.9 + 5.0:
		free_carousel((carousel.position + Vector3(0, 5, 0) - c).normalized() * (4.0 + r))
	if not ship_loose:
		var hull := ship.transform * Vector3(0, -LONG, 0)
		if hull.distance_to(c) < r * 0.8 + 2.0:
			free_ship((hull + Vector3(0, 3, 0) - c).normalized() * (3.0 + r))
		else:                    # the pressure sets it swinging
			swing_v += signf(hull.x - c.x) * clampf(r * 3.0 / maxf(hull.distance_to(c), 4.0), 0.0, 1.2)
	for b in loose:
		if is_instance_valid(b) and not b.freeze and b.global_position.distance_to(c) < r * 2.2:
			b.sleeping = false
			var way := (b.global_position + Vector3(0, 2, 0) - c).normalized()
			b.apply_central_impulse(way * minf(b.mass, 60.0) * (4.0 + r * 0.7))

# ---------------------------------------------------------------- the visitors

## Where one can walk: places on the ground plan and the ways between them.
const PLACES := [Vector2(285, 0), Vector2(328, 0), Vector2(346.5, 0), Vector2(357.5, 0), Vector2(357.5, -13), Vector2(357.5, 13), Vector2(357.5, -32), Vector2(357.5, 32),
	Vector2(384, -11.8), Vector2(384, 11.8), Vector2(402.5, -11.8), Vector2(402.5, 11.8), Vector2(407, 0), Vector2(402.5, -33), Vector2(402.5, 33), Vector2(487, -33), Vector2(487, 33)]
const WAYS := [[0, 1], [1, 2], [2, 3], [3, 4], [3, 5], [4, 6], [5, 7], [4, 8], [5, 9], [8, 10], [9, 11], [10, 12], [12, 11], [10, 13], [11, 14], [13, 15], [14, 16], [15, 16]]
## Things to do: [place nearest to it, steps from there (y above the deck), which way one looks, does one get on]
const FUN := [
	[8, [Vector3(382, 0, -8), Vector3(382, 0.55, -4.6)], Vector3.BACK, "wheel"], [9, [Vector3(384, 0, 8), Vector3(383, 0.55, 4.6)], Vector3.FORWARD, "wheel"],
	[11, [Vector3(412.4, 0, 12.2), Vector3(412.4, 1.75, 8.4), Vector3(413.6, 1.75, 2.0)], Vector3.RIGHT, "coaster"],
	[9, [Vector3(375.4, 0, 15.6), Vector3(375.4, 0.75, 17.6)], Vector3.BACK, "ship"], [4, [Vector3(361.6, 0, -17.6)], Vector3(0.7, 0, -0.7), "carousel"], [4, [Vector3(372, 0, -15.8)], Vector3(-0.3, 0, -1), "carousel"],
	[6, [Vector3(356.4, 0, -31)], Vector3.LEFT, "stall"], [4, [Vector3(356.4, 0, -20)], Vector3.LEFT, "stall"], [5, [Vector3(356.4, 0, 20)], Vector3.LEFT, "stall"], [7, [Vector3(356.4, 0, 31)], Vector3.LEFT, "stall"],
	[13, [Vector3(399.4, 0, -31)], Vector3.LEFT, "stall"], [10, [Vector3(399.4, 0, -20)], Vector3.LEFT, "stall"], [11, [Vector3(399.4, 0, 20)], Vector3.LEFT, "stall"], [14, [Vector3(399.4, 0, 31)], Vector3.LEFT, "stall"],
	[13, [Vector3(420, 0, -34.8)], Vector3.FORWARD, "sea"], [14, [Vector3(424, 0, 34.8)], Vector3.BACK, "sea"], [15, [Vector3(488.9, 0, -25)], Vector3.RIGHT, "sea"], [16, [Vector3(488.9, 0, 12)], Vector3.RIGHT, "sea"], [6, [Vector3(366, 0, -34.8)], Vector3.FORWARD, "sea"], [7, [Vector3(385, 0, 34.8)], Vector3.BACK, "sea"],
	[10, [Vector3(405, 0, -22)], Vector3(1, 0, 0.2), "watch"], [11, [Vector3(405, 0, 24)], Vector3(1, 0, -0.2), "watch"], [3, [Vector3(357, 0, 5)], Vector3.RIGHT, "watch"]]

static func near(p: Vector3, r := 90.0) -> bool:
	return Vector2(maxf(maxf(300.0 - p.x, p.x - 490.0), 0.0), maxf(absf(p.z) - 36.0, 0.0)).length() < r

static func _stand(q: Vector2) -> Vector3:
	return Vector3(q.x, floor_at(q.x, q.y), q.y)

## The places on the way from one to another.
static func way(from: int, to: int) -> Array[int]:
	var back := {from: -1}
	var queue := [from]
	while not queue.is_empty():
		var a: int = queue.pop_front()
		if a == to:
			break
		for w: Array in WAYS:
			var b: int = w[1] if w[0] == a else (w[0] if w[1] == a else -1)
			if b >= 0 and not back.has(b):
				back[b] = a
				queue.append(b)
	var out: Array[int] = []
	var at_ := to
	while at_ != -1:
		out.push_front(at_)
		at_ = back[at_]
	return out

static func nearest_place(p: Vector3) -> int:
	var best := 0
	for i in PLACES.size():
		if PLACES[i].distance_squared_to(Vector2(p.x, p.z)) < PLACES[best].distance_squared_to(Vector2(p.x, p.z)):
			best = i
	return best

## The steps to something to do, starting at a place; everybody keeps a little to one side.
static func steps(from: int, fun: int, off: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in way(from, FUN[fun][0]):
		out.append(_stand(PLACES[i]) + off * 1.6)
	for s: Vector3 in FUN[fun][1]:
		out.append(Vector3(s.x, DECK + s.y, s.z) + off * 0.5)
	return out

## Can one get on now?
func boarding(what: String) -> bool:
	if not running:
		return false
	match what:
		"wheel": return not wheel_loose
		"coaster": return not derailed and rest > 1.5
		"ship": return not ship_loose and absf(swing) < 0.05
		"carousel": return not carousel_loose and _whirl < 0.05
	return false
