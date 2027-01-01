class_name Traffic
extends Node3D
## Cars on all the streets of the district. At every crossing a driver picks a way on. They keep right, stop at red, brake for people, holes, rubble
## and each other, and turn round when the road ahead is gone. A driven car is moved along its lane
## (kinematic); once a blast, falling debris or a hole gets it, it is an ordinary loose body: a wreck.

signal honk(pos: Vector3)
signal screech(pos: Vector3)

const LANE := 2.7
const OUT := 14.0                # past the middle of a crossing the next one is what counts
const STOP_AT := 13.6            # a waiting car's middle, metres from the centre of the crossing
const GREEN := 10.0
const AMBER := 2.0
const CLEAR := 1.5
const MAX_WRECKS := 60
const MESS := 34.0               # side of the squares in which `mess` is kept
const COLS := [Color(0.80, 0.20, 0.17), Color(0.92, 0.92, 0.92), Color(0.20, 0.42, 0.66), Color(0.93, 0.74, 0.18),
	Color(0.24, 0.26, 0.29), Color(0.26, 0.55, 0.42), Color(0.85, 0.45, 0.16), Color(0.55, 0.60, 0.66)]

class Car:
	var body: RigidBody3D
	var path: Array = []         # legs: {p, d, len} straight, plus {turn: +1 right / -1 left, r} for a bend
	var at := Vector3.ZERO       # the crossing ahead (or the one it is on)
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
	var hit_on: RigidBody3D      # it has run into this, and minds it from now on, however flat it lies
	var shocked := 0.0           # seconds the driver stays on the brake
	var left := false            # will turn left at the crossing
	var go := false              # and has a gap in the oncoming traffic
	var back := 0.0              # seconds left of backing away from a dead end
	var boxed := 0               # how often there was no room for that
	var waiting := false         # off the map until its lane is free
	var dest := Vector3.INF      # the crossing nearest to where the driver is going
	var pull := 0.0              # metres it has moved over towards the kerb
	var slant := 0.0             # its nose points this far to the right while it does
	var aside := false           # to let somebody with a siren pass
	var bus := 0.0              # a bus: how long it still stands at its stop
	var served := Vector3.INF   # the stop it has just been at
	var lost := false            # there is no road where it is going: somebody else drives instead
	var kind := ""
	var look: MeshInstance3D
	var lamps := Vector2.ZERO    # what its lamps show (car.gdshader)
	var drop := {}               # a parcel van: where it will stop (Cycles.kerb)
	var parked := false          # it stands at the kerb, or is on its way there or back
	var goal := {}               # {at, d}: the end of the street it has to come to, and from where
	var line := -1               # buses: their line (Buses), and the corner they drive to
	var corner := 0
	var fare: People.Person      # taxis: who has waved at it
	var part := 0                # 0 pulls over, 1 the driver is at the door, 2 leaves
	var wait := 0.0
	var by: Array = []           # cyclists close by, while it is in a crossing
	var brake := 0.0             # seconds it has stood because of one of them
	var hold := false            # somebody crosses where it wants to turn
	var yields := 0.0            # seconds it has let cyclists pass before it turns
	var slot: Country.Slot       # it leaves the city there, for this parking place
	func along() -> float:       # metres past the middle of the crossing (negative: still before it)
		return (pos - at).dot(dir)

var loose: Array = []             # vehicles nobody of the city drives: the player's. {body, pos, dir, half, wide}
var terrain: DigTerrain
var people: People
var life: CityLife
var country: Country
var daily: Daily
var cycles: Cycles
var buses: Buses
var highway: Highway
var _fields := {}                # [crossing, direction] -> how far it is from everywhere
var _shut := 0
var _lines := 0
var fares := 0                   # people who got into a taxi
var dropped := 0                 # and out of one
var arrived := 0                 # cars that got where they were going
var wanted := 0                  # so many cars are on the road at this time of day
var driving := 0
var make_car: Callable           # (pos, yaw, colour) -> RigidBody3D
var cars: Array[Car] = []        # driven
var wrecks: Array[RigidBody3D] = []
var signals: Array = []          # [{at, d, item, shown}]
var mess := {}                   # squares where something was destroyed: only there drivers have to look out for holes and rubble
var lens: MultiMesh              # the one lamp that is lit on every signal
var _at := {}                    # crossing -> cars heading for it, renewed every tick
var _slots := {}                 # crossing -> its place in the wave of green lights
var clock := 0.0
var cut := Vector4.ZERO          # part of the street that is taken off (Metro.cut)
var headlights := false:
	set(on):
		if on != headlights:
			headlights = on
			for c in cars:
				c.body.get_node("Beam").visible = on
var dark := {}                   # crossings without electricity: everybody stops and goes in turn
var powered: bool:               # the middle crossing
	get: return not dark.has(Vector3.ZERO)
var units: Array = []            # fire engines and the like on the road (Squad.Unit)
var wrecked := Callable()        # (where): the driver gets out
var priority := {}               # crossings where one of them is about to come through: red for everybody else
var closed := {}                 # streets the police have closed (City.street)
var turns := {}                  # dark crossing -> [the car that may cross, for how long now]
var _tick := 0
var _box := BoxShape3D.new()

## `poles`: the scenery items of the traffic lights, each with the direction of the cars it is for.
func setup(n: int, poles: Array) -> void:
	_box.size = Vector3(1.7, 0.9, 1.0)
	for i in range(-City.R, City.R + 1):
		for k in range(-City.R, City.R + 1):
			_slots[Vector3(i, 0, k) * City.BLOCK] = float((i * 5 + k * 7 + 88) % 4) * 6.75 if i != 0 or k != 0 else 0.0
	var m := SphereMesh.new()
	m.radius = 0.23
	m.height = 0.46
	m.radial_segments = 12
	m.rings = 6
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	m.material = mat
	lens = MultiMesh.new()
	lens.transform_format = MultiMesh.TRANSFORM_3D
	lens.use_colors = true
	lens.mesh = m
	lens.instance_count = poles.size()
	var mi := MultiMeshInstance3D.new()
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.multimesh = lens
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	for p in poles:
		signals.append({"at": p[1], "d": p[2], "item": p[0], "shown": -9})
	_rush(n)
	for i in n:
		Fleet.force = "bus" if i < Buses.NUM else ("armored" if i == Buses.NUM else "")
		_new_car(i < wanted)
	Fleet.force = ""

static func corners() -> Array:      # [crossing, direction of the cars] for every traffic light
	var out := []
	for i in range(-City.R, City.R + 1):
		for k in range(-City.R, City.R + 1):
			var at := Vector3(i, 0, k) * City.BLOCK
			for d: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
				if City.is_crossing(at - d * City.BLOCK):
					out.append([at, d])
	return out

