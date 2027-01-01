class_name Cycles
extends Node3D
## Bicycles, and everybody who brings something to a door (C36). A rider has an errand: from one real door to another, by
## the shortest way through the streets. They keep to the green lane, wait for their light, turn left in two stages, get
## off and push past whatever stands in their way. Food is fetched at a real shop and carried to a real front door; the
## drivers of the parcel vans (Traffic) carry their parcels in the same way.

const E := 4.36                  # middle of the cycle lane, from the middle of the street
const OUT := 8.0
const STOP_AT := 11.9
const PUSH := 2.75               # over on the pavement, on foot
const BACK := 0.75               # waiting to turn left: so far back from the cars that go straight on
const KERB := 1.5                # parked at the kerb
const TOTAL := 46
const NEAR := 185.0
const WALKERS := 16
const FOOD := ["Bakery", "Cafe", "Noodles", "Supermarket", "Bubble tea", "Pizza", "Deli", "Burgers"]
enum { RIDE, PARK, AFOOT }

class Ride:
	var body: RigidBody3D
	var look: MeshInstance3D
	var kind := "bicycle"
	var col := Color.WHITE
	var path: Array = []         # legs {p, d, len}, plus {turn, r} for the bend, {hook} for a stop in mid-crossing, {over} on foot to the other side
	var at := Vector3.ZERO       # the crossing ahead
	var dir := Vector3.FORWARD
	var pos := Vector3.ZERO
	var s := 0.0
	var v := 0.0
	var vmax := 5.0
	var side := 0.0              # over towards the pavement
	var slant := 0.0             # its front wheel points this far to the right
	var give := 0.0              # seconds it stands aside for a lorry that asked
	var gap := INF
	var why := ""
	var still := 0.0
	var state := 0
	var goal := {}               # {b, p (at the kerb), at, d}
	var field: PackedInt32Array
	var shut := 0                # so many streets were closed when it was worked out
	var from := -1               # food: the shop, until it has been there
	var to := -1
	var walker: Walker
	var out := false             # is on the road at all
	func along() -> float:
		return (pos - at).dot(dir)

## Somebody who carries something from the kerb to a door and comes back.
class Walker:
	var p: People.Person
	var bag: MeshInstance3D
	var step := 0
	var time := 0.0
	var home := Vector3.ZERO     # where his vehicle stands
	var b := -1
	var fetch := false           # he comes back with something
	var done := Callable()
	var busy := false

var traffic: Traffic
var people: People
var life: CityLife
var terrain: DigTerrain
var daily: Daily
var rides: Array[Ride] = []
var walkers: Array[Walker] = []
var fetched := 0                 # meals picked up, meals and parcels handed over
var delivered := 0
var parcels := 0
var takings := 0                 # sacks of money the armoured van has fetched
static var _kerbs := {}
var _tick := 0
var _food: Array = []            # numbers of the buildings that sell something to eat

func setup() -> void:
	for i in TOTAL:
		var r := Ride.new()
		r.kind = "ebike" if i % 5 < 2 else "bicycle"
		r.col = Traffic.COLS.pick_random()
		r.vmax = randf_range(5.8, 6.8) if r.kind == "ebike" else randf_range(3.9, 5.4)
		_new_body(r)
		rides.append(r)
	for p in people.hire(WALKERS):
		var w := Walker.new()
		w.p = p
		w.bag = MeshInstance3D.new()
		w.bag.position = Vector3(0, 0.95, -0.36)
		w.bag.visible = false
		p.node.add_child(w.bag)
		walkers.append(w)
	for n in daily.kinds:
		if daily.kinds[n] in FOOD:
			_food.append(n)
	for r in rides:
		if _count() < _wanted():
			for k in 8:
				if _enter(r, 0.0):
					break

func _new_body(r: Ride) -> void:
	r.body = RigidBody3D.new()
	r.body.mass = 0.9
	r.body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	r.body.freeze = true
	r.body.set_meta("driven", true)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.5, 1.0, 1.7)
	cs.shape = bs
	cs.position.y = 0.6
	r.body.add_child(cs)
	Matter.make(r.body, "bike", 0.12)
	r.look = MeshInstance3D.new()
	r.look.mesh = Fleet.civil(r.kind, r.col)
	r.look.visibility_range_end = 260.0
	r.body.add_child(r.look)
	r.body.position = Vector3(0, -60, 0)
	r.body.visible = false
	add_child(r.body)

func _count() -> int:
	return rides.reduce(func(a, r): return a + (1 if r.out else 0), 0)

## Many by day, most of all at meal times and in the rush hours; a few couriers late at night.
func _wanted() -> int:
	return roundi(lerpf(3.0, TOTAL, clampf(life.crowd() * 0.75 + hunger() * 0.4, 0.0, 1.0)))

## How many people order something to eat just now, 0..1
func hunger() -> float:
	var h := life.hour
	return maxf(maxf(1.0 - absf(h - 12.4) / 1.6, 1.0 - absf(h - 19.3) / 2.6), 0.12 if h < 1.5 or h > 7.0 else 0.0)

# ---------------------------------------------------------------- the way there

