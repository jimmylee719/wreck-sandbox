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
	var shocked := 0.0           # seconds the driver stays on the brake
	var left := false            # will turn left at the crossing
	var go := false              # and has a gap in the oncoming traffic
	var back := 0.0              # seconds left of backing away from a dead end
	var boxed := 0               # how often there was no room for that
	var waiting := false         # off the map until its lane is free
	var dest := Vector3.INF      # the crossing nearest to where the driver is going
	var pull := 0.0              # metres it has moved over towards the kerb
	var aside := false           # to let somebody with a siren pass
	var bus := 0.0              # a bus: how long it still stands at its stop
	var served := Vector3.INF   # the stop it has just been at
	var lost := false            # there is no road where it is going: somebody else drives instead
	var slot: Country.Slot       # it leaves the city there, for this parking place
	func along() -> float:       # metres past the middle of the crossing (negative: still before it)
		return (pos - at).dot(dir)

var terrain: DigTerrain
var people: People
var life: CityLife
var country: Country
var daily: Daily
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
		_new_car(i < wanted)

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
	c.body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	c.body.freeze = true
	c.vmax = randf_range(9.0, 12.5)
	cars.append(c)
	_park(c)
	if start:
		for k in 12:
			if _enter(c, 0.0):
				return

func _park(c: Car) -> void:
	c.waiting = true
	c.v = 0.0
	c.pos = Vector3(0, -60, 0)
	c.body.position = c.pos
	c.body.visible = false
	c.body.reset_physics_interpolation()

## Puts a car on some street, out of sight (`far` metres from where the player looks). False: no room there.
func _enter(c: Car, far: float) -> bool:
	var d: Vector3 = [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT].pick_random()
	c.at = Vector3(randi_range(-City.R, City.R), 0, randi_range(-City.R, City.R)) * City.BLOCK
	var t = _errand() if life else null
	if t:                        # leaves from the block it lives in
		_aim(c, t.y)
		if randf() < 0.7:
			c.at = City.crossing_at(City.buildings[t.x].pos)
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
	if life and (c.dest == Vector3.INF or c.dest == c.at and c.slot == null):      # there: off to the next errand
		var t = _errand()
		c.dest = Vector3.INF
		if t:
			_aim(c, t.y)
	var ways := []
	for w in [[d, 0.6], [r, 0.22], [-r, 0.18]]:
		if City.is_crossing(c.at + w[0] * City.BLOCK):
			if c.dest != Vector3.INF:
				w[1] *= (30.0 if c.slot else 3.0) if (c.dest - c.at).dot(w[0]) > 1.0 else 0.5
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
	var pick: float = randf() * ways.reduce(func(a, w): return a + w[1], 0.0)
	var way: Vector3 = ways[-1][0]
	for w in ways:
		pick -= w[1]
		if pick <= 0.0:
			way = w[0]
			break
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
			if (_tick + i) % 20 == 0 and driving < wanted and _enter(c, 130.0):
				driving += 1
			continue
		if driving > wanted and (_tick + i) % 60 == 0 and people and c.pos.distance_to(people.focus) > 150.0:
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
	return false

func _drive(c: Car, dt: float) -> void:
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
		var held := l == 2 or (l == 1 and not _makes_it(c, to_line)) or (l == 0 and c.left and not c.go) or (l == -1 and not _my_turn(c)) or (l == 0 and c.v * c.v / 22.0 <= to_line and (_turning_across(c) or _still_inside(c)))
		if held and to_line < gap:
			gap = maxf(to_line, 0.0)
			why = "light"
	if c.left and to_line <= -0.4 and c.path.size() > 1 and not c.path[0].has("turn") and not dark.has(c.at):
		var bend: float = c.path[0].len - c.s
		if c.v * c.v / 22.0 <= bend and bend + 0.3 < gap and _oncoming(c):
			gap = bend + 0.3
			why = "light"
	if daily and c.body.get_meta("kind", "") == "bus" and not c.path[0].has("turn"):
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
				if c.bus > 5.0:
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
	c.pull = move_toward(c.pull, over, dt * (0.9 if c.v < 0.5 else 1.6))
	var want := minf(c.vmax, sqrt(2.0 * 4.0 * maxf(gap - 0.3, 0.0)))
	if c.path[0].has("turn"):
		want = minf(want, 5.0)
	elif c.path.size() > 1 and not c.path[0].has("turn"):
		want = minf(want, sqrt(25.0 + 2.0 * 3.0 * maxf(c.path[0].len - c.s, 0.0)))      # slow down for the bend
	if c.aside and straight:
		want = minf(want, 1.0 if c.pull < 1.4 else 0.0)
	if c.shocked > 0.0:
		c.shocked -= dt
		want = 0.0
	c.v = move_toward(c.v, want, (3.5 if want > c.v else 11.0) * dt)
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
		var same := absf(u.dir.dot(c.dir))
		if a > 0.0 and a < 3.4 + lerpf(1.2, u.half, same) + u.v * 1.2 and absf(rel.dot(r)) < 1.1 + lerpf(u.half, 1.2, same):
			return false
	for p in people.list:
		var rel: Vector3 = p.pos - c.pos
		var a := -rel.dot(c.dir)
		if a > 0.0 and a < 4.5 and absf(rel.dot(r)) < 1.6 and p.on_ground():
			return false
	return _blocker(c, c.pos - c.dir * 3.1 + Vector3(0, 0.95, 0), c.dir, Vector3(1.7, 1.0, 1.2)) == null

func _move(c: Car) -> void:
	c.body.global_transform = Transform3D(Basis(Vector3.UP, atan2(-c.dir.x, -c.dir.z)), seat(c) + Vector3(0, 0.02, 0))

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
	if people and c.pos.distance_to(people.focus) > 90.0:
		_park(c)
	elif not c.path[0].has("turn") and absf(c.along()) > 10.0 and _can_turn(c):
		_turn_round(c)
	elif not gently:
		_wreck(cars.find(c), right(c.dir) * 5.0 + Vector3.UP * 2.0)

func _can_turn(c: Car) -> bool:
	var other := c.pos - right(c.dir) * LANE * 2.0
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
		var rel := o.pos - c.pos
		var a := rel.dot(c.dir)
		if a > 0.5 and a < sight + 5.0 and absf(rel.dot(r)) < 1.9:
			if a - 5.2 < c.gap:
				c.jam = o.jam or (o.why in ["hole", "rubble", "closed"] and o.still > 1.5)
			_near(c, a - 5.2, "car")
	for u in units:
		var rel: Vector3 = u.pos - c.pos
		var a := rel.dot(c.dir)
		var same := absf(u.dir.dot(c.dir))
		var askew := sqrt(maxf(1.0 - same * same, 0.0))
		if a > 0.5 and a < sight + 8.0 and absf(rel.dot(r)) < 1.0 + 1.05 * same + u.half * askew:
			var half: float = u.half * same + 1.3 * askew
			_near(c, a - 2.7 - half - (1.6 if u.v < 0.2 else 0.0), "closed" if u.v < 0.2 else "car")      # room to turn round behind it
	if people and c.pos.distance_squared_to(people.focus) < 150.0 * 150.0:
		for p in people.list:
			var rel: Vector3 = p.pos - c.pos
			var a := rel.dot(c.dir)
			if a > 1.0 and a < sight and absf(rel.dot(r)) < 1.9 and p.on_ground():
				_near(c, a - 3.4, "people")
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
