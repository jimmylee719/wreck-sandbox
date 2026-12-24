class_name Traffic
extends Node3D
## Cars on the two streets of the crossing. They keep right, stop at red, brake for people, holes, rubble
## and each other, and turn round when the road ahead is gone. A driven car is moved along its lane
## (kinematic); once a blast, falling debris or a hole gets it, it is an ordinary loose body: a wreck.

signal honk(pos: Vector3)
signal screech(pos: Vector3)

const LANE := 2.7
const REACH := 190.0             # cars come from and vanish this far out
const STOP_AT := 13.6            # a waiting car's middle, metres from the centre of the crossing
const GREEN := 10.0
const AMBER := 2.0
const CLEAR := 1.5
const MAX_BODIES := 46
const COLS := [Color(0.80, 0.20, 0.17), Color(0.92, 0.92, 0.92), Color(0.20, 0.42, 0.66), Color(0.93, 0.74, 0.18),
	Color(0.24, 0.26, 0.29), Color(0.26, 0.55, 0.42), Color(0.85, 0.45, 0.16), Color(0.55, 0.60, 0.66)]

class Car:
	var body: RigidBody3D
	var path: Array = []         # legs: {p, d, len} straight, plus {turn: +1 right / -1 left, r} for a bend
	var s := 0.0                 # metres into the first leg
	var v := 0.0
	var vmax := 11.0
	var pos := Vector3.ZERO
	var dir := Vector3.FORWARD
	var gap := INF               # free road ahead
	var why := ""                # what is in the way: light, car, people, hole, rubble
	var jam := false             # the queue ahead is stuck for good, not waiting for a light
	var nerve := randf_range(3.0, 8.0)
	var still := 0.0             # seconds spent standing
	var shocked := 0.0           # seconds the driver stays on the brake
	var left := false            # will turn left at the crossing
	var go := false              # and has a gap in the oncoming traffic
	var back := 0.0              # seconds left of backing away from a dead end
	var waiting := false         # off the map until its lane is free

var terrain: DigTerrain
var people: People
var make_car: Callable           # (pos, yaw, colour) -> RigidBody3D
var cars: Array[Car] = []        # driven
var wrecks: Array[RigidBody3D] = []
var signals: Array = []          # [{body, axis, lamps}]
var clock := 0.0
var headlights := false:
	set(on):
		if on != headlights:
			headlights = on
			for c in cars:
				c.body.get_node("Beam").visible = on
var powered := true              # false: the lights are dark, everybody stops and goes in turn
var turn_of: Car                 # who may cross while the lights are dark
var _tick := 0
var _box := BoxShape3D.new()
var _lens := {}

func setup(n: int, signal_body: Callable) -> void:
	_box.size = Vector3(1.7, 0.9, 1.0)
	for k in 3:
		for on in [false, true]:
			var c: Color = [Color(0.15, 0.95, 0.4), Color(1.0, 0.72, 0.1), Color(1.0, 0.16, 0.12)][k]
			var m := StandardMaterial3D.new()
			m.albedo_color = c if on else c.darkened(0.78)
			m.emission_enabled = on
			m.emission = c
			m.emission_energy_multiplier = 1.8
			_lens[[k, on]] = m
	for d: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
		_signal(d, signal_body)
	for i in n:
		_new_car(randf_range(0.0, REACH * 1.9))

static func right(d: Vector3) -> Vector3:
	return d.cross(Vector3.UP)

# ---------------------------------------------------------------- lights

## 0 green, 1 amber, 2 red, -1 no electricity, for cars driving along `d`.
func light(d: Vector3) -> int:
	if not powered:
		return -1
	var half := GREEN + AMBER + CLEAR
	var u := fposmod(clock - (half if absf(d.x) > 0.5 else 0.0), half * 2.0)
	return 0 if u < GREEN else (1 if u < GREEN + AMBER else 2)

## Amber: carry on when it is too late to stop gently and the line is reached before the red.
func _makes_it(c: Car, to_line: float) -> bool:
	if c.v * c.v / 22.0 > to_line:
		return true
	var half := GREEN + AMBER + CLEAR
	var left := GREEN + AMBER - fposmod(clock - (half if absf(c.dir.x) > 0.5 else 0.0), half * 2.0)
	return c.v * c.v / 9.0 > to_line and to_line < c.v * (left - 0.05)