const WAYS := [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]

static func _state(at: Vector3, d: Vector3) -> int:
	var w := 0
	for k in 4:
		if WAYS[k].dot(d) > 0.7:
			w = k
	return ((roundi(at.x / City.BLOCK) + City.R) * (City.R * 2 + 1) + roundi(at.z / City.BLOCK) + City.R) * 4 + w

## For every crossing and every direction one can come to it from: how many streets it still is to `at` in direction `d`.
static func ways_to(at: Vector3, d: Vector3, closed: Dictionary) -> PackedInt32Array:
	var n := City.R * 2 + 1
	var f := PackedInt32Array()
	f.resize(n * n * 4)
	f.fill(9999)
	var line := [[at, d]]
	f[_state(at, d)] = 0
	var i := 0
	while i < line.size():
		var here: Vector3 = line[i][0]
		var way: Vector3 = line[i][1]
		var far := f[_state(here, way)]
		i += 1
		var back := here - way * City.BLOCK      # one drove along this street from there
		if not City.is_crossing(back) or closed.has(City.street(back, way)):
			continue
		for w: Vector3 in WAYS:
			if w.dot(way) < -0.5 or not City.is_crossing(back - w * City.BLOCK):
				continue
			var k := _state(back, w)
			if f[k] > far + 1:
				f[k] = far + 1
				line.append([back, w])
	return f

## Which way at the crossing `at` for somebody who comes along `d`. Zero: there is none.
static func turn(f: PackedInt32Array, at: Vector3, d: Vector3, closed: Dictionary) -> Vector3:
	var best := 9000
	var way := Vector3.ZERO
	for w: Vector3 in [d, Traffic.right(d), -Traffic.right(d)]:
		var next := at + w * City.BLOCK
		if not City.is_crossing(next) or closed.has(City.street(at, w)):
			continue
		var far := f[_state(next, w)]
		if far < best:
			best = far
			way = w.round()
	return way

## The place at the kerb by a building's door: {b, p, at (crossing ahead), d}. Empty: one cannot stop there.
static func kerb(n: int, off := E + KERB) -> Dictionary:
	var key := Vector2i(n, roundi(off * 100.0))
	if not _kerbs.has(key):
		_kerbs[key] = _kerb(n, off)
	return _kerbs[key]

static func _kerb(n: int, off: float) -> Dictionary:
	var b := City.buildings[n]
	if b.out == Vector3.ZERO or n >= City.in_town_count or b.works >= Works.PIER:
		return {}
	var d := Traffic.right(b.out).round()
	var step := City.doorstep(b)
	var u := step.dot(d.abs())
	var mid := floorf(u / City.BLOCK) * City.BLOCK
	u = clampf(u, mid + 17.0, mid + City.BLOCK - 17.0)
	for k: float in [0.0, 1.6, -1.6, 3.2, -3.2, 5.0, -5.0]:
		var p := step * b.out.abs() + b.out * (7.3 - off) + d.abs() * (u + k)
		var ok := not Railway.blocked(p.x, p.z, 0.7) and not Metro.blocked(p.x, p.z, 0.7)
		for l in City.lamps if ok else []:
			ok = ok and l[0].distance_to(p) > 1.25
		if ok:
			var from := (p * d.abs()).dot(d)
			var at := (step * b.out.abs() + b.out * 7.3).round() + d * ceilf(from / City.BLOCK) * City.BLOCK
			return {"b": n, "p": p, "at": at.round(), "d": d}
	return {}

func _aim(r: Ride, n: int) -> bool:
	r.goal = kerb(n)
	if r.goal.is_empty() or traffic.closed.has(City.street(r.goal.at, -r.goal.d)):
		return false
	_find(r)
	return true

func _find(r: Ride) -> void:
	r.field = ways_to(r.goal.at, r.goal.d, traffic.closed)
	r.shut = traffic.closed.size()

## A building within `far` metres of `p` that one can stop at. -1: found none.
func _door_near(p: Vector3, far: float, food := false) -> int:
	for k in 24:
		var n: int = _food.pick_random() if food and not _food.is_empty() else randi() % City.in_town_count
		var b := City.buildings[n]
		if b.pos.distance_to(p) < far and _stands(n) and not kerb(n).is_empty():
			return n
	return -1

func _stands(n: int) -> bool:
	return people._stands(n) if n >= 0 else false

## The next errand.
func _errand(r: Ride, first := false) -> bool:
	r.from = -1
	if r.kind == "ebike":
		var shop := _door_near(people.focus, 130.0, true)
		if shop >= 0 and life.lights(shop) + (1.0 if life.night() < 0.5 else 0.0) > 0.1:
			var home := _door_near(City.buildings[shop].pos, 140.0)
			if home >= 0 and home != shop:
				r.from = shop
				r.to = home
				return _aim(r, home if first and randf() < 0.5 else shop)      # some are on their way there already
	r.to = _door_near(people.focus, 120.0 if randf() < 0.6 else 400.0)
	return r.to >= 0 and _aim(r, r.to)

