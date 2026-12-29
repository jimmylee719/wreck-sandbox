class_name Daily
extends Node3D
## What people do when they are not on the way somewhere (C32): sit by the pond, exercise in the morning, play football,
## have a picnic, buy at the market, drink coffee in front of a shop, wait for the bus, walk the dog. There is a place for each
## of these things (a Spot) with its hours; whoever passes by may take one. The dogs and the pigeons live here too.

const STAY := 70.0               # seconds at one spot, more or less
const DOGS := 26
const PIGEONS := 16              # to a park
const STRIPES := [Color(0.86, 0.26, 0.22), Color(0.20, 0.52, 0.72), Color(0.95, 0.68, 0.20), Color(0.26, 0.60, 0.40)]
const SHOPS := [["Bakery", Color(0.72, 0.40, 0.20)], ["Cafe", Color(0.36, 0.23, 0.17)], ["Books", Color(0.18, 0.36, 0.56)], ["Noodles", Color(0.78, 0.18, 0.14)],
	["Flowers", Color(0.32, 0.56, 0.34)], ["Pharmacy", Color(0.12, 0.52, 0.42)], ["Toys", Color(0.92, 0.58, 0.14)], ["Supermarket", Color(0.16, 0.50, 0.28)],
	["Pizza", Color(0.76, 0.16, 0.12)], ["Deli", Color(0.14, 0.40, 0.26)], ["Burgers", Color(0.90, 0.48, 0.10)], ["Bubble tea", Color(0.62, 0.38, 0.56)], ["Pet shop", Color(0.22, 0.54, 0.64)], ["Barber", Color(0.24, 0.28, 0.44)], ["Arcade", Color(0.52, 0.22, 0.62)]]
const OFFICES := ["City hall", "Post office", "Library", "Primary school"]

class Spot:
	var at := Vector3.ZERO
	var dir := Vector3.FORWARD
	var act := ""
	var hours := [Vector2(0, 24)]
	var who: People.Person
	var item: Array = []         # what they sit on: [kind of thing, its place]
	var game := -1               # which football game
	var kid := false
	var high := 0.0              # of the seat
	func open(h: float) -> bool:
		return hours.any(func(q): return h >= q.x and h < q.y)

static var things: Array = []    # [kind, mesh, place, turn] for Scenery
static var spots: Array[Spot] = []
static var goals: Array[Vector3] = []      # middle of each football pitch
static var swings: Array = []    # [place of the seat's axle, phase]
static var stops: Array = []     # bus shelters: [place of the bus, its direction]

var life: CityLife
var people: People
var terrain: DigTerrain
var buildings: Buildings
var scenery: Scenery
var sfx: Sfx
var served := 0                  # have sat, played, bought...
var boarded := 0
var _tick := 0
var _t := 0.0
var _balls: Array = []           # [place, velocity, node]
var _seats: Array = []
var _near: Array[Spot] = []      # those round the place the player looks at
var _dogs: MultiMesh
var _leash: MultiMesh
var _dog: Array = []             # [owner, place, direction, stride, pause]
var _birds: MultiMesh
var _flying: MultiMesh
var _bird: Array = []            # [home, place, velocity, up?, time]
var _signs: Array = []           # [node, building]
var kinds := {}                  # number of the building -> what the sign over its door says

# ---------------------------------------------------------------- where everything stands (before the city is built)

static func _spot(at: Vector3, dir: Vector3, act: String, hours: Array, more := {}) -> Spot:
	var s := Spot.new()
	s.at = at
	s.dir = dir
	s.act = act
	s.hours = hours
	for k in more:
		s.set(k, more[k])
	spots.append(s)
	return s

static func _thing(mesh: String, at: Vector3, yaw := 0.0) -> Array:
	things.append(["prop", mesh, at, yaw])
	return ["prop", at]

static func plan(use: PackedInt32Array) -> void:
	groups.clear()
	things = []
	spots = []
	goals = []
	swings = []
	stops = []
	for n in City.PARKS.size():
		_plan_park((Vector3(City.PARKS[n].x, 0, City.PARKS[n].y) + Vector3(0.5, 0, 0.5)) * City.BLOCK, n)
	for b in City.buildings.slice(0, City.in_town_count):
		if use[b.seed - 1] == CityLife.SHOP and b.out != Vector3.ZERO and b.works < Works.PIER and b not in City.banks:
			_terrace(b)
	for i in [-3, -1, 2]:        # bus lines run along these streets
		for k in range(-City.R, City.R):
			for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT]:
				var at := Vector3(k * City.BLOCK + 34.0, 0, i * City.BLOCK)
				var side := Traffic.right(d)
				var here := at + side * 8.75
				if Railway.blocked(here.x, here.z, 2.2) or Metro.blocked(here.x, here.z, 2.6) or City.stations.any(func(s): return s.at.distance_to(here) < 9.0):
					continue
				stops.append([at + side * Traffic.LANE, d])
				var it := _thing("shelter", here, atan2(side.x, side.z))
				for s in 3:
					_spot(here - side * 0.75 + d * (s - 1) * 0.95, -side, "bus", [Vector2(5.5, 23.5)], {"item": it})
	for s in stops:              # no tree where the shelter stands
		var q: Vector3 = s[0] + Traffic.right(s[1]) * (8.75 - Traffic.LANE)
		City.street_trees = City.street_trees.filter(func(t): return t.distance_to(q) > 2.6)
	Bank.plan()
	Curbside.plan()

static func _plan_park(c: Vector3, n: int) -> void:
	const DAY := [Vector2(7.5, 21.5)]
	for k in 8:                  # benches round the pond
		var a := (k + 0.5) * TAU / 8.0
		var o := Vector3(cos(a), 0, sin(a))
		var it := _thing("bench", c + o * 10.3, atan2(o.x, o.z))
		for s: float in [-0.45, 0.45]:
			_spot(c + o * 10.22 + Vector3(-o.z, 0, o.x) * s, -o, "sit" if (k + n) % 3 else "eat", DAY, {"item": it, "high": 0.46})
	for k in 4:                  # looking at the water
		var a := k * TAU / 4.0 + 0.2
		var o := Vector3(cos(a), 0, sin(a))
		_spot(c + o * 7.7, -o, "feed", DAY)
	for q in 4:
		var m := c + Vector3([15.0, -15.0, -15.0, 15.0][q], 0, [15.0, 15.0, -15.0, -15.0][q])
		City.park_trees = City.park_trees.filter(func(t): return maxf(absf(t.x - m.x), absf(t.z - m.z)) > 7.4)
		match (q + n) % 4:
			0: _playground(m)
			1: _market(m, n)
			2: _picnic(m)
			3: _pitch(m)
	var cart := c + Vector3(2.9, 0, 12.6)
	var it := _thing("cart", cart, PI * 0.5)
	_spot(cart + Vector3(1.25, 0, 0), Vector3.LEFT, "sell", [Vector2(10, 21)], {"item": it})
	for k in 3:
		_spot(cart + Vector3(-1.5, 0, 0) + Vector3(-0.15, 0, 0.95) * k, Vector3.RIGHT if k == 0 else Vector3.FORWARD, "stand", [Vector2(10, 21)], {"item": it, "kid": k == 1})