## May someone on foot start across, walking along `d`? Only early in the green that runs their way.
func walk(d: Vector3) -> bool:
	if not powered:
		return turn_of == null
	var half := GREEN + AMBER + CLEAR
	return fposmod(clock - (half if absf(d.x) > 0.5 else 0.0), half * 2.0) < 3.5

func _signal(d: Vector3, body: Callable) -> void:
	var b: RigidBody3D = body.call()
	b.position = d * 12.6 + right(d) * 6.3
	b.rotation.y = atan2(-d.x, -d.z)             # its back is towards -Z, it faces the cars
	var mi := MeshInstance3D.new()
	mi.mesh = MeshUtil.cached("signal", func(st: SurfaceTool):
		var c := Color(0.20, 0.22, 0.25)
		MeshUtil.add_box(st, Vector3(0, 0.25, 0), Vector3(0.4, 0.5, 0.4), c)
		MeshUtil.add_box(st, Vector3(0, 2.9, 0), Vector3(0.18, 5.8, 0.18), c)
		MeshUtil.add_box(st, Vector3(-1.9, 5.7, 0), Vector3(3.9, 0.14, 0.14), c)
		MeshUtil.add_box(st, Vector3(-3.5, 5.3, 0), Vector3(0.62, 1.7, 0.36), Color(0.11, 0.12, 0.13))
		MeshUtil.add_box(st, Vector3(0, -0.6, 0), Vector3(0.5, 1.2, 0.5), Color(0.62, 0.61, 0.59)))
	b.add_child(mi)
	var lamps := []
	for k in 3:
		var l := MeshInstance3D.new()
		var m := SphereMesh.new()
		m.radius = 0.21
		m.height = 0.42
		m.radial_segments = 12
		m.rings = 6
		l.mesh = m
		l.position = Vector3(-3.5, 4.78 + k * 0.52, 0.14)
		l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.add_child(l)
		lamps.append(l)
	signals.append({"body": b, "d": d, "lamps": lamps, "shown": -9})

func _show_lights() -> void:
	for s in signals:
		if not is_instance_valid(s.body):
			continue
		var now: int = light(s.d) if s.body.freeze else -1      # knocked over: dark
		if now == s.shown:
			continue
		s.shown = now
		for k in 3:
			s.lamps[k].material_override = _lens[[k, k == now]]

# ---------------------------------------------------------------- routes

func _new_car(start: float) -> void:
	var c := Car.new()
	c.body = make_car.call(Vector3(0, -60, 0), 0.0, COLS.pick_random())
	c.body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	c.body.freeze = true
	c.vmax = randf_range(9.0, 12.5)
	cars.append(c)
	for k in 12:      # a free place to begin
		_route(c)
		c.s = minf(start, c.path[0].len - 1.0)
		if start > 0.0:
			start = randf_range(0.0, REACH * 1.9)
		_place(c)
		if absf(c.pos.dot(c.dir)) > 24.0 and _lane_free(c, 9.0):      # far enough to stop at a red light
			c.waiting = false
			c.v = c.vmax * 0.8
			c.body.reset_physics_interpolation()
			return
	_park(c)

func _park(c: Car) -> void:
	c.waiting = true
	c.pos = Vector3(0, -60, 0)
	c.body.position = c.pos
	c.body.visible = false
	c.body.reset_physics_interpolation()

func _route(c: Car) -> void:
	c.left = false
	c.go = false
	c.back = 0.0
	var d: Vector3 = [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT].pick_random()
	var r := right(d)
	var p := -d * REACH + r * LANE
	var way := randf()
	if way < 0.18:
		const R := 5.0
		var l := REACH + LANE - R
		c.left = true
		c.path = [{"p": p, "d": d, "len": l}, {"p": p + d * l, "d": d, "len": R * PI * 0.5, "turn": -1.0, "r": R},
			{"p": r * (LANE - R) + d * LANE, "d": -r, "len": REACH + LANE - R}]
	elif way < 0.4:
		const R := 4.0
		var l := REACH - LANE - R
		var q := r * (LANE + R) - d * LANE      # where the bend ends
		c.path = [{"p": p, "d": d, "len": l}, {"p": p + d * l, "d": d, "len": R * PI * 0.5, "turn": 1.0, "r": R},
			{"p": q, "d": r, "len": REACH - LANE - R}]
	else:
		c.path = [{"p": p, "d": d, "len": REACH * 2.0}]
	c.s = 0.0