## Turns up somewhere in the streets at least `far` metres from where the player looks.
func _enter(r: Ride, far: float) -> bool:
	if not _errand(r, true):
		return false
	var d: Vector3 = WAYS.pick_random()
	r.at = (City.crossing_at(people.focus) + Vector3(randi_range(-2, 2), 0, randi_range(-2, 2)) * City.BLOCK).round()
	if not City.is_crossing(r.at) or not City.is_crossing(r.at - d * City.BLOCK) or traffic.closed.has(City.street(r.at, -d)):
		return false
	r.pos = r.at - d * randf_range(20.0, City.BLOCK - OUT - 6.0) + Traffic.right(d) * E
	r.dir = d
	if r.pos.distance_to(people.focus) < far or r.pos.distance_to(people.focus) > NEAR - 15.0 or traffic.mess.has(Traffic._square(r.pos)):
		return false
	if rides.any(func(o): return o != r and o.out and o.pos.distance_to(r.pos) < 4.0) or traffic.units.any(func(u): return u.pos.distance_to(r.pos) < 9.0):
		return false
	r.path = []
	r.state = RIDE
	r.side = 0.0
	r.still = 0.0
	r.v = r.vmax * 0.7
	if not _plan(r, r.pos):
		return false
	r.out = true
	r.body.visible = true
	r.look.mesh = Fleet.civil(r.kind, r.col)
	_place(r)
	_move(r, 1.0)
	r.body.reset_physics_interpolation()
	return true

func _hide(r: Ride) -> void:
	r.out = false
	r.pos = Vector3(0, -60, 0)
	Matter.move(r.body, Transform3D(r.body.basis, r.pos))
	r.body.visible = false
	r.body.reset_physics_interpolation()

## The legs across the crossing ahead, from `p` on the cycle lane.
func _plan(r: Ride, p: Vector3) -> bool:
	var d := r.dir.round()
	var side := Traffic.right(d)
	var far := -(p - r.at).dot(d)
	r.s = 0.0
	if r.shut != traffic.closed.size() and not r.goal.is_empty():
		_find(r)
	if r.at == r.goal.at and d.dot(r.goal.d) > 0.9 and (r.goal.p - p).dot(d) > 1.0:      # it is in this street
		r.path = [{"p": p, "d": d, "len": far + OUT, "last": (r.goal.p - p).dot(d)}]
		return true
	var way := turn(r.field, r.at, d, traffic.closed)
	if way == Vector3.ZERO:
		r.path = [{"p": p, "d": d, "len": maxf(far - 16.0, 0.0)}, {"over": true}]
	elif way == d:
		r.path = [{"p": p, "d": d, "len": far + OUT}]
	elif way.dot(side) > 0.5:
		const R := 1.8
		var l := far - E - R
		r.path = [{"p": p, "d": d, "len": l}, {"p": p + d * l, "d": d, "len": R * PI * 0.5, "turn": 1.0, "r": R},
			{"p": r.at + side * (E + R) - d * E, "d": side, "len": OUT - E - R}]
	else:                        # left in two stages: straight over, then with the traffic from the side
		r.path = [{"p": p, "d": d, "len": far + E}, {"hook": -side, "p": r.at + side * E + d * E}, {"p": r.at + side * (E + BACK) + d * E, "d": -side, "len": E + BACK + OUT}]
	return true

# ---------------------------------------------------------------- riding

func _physics_process(dt: float) -> void:
	_tick += 1
	var n := _count() if _tick % 15 == 0 else -1
	for i in rides.size():
		var r := rides[i]
		if not r.out:
			if n >= 0 and n < _wanted() and (_tick / 15 + i) % 6 == 0 and _enter(r, 95.0):
				n += 1
			continue
		if not r.body.freeze:
			_wreck(r, r.dir * r.v)
			continue
		if r.give > 0.0:
			r.give -= dt
			var g: Dictionary = r.path[0] if r.path else {}
			if r.v < 0.3 and not (g.get("go", 0.0) > 0.0 or g.has("hook") and not g.has("back")):
				r.v = 0.0
				if g.has("hook"):      # waits on the corner to turn left: further back as well
					g.back = move_toward(g.back, 2.0, dt * 0.8)
					r.pos = g.p - r.dir * g.back
				if not _stairs(r, 1.35):
					r.side = move_toward(r.side, 1.35, dt * 0.8)      # up onto the pavement
				_move(r, 0.1)
				if r.state == RIDE:
					continue
		var away := r.pos.distance_to(people.focus)
		if (_tick + i) % 30 == 0 and r.walker == null and (away > NEAR or away > 110.0 and _count() > _wanted()):
			_hide(r)
			continue
		if (_tick + i) % 4 == 0:
			if traffic.mess.has(Traffic._square(r.pos)) and not terrain.solid_at(r.pos + Vector3(0, -1, 0)):
				_wreck(r, r.dir * r.v)
				continue
			_look(r)
		_go(r, dt)
	for w in walkers:
		if w.busy:
			_carry(w, dt)