static func _playground(m: Vector3) -> void:
	const H := [Vector2(9, 12), Vector2(14.5, 19)]
	var it := _thing("swing", m + Vector3(-3.6, 0, -2.0))
	for s: float in [-0.9, 0.9]:
		swings.append([m + Vector3(-3.6 + s, 2.35, -2.0), s])
		_spot(m + Vector3(-3.6 + s, 0, -2.0), Vector3.FORWARD, "swing%d" % (swings.size() - 1), H, {"item": it, "kid": true, "high": 0.5})
	_thing("slide", m + Vector3(3.2, 0, -2.4))
	_thing("sandbox", m + Vector3(-2.6, 0, 3.6))
	for k in 3:
		_spot(m + Vector3(-3.4 + k * 0.85, 0, 3.0 + (k % 2) * 1.1), Vector3(1, 0, 0.4) if k == 0 else Vector3(-1, 0, 0.3), "dig", H, {"kid": true})
	for k in 5:                  # it: catch me if you can
		_spot(m + Vector3(2.5, 0, 3.2), Vector3.FORWARD, "tag%d" % k, H, {"kid": true})
	var b := _thing("bench", m + Vector3(0, 0, 6.6), 0.0)
	for s: float in [-0.45, 0.45]:
		_spot(m + Vector3(s, 0, 6.52), Vector3.FORWARD, "sit", H, {"item": b, "high": 0.46})

static func _market(m: Vector3, n: int) -> void:
	const H := [Vector2(6, 13), Vector2(16, 22.5)]
	for k in 4:
		var at := m + Vector3((k % 2) * 6.4 - 3.2, 0, (k / 2) * 6.6 - 3.3)
		var it := _thing("stall%d" % ((k + n) % 4), at, 0.0)
		_spot(at + Vector3(0, 0, 1.0), Vector3.FORWARD, "sell", H, {"item": it})
		for s in 3:
			_spot(at + Vector3((s - 1) * 0.95, 0, -1.45 - (s % 2) * 0.35), Vector3.BACK, "buy", H, {"item": it})

static func _picnic(m: Vector3) -> void:
	groups.append([m + Vector3(0, 0, 0.6), 4.2, ["taichi"], 4])
	for k in 3:
		var at := m + [Vector3(-3.6, 0, -3), Vector3(3.4, 0, -1.6), Vector3(-0.8, 0, 4.0)][k] as Vector3
		var it := _thing("blanket%d" % k, at, k * 0.7)
		groups.append([at, 1.7, ["eat", "sit"], 1])
		for s in 3:
			var o := Vector3(cos(s * 2.1 + k), 0, sin(s * 2.1 + k))
			_spot(at + o * 0.95, -o, "eat" if s else "sit", [Vector2(10, 18.5)], {"item": it, "high": 0.12, "kid": s == 2})
	for k in 9:                  # slow exercise before breakfast, all together
		_spot(m + Vector3((k % 3 - 1) * 2.1, 0, (k / 3 - 1) * 2.1 + 0.6), Vector3.FORWARD, "taichi", [Vector2(5.2, 8.2)])

static func _pitch(m: Vector3) -> void:
	var g := goals.size()
	goals.append(m)
	for s: float in [-1.0, 1.0]:
		_thing("goal", m + Vector3(s * 7.0, 0, 0), s * PI * 0.5)
		_spot(m + Vector3(s * 6.4, 0, 0), Vector3(-s, 0, 0), "keeper", [Vector2(9, 11.5), Vector2(14, 18)], {"game": g})
	for k in 6:
		_spot(m + Vector3((k % 3 - 1) * 3.0, 0, 2.4 if k < 3 else -2.4), Vector3.RIGHT, "ball%d" % (k % 2), [Vector2(9, 11.5), Vector2(14, 18)], {"game": g, "kid": g % 2 == 0})
	groups.append([m, 5.0, ["dance"], 4])
	groups.append([m, 8.6, ["ball0", "ball1", "keeper"], 3])
	for k in 12:                 # and dancing at night
		_spot(m + Vector3((k % 4 - 1.5) * 2.0, 0, (k / 4 - 1) * 2.0), Vector3.FORWARD, "dance", [Vector2(18.6, 22)])

## Two tables on the pavement beside the door of a shop.
static func _terrace(b: City.Building) -> void:
	var side := Vector3(b.out.z, 0, b.out.x).abs()
	var half := (b.size() * 0.5).dot(side)
	for s: float in [-1.0, 1.0]:
		var at := b.door + side * s * 2.9 + b.out * (0.85 if b.works != Works.BRICK else 3.6)
		if absf((at - b.pos).dot(side)) > half - 0.6:
			continue
		if Railway.blocked(at.x, at.z, 1.2) or Metro.blocked(at.x, at.z, 1.4) or City.building_at(at.x, at.z, 0.3) != null or City.lamps.any(func(l): return l[0].distance_to(at) < 1.3) or City.street_trees.any(func(t): return t.distance_to(at) < 1.3):
			continue
		if City.stations.any(func(q): return q.at.distance_to(at) < 5.0):
			continue
		var it := _thing("table%d" % (b.seed % 4), at, atan2(side.x, side.z))
		for k: float in [-1.0, 1.0]:
			_spot(at + side * k * 0.72, -side * k, "eat", [Vector2(7.5, 22.5)], {"item": it, "high": 0.46})