func _turn_round(c: Car) -> void:
	var d := c.dir
	var p := c.pos - right(d) * LANE * 2.0
	c.path = [{"p": c.pos, "d": d, "len": LANE * PI, "turn": -1.0, "r": LANE, "u": true}, {"p": p, "d": -d, "len": REACH + d.dot(p)}]
	c.s = 0.0
	c.still = 0.0
	c.gap = INF
	c.why = ""
	c.left = false
	c.back = 0.0

func _place(c: Car) -> void:
	var g: Dictionary = c.path[0]
	if g.has("turn"):
		var a: float = -g.turn * c.s / g.r
		var out: Vector3 = -right(g.d) * g.turn * g.r
		c.pos = g.p - out + out.rotated(Vector3.UP, a)
		c.dir = g.d.rotated(Vector3.UP, a)
	else:
		c.pos = g.p + g.d * c.s
		c.dir = g.d

func _lane_free(c: Car, room: float) -> bool:
	for o in cars:
		if o != c and not o.waiting and o.pos.distance_to(c.pos) < room:
			return false
	for w in wrecks:
		if is_instance_valid(w) and w.position.distance_to(c.pos) < room:
			return false
	return true

# ---------------------------------------------------------------- driving

func _physics_process(dt: float) -> void:
	clock += dt
	_tick += 1
	_show_lights()
	if not powered:
		_take_turns(dt)
	for i in range(cars.size() - 1, -1, -1):
		var c := cars[i]
		if c.waiting:
			if (_tick + i) % 20 == 0:
				_route(c)
				_place(c)
				if _lane_free(c, 16.0):
					c.waiting = false
					c.v = c.vmax
					c.still = 0.0
					c.body.visible = true
					_move(c)
					c.body.reset_physics_interpolation()
				else:
					_park(c)
			continue
		if not c.body.freeze:            # something knocked it loose
			_wreck(i, c.dir * c.v)
			continue
		if not terrain.solid_at(c.pos + Vector3(0, -1, 0)):
			_wreck(i, c.dir * c.v)
			continue
		if (_tick + i) % 4 == 0:
			_look(c)
			if _struck(c):
				_wreck(i, c.dir * c.v)
				continue
		_drive(c, dt)

## Dark traffic lights: the car that has waited longest at the line goes next.
func _take_turns(dt: float) -> void:
	if turn_of:
		_turn_time += dt
		if turn_of in cars and not turn_of.waiting and turn_of.pos.dot(turn_of.dir) < 11.0 and turn_of.v + 8.0 > _turn_time:
			return
		turn_of = null
	_turn_time = 0.0
	var longest := 0.25
	for c in cars:
		var to_line := -c.pos.dot(c.dir) - STOP_AT
		if not c.waiting and c.back <= 0.0 and to_line > -0.5 and to_line < 1.2 and not c.path[0].has("turn") and c.still > longest and c.why not in ["hole", "rubble", "car"]:
			longest = c.still
			turn_of = c
	if turn_of:
		turn_of.go = true

var _turn_time := 0.0

## Is the oncoming lane free for long enough to turn left across it?
func _gap(c: Car) -> bool:
	var coming := []
	var plug := INF              # an oncoming car that waits to turn left itself holds up everybody behind it
	for o in cars:
		if o == c or o.waiting or o.dir.dot(c.dir) > -0.9 or o.pos.dot(right(c.dir)) > 0.0:
			continue
		var along := o.pos.dot(c.dir)
		if along < -5.0:
			continue
		if o.left and not o.go and o.v < 1.0 and along > STOP_AT - 0.5 and along < STOP_AT + 1.5:
			plug = along
		coming.append([along, o.v])
	for o in coming:
		if o[0] < plug and o[0] < maxf(STOP_AT + 9.0, 8.0 + o[1] * 4.4):
			return false
	return true