static func right(d: Vector3) -> Vector3:
	return d.cross(Vector3.UP)

# ---------------------------------------------------------------- lights

## Seconds into the cycle of a crossing, for cars driving along `d`.
func _phase(d: Vector3, at: Vector3) -> float:
	var half := GREEN + AMBER + CLEAR
	return fposmod(clock + float(_slots.get(at, 0.0)) - (half if absf(d.x) > 0.5 else 0.0), half * 2.0)

## 0 green, 1 amber, 2 red, -1 no electricity, for cars driving along `d`.
func light(d: Vector3, at := Vector3.ZERO) -> int:
	if priority.has(at):
		return 2
	if dark.has(at):
		return -1
	var u := _phase(d, at)
	return 0 if u < GREEN else (1 if u < GREEN + AMBER else 2)

## Amber: carry on when it is too late to stop gently and the line is reached before the red.
func _makes_it(c: Car, to_line: float) -> bool:
	if c.v * c.v / 22.0 > to_line:
		return true
	return c.v * c.v / 9.0 > to_line and to_line < c.v * (GREEN + AMBER - _phase(c.dir, c.at) - 0.05)

## May someone on foot start across, walking along `d`? Only early in the green that runs their way.
func walk(d: Vector3, at := Vector3.ZERO) -> bool:
	if priority.has(at):
		return false
	if dark.has(at):
		return not turns.has(at)
	return _phase(d, at) < 3.5

const GLOW := [Color(0.25, 1.0, 0.5), Color(1.0, 0.75, 0.15), Color(1.0, 0.2, 0.15)]

func _show_lights() -> void:
	for i in range(_tick % 6, signals.size(), 6):
		var s: Dictionary = signals[i]
		var now: int = light(s.d, s.at) if s.item.standing() else -1      # knocked over: dark
		if now == s.shown:
			continue
		s.shown = now
		if now < 0 or (absf(s.item.at.x) < cut.x and s.item.at.z > cut.y and s.item.at.z < cut.z):
			lens.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -90, 0)))
		else:
			lens.set_instance_transform(i, Scenery.xform(s.item) * Transform3D(Basis.IDENTITY, Vector3(-3.5, 4.78 + now * 0.52, 0.14)))
			lens.set_instance_color(i, GLOW[now])

# ---------------------------------------------------------------- routes

## The number of cars follows the clock: rush hours, and a handful of taxis in the middle of the night.
func _rush(all: int) -> void:
	wanted = roundi(lerpf(8.0, all, life.cars())) if life else all

func _new_car(start: bool) -> void:
	var c := Car.new()
	c.body = make_car.call(Vector3(0, -60, 0), 0.0, COLS.pick_random())
	_own(c)
	c.body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	c.body.freeze = true
	c.vmax = randf_range(9.0, 12.5)
	cars.append(c)
	_park(c)
	if start:
		for k in 12:
			if _enter(c, 0.0):
				return

func _own(c: Car) -> void:
	c.kind = c.body.get_meta("kind", "")
	c.look = c.body.get_node_or_null("Look")
	if c.kind == "bus" and c.line < 0:
		c.line = _lines % 4
		_lines += 1
		for s: float in [-1.0, 1.0]:
			var l := Label3D.new()
			l.text = str(c.line / 2 + 1)
			l.font_size = 72
			l.pixel_size = 0.006
			l.outline_size = 0
			l.modulate = Color(1.0, 0.75, 0.25)
			l.double_sided = false
			l.visibility_range_end = 90.0
			l.position = Vector3(0, 2.36, s * 2.66)
			l.rotation.y = 0.0 if s > 0.0 else PI
			c.body.add_child(l)

func _park(c: Car) -> void:
	_let_go(c)
	c.drop = {}
	c.goal = {}
	c.parked = false
	c.pull = 0.0
	c.slant = 0.0
	c.waiting = true
	c.v = 0.0
	c.pos = Vector3(0, -60, 0)
	Matter.move(c.body, Transform3D(c.body.basis, c.pos))
	c.body.visible = false
	c.body.reset_physics_interpolation()

## Puts a car on some street, out of sight (`far` metres from where the player looks). False: no room there.
func _enter(c: Car, far: float) -> bool:
	var d: Vector3 = [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT].pick_random()
	c.at = Vector3(randi_range(-City.R, City.R), 0, randi_range(-City.R, City.R)) * City.BLOCK
	var t = _errand() if life else null
	if c.kind == "bus":          # somewhere on its line
		var w := Buses.way(c.line)
		c.corner = randi() % 4
		c.goal = {"at": w[c.corner][0], "d": w[c.corner][1]}
		d = c.goal.d
		c.at = c.goal.at - d * City.BLOCK * randi_range(0, 7 if absf(d.x) > 0.5 else 1)
		t = null
	elif c.kind in ["parcel", "armored"] and _round(c):
		t = null
	if t:                        # leaves from the block it lives in
		_aim(c, t.y)
		if randf() < 0.7:
			c.at = City.crossing_at(City.buildings[t.x].pos)
		_by_motorway(c)
	if not City.is_crossing(c.at - d * City.BLOCK):
		return false
	if closed.has(City.street(c.at, d * -1.0)):
		return false
	c.pos = c.at - d * randf_range(26.0, City.BLOCK - OUT) + right(d) * LANE      # far enough to stop at a red light
	c.dir = d
	if (people and c.pos.distance_to(people.focus) < far) or mess.has(_square(c.pos)) or not _lane_free(c, 12.0):
		c.pos = Vector3(0, -60, 0)
		return false
	c.path = []
	_plan(c, c.pos)
	c.s = 0.0
	c.waiting = false
	c.v = c.vmax * 0.8
	c.still = 0.0
	c.body.visible = true
	_place(c)
	_move(c)
	c.body.reset_physics_interpolation()
	return true

## What it costs to go on in direction `w`, in streets: how far it still is, who queues there already, holes in the way.
func _cost(c: Car, w: Vector3, left: bool) -> float:
	var next := (c.at + w * City.BLOCK).round()
	var far := 0.0
	if not c.goal.is_empty():
		far = _far(c.goal, next, w)
	elif c.dest != Vector3.INF:
		far = (absf(c.dest.x - next.x) + absf(c.dest.z - next.z)) / City.BLOCK
	var queue := 0
	for o: Car in _at.get(next, []):
		if o.dir.dot(w) > 0.7:
			queue += 1
	return far + (0.0 if c.line >= 0 else queue * 0.28) + (0.35 if left else 0.0) + (3.0 if mess.has(_square(c.at + w * City.BLOCK * 0.5)) else 0.0) + randf() * 0.4