func _go(r: Ride, dt: float) -> void:
	if r.state == PARK or r.state == AFOOT:
		r.side = move_toward(r.side, KERB, dt * 0.8)
		r.slant = move_toward(r.slant, 0.0, dt * 0.6)
		_move(r, 0.2)
		if r.state == PARK and r.side == KERB:
			_get_off(r)
		return
	var g: Dictionary = r.path[0]
	if g.has("hook"):            # stands on the far corner, turned to the left, until that side has green
		r.v = 0.0
		if not g.has("back"):     # first a step aside, then it turns: or the front wheel swings into the cars' lane
			r.side = move_toward(r.side, BACK, dt * 1.1)
			if r.side < BACK:
				_move(r, 0.12)
				return
			g.back = BACK
			r.side = 0.0
		r.dir = g.hook
		g.back = move_toward(g.back, BACK, dt * 0.7)
		r.pos = g.p - r.dir * g.back
		r.side = move_toward(r.side, 0.28, dt * 0.4)      # close to the edge: long cars swing out here
		if g.back == BACK and _green(r, 2.5) and _way_clear(r, 22.0):
			r.path.pop_front()
			r.s = 0.0
		_move(r, 0.12)
		return
	if g.has("over"):            # no way on: pushes it across to the other side
		_cross_over(r, dt)
		return
	var gap := r.gap
	var why := r.why
	var bend: bool = g.has("turn")
	var to_line := -r.along() - STOP_AT
	if not bend and not g.has("last") and to_line > -0.4 and to_line < gap:
		if not _green(r, 4.5) and r.v * r.v / 14.0 <= to_line + 0.6:
			gap = maxf(to_line, 0.0)
			why = "light"
	if g.has("last") and g.last - r.s < 12.0 and (_tick + int(r.vmax * 50.0)) % 10 == 0:      # somebody else stands at that door: behind him
		for c in traffic.cars:
			if c.parked and c.dir.dot(r.dir) > 0.9 and absf((Traffic.seat(c) - r.goal.p).dot(r.dir)) < 3.6 and absf((c.pos - r.pos).dot(Traffic.right(r.dir))) < 4.0:
				g.last = maxf(minf(g.last, r.s + (c.pos - r.pos).dot(r.dir) - 3.7), r.s + 0.3)
		for u in traffic.units:
			if _lane_hit(r, u.pos - r.dir * (g.last - r.s), u.dir, u.half + 1.3, 1.6):
				g.last = maxf(minf(g.last, r.s + (u.pos - r.pos).dot(r.dir) - u.half - 1.6), r.s + 0.3)
	if g.has("last") and g.last - r.s < gap:
		gap = g.last - r.s
		why = "there"
		if gap < 0.35:
			r.state = PARK
			r.v = 0.0
			return
	var in_street := absf(r.along()) > 11.0 and not bend
	var want := minf(r.vmax, sqrt(2.0 * 2.6 * maxf(gap - 0.2, 0.0)))
	if bend:
		want = minf(want, 2.6)
	elif r.path.size() > 1 and r.path[1].has("turn"):
		want = minf(want, sqrt(7.0 + 2.0 * 2.0 * maxf(g.len - r.s, 0.0)))
	var over := 0.0
	if in_street and why not in ["light", "there"] and (r.why in ["van", "unit"] and gap < 5.0 or r.side > 0.3 and _beside(r)):
		over = PUSH              # gets off and pushes it past on the pavement
		want = 1.3 if r.side > PUSH - 0.7 or r.gap > (PUSH - r.side) * 1.4 + 0.6 else 0.0
		if _stairs(r, PUSH):     # no room there: waits, or turns back
			over = r.side
			want = 0.0
	elif r.side > 0.05:
		want = minf(want, 1.4)
		if _beside(r):
			over = r.side
	if g.has("last") and gap < 6.0 and why == "there" and over == 0.0:      # in to the kerb
		over = KERB * smoothstep(6.0, 1.0, gap)
	var was := r.side
	r.side = move_toward(r.side, over, dt * (minf(r.v * 0.6, 1.3) if r.v > 0.4 else (0.7 if want == 0.0 else 0.0)))
	r.slant = lerpf(r.slant, clampf(atan2(r.side - was, maxf(r.v, 0.4) * dt), -0.5, 0.5), minf(dt * 5.0, 1.0))
	r.v = move_toward(r.v, want, (1.6 if want > r.v else 6.0) * dt)
	r.still = r.still + dt if r.v < 0.05 and why != "light" else 0.0
	if r.still > 14.0 and in_street and r.along() < 0.0:
		if r.pos.distance_to(people.focus) > 100.0:
			_hide(r)
			return
		r.path = [{"over": true}]
		r.still = 0.0
		return
	if r.still > 1.5 and why == "car" and not in_street and not bend and r.gap < 0.6:      # both wait for the other: a step back
		r.s = maxf(r.s - 0.9 * dt, 0.0)
	r.s += r.v * dt
	r.gap = maxf(r.gap - r.v * dt, 0.0)
	if r.s >= g.len:
		var rest: float = r.s - g.len
		r.path.pop_front()
		r.s = rest
		if r.path.is_empty():
			r.dir = r.dir.round()
			r.at = (r.at + r.dir * City.BLOCK).round()
			_plan(r, r.at - r.dir * (City.BLOCK - OUT) + Traffic.right(r.dir) * E)
		if r.path[0].has("hook") or r.path[0].has("over"):
			return
	_place(r)
	_move(r, 0.4)

