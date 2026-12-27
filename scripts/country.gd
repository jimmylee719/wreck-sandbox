class_name Country
extends Node3D
## Driving outside the city (C16). Cars stand in front of the houses, farms and factories; when somebody there has a
## trip to make (CityLife) one pulls out, follows the country roads and is handed over to Traffic at the edge of the
## city, and the other way round. They keep right, one car at a time crosses a junction, and they turn round at a
## bridge that is gone or a road with a hole in it.

enum { PARKED, DRIVE, BEND }
const NODE := 6.0                # metres before the end of a road where the junction begins
const HAND := 40.0               # metres from the middle of the crossing where the city takes over
const GAP := 6.4

class Slot:
	var b := 0                   # building
	var at := Vector3.ZERO
	var out := Vector3.ZERO
	var road: Land.Road
	var s := 0.0
	var gate: Dictionary = {}    # the way into the city
	var car: Auto                # stands there or is on its way there

class Auto:
	var body: RigidBody3D
	var state := PARKED
	var road: Land.Road
	var way := 1.0               # 1: in the direction of the road's points, -1: the other way
	var s := 0.0                 # metres from the start of the road
	var v := 0.0
	var vmax := 12.0
	var pos := Vector3.ZERO
	var dir := Vector3.FORWARD
	var slot: Slot               # where it goes or stands
	var gate: Dictionary = {}    # or it goes into the city here
	var town := -1               # to this building
	var bend: PackedVector3Array = []
	var u := 0.0
	var then := DRIVE            # after the bend
	var gap := INF
	var still := 0.0
	var shocked := 0.0
	var node := ""               # junction it has to itself

var life: CityLife
var traffic: Traffic
var people: People
var terrain: DigTerrain
var buildings: Buildings
var herd: Animals                # some of them may stand on the road
var make_car: Callable
var cars: Array[Auto] = []
var slots: Array[Slot] = []
var by_building := {}
var nodes := {}                  # name -> [[road, way to drive away from here]]
var gates := []                  # {at, d (out of the city), road, way, node}
var closed := {}                 # roads nobody gets through
var moving := 0
var _held := {}                  # node -> the car on it
var _tick := 0

static func key(p: Vector2) -> String:
	return "%d %d" % [roundi(p.x), roundi(p.y)]

func setup() -> void:
	for r in Land.roads:
		for e in 2:
			var k := key(r.ends[e])
			if not nodes.has(k):
				nodes[k] = []
			nodes[k].append([r, 1.0 if e == 0 else -1.0])
			if City.in_streets(r.ends[e].x, r.ends[e].y):
				var at := Vector3(r.ends[e].x, 0, r.ends[e].y)
				var d := Vector3(signf(at.x), 0, 0) if absf(at.x) > City.EDGE - 1.0 else Vector3(0, 0, signf(at.z))
				gates.append({"at": at, "d": d, "road": r, "way": 1.0 if e == 0 else -1.0, "node": k})
	for l: Array in Outskirts.slots:
		var s := Slot.new()
		s.b = l[0]
		s.at = l[1]
		s.out = l[2]
		var best := INF
		for r in Land.roads:
			for i in r.pts.size():
				var d := r.pts[i].distance_to(Vector2(s.at.x, s.at.z) + Vector2(s.out.x, s.out.z) * 8.0)
				if d < best:
					best = d
					s.road = r
					s.s = clampf(float(i) / (r.pts.size() - 1) * r.len, 14.0, r.len - 14.0)
		var near := INF
		for g in gates:
			var w := _length(s, g)
			if w < near:
				near = w
				s.gate = g
		slots.append(s)
		if not by_building.has(s.b):
			by_building[s.b] = []
		by_building[s.b].append(s)
	var home := life.use
	for i in slots.size():
		if (i * 7) % 10 < (6 if home[slots[i].b] == CityLife.HOME else 3):
			_stand(_new(), slots[i])

func _new() -> Auto:
	var c := Auto.new()
	c.body = make_car.call(Vector3(0, -60, 0), 0.0, Traffic.COLS.pick_random())
	c.body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	c.body.freeze = true
	c.vmax = randf_range(10.0, 14.0)
	cars.append(c)
	return c

func _stand(c: Auto, s: Slot) -> void:
	c.state = PARKED
	c.slot = s
	c.gate = {}
	s.car = c
	c.v = 0.0
	c.pos = s.at
	c.dir = -s.out
	c.body.get_node("Beam").visible = false
	_move(c)
	c.body.reset_physics_interpolation()

# ---------------------------------------------------------------- the way