static func props() -> Dictionary:
	var wood := Color(0.62, 0.42, 0.25)
	var iron := Color(0.22, 0.25, 0.28)
	var got := Curbside.props()
	Bank.props(got)
	got["bench"] = func(st: SurfaceTool):      # the seat faces -Z
		for k in 4:
			MeshUtil.add_box(st, Vector3(0, 0.44, -0.24 + k * 0.13), Vector3(1.9, 0.05, 0.11), wood.lightened(0.04 * (k % 2)))
		for k in 3:
			MeshUtil.add_box(st, Vector3(0, 0.60 + k * 0.14, 0.27 + k * 0.03), Vector3(1.9, 0.11, 0.05), wood)
		for x: float in [-0.8, 0.8]:
			MeshUtil.add_box(st, Vector3(x, 0.22, -0.2), Vector3(0.07, 0.44, 0.07), iron)
			MeshUtil.add_box(st, Vector3(x, 0.46, 0.24), Vector3(0.07, 0.92, 0.07), iron)
			MeshUtil.add_box(st, Vector3(x, 0.40, 0.0), Vector3(0.07, 0.06, 0.55), iron)
	for i in 4:
		got["table%d" % i] = func(st: SurfaceTool):      # chairs at +-Z, a parasol
			MeshUtil.add_box(st, Vector3(0, 0.72, 0), Vector3(0.66, 0.05, 0.66), Color(0.95, 0.94, 0.90))
			MeshUtil.add_box(st, Vector3(0, 1.2, 0), Vector3(0.06, 2.4, 0.06), iron)
			MeshUtil.add_box(st, Vector3(0, 0.03, 0), Vector3(0.5, 0.06, 0.5), iron)
			MeshUtil.add_box(st, Vector3(0.18, 0.80, 0.1), Vector3(0.09, 0.11, 0.09), Color.WHITE)
			MeshUtil.add_box(st, Vector3(-0.17, 0.80, -0.12), Vector3(0.09, 0.11, 0.09), STRIPES[i])
			for k in 8:
				var a := Vector3(cos(k * TAU / 8), 0, sin(k * TAU / 8)) * 1.15
				var b := Vector3(cos((k + 1) * TAU / 8), 0, sin((k + 1) * TAU / 8)) * 1.15
				var c: Color = STRIPES[i] if k % 2 else Color(0.97, 0.95, 0.90)
				var top := Vector3(0, 2.55, 0)
				var y := Vector3(0, 2.18, 0)
				BlastFx._face(st, [top, a + y, b + y], a + b + Vector3.UP * 3.0, c)
				BlastFx._face(st, [top, a + y, b + y], -(a + b + Vector3.UP * 3.0), c.darkened(0.25))
			for s: float in [-1.0, 1.0]:
				MeshUtil.add_box(st, Vector3(0, 0.43, s * 0.74), Vector3(0.44, 0.05, 0.44), wood)
				MeshUtil.add_box(st, Vector3(0, 0.72, s * 0.97), Vector3(0.44, 0.40, 0.05), wood)
				for x: float in [-0.18, 0.18]:
					for z: float in [0.56, 0.92]:
						MeshUtil.add_box(st, Vector3(x, 0.21, s * z), Vector3(0.05, 0.42, 0.05), iron)
		got["stall%d" % i] = func(st: SurfaceTool):      # customers at -Z
			for x: float in [-1.35, 1.35]:
				for z: float in [-0.75, 0.75]:
					MeshUtil.add_box(st, Vector3(x, 1.15, z), Vector3(0.08, 2.3, 0.08), wood)
			for k in 8:
				MeshUtil.add_box(st, Vector3(-1.4 + k * 0.4, 2.42, 0), Vector3(0.4, 0.07, 2.2), STRIPES[i] if k % 2 else Color(0.97, 0.95, 0.90), Basis(Vector3.RIGHT, 0.14))
				MeshUtil.add_box(st, Vector3(-1.4 + k * 0.4, 2.42, -1.12), Vector3(0.4, 0.24, 0.05), STRIPES[i] if k % 2 else Color(0.97, 0.95, 0.90))
			MeshUtil.add_box(st, Vector3(0, 0.42, -0.35), Vector3(2.8, 0.84, 0.75), wood.darkened(0.1))
			var goods: Array = [[Color(0.88, 0.24, 0.18), Color(0.95, 0.62, 0.15), Color(0.50, 0.72, 0.24)], [Color(0.93, 0.80, 0.52), Color(0.78, 0.52, 0.28), Color(0.60, 0.36, 0.20)],
				[Color(0.95, 0.55, 0.70), Color(0.95, 0.85, 0.35), Color(0.65, 0.50, 0.85)], [Color(0.55, 0.70, 0.80), Color(0.92, 0.55, 0.45), Color(0.85, 0.88, 0.90)]][i]
			for k in 3:
				MeshUtil.add_box(st, Vector3(-0.92 + k * 0.92, 0.90, -0.35), Vector3(0.84, 0.12, 0.68), wood.lightened(0.15))
				for q in 12:
					MeshUtil.add_box(st, Vector3(-1.2 + k * 0.92 + (q % 4) * 0.19, 1.0, -0.56 + (q / 4) * 0.2), Vector3(0.14, 0.13, 0.14), goods[k].darkened(0.08 * (q % 3)), Basis(Vector3.UP, q))
	for i in 3:
		got["blanket%d" % i] = func(st: SurfaceTool):
			for k in 36:
				MeshUtil.add_box(st, Vector3(-1.0 + (k % 6) * 0.4, 0.03, -1.0 + (k / 6) * 0.4), Vector3(0.4, 0.03, 0.4), STRIPES[i] if (k + k / 6) % 2 else Color(0.97, 0.95, 0.90))
			MeshUtil.add_box(st, Vector3(0.1, 0.2, 0.05), Vector3(0.5, 0.3, 0.34), wood)
			MeshUtil.add_box(st, Vector3(0.1, 0.42, 0.05), Vector3(0.05, 0.16, 0.3), wood.darkened(0.2))
			MeshUtil.add_box(st, Vector3(-0.35, 0.09, 0.2), Vector3(0.24, 0.09, 0.24), Color(0.95, 0.93, 0.88))
			MeshUtil.add_box(st, Vector3(-0.35, 0.15, 0.2), Vector3(0.14, 0.07, 0.14), Color(0.88, 0.30, 0.22))
	got["cart"] = func(st: SurfaceTool):       # ice cream; the window faces -Z
		MeshUtil.add_box(st, Vector3(0, 0.78, 0), Vector3(1.7, 0.85, 0.95), Color(0.96, 0.78, 0.82))
		MeshUtil.add_box(st, Vector3(0, 0.62, 0), Vector3(1.72, 0.18, 0.97), Color(0.98, 0.97, 0.94))
		MeshUtil.add_box(st, Vector3(0, 1.23, 0), Vector3(1.8, 0.06, 1.05), Color(0.98, 0.97, 0.94))
		for x: float in [-0.8, 0.8]:
			MeshUtil.add_box(st, Vector3(x, 1.75, 0), Vector3(0.05, 1.0, 0.05), Color(0.9, 0.9, 0.9))
		for k in 6:
			MeshUtil.add_box(st, Vector3(-1.0 + k * 0.4, 2.28, 0), Vector3(0.4, 0.1, 1.5), Color(0.95, 0.45, 0.58) if k % 2 else Color(0.98, 0.97, 0.94))
		for x: float in [-0.95, 0.95]:
			for k in 4:
				MeshUtil.add_box(st, Vector3(x, 0.36, 0), Vector3(0.08, 0.28, 0.70), Color(0.3, 0.3, 0.32), Basis(Vector3.RIGHT, k * PI * 0.25))
		Beast.spike(st, Vector3(0, 2.75, 0), Vector3(0, 2.34, 0), 0.18, Color(0.85, 0.62, 0.35), 6)      # a cone on the roof
		MeshUtil.add_box(st, Vector3(0, 2.86, 0), Vector3(0.34, 0.26, 0.34), Color(1.0, 0.96, 0.90))
		MeshUtil.add_box(st, Vector3(0, 3.03, 0), Vector3(0.16, 0.14, 0.16), Color(0.88, 0.2, 0.2))
	got["swing"] = func(st: SurfaceTool):
		var red := Color(0.86, 0.26, 0.20)
		MeshUtil.add_box(st, Vector3(0, 2.4, 0), Vector3(4.2, 0.1, 0.1), red)
		for x: float in [-2.0, 2.0]:
			for s: float in [-1.0, 1.0]:
				MeshUtil.add_box(st, Vector3(x, 1.2, s * 0.42), Vector3(0.1, 2.5, 0.1), red, Basis(Vector3.RIGHT, -s * 0.34))
	got["slide"] = func(st: SurfaceTool):
		var y := Color(0.97, 0.76, 0.20)
		var blue := Color(0.20, 0.48, 0.74)
		MeshUtil.add_box(st, Vector3(0, 1.6, 0), Vector3(1.3, 0.1, 1.3), wood)
		for x: float in [-0.6, 0.6]:
			for z: float in [-0.6, 0.6]:
				MeshUtil.add_box(st, Vector3(x, 1.35, z), Vector3(0.1, 2.7, 0.1), blue)
		for s: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(s * 0.38, 2.95, 0), Vector3(1.05, 0.08, 1.6), Color(0.86, 0.26, 0.20), Basis(Vector3.BACK, -s * 0.6))
			MeshUtil.add_box(st, Vector3(s * 0.38, 1.02, 1.95), Vector3(0.08, 0.32, 2.95), y.darkened(0.12), Basis(Vector3.RIGHT, 0.58))
			MeshUtil.add_box(st, Vector3(s * 0.62, 2.0, 0), Vector3(0.05, 0.6, 1.2), y)
		MeshUtil.add_box(st, Vector3(0, 0.88, 1.92), Vector3(0.74, 0.07, 2.95), y, Basis(Vector3.RIGHT, 0.58))
		for k in 5:
			MeshUtil.add_box(st, Vector3(0, 0.25 + k * 0.32, -0.72), Vector3(0.6, 0.07, 0.1), blue)
	got["sandbox"] = func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 0.06, 0), Vector3(2.9, 0.1, 2.5), Color(0.94, 0.84, 0.60))
		for s: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(s * 1.5, 0.12, 0), Vector3(0.16, 0.24, 2.7), wood)
			MeshUtil.add_box(st, Vector3(0, 0.12, s * 1.3), Vector3(3.1, 0.24, 0.16), wood)
		for q in [Vector3(0.8, 0.22, -0.5), Vector3(0.95, 0.22, -0.2), Vector3(0.65, 0.22, -0.25)]:      # a castle
			MeshUtil.add_box(st, q, Vector3(0.2, 0.3, 0.2), Color(0.88, 0.76, 0.52))
		MeshUtil.add_box(st, Vector3(0.1, 0.2, 0.7), Vector3(0.2, 0.2, 0.2), Color(0.20, 0.52, 0.80))
	got["goal"] = func(st: SurfaceTool):       # open towards -Z
		for x: float in [-1.4, 1.4]:
			MeshUtil.add_box(st, Vector3(x, 0.85, 0), Vector3(0.09, 1.7, 0.09), Color.WHITE)
			MeshUtil.add_box(st, Vector3(x, 0.85, 0.4), Vector3(0.05, 1.95, 0.05), Color.WHITE, Basis(Vector3.RIGHT, 0.46))
		MeshUtil.add_box(st, Vector3(0, 1.7, 0), Vector3(2.9, 0.09, 0.09), Color.WHITE)
		MeshUtil.add_box(st, Vector3(0, 0.05, 0.85), Vector3(2.9, 0.06, 0.06), Color.WHITE)
		for k in 9:
			MeshUtil.add_box(st, Vector3(-1.2 + k * 0.3, 0.86, 0.42), Vector3(0.02, 1.9, 0.02), Color(0.85, 0.87, 0.9), Basis(Vector3.RIGHT, 0.46))
		for k in 5:
			MeshUtil.add_box(st, Vector3(0, 0.3 + k * 0.32, 0.72 - k * 0.15), Vector3(2.8, 0.02, 0.02), Color(0.85, 0.87, 0.9))
	got["shelter"] = func(st: SurfaceTool):    # the street is at -Z
		var g := Color(0.24, 0.36, 0.44)
		for x: float in [-1.7, 1.7]:
			for z: float in [-0.25, 0.42]:
				MeshUtil.add_box(st, Vector3(x, 1.2, z), Vector3(0.08, 2.4, 0.08), g)
		MeshUtil.add_box(st, Vector3(0, 2.45, 0), Vector3(3.7, 0.12, 1.35), g)
		MeshUtil.add_box(st, Vector3(0, 2.36, 0), Vector3(3.2, 0.05, 0.2), Color(1.0, 0.95, 0.82, 0.0))
		MeshUtil.add_box(st, Vector3(0.45, 1.3, 0.42), Vector3(2.4, 1.6, 0.04), Color(0.68, 0.84, 0.90))
		MeshUtil.add_box(st, Vector3(-1.2, 1.3, 0.42), Vector3(0.9, 1.7, 0.10), Color(0.95, 0.62, 0.22, 0.0))      # a poster
		MeshUtil.add_box(st, Vector3(-1.2, 1.15, 0.36), Vector3(0.5, 0.6, 0.02), Color(0.98, 0.95, 0.88, 0.0))
		MeshUtil.add_box(st, Vector3(0.45, 0.45, 0.22), Vector3(2.3, 0.07, 0.34), wood)
		MeshUtil.add_box(st, Vector3(1.95, 1.4, -0.35), Vector3(0.07, 2.8, 0.07), g)
		MeshUtil.add_box(st, Vector3(1.95, 2.75, -0.35), Vector3(0.5, 0.5, 0.06), Color(0.16, 0.44, 0.72, 0.0))
		MeshUtil.add_box(st, Vector3(1.95, 2.76, -0.39), Vector3(0.30, 0.2, 0.03), Color.WHITE)
	return got