## Do the stairs of a station stand on the pavement here, `side` metres over?
func _stairs(r: Ride, side: float) -> bool:
	for k: float in [-0.8, 0.8, 2.4]:
		var q := r.pos + Traffic.right(r.dir) * side + r.dir * k
		if Railway.blocked(q.x, q.z, 0.35) or Metro.blocked(q.x, q.z, 0.35):
			return true
	return false

func _cross_over(r: Ride, dt: float) -> void:
	var g: Dictionary = r.path[0]
	if not g.has("p"):
		g.p = r.pos
		g.d = r.dir.round()
		g.go = 0.0
		if not City.is_crossing(r.at - g.d * City.BLOCK) or not terrain.solid_at(r.pos - Traffic.right(g.d) * E * 2.0 + Vector3(0, -1, 0)):
			g.stay = true
	r.v = 0.0
	if g.has("stay"):            # neither on nor back: waits until nobody looks
		if r.pos.distance_to(people.focus) > 100.0:
			_hide(r)
		return
	var left: Vector3 = -Traffic.right(g.d)
	if g.go == 0.0:              # a pillar of the railway in the middle of the street: back a little, then across
		for k in 12:
			var q: Vector3 = r.pos + left * (E * 2.0 * k / 11.0)
			if Railway.blocked(q.x, q.z, 0.9):
				r.pos -= g.d * dt
				_move(r, 0.15)
				return
	if g.go == 0.0 and (_tick + int(r.vmax * 100.0)) % 10 != 0:
		return
	if g.go == 0.0:
		for c in traffic.cars:
			if not c.waiting and absf((c.pos - r.pos).dot(g.d)) < (maxf(26.0, c.v * 4.0) if c.v > 0.5 else 3.6) and absf((c.pos - r.pos).dot(left)) < 12.0:
				return
		for u in traffic.units:
			if u.pos.distance_to(r.pos) < 13.0:
				return
		for q in _lying(r.pos + left * E, E + 6.0):      # a wreck lies where it wants to cross
			if absf((q.pos - r.pos).dot(left) - E) < E + 2.5 and absf((q.pos - r.pos).dot(g.d)) < q.half + 1.2:
				if r.pos.distance_to(people.focus) > 100.0: _hide(r)
				return
		g.p = r.pos + Traffic.right(g.d) * r.side      # from where the bicycle really stands
		g.far = E * 2.0 + r.side
		r.side = 0.0
	g.go += dt * 1.5
	r.dir = left
	r.pos = g.p + left * minf(g.go, g.far)
	_move(r, 0.15)
	if g.go >= g.far:
		r.at = (r.at - g.d * City.BLOCK).round()
		r.dir = -g.d
		if r.at == r.goal.at and (r.goal.p - r.pos).dot(r.dir) < 1.0 and r.goal.d.dot(r.dir) > 0.9:
			_errand(r)
		_plan(r, r.pos)

func _green(r: Ride, spare: float) -> bool:
	var l := traffic.light(r.dir, r.at)
	if l == -1:                  # the lights are dark: goes when nobody is in the way
		return _way_clear(r, 14.0)
	return l == 0 and traffic._phase(r.dir, r.at) < Traffic.GREEN - spare

## Nobody drives across in front.
func _way_clear(r: Ride, far: float) -> bool:
	for c in traffic._at.get(r.at, []):
		if absf(c.dir.dot(r.dir)) < 0.8 and c.v > 0.6 and c.pos.distance_to(r.at) < far:
			return false
	return true

## Does a cyclist cross the way of a car that is about to turn? `turn`: 1 right, -1 left.
func crosses(c: Traffic.Car, turn: float) -> bool:
	for r in rides:
		var caught: bool = r.state == RIDE and r.why == "car" and r.at == c.at and r.along() > -STOP_AT and r.along() < 0.0      # stopped for us, already in the crossing
		if not r.out or r.v < 0.2 and not (caught and turn > 0.0) or absf(r.pos.x - c.pos.x) + absf(r.pos.z - c.pos.z) > 45.0:
			continue
		if turn > 0.0:
			var rel := r.pos - c.pos
			var lat := rel.dot(Traffic.right(c.dir))
			var a := rel.dot(c.dir)
			if r.dir.dot(c.dir) > 0.9 and lat > 0.6 and lat < 3.2 and a > -5.0 - r.v * 2.6 and a < 11.0:
				return true
		elif r.dir.dot(c.dir) < -0.9 and r.at == c.at:
			var a := -r.along()
			if a > -6.0 and a < 6.0 + r.v * 3.0 and (a < STOP_AT - 0.5 or traffic.light(r.dir, r.at) == 0):
				return true
	return false