## Shortest way from the end `n` to a road, as the next road to take: [road, way] or empty.
func _next(n: String, goal: Land.Road, gate := "") -> Array:
	var done := {}
	var open := {n: [0.0, []]}
	while not open.is_empty():
		var k := ""
		for q in open:
			if k == "" or open[q][0] < open[k][0]:
				k = q
		var here: Array = open[k]
		open.erase(k)
		done[k] = true
		if gate != "" and k == gate:
			return here[1]
		for w: Array in nodes[k]:
			var r: Land.Road = w[0]
			if closed.has(r):
				continue
			var first: Array = here[1] if not here[1].is_empty() else w
			if gate == "" and r == goal:
				return first
			var to := key(r.ends[1 if w[1] > 0.0 else 0])
			var d: float = here[0] + r.len
			if not done.has(to) and (not open.has(to) or open[to][0] > d):
				open[to] = [d, first]
	return []

func _length(s: Slot, g: Dictionary) -> float:
	var best := INF
	for way: float in [1.0, -1.0]:
		var d := s.s if way < 0.0 else s.road.len - s.s
		var n := key(s.road.ends[0 if way < 0.0 else 1])
		var steps := 0
		while n != g.node and steps < 20:
			var w := _next(n, null, g.node)
			if w.is_empty():
				d = INF
				break
			d += w[0].len
			n = key(w[0].ends[1 if w[1] > 0.0 else 0])
			steps += 1
		best = minf(best, d)
	return best

static func side(d: Vector3) -> Vector3:
	return d.cross(Vector3.UP).normalized()

## A place in the right-hand lane: [point, direction]
static func lane(r: Land.Road, s: float, way: float) -> Array:
	var a := r.at(s - 1.5)
	var b := r.at(s + 1.5)
	var d := (b - a).normalized() * way
	var off := Land.LANE
	for e in 2:                  # the streets of the city are wider
		if City.in_streets(r.ends[e].x, r.ends[e].y):
			off = lerpf(Traffic.LANE, off, smoothstep(14.0, 50.0, s if e == 0 else r.len - s))
	return [r.at(s) + side(d) * off, d]

static func _curve(a: Vector3, da: Vector3, b: Vector3, db: Vector3) -> PackedVector3Array:
	var l := a.distance_to(b) * 0.4
	var out := PackedVector3Array()
	for i in 13:
		out.append(a.bezier_interpolate(a + da * l, b - db * l, b, i / 12.0))
	return out

func _bend(c: Auto, b: Vector3, db: Vector3, then: int) -> void:
	c.bend = _curve(c.pos, c.dir, b, db)
	c.u = 0.0
	c.state = BEND
	c.then = then

# ---------------------------------------------------------------- coming and going

## Is there room for one more in front of that building?
func free_slot(b: int) -> Slot:
	for s: Slot in by_building.get(b, []):
		if s.car == null and not closed.has(s.road):
			return s
	return null

## A car leaves the city: from now on it is driven here.
func take(body: RigidBody3D, v: float, s: Slot, g: Dictionary) -> void:
	var c := Auto.new()
	c.body = body
	c.vmax = randf_range(10.0, 14.0)
	c.v = v
	c.road = g.road
	c.way = g.way
	c.s = Traffic.OUT if c.way > 0.0 else c.road.len - Traffic.OUT
	c.slot = s
	s.car = c
	c.state = DRIVE
	cars.append(c)
	_at(c)
	_move(c)

func _set_out(c: Auto) -> void:
	var t = life.trip_from(c.slot.b)
	if t == null or t.y == c.slot.b:
		return
	var from := c.slot
	var to: Slot = null
	if t.y >= City.in_town_count:
		to = free_slot(t.y)
		if to == null:
			return
	elif closed.has(from.gate.get("road")):
		return
	var goal_road: Land.Road = to.road if to else null
	var way := 1.0
	var best := INF
	for w: float in [1.0, -1.0]:      # out to the left or to the right?
		var d := INF
		if to and to.road == from.road:
			d = 0.0 if (to.s - from.s) * w > 18.0 else INF
		if d == INF:
			d = from.road.len - from.s if w > 0.0 else from.s
			var n := key(from.road.ends[1 if w > 0.0 else 0])
			if to == null and n == from.gate.node:
				d *= 0.2
			else:
				var x := _next(n, goal_road, "" if to else from.gate.node)
				d = d + 1000.0 if x.is_empty() else (d + 400.0 if x[0] == from.road else d)
		if (from.road.len - from.s if w > 0.0 else from.s) < 9.0 + NODE + 2.0:
			d += 5000.0          # that would end in the middle of the crossing
		if d < best:
			best = d
			way = w
	var s0 := from.s + way * 9.0
	var l := lane(from.road, s0, way)
	for o in cars:
		if o == c or o.state == PARKED:
			continue
		var room := 30.0
		if o.road == from.road and o.way == way and o.state == DRIVE:      # one that comes from behind needs time to brake
			room = 50.0 if (s0 - o.s) * way > 0.0 else 14.0
		if o.pos.distance_to(l[0]) < room:
			return
	if people and people.list.any(func(p): return p.pos.distance_to(from.at + from.out * 5.0) < 3.5 and p.on_ground()):
		return
	from.car = null
	c.slot = to
	if to:
		to.car = c
	c.town = -1 if to else t.y
	c.gate = {} if to else from.gate
	c.road = from.road
	c.way = way
	c.s = s0
	c.bend = _curve(c.pos, from.out, l[0], l[1])      # it backs out and is off: nobody minds that it turned on the spot
	c.u = 0.0
	c.state = BEND
	c.then = DRIVE
	c.body.get_node("Beam").visible = traffic.headlights