func _drive(c: Car, dt: float) -> void:
	if c.back > 0.0:
		_back_off(c, dt)
		return
	var gap := c.gap
	var why := c.why
	# the stop line
	var to_line := -c.pos.dot(c.dir) - STOP_AT
	if not c.path[0].has("turn") and to_line > -0.4 and to_line < 60.0:
		var l := light(c.dir)
		if l > 0 and to_line > 0.3:
			c.go = false
		elif l == 0 and c.left and not c.go and to_line < 14.0 and (_tick % 6 == 0) and _gap(c):
			c.go = true
		var held := l == 2 or (l == 1 and not _makes_it(c, to_line)) or (l == 0 and c.left and not c.go) or (l == -1 and turn_of != c)
		if held and to_line < gap:
			gap = maxf(to_line, 0.0)
			why = "light"
	var want := minf(c.vmax, sqrt(2.0 * 4.0 * maxf(gap - 0.3, 0.0)))
	if c.path[0].has("turn"):
		want = minf(want, 5.0)
	elif c.path.size() > 1 and not c.path[0].has("turn"):
		want = minf(want, sqrt(25.0 + 2.0 * 3.0 * maxf(c.path[0].len - c.s, 0.0)))      # slow down for the bend
	if c.shocked > 0.0:
		c.shocked -= dt
		want = 0.0
	c.v = move_toward(c.v, want, (3.5 if want > c.v else 11.0) * dt)
	if c.v < 0.05 and c.shocked <= 0.0:
		c.still += dt
		if why != "light" and randf() < dt * 0.12:
			honk.emit(c.pos)
		var patience := 2.5 if why in ["hole", "rubble"] else ((c.nerve if c.jam else 40.0) if why == "car" else INF)
		if c.still > patience and not c.path[0].has("turn") and absf(c.pos.dot(c.dir)) > 10.0 and _tick % 12 == 0:
			if _can_turn(c):
				_turn_round(c)
			else:
				c.back = 6.0
	elif c.v > 0.5:
		c.still = 0.0
	c.s += c.v * dt
	c.gap = maxf(c.gap - c.v * dt, 0.0) if c.gap < INF else INF
	if c.s >= c.path[0].len:
		var rest: float = c.s - c.path[0].len
		c.path.pop_front()
		c.s = rest
		if c.path.is_empty():
			_park(c)
			return
	_place(c)
	_move(c)

## No room to turn beside a hole or a heap of rubble: reverse until there is.
func _back_off(c: Car, dt: float) -> void:
	c.back -= dt
	c.v = 0.0
	if _tick % 6 == 0:
		if absf(c.pos.dot(c.dir)) > 10.0 and _can_turn(c):
			_turn_round(c)
			return
		c.go = _room_behind(c)
	if c.go and c.s > 1.0:
		c.s -= 1.9 * dt
		_place(c)
		_move(c)
	elif c.back < 5.0:
		c.back = 0.0             # boxed in: wait and try again
	if c.back <= 0.0:
		c.go = false

func _room_behind(c: Car) -> bool:
	if not terrain.solid_at(c.pos - c.dir * 3.6 + Vector3(0, -1, 0)):
		return false
	var r := right(c.dir)
	for o in cars:
		var rel := o.pos - c.pos
		var a := -rel.dot(c.dir)
		if o != c and not o.waiting and a > 0.0 and a < 6.6 and absf(rel.dot(r)) < 2.4:
			return false
	for p in people.list:
		var rel: Vector3 = p.pos - c.pos
		var a := -rel.dot(c.dir)
		if a > 0.0 and a < 4.5 and absf(rel.dot(r)) < 1.6 and p.on_ground():
			return false
	return _blocker(c, c.pos - c.dir * 3.1 + Vector3(0, 0.95, 0), c.dir, Vector3(1.7, 1.0, 1.2)) == null

func _move(c: Car) -> void:
	c.body.global_transform = Transform3D(Basis(Vector3.UP, atan2(-c.dir.x, -c.dir.z)), c.pos + Vector3(0, 0.02, 0))

func _can_turn(c: Car) -> bool:
	var other := c.pos - right(c.dir) * LANE * 2.0
	for k in [-4.0, 0.0, 3.0]:
		if not terrain.solid_at(other + c.dir * k + Vector3(0, -1, 0)):
			return false
	for o in cars:
		if o != c and not o.waiting:
			var rel := o.pos - other
			if absf(rel.dot(right(c.dir))) < 1.8 and absf(rel.dot(c.dir)) < 9.0:
				return false
	return _blocker(c, other + Vector3(0, 0.95, 0), c.dir, Vector3(1.8, 1.0, 6.0)) == null