## A cyclist is beside a van that wants to pull over, or about to be.
func beside(c: Traffic.Car) -> bool:
	for r in rides:
		if r.out and r.dir.dot(c.dir) > 0.7:
			var a := (r.pos - c.pos).dot(c.dir)
			var far := 4.0 + maxf(c.v - r.v, 0.0) * 1.8      # or stands where it is going to pull in
			if not c.drop.is_empty():
				far = clampf((c.drop.p - c.pos).dot(c.dir) + 4.0, 4.0, far)
			if a > -4.0 - r.v * 2.0 and a < far and absf((r.pos - c.pos).dot(Traffic.right(c.dir))) < 3.7 and (r.state == RIDE or a > -4.0):
				return true
	return false

## Is it still next to what it is pushed past?
func _beside(r: Ride) -> bool:
	for u in traffic.units:
		if _lane_hit(r, u.pos, u.dir, u.half + 1.6, 1.2):
			return true
	for c in traffic.cars:
		if c.parked and _lane_hit(r, Traffic.seat(c), c.dir, 4.0, 1.0):
			return true
	for q in _lying(r.pos, 12.0):
		if _lane_hit(r, q.pos, q.dir, q.half + 1.3, q.wide): return true
	return false

func _lane_hit(r: Ride, at: Vector3, d: Vector3, half: float, wide: float) -> bool:
	var rel := at - r.pos
	var same := absf(d.dot(r.dir))
	return absf(rel.dot(r.dir)) < lerpf(wide + 1.2, half, same) and absf(rel.dot(Traffic.right(r.dir))) < lerpf(half, wide, same) + 0.45

## How far the way ahead is free, and what ends it.
func _look(r: Ride) -> void:
	r.gap = INF
	r.why = ""
	var me := r.pos + Traffic.right(r.dir) * r.side
	var sight := 2.5 + r.v * 1.7
	var side := Traffic.right(r.dir)
	for o in rides:
		if o == r or not o.out:
			continue
		var rel := o.pos + Traffic.right(o.dir) * o.side - me
		var a := rel.dot(r.dir)
		if a > 0.2 and a < sight + 1.0 and absf(rel.dot(side)) < 0.6 and (o.dir.dot(r.dir) > -0.5 or r.side < 1.0) and (o.dir.dot(r.dir) > 0.5 or o.get_instance_id() > r.get_instance_id()):
			_near(r, a - 2.1, "bike")
	for c in traffic.cars:
		if c.waiting:
			continue
		var q := Traffic.seat(c)
		if absf(q.x - me.x) + absf(q.z - me.z) < sight + 5.0:
			_box(r, me, q, c.dir, 1.2, 2.75, sight, "van" if c.parked else "car")
			var turns: Dictionary = c.path[0] if not c.path.is_empty() else {}
			if turns.has("turn") and turns.turn > 0.0 and c.at == r.at and turns.d.dot(r.dir) > 0.9 and r.along() < -7.4:
				_near(r, -7.6 - r.along(), "car")      # it is on its way round the corner already
	for u in traffic.units:
		if absf(u.pos.x - me.x) + absf(u.pos.z - me.z) < sight + 9.0:
			_box(r, me, u.pos, u.dir, 1.45, u.half + 0.4, sight + 2.0, "unit" if u.v < 3.0 else "car")
			if r.why == "" and u.v > 0.2 and _lane_hit(r, u.pos + u.dir * 3.0, u.dir, u.half + 3.0, 1.25):
				_near(r, 3.0, "unit")      # it comes from behind and wants to stop here
	for q in _lying(me, sight + 9.0):
		if absf(q.pos.x - me.x) + absf(q.pos.z - me.z) < sight + q.half + 2.0:
			_box(r, me, q.pos, q.dir, q.wide + 0.3, q.half + 0.4, sight, "unit")
	for p in people.list:
		if p.pos.distance_squared_to(me) > sight * sight or not p.on_ground():
			continue
		var rel := p.pos - me
		var a := rel.dot(r.dir)
		if a > 0.3 and a < sight and absf(rel.dot(side)) < 0.75:
			if r.side > 1.0:
				p.pos += side * (0.12 if rel.dot(side) > 0.0 else -0.12)      # they make room for each other
			else:
				_near(r, a - 1.6, "people")
	if traffic.mess.has(Traffic._square(me + r.dir * sight)) or traffic.mess.has(Traffic._square(me)):
		for k: float in [1.4, 2.6, 4.0, 6.0]:
			if k < sight + 1.0 and (not terrain.solid_at(me + r.dir * k + Vector3(0, -0.6, 0)) or terrain.solid_at(me + r.dir * k + Vector3(0, 0.8, 0))):
				_near(r, k - 1.4, "hole")
				break
		var far := minf(sight, r.gap + 1.5)
		var b := traffic._blocker(r, me + r.dir * (0.9 + far * 0.5) + Vector3(0, 0.95, 0), r.dir, Vector3(0.8, 1.0, far))      # what fell down here
		if b and not b in traffic.wrecks: _near(r, (b.global_position - me).dot(r.dir) - 1.0 - Matter.of(b).thin * 0.5, "rubble")