func _physics_process(dt: float) -> void:
	_tick += 1
	if _tick % 30 == 0:
		moving = cars.reduce(func(n, c): return n + (0 if c.state == PARKED else 1), 0)
		for c in cars:
			if c.state != PARKED:
				c.body.get_node("Beam").visible = traffic.headlights
	if _tick % 20 == 0 and not cars.is_empty() and moving < 36:
		for i in 4:
			var c: Auto = cars.pick_random()
			if c.state == PARKED:
				_set_out(c)
				if c.state != PARKED:
					break
	for i in range(cars.size() - 1, -1, -1):
		var c := cars[i]
		if not c.body.freeze:
			_wreck(c)
			continue
		if c.state == PARKED:
			continue
		if (_tick + i) % 4 == 0:
			_look(c)
			if not traffic.mess.is_empty() and traffic.mess.has(Traffic._square(c.pos)) and not _bridge_at(c.road, c.s) and not terrain.solid_at(c.pos + Vector3(0, -1.0, 0)):
				_wreck(c)
				continue
		_drive(c, dt)

func _drive(c: Auto, dt: float) -> void:
	var want := minf(c.vmax, sqrt(8.0 * maxf(c.gap - 0.3, 0.0)))
	if c.state == BEND:
		want = minf(want, 5.0)
	if c.shocked > 0.0:
		c.shocked -= dt
		want = 0.0
	c.v = move_toward(c.v, want, (3.5 if want > c.v else 11.0) * dt)
	c.still = c.still + dt if c.v < 0.05 else 0.0
	if c.gap < INF:
		c.gap = maxf(c.gap - c.v * dt, 0.0)
	if c.state == BEND:
		var i := mini(int(c.u), c.bend.size() - 2)
		c.u += c.v * dt / maxf(c.bend[i].distance_to(c.bend[i + 1]), 0.05)
		if c.u >= c.bend.size() - 1.0:
			c.pos = c.bend[-1]
			_release(c)
			if c.then == PARKED:
				_stand(c, c.slot)
				return
			c.state = DRIVE
			_at(c)
		else:
			i = int(c.u)
			c.pos = c.bend[i].lerp(c.bend[i + 1], c.u - i)
			c.dir = (c.bend[i + 1] - c.bend[i]).normalized()
		_move(c)
		return
	c.s += c.v * dt * c.way
	_at(c)
	_move(c)
	var left := c.road.len - c.s if c.way > 0.0 else c.s
	if c.slot and c.road == c.slot.road and absf(c.s - c.slot.s) < 9.0 and (c.slot.s - c.s) * c.way > 0.0:
		_bend(c, c.slot.at, -c.slot.out, PARKED)
		return
	if not c.gate.is_empty() and c.road == c.gate.road and c.way == -c.gate.way and left < HAND:
		if traffic.adopt(c.body, c.gate, left, c.v, c.town):
			_release(c)
			cars.erase(c)
		return
	var n := key(c.road.ends[1 if c.way > 0.0 else 0])
	if left < NODE + 3.0 + c.v * c.v / 20.0 and not _held.has(n):      # too close to stop: the junction is its own from here
		_held[n] = c
		c.node = n
	if left > NODE:
		return
	if _held.has(n) and _held[n] != c:
		return
	var w := _next(n, c.slot.road if c.slot else null, "" if c.slot else str(c.gate.get("node", "")))
	if w.is_empty() or c.slot == null and c.gate.is_empty():
		_turn(c)
		return
	_held[n] = c
	c.node = n
	c.road = w[0]
	c.way = w[1]
	c.s = NODE if c.way > 0.0 else c.road.len - NODE
	var l := lane(c.road, c.s, c.way)
	_bend(c, l[0], l[1], DRIVE)

func _release(c: Auto) -> void:
	if c.node != "" and _held.get(c.node) == c:
		_held.erase(c.node)
	c.node = ""