## Picks a way across the crossing ahead and adds the legs that lead there from `p`.
func _plan(c: Car, p: Vector3) -> void:
	c.left = false
	c.go = false
	c.back = 0.0
	var d: Vector3 = c.path[-1].d if not c.path.is_empty() else c.dir
	if not c.path.is_empty() and c.path[-1].has("turn"):
		d = -d                   # after turning round
	var r := right(d)
	var far := -(p - c.at).dot(d)
	if c.slot and c.slot.car:    # somebody else was faster
		c.slot = null
	if not c.goal.is_empty() and c.at == c.goal.at and d.dot(c.goal.d) > 0.9:
		if c.line >= 0:
			c.corner = (c.corner + 1) % 4
			var w := Buses.way(c.line)
			c.goal = {"at": w[c.corner][0], "d": w[c.corner][1]}
		else:
			if c.path.is_empty() and _room_at(c, c.goal):
				c.drop = c.goal
			c.goal = {}
			c.dest = Vector3.INF
	if c.kind in ["parcel", "armored"] and c.goal.is_empty():
		_round(c)
	if life and c.goal.is_empty() and (c.dest == Vector3.INF or c.dest == c.at and c.slot == null):      # there: off to the next errand
		var t = _errand()
		arrived += 1 if c.dest == c.at else 0
		c.dest = Vector3.INF
		if t:
			_aim(c, t.y)
		if c.kind == "taxi" and people and randf() < 0.6:       # cruises where people are about
			c.slot = null
			c.dest = City.crossing_at(people.focus + Vector3(randf_range(-90, 90), 0, randf_range(-90, 90)))
		else:
			_by_motorway(c)
	var ways := []
	for w in [[d, 0.6], [r, 0.22], [-r, 0.18]]:
		if City.is_crossing(c.at + w[0] * City.BLOCK):
			w[1] = _cost(c, w[0], w[0] == -r)
			ways.append(w)
	if not closed.is_empty():
		var free := ways.filter(func(w): return not closed.has(City.street(c.at, w[0])))
		if not free.is_empty():
			ways = free
	if c.slot and c.at == c.slot.gate.at and c.slot.gate.d != -d:      # out of the city
		ways = [[c.slot.gate.d, 1.0]]
	if ways.is_empty():          # the road ends here
		c.lost = true
		c.path.append({"p": p, "d": d, "len": 500.0})
		return
	var way: Vector3 = ways[0][0]
	var least: float = ways[0][1]
	for w in ways:
		if w[1] < least:
			least = w[1]
			way = w[0]
	if way == d:
		c.path.append({"p": p, "d": d, "len": far + OUT})
	elif way == r:
		const R := 4.0
		var l := far - LANE - R
		c.path.append({"p": p, "d": d, "len": l})
		c.path.append({"p": p + d * l, "d": d, "len": R * PI * 0.5, "turn": 1.0, "r": R})
		c.path.append({"p": c.at + r * (LANE + R) - d * LANE, "d": r, "len": OUT - LANE - R})
	else:
		const R := 5.0
		var l := far + LANE - R
		c.left = true
		c.path.append({"p": p, "d": d, "len": l})
		c.path.append({"p": p + d * l, "d": d, "len": R * PI * 0.5, "turn": -1.0, "r": R})
		c.path.append({"p": c.at + r * (LANE - R) + d * LANE, "d": -r, "len": OUT - R + LANE})

## A trip somebody makes by car about now. One car in four is on a road out of the city, if anybody has to go there.
func _errand():
	var t = life.trip(CityLife.CAR)
	if country and randf() < 0.25:
		for i in 40:
			if t == null or t.y >= City.in_town_count and t.x < City.in_town_count:
				break
			t = life.trip(CityLife.CAR)
	return t

## Where to: a crossing, or a place outside the city and the crossing where the road to it begins.
func _aim(c: Car, b: int) -> void:
	c.slot = country.free_slot(b) if country and b >= City.in_town_count else null
	if c.slot and country.closed.has(c.slot.gate.road):
		c.slot = null
	c.dest = c.slot.gate.at if c.slot else City.crossing_at(City.buildings[b].pos)

## Some go far away.
func _by_motorway(c: Car) -> void:
	if highway and c.kind not in ["bus", "parcel", "armored", "garbage", "scooter", "taxi"] and randf() < 0.2:
		var way := highway.way_out()
		if way:
			c.slot = way
			c.dest = way.gate.at

## How far the last car waiting on a road into the city stands from the middle of the crossing.
func tail(g: Dictionary) -> float:
	var far := 0.0
	for c in cars:
		if not c.waiting and c.at == g.at and c.dir.dot(g.d) < -0.9:
			far = maxf(far, -c.along())
	return far

## A car from outside drives into the city. False: no room yet.
func adopt(body: RigidBody3D, g: Dictionary, left: float, v: float, town: int) -> bool:
	if tail(g) > left - 5.6:
		return false
	for o in cars:               # one that stands by drives home instead
		if o.waiting:
			o.body.queue_free()
			cars.erase(o)
			break
	var c := Car.new()
	c.body = body
	_own(c)
	c.vmax = randf_range(9.0, 12.5)
	c.v = v
	c.at = g.at
	c.dir = -g.d
	c.pos = c.at + g.d * left + right(c.dir) * LANE
	if town >= 0:
		_aim(c, town)
	cars.append(c)
	_plan(c, c.pos)
	_place(c)
	_move(c)
	return true

func _turn_round(c: Car) -> void:
	var d := c.dir
	if c.along() < 0.0:          # back to the crossing it came from
		c.at -= d * City.BLOCK
	c.path = [{"p": c.pos, "d": d, "len": LANE * PI, "turn": -1.0, "r": LANE, "u": true}]
	_plan(c, c.pos - right(d) * LANE * 2.0)
	c.s = 0.0
	c.still = 0.0
	c.gap = INF
	c.why = ""

static func _square(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / MESS), floori(p.z / MESS))

## Something was destroyed here: from now on drivers within `r` metres look where they are going.
func watch_out(p: Vector3, r: float) -> void:
	var lo := _square(p - Vector3(r, 0, r))
	var hi := _square(p + Vector3(r, 0, r))
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			mess[Vector2i(x, z)] = true

func _messy(c: Car) -> bool:
	return mess.has(_square(c.pos)) or mess.has(_square(c.pos + c.dir * 25.0))