## The player's vehicles and every wreck: nobody rides into those, and a bicycle does not push them out of its way.
func _lying(p: Vector3, reach: float) -> Array:
	var out: Array = traffic.loose.duplicate()
	for b in traffic.wrecks:
		if is_instance_valid(b) and b.global_position.distance_squared_to(p) < reach * reach and absf(b.global_position.y - p.y) < 2.5:
			var f := -b.global_basis.z * Vector3(1, 0, 1)
			if f.length() > 0.2:
				var s := Matter.of(b)
				out.append({"body": b, "pos": Vector3(b.global_position.x, p.y, b.global_position.z), "dir": f.normalized(), "half": s.long * 0.5, "wide": minf(s.thin * 0.5 + 0.2, 1.2)})
	return out

func _box(r: Ride, me: Vector3, at: Vector3, d: Vector3, wide: float, half: float, sight: float, why: String) -> void:
	var k := 0.9
	while k < sight:
		var rel := me + r.dir * k - at
		if absf(rel.dot(d)) < half + 0.2 and absf(rel.dot(Traffic.right(d))) < wide + 0.2:
			_near(r, k - 1.2, why)
			return
		k += 0.6

func _near(r: Ride, gap: float, why: String) -> void:
	if gap < r.gap:
		r.gap = maxf(gap, 0.0)
		r.why = why

func _place(r: Ride) -> void:
	var g: Dictionary = r.path[0]
	if g.has("turn"):
		var a: float = -g.turn * r.s / g.r
		var out: Vector3 = -Traffic.right(g.d) * g.turn * g.r
		r.pos = g.p - out + out.rotated(Vector3.UP, a)
		r.dir = g.d.rotated(Vector3.UP, a)
	else:
		r.pos = g.p + g.d * r.s
		r.dir = g.d

func _move(r: Ride, swing: float) -> void:
	var at := r.pos + Traffic.right(r.dir) * r.side
	var yaw := lerp_angle(r.body.rotation.y, atan2(-r.dir.x, -r.dir.z) - r.slant, swing)
	var lean: float = -r.path[0].turn * 0.16 if not r.path.is_empty() and r.path[0].has("turn") else 0.0
	Matter.move(r.body, Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, lean), at + Vector3(0, 0.02, 0)))

# ---------------------------------------------------------------- at the door

func _get_off(r: Ride) -> void:
	var w := _free_walker()
	if w == null:                # too much going on: stays on the saddle for a moment
		r.still += 0.02
		if r.still > 4.0:
			r.still = 0.0
			_errand(r)
			_ride_on(r)
		return
	r.state = AFOOT
	r.walker = w
	r.look.mesh = Fleet.civil(r.kind, r.col, false)
	var n: int = r.goal.b
	var fetch := n == r.from
	var food := r.kind == "ebike" and (fetch or r.from >= 0)
	_send(w, r.pos + Traffic.right(r.dir) * (r.side + 0.75), n, "" if fetch or not food else "food", "food" if fetch else "", func(ok: bool): _back(r, fetch, food, ok))

func _back(r: Ride, fetch: bool, food: bool, ok: bool) -> void:
	if r.walker == null:
		return
	r.walker = null
	if not r.body.freeze:
		return
	r.look.mesh = Fleet.civil(r.kind, r.col)
	r.still = 0.0
	if ok and fetch:
		fetched += 1
		if not _aim(r, r.to):
			_errand(r)
	else:
		if ok and food:
			delivered += 1
		_errand(r)
	_ride_on(r)

func _ride_on(r: Ride) -> void:
	r.state = RIDE
	r.v = 0.0
	if r.goal.is_empty():
		r.goal = {"b": -1, "p": r.pos - r.dir, "at": r.at, "d": r.dir.round()}
		_find(r)
	_plan(r, r.pos)

func _free_walker() -> Walker:
	for w in walkers:
		if not w.busy and w.p.state in [People.IDLE, People.DUTY]:
			return w
	return null

static func bag_mesh(what: String) -> ArrayMesh:
	return MeshUtil.cached("bag_" + what, func(st: SurfaceTool):
		if what == "food":
			MeshUtil.add_box(st, Vector3.ZERO, Vector3(0.26, 0.32, 0.18), Color(0.80, 0.62, 0.40))
			MeshUtil.add_box(st, Vector3(0, 0.0, -0.095), Vector3(0.14, 0.12, 0.01), Color(0.86, 0.24, 0.18))
		elif what == "cash":
			MeshUtil.add_box(st, Vector3.ZERO, Vector3(0.36, 0.42, 0.26), Color(0.86, 0.82, 0.70))
			MeshUtil.add_box(st, Vector3(0, 0.24, 0), Vector3(0.16, 0.08, 0.14), Color(0.86, 0.82, 0.70).darkened(0.2))
			MeshUtil.add_box(st, Vector3(0, 0, -0.135), Vector3(0.16, 0.18, 0.01), Color(0.30, 0.56, 0.34))
		else:
			MeshUtil.add_box(st, Vector3.ZERO, Vector3(0.46, 0.34, 0.36), Color(0.76, 0.58, 0.38))
			MeshUtil.add_box(st, Vector3(0, 0.0, 0), Vector3(0.47, 0.35, 0.07), Color(0.93, 0.86, 0.68)))