# ---------------------------------------------------------------- setting up

func setup() -> void:
	for m in goals:
		var b := MeshInstance3D.new()
		b.mesh = MeshUtil.cached("football", func(st: SurfaceTool):
			Beast.boulder(st, Transform3D(), Vector3.ONE * 0.36, Color(0.97, 0.97, 0.95), 1, 8)
			for k in 6:
				MeshUtil.add_box(st, [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK][k] * 0.15, Vector3.ONE * 0.10, Color(0.1, 0.1, 0.12)))
		add_child(b)
		b.position = m + Vector3(0, 0.18, 0)
		_balls.append([m, Vector3.ZERO, b])
	for s in swings:
		var n := MeshInstance3D.new()
		n.mesh = MeshUtil.cached("swing_seat", func(st: SurfaceTool):
			MeshUtil.add_box(st, Vector3(0, -1.9, 0), Vector3(0.5, 0.05, 0.24), Color(0.20, 0.48, 0.74))
			for x: float in [-0.23, 0.23]:
				MeshUtil.add_box(st, Vector3(x, -0.95, 0), Vector3(0.025, 1.9, 0.025), Color(0.6, 0.62, 0.65)))
		add_child(n)
		n.position = s[0]
		_seats.append(n)
	_dogs = _many(dog_mesh(), DOGS, true)
	_leash = _many(MeshUtil.box_mesh(Vector3(0.03, 0.03, 1.0), Color(0.75, 0.15, 0.12)), DOGS, false)
	for i in DOGS:
		_dog.append([null, Vector3.ZERO, Vector3.FORWARD, randf() * TAU, 0.0])
		_dogs.set_instance_color(i, [Color(0.86, 0.66, 0.40), Color(0.28, 0.22, 0.20), Color(0.95, 0.93, 0.88), Color(0.56, 0.36, 0.22), Color(0.62, 0.62, 0.64)][i % 5])
	var n := City.PARKS.size() * PIGEONS
	_birds = _many(MeshUtil.cached("pigeon", func(st: SurfaceTool):
		var c := Color(0.60, 0.64, 0.72)
		MeshUtil.add_box(st, Vector3(0, 0.16, 0.02), Vector3(0.14, 0.14, 0.28), c)
		MeshUtil.add_box(st, Vector3(0, 0.27, -0.14), Vector3(0.09, 0.14, 0.10), c.darkened(0.35))
		MeshUtil.add_box(st, Vector3(0, 0.27, -0.21), Vector3(0.04, 0.03, 0.06), Color(0.95, 0.70, 0.30))
		MeshUtil.add_box(st, Vector3(0, 0.17, 0.22), Vector3(0.10, 0.04, 0.16), c.darkened(0.25))
		for x: float in [-0.04, 0.04]:
			MeshUtil.add_box(st, Vector3(x, 0.045, 0), Vector3(0.025, 0.09, 0.025), Color(0.85, 0.35, 0.30))), n, false)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	MeshUtil.add_box(st, Vector3.ZERO, Vector3(0.13, 0.12, 0.40), Color.WHITE)
	for s: float in [-1.0, 1.0]:
		MeshUtil.add_box(st, Vector3(s * 0.28, 0.02, 0), Vector3(0.44, 0.03, 0.2), Color.WHITE)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/birdflock.gdshader")
	st.set_material(mat)
	_flying = _many(st.commit(), n, true)
	for i in n:
		var c := (Vector3(City.PARKS[i / PIGEONS].x, 0, City.PARKS[i / PIGEONS].y) + Vector3(0.5, 0, 0.5)) * City.BLOCK
		var a := randf() * TAU
		var home := c + Vector3(cos(a), 0, sin(a)) * randf_range(7.4, 9.2)
		_bird.append([home, home, Vector3.ZERO, false, randf() * 3.0])
		_flying.set_instance_color(i, Color(0.72, 0.75, 0.82))
		_flying.set_instance_custom_data(i, Color(randf() * TAU, 1.0, 1.0, 0))
		_flying.set_instance_transform(i, HIDDEN)
		_birds.set_instance_transform(i, Transform3D(Basis(Vector3.UP, randf() * TAU), home))
	_shop_signs()