## Cars heading for the same crossing, and those just past it in the same direction.
func _others(c: Car) -> Array:
	var d := c.dir.round()
	return _at.get(c.at, []) + _at.get((c.at + d * City.BLOCK).round(), [])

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
	_at.clear()
	for c in cars:
		if not c.waiting:
			if not _at.has(c.at):
				_at[c.at] = []
			_at[c.at].append(c)
	for at in dark:
		if not priority.has(at):
			_take_turns(at, dt)
	if _tick % 30 == 0:
		_rush(cars.size())
		driving = cars.reduce(func(a, c): return a + (0 if c.waiting else 1), 0)
	for i in range(cars.size() - 1, -1, -1):
		if i >= cars.size():
			continue
		var c := cars[i]
		if c.waiting:
			if (_tick + i) % 20 == 0 and (driving < wanted or c.kind == "bus" and life and life.hour > 5.0) and _enter(c, 130.0):
				driving += 1
			continue
		if driving > wanted and (c.kind != "bus" or life.hour < 5.0) and (_tick + i) % 60 == 0 and people and c.pos.distance_to(people.focus) > 150.0:
			_park(c)             # home, out of sight
			driving -= 1
			continue
		if not c.body.freeze:            # something knocked it loose
			_wreck(i, c.dir * c.v)
			continue
		var messy := not mess.is_empty() and _messy(c)
		if messy and not terrain.solid_at(c.pos + Vector3(0, -1, 0)):
			_wreck(i, c.dir * c.v)
			continue
		if (_tick + i) % 4 == 0:
			_look(c, messy)
			if messy and _struck(c):
				_wreck(i, c.dir * c.v)
				continue
		_drive(c, dt)
		if (_tick + i) % 4 == 1 and i < cars.size() and cars[i] == c:
			_signal(c)
		if c.lost:
			c.lost = false
			_park(c)
			driving -= 1

## Dark traffic lights: the car that has waited longest at the line goes next.
func _take_turns(at: Vector3, dt: float) -> void:
	var here: Array = _at.get(at, [])
	if turns.has(at):
		var c: Car = turns[at][0]
		turns[at][1] += dt
		if c in here and c.along() < 11.0 and c.v + 8.0 > turns[at][1]:
			return
		turns.erase(at)
	var longest := 0.25
	var next: Car = null
	for c: Car in here:
		var to_line := -c.along() - STOP_AT
		if to_line < -0.5 and c.along() < 11.0 and c.still < 4.0:      # still inside, from before the lights went out: let it get away
			return
		if c.back <= 0.0 and to_line > -0.5 and to_line < 1.2 and not c.path[0].has("turn") and c.still > longest and c.why not in ["hole", "rubble", "car", "closed"]:
			longest = c.still
			next = c
	if next:
		next.go = true
		turns[at] = [next, 0.0]

func _my_turn(c: Car) -> bool:
	return turns.has(c.at) and turns[c.at][0] == c

## Is the oncoming lane free for long enough to turn left across it?
func _gap(c: Car) -> bool:
	var coming := []
	var plug := INF              # an oncoming car that waits to turn left itself holds up everybody behind it
	for o: Car in _at.get(c.at, []):
		if o == c or o.dir.dot(c.dir) > -0.9 or (o.pos - c.at).dot(right(c.dir)) > 0.0:
			continue
		var along := (o.pos - c.at).dot(c.dir)
		if along < -5.0:
			continue
		if o.left and not o.go and o.v < 1.0 and along > STOP_AT - 0.5 and along < STOP_AT + 1.5:
			plug = along
		coming.append([along, o.v])
	for o in coming:
		if o[0] < plug and o[0] < maxf(STOP_AT + 9.0, 8.0 + o[1] * 4.4):
			return false
	return true

## Somebody is still on his way round the corner in front of us (held up by people on the zebra crossing).
func _turning_across(c: Car) -> bool:
	for o: Car in _at.get(c.at, []):
		if o != c and o.left and not o.path.is_empty() and o.path[0].has("turn") and (o.pos - c.at).dot(right(c.dir)) < LANE + 1.0 and o.path[0].d.dot(c.dir) < -0.5:
			return true
	return false

## In the middle of the crossing, about to turn left: does somebody oncoming get there before we are out of his lane?
func _oncoming(c: Car) -> bool:
	var need := 2.7 if c.v > 3.0 else 3.1
	for o: Car in _at.get(c.at, []):
		if o == c or o.left or o.path.is_empty() or o.path[0].d.dot(c.dir) > -0.9:
			continue
		if o.path[0].has("turn"):
			return true
		var a := -o.along()
		if a < -1.0 or a > 60.0:
			continue
		var to_line := a - STOP_AT
		if to_line > 0.0 and light(o.dir, o.at) > 0 and not _makes_it(o, to_line):
			continue
		if a - 6.0 < minf(o.v * need + 1.75 * need * need, o.vmax * need):
			return true
	return false

## Somebody from the side is still in the middle, waiting to turn left or turning.
func _still_inside(c: Car) -> bool:
	for o: Car in _at.get(c.at, []):
		if o.left and not o.path.is_empty() and absf(o.path[0].d.dot(c.dir)) < 0.5 and (o.path[0].has("turn") or o.path.size() > 1 and o.along() > 1.5 - STOP_AT):
			return true
		# or coming round the corner into the lane we are going to take
		if o != c and not o.path.is_empty() and o.path[0].has("turn") and o.path[0].turn > 0.0 and right(o.path[0].d).dot(c.dir) > 0.9:
			return true
	return false

## Where it will be `far` metres further on: its place and the way it points.
func _soon(c: Car, far: float) -> Array:
	var s := c.s + far
	for g: Dictionary in c.path:
		if s > g.len:
			s -= g.len
			continue
		if g.has("turn"):
			var a: float = -g.turn * s / g.r
			var out: Vector3 = -right(g.d) * g.turn * g.r
			return [g.p - out + out.rotated(Vector3.UP, a), g.d.rotated(Vector3.UP, a)]
		return [g.p + g.d * s, g.d]
	return [c.pos + c.dir * far, c.dir]

## Would it touch a bicycle in a moment that it does not touch now?
func _clips(c: Car) -> bool:
	var size := Vector2(0.4, 1.0) if c.kind in ["scooter", "moto"] else Vector2(1.0, 2.25)
	for far: float in [0.4, 0.8 + c.v * 0.25, 1.2 + c.v * 0.5]:
		var q := _soon(c, far)
		for b in c.by:
			if b.out:
				var at: Vector3 = b.pos + right(b.dir) * b.side + b.dir * b.v * far / maxf(c.v, 1.5)
				if _boxes(q[0], q[1], size, at, b.dir, Vector2(0.3, 0.9)) and not _boxes(c.pos, c.dir, size - Vector2(0.1, 0.15), b.pos + right(b.dir) * b.side, b.dir, Vector2(0.25, 0.8)):
					return true
	return false

## Do two boxes on the ground overlap? `size`: half the width, half the length.
static func _boxes(p: Vector3, d: Vector3, size: Vector2, q: Vector3, e: Vector3, other: Vector2) -> bool:
	var rel := q - p
	for n: Vector3 in [d, right(d), e, right(e)]:
		if absf(rel.dot(n)) > absf(d.dot(n)) * size.y + absf(right(d).dot(n)) * size.x + absf(e.dot(n)) * other.y + absf(right(e).dot(n)) * other.x:
			return false
	return true