## Sends somebody from `at` (at the kerb) to the door of building `n` with `bring` in his hands; he comes back with `take`.
func _send(w: Walker, at: Vector3, n: int, bring: String, take: String, done: Callable) -> void:
	var p := w.p
	w.busy = true
	w.step = 0
	w.time = 0.0
	w.home = at
	w.b = n
	w.done = done
	w.fetch = take != ""
	w.bag.visible = bring != ""
	if bring + take != "":
		w.bag.mesh = bag_mesh(bring + take)
	p.pos = Vector3(at.x, 0, at.z)
	p.floor_y = 0.0
	p.state = People.DUTY
	p.act = ""
	p.look = Vector3.INF
	p.run = false
	p.harm = false
	p.time = 0.0
	p.node.position = p.pos + Vector3(0, p.floor_y, 0)
	p.node.visible = true
	var col := Color(0.42, 0.28, 0.16) if bring == "box" else Color(0.18, 0.22, 0.32) if take == "cash" else Color.from_hsv(randf(), 0.7, 0.85)
	p.node.set_instance_shader_parameter("shirt", col)
	p.node.set_instance_shader_parameter("trousers", col.darkened(0.35) if bring == "box" else Color(0.2, 0.23, 0.3))
	p.node.set_instance_shader_parameter("hair", col.darkened(0.2))
	p.node.reset_physics_interpolation()
	var b := City.buildings[n]
	p.goal = b.door + b.out * 0.75

## The driver of a parcel van (Traffic) has pulled over.
func parcel(at: Vector3, n: int, done: Callable, cash := false) -> bool:
	var w := _free_walker()
	if w == null or not _stands(n):
		return false
	_send(w, at, n, "" if cash else "box", "cash" if cash else "", func(ok: bool):
		if ok:
			parcels += 0 if cash else 1
			takings += 1 if cash else 0
		done.call())
	return true

func _finish(w: Walker, ok: bool) -> void:
	w.busy = false
	w.bag.visible = false
	w.p.node.visible = false
	w.p.state = People.IDLE
	w.p.pos = Vector3(0, -80, 0)
	var f := w.done
	w.done = Callable()
	if f.is_valid():
		f.call(ok)

func _carry(w: Walker, dt: float) -> void:
	var p := w.p
	w.time += dt
	if p.state != People.DUTY and p.state != People.IDLE or w.step == 9:      # knocked over: never mind the meal
		w.bag.visible = false
		if w.step != 9:
			w.step = 9
			w.time = 0.0
			w.home = p.pos + (p.pos - p.fear).normalized() * 45.0
			var f := w.done
			w.done = Callable()
			if f.is_valid():
				f.call(false)
		p.goal = w.home
		p.run = true
		if w.time > 8.0 and (w.time > 40.0 or p.pos.distance_to(people.focus) > 80.0):
			_finish(w, false)
		return
	match w.step:
		0:                       # over to the door
			if w.time > 26.0 or not _stands(w.b):
				w.step = 2
				w.time = 0.0
			elif p.pos.distance_to(p.goal) < 0.8:
				w.step = 1
				w.time = 0.0
				if w.fetch:      # in
					p.state = People.IDLE
					p.node.visible = false
				else:            # rings the bell and hands it over
					p.look = City.buildings[w.b].pos
					p.act = "talk"
		1:
			if w.time > (5.0 if w.fetch else 3.0):
				p.state = People.DUTY
				p.node.visible = true
				p.act = ""
				p.look = Vector3.INF
				w.bag.visible = w.fetch
				w.step = 3
				w.time = 0.0
		2, 3:                    # and back
			p.goal = w.home
			if p.pos.distance_to(w.home) < 0.8 or w.time > 24.0:
				_finish(w, w.step == 3)

# ---------------------------------------------------------------- when it goes wrong

## The player borrows the bicycle.
func lend(r: Ride) -> RigidBody3D:
	var b := r.body
	b.remove_meta("driven")
	b.freeze = false
	b.sleeping = false
	r.look.name = "Look"
	r.look.mesh = Fleet.civil(r.kind, r.col, false)
	r.walker = null
	_new_body(r)
	r.out = false
	return b

func _wreck(r: Ride, vel: Vector3) -> void:
	var b := r.body
	b.remove_meta("driven")
	b.freeze = false
	b.sleeping = false
	b.linear_velocity += vel
	r.look.mesh = Fleet.civil(r.kind, r.col, false)
	r.walker = null
	traffic.wrecks.append(b)
	if r.state != AFOOT and traffic.wrecked.is_valid():
		traffic.wrecked.call(r.pos)
	_new_body(r)
	r.out = false

func blast(at: Vector3, r: float) -> void:
	for o in rides:
		if not o.out:
			continue
		var off := o.pos - at
		var d := off.length()
		if d < r * 1.7:
			_wreck(o, (off.normalized() + Vector3.UP) * (4.0 + r) * (1.0 - d / (r * 1.9)))
		elif d < 60.0:
			o.v = 0.0