const HIDDEN := Transform3D(Basis(Vector3(0.0001, 0, 0), Vector3(0, 0.0001, 0), Vector3(0, 0, 0.0001)), Vector3(0, -90, 0))

func _many(mesh: Mesh, n: int, more: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = more
	mm.use_custom_data = more
	mm.mesh = mesh
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.custom_aabb = AABB(Vector3(-1200, -60, -1200), Vector3(2400, 200, 2400))
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	for i in n:
		mm.set_instance_transform(i, HIDDEN)
	return mm

static func dog_mesh() -> ArrayMesh:
	return Swarm._mesh(1.0, func(_st, box: Callable):
		var c := Color.WHITE
		box.call(0.0, 0.0, Vector3(0, 0.40, 0.04), Vector3(0.24, 0.26, 0.62), c)
		box.call(0.0, 0.0, Vector3(0, 0.44, -0.22), Vector3(0.27, 0.30, 0.22), c)
		box.call(0.0, 0.0, Vector3(0, 0.62, -0.38), Vector3(0.24, 0.24, 0.24), c)
		box.call(0.0, 0.0, Vector3(0, 0.57, -0.54), Vector3(0.13, 0.12, 0.16), c.darkened(0.12))
		box.call(0.0, 0.0, Vector3(0, 0.61, -0.62), Vector3(0.06, 0.05, 0.04), Color(0.06, 0.06, 0.07))
		box.call(0.0, 0.0, Vector3(0, 0.50, -0.31), Vector3(0.28, 0.06, 0.14), Color(0.8, 0.15, 0.12), Basis(Vector3.RIGHT, 0.5))
		for s: float in [-1.0, 1.0]:
			box.call(0.0, 0.0, Vector3(s * 0.13, 0.64, -0.36), Vector3(0.05, 0.20, 0.12), c.darkened(0.35))
			box.call(0.0, 0.0, Vector3(s * 0.07, 0.65, -0.505), Vector3(0.04, 0.04, 0.02), Color(0.06, 0.06, 0.07))
			for z: float in [-0.22, 0.28]:
				box.call(s * 0.5, (0.0 if s * z > 0.0 else PI), Vector3(s * 0.08, 0.14, z), Vector3(0.08, 0.30, 0.09), c.darkened(0.08))
		box.call(0.0, 0.0, Vector3(0, 0.62, 0.40), Vector3(0.06, 0.30, 0.06), c.darkened(0.1), Basis(Vector3.RIGHT, 0.5)))

## A name over the door of every shop, and over the public offices.
func _shop_signs() -> void:
	var n := 0
	var offices := 0
	for b in City.buildings.slice(0, City.in_town_count):
		var use := life.use[b.seed - 1]
		if b.out == Vector3.ZERO or b.works >= Works.PIER or b.works == Works.SITE or City.stations.any(func(s): return s.b == b):
			continue
		var what := ""
		var col := Color.WHITE
		if b in City.banks:
			kinds[b.seed - 1] = "Bank"
			continue
		if use == CityLife.SHOP:
			what = SHOPS[n % SHOPS.size()][0]
			col = SHOPS[n % SHOPS.size()][1]
			n += 1
		elif use == CityLife.OFFICE and offices < OFFICES.size() * 2 and b.seed % 7 == 3 and b.works in [Works.RC, Works.STEEL]:
			what = OFFICES[offices % OFFICES.size()]
			col = Color(0.20, 0.30, 0.42)
			offices += 1
		else:
			continue
		kinds[b.seed - 1] = what
		var text := Lang.t(what)
		var wide := clampf(text.length() * (0.62 if Lang.zh else 0.36) + 0.7, 2.2, 4.4)
		var node := Node3D.new()
		node.transform = Transform3D(Basis.looking_at(-b.out), b.door + b.out * (0.16 if b.works not in [Works.BRICK, Works.TIMBER] else 0.2))
		add_child(node)
		var mi := MeshInstance3D.new()
		mi.mesh = MeshUtil.cached("sign_%s_%.1f" % [what, wide], func(st: SurfaceTool):
			MeshUtil.add_box(st, Vector3(0, 2.72, 0.08), Vector3(wide, 0.56, 0.16), col)
			MeshUtil.add_box(st, Vector3(0, 2.40, 0.10), Vector3(wide + 0.1, 0.07, 0.22), col.darkened(0.35)))
		mi.visibility_range_end = 420.0
		node.add_child(mi)
		var l := Label3D.new()
		l.text = text
		l.font_size = 64
		l.pixel_size = 0.0068
		l.outline_size = 0
		l.double_sided = false
		l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		l.visibility_range_end = 130.0
		l.position = Vector3(0, 2.72, 0.175)
		node.add_child(l)
		_signs.append([node, b])

# ---------------------------------------------------------------- who does what

func usable(s: Spot) -> bool:
	if s.item.is_empty():
		return true
	for i in scenery.near(s.item[1], 0.5):
		if i.kind == s.item[0] and not i.standing():
			return false
	return true

## A free place near `p` that is in use at this hour, or null.
## Can one walk straight over there, or is a house or a stairway in the way?
func _clear_way(from: Vector3, to: Vector3) -> bool:
	var d := Vector3(to.x - from.x, 0, to.z - from.z)
	var n := ceili(d.length() / 0.8)
	for k in n:
		var q := from + d * (float(k) / n)
		if City.building_at(q.x, q.z, 0.25) != null or k > 1 and (Metro.blocked(q.x, q.z, 0.4) or Railway.blocked(q.x, q.z, 0.4)):
			return false
	return true

static var groups: Array = []    # places where people do something together: [middle, how far round it, what, how many make a group]
var rings: Array = []            # ... the ones that go on just now, near the eye

func _find_rings() -> void:
	rings.clear()
	for g in groups:
		var n := 0
		for s in _near:
			if s.who and s.act in g[2] and s.at.distance_to(g[0]) < g[1] + 1.0:
				n += 1
		if n >= g[3]:
			rings.append(g)

## Nobody walks through the middle of others who do something together: round them it goes.
func around(p: People.Person, d: Vector3) -> Vector3:
	for g in rings:
		var o: Vector3 = p.pos - g[0]
		o.y = 0.0
		var far := o.length()
		if far > g[1] + 1.6 or far < 0.1 or p.spot and p.spot.at.distance_to(g[0]) < g[1] + 0.5:
			continue
		var n := o / far
		var into := -d.dot(n)
		if into <= 0.0:
			continue
		if far < g[1] - 0.4:     # stands inside when it begins: out by the shortest way
			return n
		var t := Vector3(-n.z, 0, n.x)
		if d.dot(t) < 0.0 or absf(d.dot(t)) < 0.05 and p.phase > PI: t = -t
		return (t + n * clampf((g[1] + 0.6 - far) * 0.8, 0.0, 1.0)).normalized()
	return d

const GAMES := ["ball", "keeper", "tag", "swing", "dig", "taichi", "dance"]

func free_near(p: Vector3, far: float) -> Spot:
	var got: Array[Spot] = []
	var eating := 0
	if people.clock - people.last_blast < 15.0 and people.last_at.distance_to(p) < 100.0:      # nobody sits down beside a hole that still smokes
		return null
	for s in _near:
		eating += 1 if s.who and s.act == "eat" else 0
	for s in _near:
		if s.act == "eat" and eating > 7:      # the others are out for something else
			continue
		if far < 50.0 and (floorf(s.at.x / City.BLOCK) != floorf(p.x / City.BLOCK) or floorf(s.at.z / City.BLOCK) != floorf(p.z / City.BLOCK)):      # not straight across the street
			continue
		if s.who == null and s.open(life.hour) and s.at.distance_to(p) < far:
			got.append(s)
	if randf() < 0.2:            # and some just want to get home
		var waits := got.filter(func(s): return s.act == "bus")
		if not waits.is_empty():
			got.assign(waits)
	var best: Spot
	var most := -1.0
	for k in mini(10, got.size()):
		var s: Spot = got.pick_random()
		var v := randf() + (0.0 if s.act in ["eat", "bus"] else 0.3) + (0.6 if GAMES.any(func(g): return s.act.begins_with(g)) else 0.0)      # a game needs players
		if v > most and not terrain.dug_at(s.at) and usable(s) and (far > 50.0 or _clear_way(p, s.at)):
			most = v
			best = s
	return best

func take(p: People.Person, s: Spot, there: bool) -> void:
	s.who = p
	p.spot = s
	p.state = People.PLAY
	p.time = -randf_range(0.0, STAY)
	p.crossing = false
	p.route = []
	if s.kid:
		p.node.scale = Vector3.ONE * randf_range(0.70, 0.84)
	if there:
		p.pos = Vector3(s.at.x, 0, s.at.z)
		p.floor_y = City.height(s.at.x, s.at.z)
		p.dir = s.dir
		p.node.visible = true
		p.node.position = p.pos
		people._show(p, 0.0, 0.0)
		p.node.reset_physics_interpolation()

## `far` 0: the picture begins, they are there already. Otherwise they have to walk in.
func place(p: People.Person) -> bool:
	var s := free_near(people.focus, 100.0)
	if s == null:
		return false
	p.st = null
	p.gate = null
	p.dest = -1
	take(p, s, true)
	return true

func leave(p: People.Person) -> void:
	p.spot.who = null
	p.spot = null

## One tick of somebody at a spot. False: they have had enough.
func play(p: People.Person, dt: float, think: bool) -> bool:
	var s: Spot = p.spot
	if p.time > STAY * (3.0 if s.act == "bus" else 0.5) or not s.open(life.hour):
		served += 1
		return false
	if think and (_tick + int(p.phase)) % 5 == 0 and not usable(s):
		return false
	var roams := s.act.begins_with("ball") or s.act.begins_with("tag")
	var to := s.at - p.pos
	to.y = 0.0
	if roams and to.length() < 9.0:
		_run_about(p, s, dt)
		if think:
			people._ground(p, p.pos)
		return true
	if to.length() > 0.3:
		p.dir = to.normalized()
		if think and to.length() > 1.6:
			var g := people._ground(p, p.pos + p.dir * 0.7)
			if g == 2:
				return true
			if g == 1 and not people._steer(p, p.dir):
				return true
		people._step(p, minf(p.speed * 1.1, to.length() * 4.0), dt, 0.55, 0.0)
		return true
	p.pos = p.pos.move_toward(Vector3(s.at.x, 0, s.at.z), dt)
	p.dir = s.dir
	if think and people._ground(p, p.pos) == 2:
		return true
	p.phase += dt * 5.0
	match s.act:
		"sit": _pose(p, 0.0, 0.0, 1.0, s.high)
		"eat": _pose(p, 0.0, 0.16 + 0.2 * maxf(sin(p.phase * 0.35), 0.0), 1.0, s.high)
		"dig": _pose(p, 0.0, 0.25 + 0.12 * sin(p.phase * 1.4), 1.0, 0.08)
		"sell", "buy", "atm0", "atm1": people._show(p, 0.0, 0.22 + 0.16 * sin(p.phase * 0.7))
		"feed": people._show(p, 0.0, 0.2 + 0.25 * maxf(sin(p.phase * 0.6), 0.0))
		"taichi":                # all in time with each other
			p.dir = s.dir.rotated(Vector3.UP, 0.7 * sin(_t * 0.5))
			_pose(p, 0.25, 0.32 + 0.24 * sin(_t * 0.9), 0.0, 0.0, _t * 0.9)
		"dance":
			p.dir = s.dir.rotated(Vector3.UP, [0.0, PI * 0.5, PI, PI * 1.5][int(_t / 3.2) % 4])
			_pose(p, 0.5, 0.45 + 0.4 * sin(_t * 5.0), 0.0, 0.0, _t * 5.0)
		"keeper":
			var ball: Vector3 = _balls[s.game][0]
			p.pos.z = clampf(ball.z, s.at.z - 1.0, s.at.z + 1.0)
			_pose(p, 0.3, 0.35, 0.0, 0.0, _t * 6.0)
		_:
			if s.act.begins_with("swing"):
				var a := 0.62 * sin(_t * 1.9 + swings[int(s.act.right(-5))][1])
				_pose(p, 0.0, 0.6, 1.0, 0.0)
				var ax: Vector3 = swings[int(s.act.right(-5))][0]
				var k := p.node.scale.x
				var b := Basis(Vector3.RIGHT, -a)
				p.node.global_transform = Transform3D(b.scaled(Vector3.ONE * k), ax + b * Vector3(0, -1.9 - 0.32 * k, 0))
			else:
				people._show(p, 0.0, 0.0)
	return true

func _pose(p: People.Person, swing: float, arms: float, sit: float, high: float, phase := -1.0) -> void:
	var y := p.floor_y
	p.swing = lerpf(p.swing, swing, 0.14)
	p.arms = lerpf(p.arms, arms, 0.2)
	if sit > 0.0 and high > 0.3: sit = 2.0      # on a chair the feet stay on the ground
	if sit > 0.0:                # the hips come down onto the seat
		y += high - 0.40 * p.node.scale.x
	p.node.rotation = Vector3(0, lerp_angle(p.node.rotation.y, atan2(-p.dir.x, -p.dir.z), 0.12), 0)
	p.node.scale = Vector3.ONE * p.node.scale.x
	p.node.position = Vector3(p.pos.x, lerpf(p.node.position.y, y, 0.2), p.pos.z)
	p.node.set_instance_shader_parameter("pose", Vector4(p.phase if phase < 0.0 else phase, p.swing + 200.0, p.arms, sit))

func _run_about(p: People.Person, s: Spot, dt: float) -> void:
	var to := Vector3.ZERO
	var v := 3.6
	if s.game >= 0:
		var ball: Array = _balls[s.game]
		var team := int(s.act.right(1))
		to = ball[0] - p.pos
		var n := 0               # only the nearest of a team goes for it, the others stay free
		for o in _near:
			if o.game == s.game and o.act == s.act and o != s and o.who and o.who.pos.distance_to(ball[0]) < to.length():
				n += 1
		if n > 0:
			to = ball[0].lerp(s.at, 0.65) - p.pos
			v = 2.6
		elif to.length() < 0.75 and ball[1].length() < 3.0:      # kick it at the other goal, or to somebody
			var goal: Vector3 = goals[s.game] + Vector3(7.0 if team == 0 else -7.0, 0, randf_range(-1.6, 1.6))
			ball[1] = (goal - ball[0]).normalized().rotated(Vector3.UP, randf_range(-0.5, 0.5)) * randf_range(5.0, 9.5)
	else:
		var k := int(s.act.right(1))
		var a := _t * (0.75 + k * 0.03) + k * 0.55
		to = s.at + Vector3(sin(a) * 3.0, 0, sin(a * 1.7 + 0.4) * 2.2) - p.pos
	to.y = 0.0
	if to.length() < 0.35:
		people._show(p, 0.0, 0.0)
		return
	p.dir = p.dir.slerp(to.normalized(), 0.2) if p.dir.dot(to) > -0.9 * to.length() else to.normalized()
	people._step(p, minf(v, to.length() * 3.0), dt, 0.95, 0.0)

func _physics_process(dt: float) -> void:
	_t += dt
	_tick += 1
	if _tick % 30 == 1:
		var f := people.focus
		_near = []
		for s in spots:
			if s.at.distance_squared_to(f) < 118.0 * 118.0:
				_near.append(s)
		_find_rings()
		for s in _signs:
			var b: City.Building = s[1]
			s[0].visible = not buildings.site.has(b) and (not buildings.real.has(b) or not is_instance_valid(buildings.real[b]) or (buildings.real[b] as Structure).broken_count < 12)
	for i in _seats.size():
		var up := true
		if _tick % 20 == i % 20:
			up = usable_swing(i)
			_seats[i].visible = up
		_seats[i].rotation.x = -0.62 * sin(_t * 1.9 + swings[i][1]) if spots.is_empty() or _taken(i) else lerpf(_seats[i].rotation.x, 0.0, 0.03)
	for g in _balls.size():
		var b: Array = _balls[g]
		if b[1].length() < 0.05 and b[0].distance_to(goals[g]) < 7.5:
			continue
		b[0] += b[1] * dt
		b[1] *= 1.0 - 0.9 * dt
		b[2].rotate(Vector3(b[1].z, 0, -b[1].x).normalized() if b[1].length() > 0.05 else Vector3.UP, b[1].length() * dt / 0.18)
		var o: Vector3 = b[0] - goals[g]
		if absf(o.x) > 7.6 or absf(o.z) > 6.0:      # out, or a goal: from the middle again
			b[1] = -o.normalized() * 6.0 if absf(o.z) > 6.0 else Vector3.ZERO
			b[0] = goals[g] if absf(o.x) > 7.6 else goals[g] + Vector3(o.x, 0, signf(o.z) * 5.9)
		b[2].position = b[0] + Vector3(0, 0.18, 0)
		b[2].visible = not terrain.dug_at(b[0])
	_walk_dogs(dt)
	_pigeons(dt)

func usable_swing(i: int) -> bool:
	for s in spots:
		if s.act == "swing%d" % i:
			return usable(s)
	return true

func _taken(i: int) -> bool:
	for s in _near:
		if s.act == "swing%d" % i:
			return s.who != null and s.who.pos.distance_to(s.at) < 0.4
	return false

# ---------------------------------------------------------------- dogs

func _walk_dogs(dt: float) -> void:
	var some := lerpf(0.25, 1.0, clampf(1.0 - minf(absf(life.hour - 7.5), absf(life.hour - 18.5)) / 4.0, 0.0, 1.0)) * (1.0 - life.night() * 0.4)
	for i in DOGS:
		var d: Array = _dog[i]
		var p: People.Person = d[0]
		if p == null:
			if (_tick + i * 7) % 90 == 0 and i < DOGS * some:
				for k in 8:
					var q: People.Person = people.list[randi() % people.list.size()]
					if not q.dog and not q.jog and q.state in [People.WALK, People.ROUTE] and q.st == null and q.aim != "in" and (q.pos.distance_to(people.focus) > 60.0 or people.clock < 3.0 or q.state == People.ROUTE and q.time < 0.5):
						q.dog = true
						d[0] = q
						d[1] = q.pos
						break
			continue
		if not p.node.visible:   # gone in, both of them
			p.dog = false
			d[0] = null
			_dogs.set_instance_transform(i, HIDDEN)
			_leash.set_instance_transform(i, HIDDEN)
			continue
		var side := Vector3(-p.dir.z, 0, p.dir.x)
		var to: Vector3 = p.pos + side * 0.75 + p.dir * (0.9 if p.state != People.PLAY else 0.4) - d[1]
		to.y = 0.0
		d[4] -= dt
		var v := 0.0
		if d[4] < -9.0 and p.state == People.WALK and not p.crossing and randf() < 0.004:
			d[4] = randf_range(0.8, 1.8)      # something smells interesting
		if to.length() > (1.3 if d[4] > 0.0 else 0.15):
			v = minf(to.length() * 3.0, 6.5)
			d[2] = to.normalized()
			d[1] += d[2] * v * dt
		d[3] += v * dt * 6.0
		var f: Vector3 = d[2]
		var y := lerpf(p.floor_y, City.height(d[1].x, d[1].z), 0.0)
		var at := Vector3(d[1].x, y, d[1].z)
		_dogs.set_instance_custom_data(i, Color(d[3], clampf(v * 0.6, 0.0, 1.0), 0, 0))
		_dogs.set_instance_transform(i, Transform3D(Basis.looking_at(f).scaled(Vector3.ONE * (0.8 + 0.11 * (i % 4))), at))
		var hand := p.pos + Vector3(0, p.floor_y + 0.85, 0) + side * 0.34
		var neck := at + Vector3(0, 0.45, 0) + f * 0.25
		var l := neck - hand
		if l.length() > 3.2 or p.state in [People.FLY, People.HURT, People.RISE]:
			_leash.set_instance_transform(i, HIDDEN)
			if p.state == People.HURT and _tick % 60 == i:
				sfx.play("dog_bark", at, -6.0, randf_range(0.9, 1.2), 0.8, 0.1)
		else:
			_leash.set_instance_transform(i, Transform3D(Basis.looking_at(l.normalized(), Vector3.UP if absf(l.normalized().y) < 0.95 else Vector3.RIGHT) * Basis.from_scale(Vector3(1, 1, l.length())), (hand + neck) * 0.5))

# ---------------------------------------------------------------- pigeons

func _pigeons(dt: float) -> void:
	for i in range(_tick % 2, _bird.size(), 2):
		var b: Array = _bird[i]
		if b[1].distance_squared_to(people.focus) > 200.0 * 200.0:
			continue
		var h := dt * 2.0
		b[4] -= h
		if not b[3]:
			if b[4] < 0.0:       # a few steps, then peck
				b[4] = randf_range(0.4, 2.5)
				var a := randf() * TAU
				var q: Vector3 = b[1] + Vector3(cos(a), 0, sin(a)) * 0.35
				if q.distance_to(b[0]) < 1.6:
					b[2] = q - b[1]
					b[1] = q
				_birds.set_instance_transform(i, Transform3D(Basis.looking_at(Vector3(cos(a), -0.45 if randf() < 0.5 else 0.0, sin(a))), b[1]))
				var hour := life.night() > 0.7
				if hour or terrain.dug_at(b[0]) or people.clock - people.last_blast < 4.0 and people.last_at.distance_to(b[1]) < 90.0 or randf() < 0.004:
					scare(b[1], 6.0)
		else:
			var c: Vector3 = b[0] + Vector3(0, 13.0 + i % 5, 0)
			var o: Vector3 = b[1] - c
			var want := Vector3(-o.z, 0, o.x).normalized() * 9.0 - o * 0.5 + Vector3(0, -o.y, 0)
			if b[4] < 0.0:       # down again
				want = (b[0] - b[1]).normalized() * minf(8.0, 1.0 + b[1].distance_to(b[0]) * 1.5)
				if life.night() > 0.7 or terrain.dug_at(b[0]):
					b[4] = 8.0
				if b[1].distance_to(b[0]) < 0.4:
					b[3] = false
					b[1] = b[0]
					_flying.set_instance_transform(i, HIDDEN)
					_birds.set_instance_transform(i, Transform3D(Basis(), b[0]))
					continue
			b[2] = b[2].lerp(want, 2.0 * h)
			b[1] += b[2] * h
			_flying.set_instance_transform(i, Transform3D(Basis.looking_at(b[2].normalized() if absf(b[2].normalized().y) < 0.98 else Vector3.FORWARD), b[1]))

## They fly up, all that are close.
func scare(at: Vector3, r: float) -> void:
	for i in _bird.size():
		var b: Array = _bird[i]
		if not b[3] and b[1].distance_to(at) < r:
			b[3] = true
			b[4] = randf_range(9.0, 16.0)
			b[2] = Vector3(randf_range(-3, 3), randf_range(5, 8), randf_range(-3, 3))
			_birds.set_instance_transform(i, HIDDEN)

# ---------------------------------------------------------------- the bus

## A bus stands at the stop: those who wait get on, one or two get off.
func board(at: Vector3) -> void:
	for s in _near:
		if s.act == "bus" and s.who and s.at.distance_to(at) < 9.0 and s.who.pos.distance_to(s.at) < 0.5:
			boarded += 1
			people._leave(s.who)
	for k in randi_range(0, 2):
		for p in people.list:
			if p.state == People.AWAY and not p.duty:
				p.pos = at + (at - Vector3(at.x, 0, roundf(at.z / City.BLOCK) * City.BLOCK)).normalized() * 3.2 + Vector3(k * 0.9, 0, 0)
				p.floor_y = 0.0
				p.st = null
				p.gate = null
				p.aim = ""
				p.node.visible = true
				p.node.position = p.pos
				p.node.reset_physics_interpolation()
				people._calm(p)
				p.dest = people.life.place_near(p.pos)
				people._set_off(p)
				break