## A cyclist from the side has not quite got across yet.
func _rider_inside(c: Car) -> bool:
	for b in cycles.rides if cycles else []:
		if b.out and b.at == c.at and absf(b.dir.dot(c.dir)) < 0.5 and b.still < 4.0 and not b.path.is_empty() and not b.path[0].has("hook"):
			var a: float = b.along()
			if a > -8.0 and a < 6.5:
				return true
	return false

## Before it turns: are cyclists beside it or coming, or people on the zebra crossing it will drive over?
func _held(c: Car) -> bool:
	if _tick % 4 != 0 and c.yields > 0.0:
		return c.hold
	c.hold = cycles.crosses(c, c.path[1].turn)
	if not c.hold and people and c.path[1].turn > 0.0:
		var r := right(c.dir)
		for p in people.list:
			if p.crossing and p.on_ground():
				var rel: Vector3 = p.pos - c.at
				var a := rel.dot(c.dir)
				if a > -6.0 and a < 0.6 and rel.dot(r) > 5.6 and rel.dot(r) < 9.6:
					c.hold = true
					break
	return c.hold

## Brake lamps, indicators and hazard lights.
func _signal(c: Car) -> void:
	var now := Vector2(1.0 if c.v < 0.4 or c.gap < c.v * c.v / 11.0 + 1.0 else 0.0, 0.0)
	if c.kind == "taxi":
		_look_for_fare(c)
	if c.parked or c.bus > 0.0:
		now.y = 2.0
	elif c.path.size() > 0 and c.path[0].has("turn"):
		now.y = signf(c.path[0].turn)
	elif c.path.size() > 1 and c.path[1].has("turn") and c.path[0].len - c.s < 26.0:
		now.y = signf(c.path[1].turn)
	if now != c.lamps and c.look:
		c.lamps = now
		c.look.set_instance_shader_parameter("lamps", now)

## A taxi: somebody on the pavement waves, or the one in the back wants to get out here.
func _look_for_fare(c: Car) -> void:
	if c.fare and c.drop.is_empty() and not c.parked:
		_let_go(c)
	if people == null or not c.drop.is_empty() or c.parked or c.path.is_empty() or c.path[0].has("turn") or randf() > 0.15 or c.pos.distance_to(people.focus) > 120.0 or not mess.is_empty() and _messy(c):
		return
	var r := right(c.dir)
	var p := Vector3.INF
	var who: People.Person
	if randf() < 0.4:
		p = c.pos + c.dir * 20.0
	else:
		for q in people.list:
			if q.state == People.WALK and not q.duty and not q.crossing and not q.dog and not q.jog and q.on_ground():
				var rel: Vector3 = q.pos - c.pos
				if rel.dot(c.dir) > 15.0 and rel.dot(c.dir) < 30.0 and rel.dot(r) > 3.6 and rel.dot(r) < 6.4:
					p = q.pos
					who = q
					break
	if p == Vector3.INF or (p - c.at).dot(c.dir) > -21.0 or (p - c.at).dot(c.dir) < -50.0:
		return
	if Daily.stops.any(func(s): return s[0].distance_to(p) < 13.0) or units.any(func(u): return u.pos.distance_to(p) < 15.0) or cars.any(func(o): return o != c and o.parked and o.pos.distance_to(p) < 14.0) or Railway.blocked(p.x - r.x * 2.4, p.z - r.z * 2.4, 1.4):
		return
	c.drop = {"b": -1, "p": p, "at": c.at, "d": c.dir.round()}
	c.fare = who
	if who:
		who.state = People.DUTY
		who.goal = who.pos
		who.look = c.pos
		who.act = "wave"
		who.run = false
		who.time = 0.0

func _let_go(c: Car) -> void:
	if c.fare and c.fare.state == People.DUTY and not c.fare.duty:
		people._calm(c.fare)
	c.fare = null

## At the kerb with a taxi. True: done.
func _fare(c: Car) -> bool:
	if c.fare == null:
		if c.wait < 1.5:
			return false
		for p in people.list:
			if p.state == People.AWAY and not p.duty:
				p.pos = seat(c) + right(c.dir) * 1.5
				p.floor_y = 0.0
				p.st = null
				p.aim = ""
				p.node.visible = true
				p.node.position = p.pos
				p.node.reset_physics_interpolation()
				people._calm(p)
				p.dest = life.place_near(p.pos)
				people._set_off(p)
				dropped += 1
				break
		return true
	if c.fare.state != People.DUTY or c.wait > 14.0:
		_let_go(c)
		return true
	c.fare.act = ""
	c.fare.goal = seat(c) + right(c.dir) * 1.25
	if c.fare.pos.distance_to(c.fare.goal) < 0.7:
		people._leave(c.fare)
		c.fare = null
		fares += 1
		return true
	return false

## The van is in the street of the door it was sent to: is there room to stop?
func _room_at(c: Car, k: Dictionary) -> bool:
	return cycles != null and not (not mess.is_empty() and _messy(c)) and people._stands(k.b) and (k.p - c.pos).dot(c.dir) > 14.0 and not units.any(func(u): return u.pos.distance_to(k.p) < 12.0)

## Where a van goes next: to somebody's door, or to a bank for the takings.
func _round(c: Car) -> bool:
	for i in 30:
		var n := randi() % City.in_town_count
		if c.kind == "armored":
			if City.banks.is_empty():
				return false
			n = City.banks.pick_random().seed - 1
		elif people and i < 20 and City.buildings[n].pos.distance_to(people.focus) > 170.0:
			continue
		var k := Cycles.kerb(n, 5.0)
		if k.is_empty() or (k.p - k.at).dot(k.d) > -20.0 or closed.has(City.street(k.at, -k.d)) or Daily.stops.any(func(s): return s[0].distance_to(k.p) < 10.0):
			if c.kind == "armored" and i > 8:
				return false
			continue
		c.goal = k
		c.dest = k.at
		c.slot = null
		return true
	return false

## Streets still to drive from the crossing `at`, coming along `d`, to the end of `goal`.
func _far(goal: Dictionary, at: Vector3, d: Vector3) -> int:
	if closed.size() != _shut:
		_shut = closed.size()
		_fields.clear()
	var key := [goal.at, goal.d.round()]
	if not _fields.has(key):
		if _fields.size() > 160:
			_fields.clear()
		_fields[key] = Cycles.ways_to(goal.at, goal.d.round(), closed)
	return _fields[key][Cycles._state(at, d)]