## What lies ahead, and how far.
func _look(c: Car) -> void:
	c.gap = INF
	c.why = ""
	c.jam = false
	if c.path[0].has("u"):      # turning round: that side was clear, never mind what is ahead
		return
	var sight := 5.0 + c.v * 2.0
	var r := right(c.dir)
	for o in cars:
		if o == c or o.waiting:
			continue
		var rel := o.pos - c.pos
		var a := rel.dot(c.dir)
		if a > 0.5 and a < sight + 5.0 and absf(rel.dot(r)) < 1.9:
			if a - 5.2 < c.gap:
				c.jam = o.jam or (o.why in ["hole", "rubble"] and o.still > 1.5)
			_near(c, a - 5.2, "car")
	if people:
		for p in people.list:
			var rel: Vector3 = p.pos - c.pos
			var a := rel.dot(c.dir)
			if a > 1.0 and a < sight and absf(rel.dot(r)) < 1.9 and p.on_ground():
				_near(c, a - 3.4, "people")
	var far := minf(sight, c.gap + 3.0)
	if absf(c.pos.x) < 55.0 and absf(c.pos.z) < 55.0:
		var k := 2.6
		while k < far:
			var q := c.pos + c.dir * k
			if maxf(absf(q.x), absf(q.z)) < DigTerrain.HALF - 1.0 and (not terrain.solid_at(q + Vector3(0, -1, 0)) or terrain.solid_at(q + Vector3(0, 1, 0))):
				_near(c, k - 3.2, "hole")
				break
			k += 1.0
	var len := maxf(far - 2.4, 1.0)
	var b := _blocker(c, c.pos + c.dir * (2.4 + len * 0.5) + Vector3(0, 0.95, 0), c.dir, Vector3(1.7, 1.0, len))
	if b:
		_near(c, maxf((b.global_position - c.pos).dot(c.dir) - 3.6, 0.0), "rubble")

func _near(c: Car, gap: float, why: String) -> void:
	if gap < c.gap:
		c.gap = maxf(gap, 0.0)
		c.why = why

## The nearest thing (not ground, not a driven car, not a pebble) inside a box.
func _blocker(c: Car, at: Vector3, d: Vector3, size: Vector3) -> Node3D:
	_box.size = size
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _box
	q.transform = Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), at)
	q.exclude = [c.body.get_rid()]
	var best: Node3D = null
	var near := INF
	for h in get_world_3d().direct_space_state.intersect_shape(q, 12):
		var b := h.collider as RigidBody3D
		if b == null or b.mass < 1.0 or b.has_meta("driven") or b.has_meta("person"):
			continue
		var a := (b.global_position - c.pos).dot(d)
		if a < near:
			near = a
			best = b
	return best

## Debris landing on the car.
func _struck(c: Car) -> bool:
	_box.size = Vector3(1.9, 1.5, 4.4)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _box
	q.transform = Transform3D(c.body.global_basis, c.pos + Vector3(0, 0.95, 0))
	q.exclude = [c.body.get_rid()]
	for h in get_world_3d().direct_space_state.intersect_shape(q, 6):
		var b := h.collider as RigidBody3D
		if b and not b.freeze and not b.has_meta("person") and b.mass * maxf(b.linear_velocity.length() - c.v - 1.0, 0.0) > 6.0:
			return true
	return false

func _wreck(i: int, vel: Vector3) -> void:
	var c := cars[i]
	cars.remove_at(i)
	var was := c.body.freeze
	c.body.remove_meta("driven")
	c.body.get_node("Beam").visible = false
	c.body.freeze = false
	c.body.sleeping = false
	if was:
		c.body.linear_velocity = vel
	else:
		c.body.linear_velocity += vel
	wrecks.append(c.body)
	if cars.size() + wrecks.size() < MAX_BODIES:      # somebody else drives into town
		var n := Car.new()
		n.body = make_car.call(Vector3(0, -60, 0), 0.0, COLS.pick_random())
		n.body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		n.body.freeze = true
		n.vmax = randf_range(9.0, 12.5)
		cars.append(n)
		_park(n)

## A bomb went off: near cars are thrown (they turn into wrecks), the other drivers slam the brakes.
func blast(at: Vector3, r: float) -> void:
	for i in range(cars.size() - 1, -1, -1):
		var c := cars[i]
		if c.waiting:
			continue
		var d := c.pos.distance_to(at)
		if d < r * 1.7:
			_wreck(i, c.dir * c.v)
		elif d < 80.0:
			c.shocked = randf_range(0.8, 2.2)
			if c.v > 5.0:
				screech.emit(c.pos)