func _turn(c: Auto) -> void:
	c.way = -c.way
	c.s = clampf(c.s + c.way * 3.0, 0.0, c.road.len)
	var l := lane(c.road, c.s, c.way)
	c.still = 0.0
	c.gap = INF
	_bend(c, l[0], l[1], DRIVE)

func _at(c: Auto) -> void:
	c.s = clampf(c.s, 0.0, c.road.len)
	var l := lane(c.road, c.s, c.way)
	c.pos = l[0]
	c.dir = l[1]

func _move(c: Auto) -> void:
	c.body.global_transform = Transform3D(Basis.looking_at(c.dir), c.pos + Vector3(0, 0.03, 0))

## The bridge at this place of a road, or an empty list.
func _bridge_at(r: Land.Road, s: float) -> Array:
	for b: Array in Outskirts.bridges.get(r, []):
		if s > b[1] - 2.0 and s < b[2] + 2.0:
			return b
	return []

func gone(b: City.Building) -> bool:
	return buildings.real.has(b) and not Buildings.unhurt(buildings.real[b])

func _look(c: Auto) -> void:
	c.gap = INF
	var sight := 7.0 + c.v * 2.2
	for o in cars:
		if o == c or o.state == PARKED:
			continue
		var rel := o.pos - c.pos
		var a := rel.dot(c.dir)
		if a > 0.5 and a < sight + 5.0 and rel.length() < sight + 5.0:
			var across := (rel - c.dir * a).length()
			if across < 1.7 and (o.dir.dot(c.dir) > -0.3 or o.state == BEND):
				if c.state == BEND and o.state == BEND and c.get_instance_id() < o.get_instance_id():
					continue     # two in each other's way: one has to go first
				c.gap = minf(c.gap, maxf(a - 5.4, 0.0))
	if people and c.pos.distance_squared_to(people.focus) < 22500.0:
		for p in people.list:
			var rel: Vector3 = p.pos - Vector3(c.pos.x, 0, c.pos.z)
			var a := rel.dot(c.dir)
			if a > 1.0 and a < sight and absf(rel.dot(side(c.dir))) < 1.8 and p.on_ground():
				c.gap = minf(c.gap, maxf(a - 3.4, 0.0))
	for b in herd.loose if herd else []:
		var rel: Vector3 = b.pos - c.pos
		var a := rel.dot(c.dir)
		if a > 1.0 and a < sight and absf(rel.dot(side(c.dir))) < 2.4:
			c.gap = minf(c.gap, maxf(a - 4.2, 0.0))
	if c.state == BEND:
		return
	var left := c.road.len - c.s if c.way > 0.0 else c.s
	var n := key(c.road.ends[1 if c.way > 0.0 else 0])
	if _held.has(n) and _held[n] != c and left < sight + NODE:
		c.gap = minf(c.gap, maxf(left - NODE - 1.5, 0.0))
	if not c.gate.is_empty() and c.road == c.gate.road and c.way == -c.gate.way and left < HAND + 30.0:      # the queue at the lights
		c.gap = minf(c.gap, maxf(left - traffic.tail(c.gate) - 5.4, 0.0))
	if traffic.mess.is_empty():
		return
	var k := 3.0
	while k < sight:
		var s := c.s + k * c.way
		if s < 0.0 or s > c.road.len:
			break
		var b := _bridge_at(c.road, s)
		var p: Vector3 = lane(c.road, s, c.way)[0]
		if gone(b[0]) if not b.is_empty() else (traffic.mess.has(Traffic._square(p)) and not terrain.solid_at(p + Vector3(0, -1.0, 0))):
			c.gap = minf(c.gap, maxf(k - 3.4, 0.0))
			if c.still > 1.8:
				closed[c.road] = true
				if not c.slot:
					_somewhere(c)
				_turn(c)
			break
		k += 1.5

## It cannot get into the city: back to any free place.
func _somewhere(c: Auto) -> void:
	for i in 30:
		var s: Slot = slots.pick_random()
		if s.car == null and not closed.has(s.road):
			c.slot = s
			s.car = c
			c.gate = {}
			return

func _wreck(c: Auto) -> void:
	cars.erase(c)
	_release(c)
	if c.slot and c.slot.car == c:
		c.slot.car = null
	c.body.remove_meta("driven")
	c.body.get_node("Beam").visible = false
	c.body.freeze = false
	c.body.sleeping = false
	c.body.linear_velocity += c.dir * c.v
	Fleet.rider_off(c.body)
	traffic.wrecks.append(c.body)

func blast(at: Vector3, r: float) -> void:
	for i in range(cars.size() - 1, -1, -1):
		var c := cars[i]
		var d := c.pos.distance_to(at)
		if d < r * 1.7:
			_wreck(c)
		elif d < 80.0:
			c.shocked = randf_range(0.8, 2.2)