## At the kerb: two wheels on the pavement, hazard lights on, the driver carries the parcel to the door.
func _stand(c: Car, dt: float) -> void:
	c.v = 0.0
	c.still = 0.0
	c.wait += dt
	match c.part:
		0:
			c.slant = move_toward(c.slant, 0.0, dt * 0.3)      # it has come in along the kerb (see _drive); there it stands
			if c.wait > 0.5:
				c.part = 1
				c.wait = 0.0
				if c.kind != "taxi" and not cycles.parcel(seat(c) + right(c.dir) * 1.5 - c.dir * 0.6, c.drop.b, func(): c.part = 2, c.kind == "armored"):
					c.part = 2
		1:
			if c.wait > 75.0 or c.kind == "taxi" and _fare(c):
				c.part = 2
		2:
			var free := _tick % 6 == 0
			if free:
				for o: Car in _others(c) + _at.get((c.at - c.dir.round() * City.BLOCK).round(), []):
					var a := (o.pos - c.pos).dot(c.dir)
					if o != c and o.dir.dot(c.dir) > 0.5 and absf((o.pos - c.pos).dot(right(c.dir))) < 2.0 and a > -8.0 - o.v * 1.6 and a < 6.0:
						free = false
				free = free and not cycles.rides.any(func(r): return r.out and r.pos.distance_to(c.pos) < 7.0) and not units.any(func(u): return u.pos.distance_to(c.pos) < u.half + 9.0)
			if free:             # and out into the lane as it drives off
				c.parked = false
				c.drop = {}
	_move(c)

func _drive(c: Car, dt: float) -> void:
	if c.parked:
		_stand(c, dt)
		return
	if c.back > 0.0:
		_back_off(c, dt)
		return
	var gap := c.gap
	var why := c.why
	# the stop line
	var to_line := -c.along() - STOP_AT
	if not c.path[0].has("turn") and to_line > -0.4 and to_line < 60.0:
		var l := light(c.dir, c.at)
		if l > 0 and to_line > 0.3:
			c.go = false
		elif l == 0 and c.left and not c.go and to_line < 14.0 and (_tick % 6 == 0) and _gap(c):
			c.go = true
		if c.left and not c.go and c.still > 13.0 and to_line > -0.2 and to_line < 1.5 and c.path.size() > 1:
			for k in 6:          # no gap in all that time: never mind the left turn, go another way
				if c.left:
					c.path = []
					_plan(c, c.pos)
					c.s = 0.0
		var held := l == 2 or (l == 1 and not _makes_it(c, to_line)) or (l == 0 and c.left and not c.go) or (l == -1 and not _my_turn(c)) or (l == 0 and c.v * c.v / 22.0 <= to_line and (_turning_across(c) or _still_inside(c) or to_line < 14.0 and _rider_inside(c)))
		if held and to_line < gap:
			gap = maxf(to_line, 0.0)
			why = "light"
	if c.left and to_line <= -0.4 and c.path.size() > 1 and not c.path[0].has("turn") and not dark.has(c.at):
		var bend: float = c.path[0].len - c.s
		if c.v * c.v / 22.0 <= bend and bend + 0.3 < gap and _oncoming(c):
			gap = bend + 0.3
			why = "light"
	if cycles and c.path.size() > 1 and not c.path[0].has("turn") and c.path[1].has("turn") and not c.path[1].has("u") and c.yields < 16.0:
		var bend: float = c.path[0].len - c.s
		if bend < 12.0 and c.v * c.v / 22.0 <= bend and bend + 0.3 < gap and _held(c):
			gap = bend + 0.3
			why = "light"
			c.yields += dt
	elif c.path.size() < 2:
		c.yields = 0.0
	if not c.drop.is_empty() and not c.path[0].has("turn"):
		var a: float = (c.drop.p - c.pos).dot(c.dir)
		if c.at != c.drop.at or a < -1.0 or c.aside:
			c.drop = {}
		elif a < gap:
			gap = maxf(a, 0.0)
			why = "light"
			if a < 0.7 and c.v < 0.3:
				c.parked = true
				c.part = 0
				c.wait = 0.0
	if daily and c.kind == "bus" and not c.path[0].has("turn"):
		for s in Daily.stops:
			var rel: Vector3 = s[0] - c.pos
			var a := rel.dot(c.dir)
			if s[1].dot(c.dir) < 0.9 or absf(rel.x) + absf(rel.z) > 40.0 or absf(rel.dot(right(c.dir))) > 1.0 or a < -0.5 or a > 24.0 or s[0] == c.served:
				continue
			if a < gap:
				gap = maxf(a, 0.0)
				why = "light"
			if a < 0.7 and c.v < 0.3:
				if c.bus == 0.0:
					daily.board(s[0])
				c.bus += dt
				if c.bus > (buses.stay(c) if buses else 5.0):
					c.bus = 0.0
					c.served = s[0]
	if not closed.is_empty() and _tick % 24 == 0 and to_line > 1.0 and not c.path[0].has("turn") and c.path.size() > 0:
		var on: Vector3 = c.path[-1].d.rotated(Vector3.UP, -c.path[-1].turn * PI * 0.5).round() if c.path[-1].has("turn") else c.path[-1].d
		if closed.has(City.street(c.at, on)) and not c.path[0].has("u"):
			c.path = []
			_plan(c, c.pos)
			c.s = 0.0
	if (_tick + int(c.nerve * 7.0)) % 8 == 0:
		c.aside = _siren_near(c)
	var straight: bool = not c.path[0].has("turn") and absf(c.along()) > 11.0
	var over := 1.5 if c.aside and straight else 0.0
	if over > c.pull and units.any(func(u): return absf((u.pos - c.pos).dot(c.dir)) < u.half + 4.5 and (u.pos - c.pos).dot(right(c.dir)) > 0.3):
		over = c.pull            # one of them stands at the kerb there
	elif over < c.pull and units.any(func(u): return absf((u.pos - c.pos).dot(c.dir)) < u.half + 4.5 and absf((u.pos - c.pos).dot(right(c.dir))) < 3.4):
		over = c.pull            # one without a siren is still beside it: not back into the lane yet
	if not c.drop.is_empty() and straight and not c.aside and (c.pull > 0.4 or not cycles.beside(c)):      # in to the kerb in one long bend
		over = 2.3 * smoothstep(14.0, 3.0, (c.drop.p - c.pos).dot(c.dir))
	# no car slides sideways: it gets over as far as its wheels carry it, its nose first
	var was := c.pull
	c.pull = move_toward(c.pull, over, dt * maxf(minf(c.v * 0.42, 1.7), 0.35 if c.aside and c.v < 0.5 else 0.0))
	var by := c.pull - was
	c.slant = lerpf(c.slant, clampf(atan2(by, maxf(c.v * dt, absf(by) * 3.0 + 0.0001)), -0.42, 0.42), minf(dt * 5.0, 1.0))
	var want := minf(c.vmax, sqrt(2.0 * 4.0 * maxf(gap - 0.3, 0.0)))
	if c.path[0].has("turn"):
		want = minf(want, 5.0)
	elif c.path.size() > 1 and not c.path[0].has("turn"):
		want = minf(want, sqrt(25.0 + 2.0 * 3.0 * maxf(c.path[0].len - c.s, 0.0)))      # slow down for the bend
	if c.aside and straight:
		want = minf(want, 2.6 if c.pull < 1.4 else 0.0)
	if c.shocked > 0.0:
		c.shocked -= dt
		want = 0.0
	if not c.by.is_empty() and c.brake < 7.0 and _clips(c):
		want = 0.0
		c.brake += dt
	elif c.v > 1.0:
		c.brake = 0.0
	c.v = move_toward(c.v, want, (3.5 * Matter.nimble(c.body.mass) if want > c.v else 11.0) * dt)
	if c.v < 0.05 and c.shocked <= 0.0:
		c.still += dt
		if why != "light" and randf() < dt * 0.12:
			honk.emit(c.pos)
		var patience := 2.5 if why in ["hole", "rubble", "closed"] else ((c.nerve if c.jam else 40.0) if why == "car" else INF)
		if c.still > patience and not c.path[0].has("turn") and absf(c.along()) > 10.0 and _tick % 12 == 0:
			if _can_turn(c):
				_turn_round(c)
			else:
				c.back = 6.0
	elif c.v > 0.5:
		c.still = 0.0
		c.boxed = 0
	c.s += c.v * dt
	c.gap = maxf(c.gap - c.v * dt, 0.0) if c.gap < INF else INF
	if c.s >= c.path[0].len:
		var rest: float = c.s - c.path[0].len
		c.path.pop_front()
		c.s = rest
		if c.path.is_empty() and c.slot and c.at == c.slot.gate.at and c.dir.dot(c.slot.gate.d) > 0.9:
			cars.erase(c)
			if c.slot.gate.has("hw"):
				highway.take(c.body, c.v, c.slot.gate)
			else:
				country.take(c.body, c.v, c.slot, c.slot.gate)
			_new_car(false)
			return
		if c.path.is_empty():      # across: on to the next crossing
			c.at = (c.at + c.dir.round() * City.BLOCK).round()
			_plan(c, c.at - c.dir.round() * (City.BLOCK - OUT) + right(c.dir.round()) * LANE)
	_place(c)
	_move(c)

## No room to turn beside a hole or a heap of rubble: reverse until there is.
func _back_off(c: Car, dt: float) -> void:
	c.back -= dt
	c.v = 0.0
	if _tick % 6 == 0:
		if absf(c.along()) > 10.0 and _can_turn(c):
			_turn_round(c)
			return
		c.go = _room_behind(c)
	if c.go and c.s > 1.0:
		c.s -= 1.9 * dt
		_place(c)
		_move(c)
	elif c.back < 5.0:
		c.back = 0.0             # boxed in: wait and try again
		c.boxed += 1
	if c.back <= 0.0:
		c.go = false

func _room_behind(c: Car) -> bool:
	if not terrain.solid_at(c.pos - c.dir * 3.6 + Vector3(0, -1, 0)):
		return false
	var r := right(c.dir)
	for o: Car in _others(c) + _at.get((c.at - c.dir.round() * City.BLOCK).round(), []):
		var rel := o.pos - c.pos
		var a := -rel.dot(c.dir)
		if o != c and a > 0.0 and a < 6.6 and absf(rel.dot(r)) < 2.4:
			return false
	for u in units:
		var rel: Vector3 = u.pos - c.pos
		var a := -rel.dot(c.dir)
		var same := minf(absf(u.dir.dot(c.dir)), 1.0)
		var slant := sqrt(1.0 - same * same)      # it may stand at an angle, halfway round a corner
		if a > 0.0 and a < 2.9 + u.half * same + 1.2 * slant + u.v * 1.2 and absf(rel.dot(r)) < 1.2 + u.half * slant + 1.2 * same:
			return false
	for p in people.list:
		var rel: Vector3 = p.pos - c.pos
		var a := -rel.dot(c.dir)
		if a > 0.0 and a < 4.5 and absf(rel.dot(r)) < 1.6 and p.on_ground():
			return false
	return _blocker(c, c.pos - c.dir * 3.1 + Vector3(0, 0.95, 0), c.dir, Vector3(1.7, 1.0, 1.2)) == null

func _move(c: Car) -> void:
	Matter.move(c.body, Transform3D(Basis(Vector3.UP, atan2(-c.dir.x, -c.dir.z) - c.slant), seat(c) + Vector3(0, 0.02, 0)))

## Where the car really is: moved over to the kerb or not.
static func seat(c: Car) -> Vector3:
	return c.pos + right(c.dir) * c.pull

## Is somebody with a siren coming along this street?
func _siren_near(c: Car) -> bool:
	for u in units:
		if not u.siren or u.v < 0.5:
			continue
		var rel: Vector3 = u.pos - c.pos
		var a := rel.dot(c.dir)
		if absf(rel.dot(right(c.dir))) < 7.0 and a > -55.0 and a < 42.0 and absf(u.dir.dot(c.dir)) > 0.7:
			if (a < 7.0) if u.dir.dot(c.dir) > 0.0 else (a > -7.0):      # not once it is past
				return true
	return false

## In the way of a fire engine for too long: it drives off, or is pushed aside.
## `gently`: by somebody without a siren, who has to wait his turn like everybody else.
func shoo(c: Car, gently := false) -> void:
	if c.parked and (gently or c.part < 2):
		c.part = 2
		return
	if people and c.pos.distance_to(people.focus) > 90.0:
		_park(c)
	elif not c.path[0].has("turn") and absf(c.along()) > 10.0 and _can_turn(c):
		_turn_round(c)
	elif gently and absf(c.along()) <= 10.0 and c.back <= 0.0 and c.v < 0.1 and _room_behind(c):
		c.back = 6.0             # nose to nose in a crossing: the car reverses a little
	elif not gently:
		_wreck(cars.find(c), right(c.dir) * 5.0 + Vector3.UP * 2.0)

func _can_turn(c: Car) -> bool:
	var other := c.pos - right(c.dir) * LANE * 2.0
	if is_instance_valid(c.hit_on) and c.boxed < 2 and c.hit_on.global_position.distance_to(c.pos) < 5.5:      # back first: its nose would sweep it along
		return false
	for k: float in [-2.0, 0.0, 2.0, 4.0]:      # not into a pillar of the railway
		if Railway.blocked(c.pos.x - right(c.dir).x * LANE + c.dir.x * k, c.pos.z - right(c.dir).z * LANE + c.dir.z * k, 1.2):
			return false
	for k in [-4.0, 0.0, 3.0]:
		if not terrain.solid_at(other + c.dir * k + Vector3(0, -1, 0)):
			return false
	for o in cars:
		if o != c and not o.waiting:
			var rel := o.pos - other
			if absf(rel.dot(right(c.dir))) < 1.8 and absf(rel.dot(c.dir)) < 9.0:
				return false
	for u in units if c.boxed < 2 else []:              # its nose swings round: not right behind an ambulance
		var rel: Vector3 = u.pos - c.pos
		var a := rel.dot(c.dir)
		if absf(rel.dot(right(c.dir))) < 2.8 and a > 0.0 and a < 3.7 + lerpf(1.2, u.half, absf(u.dir.dot(c.dir))):
			return false
	return _blocker(c, other + Vector3(0, 0.95, 0), c.dir, Vector3(1.8, 1.0, 6.0)) == null

## What lies ahead, and how far.
func _look(c: Car, messy: bool) -> void:
	c.gap = INF
	c.why = ""
	c.jam = false
	if c.path[0].has("u"):      # turning round: that side was clear, never mind what is ahead
		return
	var sight := 5.0 + c.v * 2.0
	var r := right(c.dir)
	for o: Car in _others(c):
		if o == c:
			continue
		var rel := (seat(o) if o.parked else o.pos) - c.pos
		var a := rel.dot(c.dir)
		if a > 0.5 and a < sight + 5.0 and absf(rel.dot(r)) < 1.9:
			if a - 5.2 < c.gap:
				c.jam = o.jam or (o.why in ["hole", "rubble", "closed"] and o.still > 1.5)
			_near(c, a - 5.2, "car")
	c.by.clear()
	var inside := absf(c.along()) < 17.0
	for b in cycles.rides if cycles else []:
		if b.out:
			var rel: Vector3 = b.pos - c.pos
			if inside and absf(rel.x) + absf(rel.z) < 11.0:
				c.by.append(b)
			var a := rel.dot(c.dir)
			var on_foot: bool = not b.path.is_empty() and b.path[0].get("go", 0.0) > 0.0      # pushes it across the street
			if a > 0.5 and a < sight + 2.0 and absf(rel.dot(r)) < (4.0 if on_foot else 1.35) and b.side < 0.6:
				_near(c, a - 3.6, "car")
	for u in units:
		var rel: Vector3 = u.pos - c.pos
		var a := rel.dot(c.dir)
		var same := absf(u.dir.dot(c.dir))
		var askew := sqrt(maxf(1.0 - same * same, 0.0))
		if a > 0.5 and a < sight + 8.0 and absf(rel.dot(r)) < 1.0 + 1.05 * same + u.half * askew:
			var half: float = u.half * same + 1.3 * askew
			_near(c, a - 2.7 - half - (1.6 if u.v < 0.2 else 0.0), "closed" if u.v < 0.2 and (u.state == Squad.STAND or u.stuck > 8.0) else "car")      # room to turn round behind it
	for q in loose:
		var rel: Vector3 = q.pos - c.pos
		var a := rel.dot(c.dir)
		if a < 0.5 or a > sight + q.half + 3.0:
			continue
		var same := absf(q.dir.dot(c.dir))
		var askew := sqrt(maxf(1.0 - same * same, 0.0))
		if absf(rel.dot(r)) < 1.0 + q.wide * same + q.half * askew:
			_near(c, a - 2.8 - q.half * same - q.wide * askew, "car")
	if people and c.pos.distance_squared_to(people.focus) < 150.0 * 150.0:
		for p in people.list:
			var rel: Vector3 = p.pos - c.pos
			var a := rel.dot(c.dir)
			if a > 1.0 and a < sight and absf(rel.dot(r)) < 1.9 and p.on_ground():
				_near(c, a - 3.4, "people")
	if is_instance_valid(c.hit_on):
		var rel := c.hit_on.global_position - c.pos
		var a := rel.dot(c.dir)
		if a > 0.0 and a < sight and absf(rel.dot(r)) < 1.7:
			_near(c, maxf(a - 3.8, 0.0), "rubble")
		elif rel.length() > 30.0:
			c.hit_on = null
	if not messy:
		return
	var far := minf(sight, c.gap + 3.0)
	if terrain.dug_at(c.pos) or terrain.dug_at(c.pos + c.dir * 12.0) or terrain.dug_at(c.pos + c.dir * 25.0):
		var k := 2.6
		while k < far:
			var q := c.pos + c.dir * k
			if (not terrain.solid_at(q + Vector3(0, -1, 0)) or terrain.solid_at(q + Vector3(0, 1, 0))):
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
func _blocker(c: Variant, at: Vector3, d: Vector3, size: Vector3) -> Node3D:
	_box.size = size
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _box
	q.transform = Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), at)
	q.exclude = [c.body.get_rid()]
	var best: Node3D = null
	var near := INF
	for h in get_world_3d().direct_space_state.intersect_shape(q, 12):
		var b := h.collider as RigidBody3D
		if b == null or b.has_meta("driven") or b.has_meta("person") or Matter.small(b):
			continue
		var a: float = (b.global_position - c.pos).dot(d)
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
		if b and not b.freeze and not b.has_meta("person") and b.mass * maxf(b.linear_velocity.length() - c.v - 1.0, 0.0) > 3.0:
			return true
	return false

## The player borrows it. Somebody else drives into town instead.
func lend(c: Car) -> RigidBody3D:
	_let_go(c)
	cars.erase(c)
	var b := c.body
	b.remove_meta("driven")
	Fleet.rider_off(b)
	b.freeze = false
	b.sleeping = false
	b.linear_velocity = c.dir * c.v
	_new_car(false)
	return b

func _wreck(i: int, vel: Vector3) -> void:
	var c := cars[i]
	cars.remove_at(i)
	var was := c.body.freeze
	c.body.remove_meta("driven")
	c.body.get_node("Beam").visible = false
	Fleet.rider_off(c.body)
	c.body.freeze = false
	c.body.sleeping = false
	if was:
		c.body.linear_velocity = vel
	else:
		c.body.linear_velocity += vel
	wrecks.append(c.body)
	if wrecked.is_valid() and City.in_streets(c.pos.x, c.pos.z):
		wrecked.call(c.pos)
	watch_out(c.pos, 10.0)
	while wrecks.size() > MAX_WRECKS:      # the oldest wreck is towed away
		var old: RigidBody3D = wrecks.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	_new_car(false)              # somebody else drives into town

## A bomb went off: near cars are thrown (they turn into wrecks), the other drivers slam the brakes.
func blast(at: Vector3, r: float) -> void:
	watch_out(at, r * 2.0 + 24.0)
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
