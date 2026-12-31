class_name Metro
extends Node3D
## The metro (C28): two tracks under the middle street with three stations, built like real ones, by cut and
## cover. From the top down: pipes and cables (Utilities), the ticket hall with an underground shopping
## street, and the island platform between the tracks. Each level can be reached by a bigger bomb.
## A station is made in bays of 5 m. An untouched bay is one body and three pictures (one per level); near a blast
## it becomes separate slabs, walls, columns and fittings. A slab whose columns are gone comes down.

signal opened(train: Railway.Train, stop: Stop)
signal derailed(pos: Vector3, speed: float)
signal passing(train: int)
signal collapsed(pos: Vector3)
signal closed(hall: Hall)       # nobody can look in any more

const STATIONS := [-140.0, 0.0, 140.0]
const NAMES := ["NORTH GATE", "CENTRAL", "SOUTH GATE"]
const TRACK := 5.2               # the tracks lie at -TRACK (towards +z) and +TRACK
const BAY := 5.0
const HALL_BAYS := 12            # of these are over the platforms, the others are shops only
const BAYS := 18
const HALF := 8.3                # inner half width
const WALL := 0.35
const ROOF := -3.55              # top of the station's roof
const HALL := -7.35              # floor of the ticket hall
const PLATFORM := -11.8
const BED := Subway.FLOOR_Y
const SLAB := 0.4
const FROM_X := 11.5             # the stairs to the street run from here ...
const TO_X := 24.2               # ... to here
const VIEW := 62.0               # an opened station is drawn while it is this close

const TILE := Color(0.90, 0.91, 0.89)
const FLOOR := Color(0.74, 0.73, 0.70)
const CONC := Color(0.64, 0.64, 0.62)
const DARK := Color(0.26, 0.28, 0.31)
const STEEL := Color(0.70, 0.73, 0.76)
const YELLOW := Color(0.98, 0.78, 0.20)
const GLASS := Color(0.62, 0.80, 0.86)
const LAMP := Color(1.0, 0.96, 0.86, 0.0)
const LINE := [Color(0.84, 0.20, 0.16), Color(0.16, 0.42, 0.74)]      # colour of each direction
const SHOPS := [["NOODLES", Color(0.86, 0.28, 0.18)], ["BOOKS", Color(0.20, 0.40, 0.62)], ["COFFEE", Color(0.45, 0.29, 0.18)],
	["FLOWERS", Color(0.86, 0.42, 0.58)], ["BAKERY", Color(0.92, 0.66, 0.24)], ["TOYS", Color(0.22, 0.62, 0.42)],
	["SHOES", Color(0.40, 0.34, 0.56)], ["PHONES", Color(0.16, 0.55, 0.62)], ["TEA", Color(0.42, 0.58, 0.26)]]

class Part:
	var name := ""
	var level := 0               # 0 roof, 1 hall, 2 platform; 3 entrance (always to be seen)
	var boxes: Array = []        # what can be bumped into: [size, middle, basis]
	var draw: Callable           # (SurfaceTool)
	var key := ""                # of its picture
	var at := Vector3.ZERO
	var mass := 10.0
	var on: Array = []           # names of the parts it rests on
	var need := 1                # it falls when fewer than this many are left
	var body: RigidBody3D
	var gone := false
class Group:                     # a bay, or a piece of an entrance
	var st: Hall
	var bay := -1
	var pos := Vector3.ZERO
	var parts: Array[Part] = []
	var node: StaticBody3D
	var pics: Array[MeshInstance3D] = []
	var split := false
	func find(n: String) -> Part:
		for p in parts:
			if p.name == n:
				return p
		return null
class Hall:
	var name := ""
	var index := 0
	var z := 0.0                 # its middle
	var exit := 0.0              # of the two exits, along the street
	var groups: Array[Group] = []
	var stops: Array = []        # both directions
	var labels: Array = []       # [Label3D, level]
	var lights: Array = []
	var gates: Array = []        # platform doors: [node, side, way it slides]
	var breached := false
	var shown := false
	var ways := [true, true]     # is the way in on the -x / +x side whole?

## One direction of one station, with the exit on its side. To the passengers it is a station like any other.
class Stop extends Railway.Station:
	var hall: Hall
	var side := 1.0              # -1: trains towards +z
	func whole() -> bool:
		return not hall.breached
	func usable() -> bool:
		return not hall.breached
	func gate() -> Vector3:
		return Vector3(side * 26.2, 0, hall.exit - 1.8)
	func _way(lane: float, moving: float) -> Array[Vector3]:
		var z := hall.z
		var gap := z + 2.0 + 5.0 * roundf((hall.exit - z - 2.0) / 5.0)      # between two columns
		return [Vector3(side * 25.6, 0, hall.exit + lane * 0.5), Vector3(side * TO_X, 0, hall.exit + lane * 0.55), Vector3(side * FROM_X, HALL, hall.exit + lane * 0.55),
			Vector3(side * 6.4, HALL, hall.exit), Vector3(side * 5.2, HALL, gap), Vector3(side * 2.4, HALL, gap), Vector3(side * 1.4, HALL, z + 1.2), Vector3(side * 1.4, HALL, z - 2.4),
			Vector3(side * 2.7, HALL, z - 4.6), Vector3(side * 2.7, HALL, z - 10.8), Vector3(moving, HALL, z - 11.0), Vector3(moving, HALL, z - 10.0),
			Vector3(moving, PLATFORM, z - 2.3), Vector3(moving, PLATFORM, z - 1.4), Vector3(side * 2.75, PLATFORM, z - 0.9)] as Array[Vector3]
	func way_up() -> Array[Vector3]:      # in from the street
		return _way(-1.0, side * 1.2)
	## Down to the shops, up to a counter.
	func way_shop() -> Array[Vector3]:
		var s := -1.0 if randf() < 0.5 else 1.0
		var at := hall.z - 27.5 + randi_range(9, BAYS - 1) * BAY + randf_range(-1.7, 0.5)
		return way_up().slice(0, 6) + ([Vector3(s * 2.0, HALL, at), Vector3(s * randf_range(4.7, 4.95), HALL, at)] as Array[Vector3])
	func way_out() -> Array[Vector3]:
		var w := _way(1.0, side * 0.35)
		w.reverse()
		return w
	func place() -> Vector3:
		var z := randf_range(-24.0, 24.0)
		return Vector3(side * (randf_range(2.65, 2.9) if z < -1.0 else randf_range(1.7, 2.9)), PLATFORM, hall.z + z)
	func door_near(p: Vector3) -> Array[Vector3]:
		var best := INF
		for i in Subway.CARS:
			for d: float in Subway.DOORS:
				var z := hall.z + (i - (Subway.CARS - 1) * 0.5) * (Subway.CAR_L + Subway.GAP) + d
				if absf(z - p.z) < absf(best - p.z):
					best = z
		return [Vector3(side * 3.0, PLATFORM, best + randf_range(-0.4, 0.4)), Vector3(side * 4.8, PLATFORM, best)] as Array[Vector3]
	func from_train() -> Array[Vector3]:
		var z: float = hall.z + (randi_range(0, 3) - 1.5) * (Subway.CAR_L + Subway.GAP) + Subway.DOORS.pick_random()
		return [Vector3(side * 4.6, PLATFORM, z), Vector3(side * randf_range(2.65, 2.9), PLATFORM, z)] as Array[Vector3]
	func to_train() -> Vector3:
		return Vector3(side, 0, 0)
	func at_street(y: float) -> bool:
		return y > -0.3
	func fallen(p: Vector3) -> bool:
		return hall.breached and not line.holds(p)
	func room() -> int:          # nobody sees them wait before the station is open
		return 16 if hall.shown else 4
	func far(p: Vector3) -> float:
		return Vector2(p.x, p.z - hall.z).length()

var lines: Array[Subway] = []
var halls: Array[Hall] = []
var stops: Array[Stop] = []
var trains: Array[Subway.Train] = []
var focus := Vector3.ZERO:
	set(p):
		focus = p
		for l in lines:
			l.focus = p
var broken := false:
	get: return lines.any(func(l): return l.breached or not l.running)
var service := true:
	set(v):
		service = v
		for l in lines:
			l.service = v
var on := true
var peel := 0                    # what the player has taken off to look inside: 1 street, 2 roof, 3 hall
var running: bool:
	get: return lines.all(func(l): return l.running)
var ground: Material               # of the terrain, for the sides of the cut
var breached: bool:
	get: return lines.any(func(l): return l.breached) or halls.any(func(h): return h.breached)
var _tick := 0

# ---------------------------------------------------------------- the plan

static func exit_z(k: int) -> float:
	return roundf(STATIONS[k] / City.BLOCK) * City.BLOCK + 9.0

static func plan_voids() -> Array[AABB]:
	var out: Array[AABB] = [Subway.void_box(-TRACK), Subway.void_box(TRACK)]
	const W := HALF + WALL + 0.45
	for k in STATIONS.size():
		var z: float = STATIONS[k]
		out.append(AABB(Vector3(-W, BED - 0.9, z - 30.6), Vector3(W * 2.0, ROOF - BED + 1.0, 61.2)))
		out.append(AABB(Vector3(-W, HALL - 0.6, z + 29.0), Vector3(W * 2.0, ROOF - HALL + 0.7, 31.6)))
		var e := exit_z(k)
		for side: float in [-1.0, 1.0]:
			for b in [[8.0, 14.0, HALL - 0.7, ROOF + 0.1], [14.0, 17.0, -6.9, -2.1], [17.0, 19.6, -5.1, -0.5], [19.0, 21.5, -3.7, 2.0], [21.5, 24.4, -2.4, 2.0]]:
				out.append(AABB(Vector3(b[0] if side > 0 else -b[1], b[2], e - 1.35), Vector3(b[1] - b[0], b[3] - b[2], 2.7)))
	return out

## Is a way down to a station in the way here?
static func blocked(x: float, z: float, margin := 0.0) -> bool:
	if absf(x) < 18.4 - margin or absf(x) > 24.7 + margin:
		return false
	for k in STATIONS.size():
		if absf(z - exit_z(k)) < 1.5 + margin:
			return true
	return false

## Walkers pass on the street side of it.
static func sidestep(p: Vector3) -> Vector3:
	if absf(p.x) < 15.0 or absf(p.x) > 28.0:
		return p
	for k in STATIONS.size():
		var z := p.z - exit_z(k)
		if z > -3.6 and z < 0.0:
			var w := smoothstep(15.0, 18.0, absf(p.x)) * (1.0 - smoothstep(25.0, 28.0, absf(p.x)))
			p.z = exit_z(k) + minf(z, lerpf(0.0, -1.95, w))
	return p

func setup() -> void:
	for d in 2:
		var l := Subway.new()
		l.position.x = -TRACK if d == 0 else TRACK
		l.rotation.y = 0.0 if d == 0 else PI
		l.stops = [-140.0, 0.0, 140.0]
		l.station_ok = _track_ok
		add_child(l)
		lines.append(l)
		l.derailed.connect(func(p, v): derailed.emit(p, v))
		l.passing.connect(func(k): passing.emit(d * Subway.TRAINS + k))
		l.opened.connect(func(t, k): _doors(d, t, k))
		trains.append_array(l.trains)
	for k in STATIONS.size():
		_build(k)
	for d in 2:
		for h in halls:
			var s := Stop.new()
			s.name = h.name
			s.hall = h
			s.index = stops.size()
			s.side = -1.0 if d == 0 else 1.0
			s.line = self
			s.x = Transform3D(Basis.IDENTITY, Vector3(0, 0, h.z))
			stops.append(s)
			h.stops.append(s)

func _stop(d: int, k: int) -> Stop:
	return stops[d * halls.size() + (k if d == 0 else halls.size() - 1 - k)]

func _doors(d: int, t: Subway.Train, k: int) -> void:
	var s := _stop(d, k)
	s.train = t
	opened.emit(t, s)

func set_power(v: bool) -> void:
	on = v
	for l in lines:
		l.on = v
	for s in stops:
		s.on = v
	for h in halls:
		for g in h.groups:
			for m in g.pics:
				m.material_override = _mat()
			for p in g.parts:
				if p.body and is_instance_valid(p.body):
					p.body.get_child(0).material_override = _mat()
		_light(h)

func _mat() -> Material:
	return MeshUtil.indoor_material() if on else MeshUtil.dark_material()

# ---------------------------------------------------------------- building it

func _build(k: int) -> void:
	var h := Hall.new()
	h.name = NAMES[k]
	h.index = k
	h.z = STATIONS[k]
	h.exit = exit_z(k)
	halls.append(h)
	for b in BAYS:
		var g := Group.new()
		g.st = h
		g.bay = b
		g.pos = Vector3(0, 0, h.z - 27.5 + b * BAY)
		_bay(g, h.exit - g.pos.z)
		_merge(g, "bay%d_%d" % [b, roundi(h.exit - h.z)])
		h.groups.append(g)
	for side: float in [-1.0, 1.0]:
		for n in 4:
			var g := Group.new()
			g.st = h
			g.bay = 100 + n + (4 if side > 0 else 0)
			g.pos = Vector3(0, 0, h.exit)
			_entrance(g, side, n)
			_merge(g, "exit%d_%d" % [side, n])
			h.groups.append(g)
	_signs(h)

static func _part(g: Group, name: String, level: int, key: String, mass: float, boxes: Array, draw: Callable, on := [], need := 1) -> Part:
	var p := Part.new()
	p.name = name
	p.level = level
	p.key = "metro_" + key
	p.mass = mass
	p.boxes = boxes
	p.draw = draw
	p.on = on
	p.need = need
	var mid := Vector3.ZERO
	for b in boxes:
		mid += b[1]
	p.at = mid / boxes.size()
	g.parts.append(p)
	return p

## A plain box that is both what one sees and what one bumps into, plus `more` to see: [[middle, size, colour], ...]
static func _slab(g: Group, name: String, level: int, key: String, c: Vector3, s: Vector3, col: Color, more := [], on := [], need := 1) -> Part:
	return _part(g, name, level, key, clampf(s.x * s.y * s.z * 2.2, 3.0, 40.0), [[s, c]], func(st: SurfaceTool):
		MeshUtil.add_box(st, c, s, col)
		for m in more:
			MeshUtil.add_box(st, m[0], m[1], m[2])
		, on, need)

static func _bay(g: Group, e: float) -> void:
	var b := g.bay
	var deep := b < HALL_BAYS
	const Z := BAY - 0.03
	const T := (HALF + WALL) * 2.0 / 3.0
	var col_h := HALL - ROOF
	# the roof, on the walls and two rows of columns
	for i in 3:
		var x := (i - 1) * T
		_slab(g, "roof%d" % i, 0, "roof%d" % i, Vector3(x, ROOF - SLAB * 0.5, 0), Vector3(T - 0.03, SLAB, Z), CONC,
			[[Vector3(x, ROOF - SLAB - 0.05, 0), Vector3(0.3, 0.08, 3.4), LAMP], [Vector3(x + 1.6, ROOF - SLAB - 0.2, 0), Vector3(0.7, 0.35, Z), STEEL.darkened(0.15)]],
			[["wall0", "col0"], ["col0", "col1"], ["wall1", "col1"]][i], 2 if i != 1 else 1)
	var h := ROOF - SLAB - HALL
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var x := s * (HALF + WALL * 0.5)
		_wall(g, i, x, h, e)
		_slab(g, "col%d" % i, 1, "col%d" % i, Vector3(s * 3.9, HALL + h * 0.5, 2.0), Vector3(0.6, h, 0.6), TILE,
			[[Vector3(s * 3.9, HALL + 0.5, 2.0), Vector3(0.66, 1.0, 0.66), Color(0.20, 0.50, 0.55)]], ["floor%d" % (i * 2), "floor1"])
	# the floor of the hall: the ceiling of the platforms
	var hole := b == 1 or b == 4
	for i in 3:
		var x := (i - 1) * T
		var held: Array = [["low0", "post"], ["post"], ["low1", "post"]][i] if deep else []
		if i == 1 and hole:
			var strips := []
			for s: float in [-1.0, 1.0]:
				strips.append([Vector3(T * 0.5 - 1.95, SLAB, Z), Vector3(s * (T * 0.25 + 0.95), HALL - SLAB * 0.5, 0)])
			_part(g, "floor1", 1, "floor_hole", 12.0, strips, func(st: SurfaceTool):
				for q in strips:
					MeshUtil.add_box(st, q[1], q[0], FLOOR)
					for y: float in [0.5, 1.05]:
						MeshUtil.add_box(st, Vector3(signf(q[1].x) * 1.95, HALL + y, 0), Vector3(0.06, 0.06, Z), STEEL)
					MeshUtil.add_box(st, Vector3(signf(q[1].x) * 1.95, HALL + 0.55, 0), Vector3(0.03, 0.9, Z), GLASS)
				, held)
		else:
			_slab(g, "floor%d" % i, 1, "floor%d_%s" % [i, deep], Vector3(x, HALL - SLAB * 0.5, 0), Vector3(T - 0.03, SLAB, Z), FLOOR,
				[[Vector3(x, HALL + 0.006, 0), Vector3(0.36, 0.014, Z), YELLOW]] + ([[Vector3(x, HALL - SLAB - 0.05, 0), Vector3(0.3, 0.08, 3.6), LAMP]] if deep and i == 1 else []), held)
	_fit_hall(g, b)
	if b == 0 or b == BAYS - 1:
		var z := (-1.0 if b == 0 else 1.0) * (BAY * 0.5 + WALL * 0.5)
		_slab(g, "end", 1, "end%d" % b, Vector3(0, HALL + h * 0.5, z), Vector3(HALF * 2.0, h, WALL), TILE, [[Vector3(0, HALL + 1.9, z), Vector3(HALF * 2.0, 0.3, WALL + 0.04), Color(0.20, 0.50, 0.55)]], ["floor1"])
	if not deep:
		return
	# the platform level
	var lh := HALL - SLAB - BED
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var x := s * (HALF + WALL * 0.5)
		_slab(g, "low%d" % i, 2, "low%d" % i, Vector3(x, BED + lh * 0.5, 0), Vector3(WALL, lh, Z), TILE,
			[[Vector3(x - s * 0.02, PLATFORM + 1.75, 0), Vector3(WALL, 0.55, Z), LINE[i]], [Vector3(x - s * 0.02, BED + 0.5, 0), Vector3(WALL, 1.0, Z), DARK],
			[Vector3(x - s * 0.04, PLATFORM + 0.6, 0), Vector3(WALL, 1.1, 3.0), [Color(0.94, 0.80, 0.42), Color(0.55, 0.74, 0.82), Color(0.90, 0.58, 0.46), Color(0.62, 0.76, 0.56)][b % 4]]], ["base"])
	var stairs := b in [0, 1, 4, 5]
	var xs: Array = [-2.12, 2.12] if stairs else [0.0]
	var ph := HALL - SLAB - PLATFORM
	_part(g, "post", 2, "post%s" % stairs, 8.0, xs.map(func(x): return [Vector3(0.4, ph, 0.4), Vector3(x, PLATFORM + ph * 0.5, 0)]), func(st: SurfaceTool):
		for x: float in xs:
			MeshUtil.add_box(st, Vector3(x, PLATFORM + ph * 0.5, 0), Vector3(0.4, ph, 0.4), TILE)
			MeshUtil.add_box(st, Vector3(x, PLATFORM + 2.2, 0), Vector3(0.46, 0.4, 0.46), Color(0.20, 0.50, 0.55))
		, ["deck"])
	_part(g, "deck", 2, "deck", 34.0, [[Vector3(7.3, 0.35, Z), Vector3(0, PLATFORM - 0.175, 0)], [Vector3(5.6, 0.65, Z), Vector3(0, BED + 0.325, 0)]], func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, PLATFORM - 0.175, 0), Vector3(7.3, 0.35, Z), FLOOR)
		MeshUtil.add_box(st, Vector3(0, BED + 0.325, 0), Vector3(5.6, 0.65, Z), DARK)
		for x: float in [-3.05, 3.05]:      # paving one can feel, for blind people
			MeshUtil.add_box(st, Vector3(x, PLATFORM + 0.01, 0), Vector3(0.36, 0.03, Z), YELLOW)
			for k in 14:
				for d: float in [-0.09, 0.09]:
					MeshUtil.add_box(st, Vector3(x + d, PLATFORM + 0.03, -2.3 + k * 0.355), Vector3(0.07, 0.03, 0.07), YELLOW.darkened(0.2))
				, ["base"])
	_part(g, "base", 2, "base", 60.0, [[Vector3((HALF + WALL) * 2.0, SLAB, Z), Vector3(0, BED - SLAB * 0.5, 0)]], func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, BED - SLAB * 0.5, 0), Vector3((HALF + WALL) * 2.0, SLAB, Z), CONC.darkened(0.2))
		for t: float in [-TRACK, TRACK]:
			for x: float in [-0.75, 0.75]:
				MeshUtil.add_box(st, Vector3(t + x, BED + 0.2, 0), Vector3(0.12, 0.16, Z), Subway.C_RAIL)
			for k in 6:
				MeshUtil.add_box(st, Vector3(t, BED + 0.06, -2.1 + k * 0.84), Vector3(2.3, 0.12, 0.3), Subway.C_DARK))
	_fit_platform(g, b)

## A side wall of the hall, with a gap where the passage to the street comes in.
static func _wall(g: Group, i: int, x: float, h: float, e: float) -> void:
	var from := -BAY * 0.5
	var to := BAY * 0.5
	var cut := [[from, clampf(e - 1.15, from, to)], [clampf(e + 1.15, from, to), to]] if e + 1.15 > from and e - 1.15 < to else [[from, to]]
	var boxes := []
	for c in cut:
		if c[1] - c[0] > 0.15:
			boxes.append([Vector3(WALL, h, c[1] - c[0] - 0.03), Vector3(x, HALL + h * 0.5, (c[0] + c[1]) * 0.5)])
	if cut.size() > 1 or boxes.is_empty():      # over the opening
		boxes.append([Vector3(WALL, 0.6, minf(e + 1.15, to) - maxf(e - 1.15, from)), Vector3(x, ROOF - SLAB - 0.3, (minf(e + 1.15, to) + maxf(e - 1.15, from)) * 0.5)])
	var s := signf(x)
	_part(g, "wall%d" % i, 1, "wall%d_%.1f" % [i, e if cut.size() > 1 else 99.0], 14.0, boxes, func(st: SurfaceTool):
		for b in boxes:
			MeshUtil.add_box(st, b[1], b[0], TILE)
			if b[0].y > 1.0:
				MeshUtil.add_box(st, Vector3(x - s * 0.02, HALL + 1.9, b[1].z), Vector3(WALL, 0.3, b[0].z), Color(0.20, 0.50, 0.55))
				MeshUtil.add_box(st, Vector3(x - s * 0.02, HALL + 0.08, b[1].z), Vector3(WALL, 0.16, b[0].z), DARK)
			, ["floor%d" % (i * 2)])

## What stands in the hall: escalators, ticket gates, machines, the desk, and the shops.
static func _fit_hall(g: Group, b: int) -> void:
	if b == 1 or b == 4:
		var way := 1.0 if b == 4 else -1.0      # the stairs go down this way, from the edge of the hole
		var z0 := -BAY * 0.5 * way
		var drop := HALL - PLATFORM
		const RUN := 7.7
		var tilt := Basis(Vector3.RIGHT, atan2(drop, RUN) * way)
		var mid := Vector3(0, HALL - drop * 0.5, z0 + way * RUN * 0.5)
		var long := Vector2(drop, RUN).length()
		_part(g, "stairs", 2, "stairs%d" % b, 18.0, [[Vector3(3.6, 0.3, long), mid + tilt * Vector3(0, -0.2, 0), tilt]], func(st: SurfaceTool):
			MeshUtil.add_box(st, mid + tilt * Vector3(0, -0.45, 0), Vector3(3.6, 0.5, long), CONC, tilt)
			for k in 24:      # stairs in the middle, an escalator on each side
				var at := Vector3(0, HALL - (k + 0.5) * drop / 24.0 - 0.09, z0 + way * (k + 0.5) * RUN / 24.0)
				MeshUtil.add_box(st, at, Vector3(1.1, 0.19, RUN / 24.0 + 0.05), FLOOR)
				for x: float in [-1.2, 1.2]:
					MeshUtil.add_box(st, at + Vector3(x, 0, 0), Vector3(0.8, 0.19, RUN / 24.0 + 0.05), DARK)
					MeshUtil.add_box(st, at + Vector3(x, 0.08, way * RUN / 50.0), Vector3(0.8, 0.05, 0.04), YELLOW)
			for x: float in [-1.7, -0.7, 0.7, 1.7]:
				MeshUtil.add_box(st, mid + Vector3(x, 0, 0) + tilt * Vector3(0, 0.42, 0), Vector3(0.06, 0.75, long), GLASS, tilt)
				MeshUtil.add_box(st, mid + Vector3(x, 0, 0) + tilt * Vector3(0, 0.84, 0), Vector3(0.14, 0.1, long), DARK.darkened(0.3), tilt)
			, ["deck", "floor0", "floor2"], 2)
		return
	if b == 5:       # the ticket gates
		const GZ := 1.2
		var boxes := []
		for x: float in [-2.1, -0.7, 0.7, 2.1]:
			boxes.append([Vector3(0.28, 1.0, 1.7), Vector3(x, HALL + 0.5, GZ)])
		for s: float in [-1.0, 1.0]:
			boxes.append([Vector3(6.0, 1.3, 0.08), Vector3(s * 5.28, HALL + 0.65, GZ)])
		_part(g, "gates", 1, "gates", 6.0, boxes, func(st: SurfaceTool):
			for k in 4:
				var at: Vector3 = boxes[k][1]
				MeshUtil.add_box(st, at, Vector3(0.28, 0.96, 1.7), STEEL)
				MeshUtil.add_box(st, at + Vector3(0, 0.5, 0), Vector3(0.3, 0.05, 1.74), DARK)
				MeshUtil.add_box(st, at + Vector3(0, 0.54, 0.55), Vector3(0.2, 0.04, 0.3), Color(0.25, 0.70, 0.95, 0.0))
				if k < 3:      # the flaps
					for w: float in [0.24, 1.16]:
						MeshUtil.add_box(st, at + Vector3(w, 0.18, 0.0), Vector3(0.22, 0.5, 0.05), Color(0.90, 0.30, 0.22))
					MeshUtil.add_box(st, at + Vector3(0.14, 0.1, 0.86), Vector3(0.1, 0.16, 0.03), Color(0.3, 0.95, 0.45, 0.0))
			for k in [4, 5]:
				MeshUtil.add_box(st, boxes[k][1], boxes[k][0], GLASS)
				MeshUtil.add_box(st, boxes[k][1] + Vector3(0, 0.67, 0), Vector3(6.0, 0.06, 0.12), STEEL)
			MeshUtil.add_box(st, Vector3(0, HALL + 2.75, GZ), Vector3(5.2, 0.55, 0.16), Color(0.10, 0.13, 0.17))
		, ["floor1", "floor0", "floor2"], 2)
	elif b == 6:     # ticket machines, the station master's desk, a map
		_part(g, "desk", 1, "desk", 8.0, [[Vector3(0.7, 1.9, 2.8), Vector3(-7.9, HALL + 0.95, -1.0)], [Vector3(2.2, 1.1, 1.8), Vector3(6.4, HALL + 0.55, -1.4)]], func(st: SurfaceTool):
			for k in 4:
				var z := -2.05 + k * 0.7
				MeshUtil.add_box(st, Vector3(-7.9, HALL + 0.95, z), Vector3(0.7, 1.9, 0.62), Color(0.88, 0.45, 0.16))
				MeshUtil.add_box(st, Vector3(-7.54, HALL + 1.35, z), Vector3(0.04, 0.45, 0.44), Color(0.45, 0.80, 0.95, 0.0))
				MeshUtil.add_box(st, Vector3(-7.53, HALL + 0.85, z), Vector3(0.06, 0.1, 0.3), DARK)
			MeshUtil.add_box(st, Vector3(6.4, HALL + 0.55, -1.4), Vector3(2.2, 1.1, 1.8), Color(0.20, 0.50, 0.55))
			MeshUtil.add_box(st, Vector3(6.4, HALL + 1.13, -1.4), Vector3(2.4, 0.08, 2.0), TILE)
			MeshUtil.add_box(st, Vector3(6.4, HALL + 1.7, -1.4), Vector3(2.1, 1.0, 1.7), GLASS)
			MeshUtil.add_box(st, Vector3(6.4, HALL + 2.3, -1.4), Vector3(2.4, 0.2, 2.0), Color(0.20, 0.50, 0.55))
		, ["floor0", "floor2"])
	elif b >= 9:     # the shopping street
		for i in 2:
			var s := -1.0 if i == 0 else 1.0
			var kind: Array = SHOPS[(b * 2 + i * 5) % SHOPS.size()]
			var tone: Color = kind[1]
			var goods := (b * 2 + i * 5) % 3
			_part(g, "shop%d" % i, 1, "shop%d_%s" % [i, kind[0]], 9.0, [[Vector3(4.0, 2.9, 0.12), Vector3(s * 6.3, HALL + 1.45, 2.4)], [Vector3(0.9, 1.0, 2.8), Vector3(s * 5.6, HALL + 0.5, -0.6)], [Vector3(0.5, 2.0, 4.0), Vector3(s * 8.0, HALL + 1.0, 0)]], func(st: SurfaceTool):
				MeshUtil.add_box(st, Vector3(s * 6.3, HALL + 1.45, 2.4), Vector3(4.0, 2.9, 0.12), TILE)
				MeshUtil.add_box(st, Vector3(s * 4.3, HALL + 2.75, 0), Vector3(0.22, 0.62, 4.9), tone)
				MeshUtil.add_box(st, Vector3(s * 4.17, HALL + 2.42, 0), Vector3(0.06, 0.06, 4.7), LAMP)
				MeshUtil.add_box(st, Vector3(s * 6.3, HALL + 0.01, 0), Vector3(3.9, 0.03, 4.8), tone.lerp(Color.WHITE, 0.65))
				MeshUtil.add_box(st, Vector3(s * 6.3, HALL + 2.95, 0), Vector3(2.4, 0.06, 0.4), LAMP)
				MeshUtil.add_box(st, Vector3(s * 5.6, HALL + 0.5, -0.6), Vector3(0.9, 1.0, 2.8), tone.lerp(Color(0.72, 0.52, 0.34), 0.6))
				MeshUtil.add_box(st, Vector3(s * 5.6, HALL + 1.03, -0.6), Vector3(1.0, 0.07, 2.9), TILE)
				MeshUtil.add_box(st, Vector3(s * 8.0, HALL + 1.0, 0), Vector3(0.5, 2.0, 4.0), Color(0.50, 0.38, 0.28))
				for y in 3:
					for k in 6:
						var c := Color.from_hsv(fposmod(tone.h + (k * 5 + y * 3) % 7 * 0.05, 1.0), 0.6, 0.55 + (k + y) % 3 * 0.18)
						MeshUtil.add_box(st, Vector3(s * 7.7, HALL + 0.5 + y * 0.62, -1.65 + k * 0.66), Vector3(0.3, [0.42, 0.28, 0.36][goods], 0.4), c)
				for k in 2:      # a table and stools, or a rack
					MeshUtil.add_box(st, Vector3(s * 4.7, HALL + 0.38, 1.0 + k * 0.7), Vector3(0.4, 0.76 if goods == 1 else 0.46, 0.4), tone.darkened(0.2))
				MeshUtil.add_box(st, Vector3(s * 5.9, HALL + 1.25, -1.6), Vector3(0.4, 0.34, 0.3), DARK)
			, ["floor%d" % (i * 2)])

## What stands on the platforms: glass doors along the edge, benches, a line map.
static func _fit_platform(g: Group, b: int) -> void:
	var z0 := -27.5 + b * BAY            # of the middle of this bay, from the middle of the station
	var boxes := []
	for s: float in [-1.0, 1.0]:
		var at := z0 - BAY * 0.5
		var open := []
		for i in Subway.CARS:
			for d: float in Subway.DOORS:
				open.append((i - 1.5) * (Subway.CAR_L + Subway.GAP) + d)
		open.sort()
		for o: float in open + [INF]:
			var a := clampf(o - 0.72, z0 - BAY * 0.5, z0 + BAY * 0.5)
			if a - at > 0.05:
				boxes.append([Vector3(0.1, 2.2, a - at), Vector3(s * 3.5, PLATFORM + 1.1, (a + at) * 0.5 - z0)])
			at = maxf(at, clampf(o + 0.72, z0 - BAY * 0.5, z0 + BAY * 0.5)) if o < INF else at
	_part(g, "screen", 2, "screen%d" % b, 5.0, boxes, func(st: SurfaceTool):
		for q in boxes:
			MeshUtil.add_box(st, q[1], Vector3(0.06, 2.1, q[0].z), GLASS)
			MeshUtil.add_box(st, q[1] + Vector3(0, -0.95, 0), Vector3(0.1, 0.3, q[0].z), STEEL)
			for w: float in [-0.5, 0.5]:
				MeshUtil.add_box(st, q[1] + Vector3(0, 0, w * (q[0].z - 0.08)), Vector3(0.12, 2.2, 0.08), STEEL)
		for s: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(s * 3.5, PLATFORM + 2.36, 0), Vector3(0.26, 0.36, BAY - 0.02), LINE[0 if s < 0 else 1])
		, ["deck"])
	if b in [2, 7, 10]:
		_part(g, "bench", 2, "bench", 3.0, [[Vector3(1.0, 0.5, 2.6), Vector3(0, PLATFORM + 0.25, -0.3 if b == 2 else 1.6)]], func(st: SurfaceTool):
			var z := -0.3 if b == 2 else 1.6
			MeshUtil.add_box(st, Vector3(0, PLATFORM + 0.45, z), Vector3(1.0, 0.1, 2.6), Color(0.72, 0.50, 0.30))
			for k: float in [-0.9, 0.9]:
				MeshUtil.add_box(st, Vector3(0, PLATFORM + 0.2, z + k), Vector3(0.7, 0.4, 0.12), STEEL)
			, ["deck"])
	elif b in [3, 8]:
		_part(g, "map", 2, "map", 3.0, [[Vector3(0.2, 1.9, 1.8), Vector3(0, PLATFORM + 1.1, 1.6)]], func(st: SurfaceTool):
			MeshUtil.add_box(st, Vector3(0, PLATFORM + 1.15, 1.6), Vector3(0.16, 1.7, 1.8), Color(0.95, 0.95, 0.92))
			for s: float in [-0.09, 0.09]:
				MeshUtil.add_box(st, Vector3(s, PLATFORM + 1.5, 1.6), Vector3(0.02, 0.07, 1.5), LINE[0])
				MeshUtil.add_box(st, Vector3(s, PLATFORM + 1.1, 1.6), Vector3(0.02, 0.07, 1.5), LINE[1])
				for k in 3:
					MeshUtil.add_box(st, Vector3(s * 1.1, PLATFORM + 1.3, 1.0 + k * 0.6), Vector3(0.02, 0.56, 0.13), DARK)
			MeshUtil.add_box(st, Vector3(0, PLATFORM + 0.15, 1.6), Vector3(0.3, 0.3, 1.5), STEEL)
		, ["deck"])

## The way to the street: a passage (0) and three pieces of stairs, the last two in the open.
static func _entrance(g: Group, s: float, n: int) -> void:
	var rise := -HALL
	const RUN := TO_X - FROM_X
	var slope := atan2(rise, RUN)
	if n == 0:
		_part(g, "passage", 3, "passage%d" % s, 20.0, [[Vector3(3.6, 0.3, 2.6), Vector3(s * 10.1, HALL - 0.15, 0)], [Vector3(5.4, 0.35, 2.7), Vector3(s * 11.2, ROOF - 0.55, 0)],
			[Vector3(3.6, 3.4, 0.2), Vector3(s * 10.1, HALL + 1.6, 1.2)], [Vector3(3.6, 3.4, 0.2), Vector3(s * 10.1, HALL + 1.6, -1.2)]], func(st: SurfaceTool):
			MeshUtil.add_box(st, Vector3(s * 10.1, HALL - 0.15, 0), Vector3(3.6, 0.3, 2.6), FLOOR)
			MeshUtil.add_box(st, Vector3(s * 10.1, HALL + 0.01, 0), Vector3(3.6, 0.03, 0.36), YELLOW)
			MeshUtil.add_box(st, Vector3(s * 11.2, ROOF - 0.55, 0), Vector3(5.4, 0.35, 2.7), CONC)
			MeshUtil.add_box(st, Vector3(s * 10.3, ROOF - 0.75, 0), Vector3(2.4, 0.08, 0.3), LAMP)
			for z: float in [-1.2, 1.2]:
				MeshUtil.add_box(st, Vector3(s * 10.1, HALL + 1.6, z), Vector3(3.6, 3.4, 0.2), TILE)
				MeshUtil.add_box(st, Vector3(s * 10.1, HALL + 1.9, z * 0.985), Vector3(3.6, 0.3, 0.2), Color(0.20, 0.50, 0.55)))
		return
	const THIRD := RUN / 3.0
	var x0 := FROM_X + (n - 1) * THIRD
	var y0 := HALL + (n - 1) * rise / 3.0
	var tilt := Basis(Vector3.BACK, slope * s)
	var long := Vector2(THIRD, rise / 3.0).length()
	var mid := Vector3(s * (x0 + THIRD * 0.5), y0 + rise / 6.0, 0)
	var boxes := [[Vector3(long, 0.3, 2.5), mid + tilt * Vector3(0, -0.2, 0), tilt]]
	var side_y := minf(mid.y + 1.4, 0.55 - 1.7)      # the side walls end in a parapet
	var high := 5.2 if n == 1 else (4.6 if n == 2 else 3.4)
	for z: float in [-1.3, 1.3]:
		boxes.append([Vector3(THIRD, high, 0.2), Vector3(mid.x, side_y if n < 3 else -1.15, z)])
	_part(g, "flight", 3, "flight%d_%d" % [s, n], 22.0, boxes, func(st: SurfaceTool):
		MeshUtil.add_box(st, mid + tilt * Vector3(0, -0.4, 0), Vector3(long, 0.5, 2.5), CONC, tilt)
		for k in 14:
			var at := Vector3(s * (x0 + (k + 0.5) * THIRD / 14.0), y0 + (k + 0.5) * rise / 42.0 - 0.09, 0)
			MeshUtil.add_box(st, at + Vector3(0, 0, 0.6), Vector3(THIRD / 14.0 + 0.05, 0.19, 1.15), FLOOR)
			MeshUtil.add_box(st, at + Vector3(0, 0, -0.6), Vector3(THIRD / 14.0 + 0.05, 0.19, 0.85), DARK)      # escalator
			MeshUtil.add_box(st, at + Vector3(-s * 0.13, 0.08, -0.6), Vector3(0.04, 0.05, 0.85), YELLOW)
		for z: float in [-1.12, -0.06]:
			MeshUtil.add_box(st, mid + Vector3(0, 0, z) + tilt * Vector3(0, 0.42, 0), Vector3(long, 0.75, 0.06), GLASS, tilt)
			MeshUtil.add_box(st, mid + Vector3(0, 0, z) + tilt * Vector3(0, 0.84, 0), Vector3(long, 0.1, 0.14), DARK.darkened(0.3), tilt)
		for q in boxes.slice(1):
			MeshUtil.add_box(st, q[1], q[0], TILE))
	if n < 3:                    # a roof over the stairs, sloping with them, as far as there is earth above
		var len2 := long if n == 1 else 3.4
		var up := mid + tilt * Vector3(0.0 if n == 1 else -s * (long - len2) * 0.5, 2.75, 0)
		_part(g, "cover", 3, "cover%d_%d" % [s, n], 12.0, [[Vector3(len2, 0.3, 2.7), up, tilt]], func(st: SurfaceTool):
			MeshUtil.add_box(st, up, Vector3(len2, 0.3, 2.7), CONC, tilt)
			MeshUtil.add_box(st, up + tilt * Vector3(0, -0.2, 0), Vector3(len2 * 0.7, 0.06, 0.3), LAMP, tilt)
		, ["flight"])
	else:                        # what one sees from the street
		_part(g, "parapet", 3, "parapet%d" % s, 9.0, [[Vector3(6.2, 1.1, 0.24), Vector3(s * 21.5, 0.5, 1.3)], [Vector3(6.2, 1.1, 0.24), Vector3(s * 21.5, 0.5, -1.3)], [Vector3(0.3, 1.1, 2.8), Vector3(s * 18.5, 0.5, 0)], [Vector3(0.9, 0.2, 2.8), Vector3(s * 24.6, -0.1, 0)]], func(st: SurfaceTool):
			for z: float in [-1.3, 1.3]:
				MeshUtil.add_box(st, Vector3(s * 21.5, 0.1, z), Vector3(6.2, 0.9, 0.28), Color(0.80, 0.79, 0.76))
				MeshUtil.add_box(st, Vector3(s * 21.5, 0.95, z), Vector3(6.0, 0.85, 0.06), GLASS)
				MeshUtil.add_box(st, Vector3(s * 21.5, 1.4, z), Vector3(6.2, 0.08, 0.14), STEEL)
			MeshUtil.add_box(st, Vector3(s * 18.5, 0.35, 0), Vector3(0.32, 1.4, 2.84), Color(0.80, 0.79, 0.76))
			MeshUtil.add_box(st, Vector3(s * 24.5, -0.05, 0), Vector3(0.7, 0.2, 2.8), Color(0.80, 0.79, 0.76)))
		_part(g, "canopy", 3, "canopy%d" % s, 6.0, [[Vector3(6.8, 0.2, 2.8), Vector3(s * 21.4, 3.1, 0)], [Vector3(0.16, 3.0, 0.16), Vector3(s * 18.6, 1.6, 1.3)], [Vector3(0.16, 3.0, 0.16), Vector3(s * 18.6, 1.6, -1.3)],
			[Vector3(0.16, 3.0, 0.16), Vector3(s * 24.2, 1.6, 1.3)], [Vector3(0.16, 3.0, 0.16), Vector3(s * 24.2, 1.6, -1.3)]], func(st: SurfaceTool):
			MeshUtil.add_box(st, Vector3(s * 21.4, 3.1, 0), Vector3(6.8, 0.16, 2.8), GLASS.darkened(0.1))
			for x: float in [18.1, 19.9, 21.6, 23.3, 24.75]:
				MeshUtil.add_box(st, Vector3(s * x, 3.02, 0), Vector3(0.12, 0.2, 2.8), STEEL)
			for x: float in [18.6, 24.2]:
				for z: float in [-1.3, 1.3]:
					MeshUtil.add_box(st, Vector3(s * x, 1.55, z), Vector3(0.14, 3.0, 0.14), STEEL)
			MeshUtil.add_box(st, Vector3(s * 24.85, 2.75, 0), Vector3(0.16, 0.6, 2.8), Color(0.20, 0.50, 0.55))
			MeshUtil.add_box(st, Vector3(s * 24.5, 2.0, 1.3), Vector3(0.2, 4.0, 0.2), STEEL)      # the sign on its post
			MeshUtil.add_box(st, Vector3(s * 24.5, 4.4, 1.3), Vector3(1.2, 1.2, 0.24), LINE[1])
			for q in [[-0.32, 0.0, 0.14, 0.0], [0.32, 0.0, 0.14, 0.0]]:
				MeshUtil.add_box(st, Vector3(s * 24.5 + q[0], 4.4, 1.3), Vector3(q[2], 0.76, 0.28), Color(1, 1, 1, 0.1))
			for w: float in [-1.0, 1.0]:
				MeshUtil.add_box(st, Vector3(s * 24.5 + w * 0.16, 4.52, 1.3), Vector3(0.13, 0.56, 0.28), Color(1, 1, 1, 0.1), Basis(Vector3.BACK, -w * 0.6))
			, ["parapet"])

## One body and a picture per level for the whole group.
func _merge(g: Group, key: String) -> void:
	g.node = StaticBody3D.new()
	for level in 4:
		var mine := g.parts.filter(func(p): return p.level == level)
		if mine.is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = MeshUtil.cached("metro_%s_%d" % [key, level], func(st: SurfaceTool):
			for p in mine:
				p.draw.call(st))
		mi.material_override = _mat()
		mi.set_meta("level", level)
		mi.visible = level == 3
		if level < 3:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.node.add_child(mi)
		g.pics.append(mi)
	for p in g.parts:
		_shapes(g.node, p, Vector3.ZERO)
	g.node.position = g.pos
	add_child(g.node)

static func _shapes(b: Node3D, p: Part, off: Vector3) -> void:
	for q in p.boxes:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = q[0]
		cs.shape = bs
		cs.transform = Transform3D(q[2] if q.size() > 2 else Basis.IDENTITY, q[1] - off)
		b.add_child(cs)

func _signs(h: Hall) -> void:
	var say := func(text: String, at: Vector3, turn: float, size: float, col: Color, level: int):
		var l := Label3D.new()
		l.text = text
		l.font_size = 72
		l.pixel_size = size / 72.0
		l.outline_size = 0
		l.modulate = col
		l.double_sided = false
		l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		l.visible = level == 3
		add_child(l)
		l.position = Vector3(0, 0, h.z) + at
		l.rotation.y = turn
		h.labels.append([l, level])
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		for z: float in [-20.0, 0.0, 20.0]:
			say.call(h.name, Vector3(s * (HALF - 0.06), PLATFORM + 1.75, z), -s * PI * 0.5, 0.42, Color.WHITE, 2)
		say.call(h.name, Vector3(s * 24.95, 2.75, h.exit - h.z), s * PI * 0.5, 0.42, Color.WHITE, 3)
		for b in range(9, BAYS):
			var kind: Array = SHOPS[(b * 2 + i * 5) % SHOPS.size()]
			say.call(kind[0], Vector3(s * 4.11, HALL + 2.77, -27.5 + b * BAY), -s * PI * 0.5, 0.42, Color(1.0, 0.98, 0.92), 1)
	say.call("TO THE TRAINS", Vector3(0, HALL + 2.75, -1.21), 0.0, 0.36, YELLOW, 1)
	say.call("EXIT · SHOPS", Vector3(0, HALL + 2.75, -1.39), PI, 0.36, YELLOW, 1)
	for z: float in [-20.0, -2.0, 18.0]:
		for level in [1, 2]:
			var o := OmniLight3D.new()
			o.light_color = Color(1.0, 0.93, 0.80)
			o.light_energy = 1.6
			o.omni_range = 12.0
			o.visible = false
			o.set_meta("level", level)
			add_child(o)
			o.position = Vector3(0, (ROOF if level == 1 else HALL) - 1.4, h.z + z)
			h.lights.append(o)
	# the sliding doors in the glass wall: one node for all that move the same way
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		for w: float in [-1.0, 1.0]:
			var mi := MeshInstance3D.new()
			mi.mesh = MeshUtil.cached("metro_gate_%d_%d" % [s, w], func(st: SurfaceTool):
				for c in Subway.CARS:
					for d: float in Subway.DOORS:
						MeshUtil.add_box(st, Vector3(s * 3.44, PLATFORM + 1.05, (c - 1.5) * (Subway.CAR_L + Subway.GAP) + d + w * 0.36), Vector3(0.05, 2.1, 0.7), GLASS.lightened(0.25)))
			mi.material_override = MeshUtil.indoor_material()
			mi.visible = false
			add_child(mi)
			mi.position.z = h.z
			h.gates.append([mi, i, w])

# ---------------------------------------------------------------- what is to be seen

func _physics_process(_dt: float) -> void:
	_tick += 1
	for d in 2:
		for k in halls.size():
			var s := _stop(d, k)
			if s.train and (not s.train.standing or not s.train.running or (s.train.time > Subway.DWELL and s.train.open < 1.0)):
				s.train = null
	for h in halls:
		if not h.shown:
			continue
		for g in h.gates:
			var t: Railway.Train = null
			for q in lines[g[1]].trains:
				if q.standing and _stop(g[1], q.next).hall == h:
					t = q
			g[0].position.z = h.z + g[2] * 0.62 * (t.open if t else 0.0)
	if _tick % 10 == 0:
		refresh()

## Draws the stations and trains one can look into.
func refresh() -> void:
	for h in halls:
		var near := Vector2(focus.x, focus.z - h.z - 15.0).length() < VIEW + 60.0
		var show_it := near and (h.breached or (peel > 0 and h.z == _cut_z))
		if show_it != h.shown or peel != h.get_meta("peel", 0):
			if h.shown and not show_it:
				closed.emit(h)
			h.shown = show_it
			h.set_meta("peel", peel)
			for g in h.groups:
				for m in g.pics:
					m.visible = m.get_meta("level") == 3 or _seen(h, m.get_meta("level"))
				for p in g.parts:
					if p.body and is_instance_valid(p.body) and p.body.freeze:
						p.body.visible = p.level == 3 or _seen(h, p.level)
			for l in h.labels:
				l[0].visible = (l[1] == 3 or _seen(h, l[1])) and is_instance_valid(l[0]) and not l[0].has_meta("gone")
			for g in h.gates:
				g[0].visible = _seen(h, 2) and not h.breached
			_light(h)
	for l in lines:
		for t in l.trains:
			for c in t.cars:
				c.visible = not t.running or l.open_near(c.global_position, 90.0) or halls.any(func(h): return h.shown and absf(c.global_position.z - h.z) < 45.0)

func _seen(h: Hall, level: int) -> bool:
	return h.shown and level >= peel - 1

func _light(h: Hall) -> void:
	for o in h.lights:
		o.visible = on and _seen(h, o.get_meta("level")) and not o.has_meta("gone")

## The cut through the street: half width, z from, z to (nothing while the street is on).
func cut() -> Vector4:
	return Vector4(8.68, _cut_z - 30.6, _cut_z + 60.6, 0.0) if peel > 0 else Vector4.ZERO

var _cut_z := 0.0
var _pit: MeshInstance3D
var _away: Array = []            # lamps and trees that stand on the street that was taken off

func look(at: Vector3, scenery: Scenery, utilities: Utilities) -> void:
	var h: Hall = halls.reduce(func(a, b): return a if absf(a.z + 15.0 - at.z) <= absf(b.z + 15.0 - at.z) else b)
	_cut_z = h.z
	for i in _away:
		if i.body == null:
			scenery._draw(i, true)
	_away.clear()
	if _pit:
		_pit.queue_free()
		_pit = null
	if peel > 0:
		var c := cut()
		for i in scenery.near(Vector3(0, 0, _cut_z + 15.0), 50.0):
			if absf(i.at.x) < c.x and i.at.z > c.y and i.at.z < c.z and i.body == null:
				_away.append(i)
				scenery._draw(i, false)
		for k in utilities.near(Vector3(0, 0, _cut_z + 15.0), 46.0):
			if absf(utilities.segs[k].pos.x) < 11.0:
				utilities.reveal(utilities.segs[k], true)
		_pit = MeshInstance3D.new()      # the sides of the cut, painted by the ground shader
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var x := c.x + 0.02
		var y := BED - 0.9
		for q in [[Vector3(-x, 0, c.z), Vector3(-x, 0, c.y), Vector3.RIGHT], [Vector3(x, 0, c.y), Vector3(x, 0, c.z), Vector3.LEFT],
				[Vector3(-x, 0, c.y - 0.02), Vector3(x, 0, c.y - 0.02), Vector3.BACK], [Vector3(x, 0, c.z + 0.02), Vector3(-x, 0, c.z + 0.02), Vector3.FORWARD]]:
			var a: Vector3 = q[0]
			var b: Vector3 = q[1]
			var down := Vector3(0, y, 0)
			for v: Vector3 in [a, b, b + down, a, b + down, a + down]:
				st.set_normal(q[2])
				st.add_vertex(v)
		_pit.mesh = st.commit()
		_pit.material_override = ground
		_pit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_pit)
	refresh()

# ---------------------------------------------------------------- breaking it

func track_ok(z: float) -> bool:      # both tracks
	return lines[0].track_ok(z) and lines[1].track_ok(-z)

func _track_ok(p: Vector3) -> bool:
	for h in halls:
		var b := floori((p.z - h.z + 30.0) / BAY)
		if b >= 0 and b < HALL_BAYS:
			var side := 0 if p.x < 0.0 else 2
			return not h.groups[b].parts.any(func(q): return q.gone and q.name in ["base", "floor%d" % side, "low%d" % (side / 2)])
	return true

## Is there an open hole down to the metro near `c`?
func open_near(c: Vector3, r: float) -> bool:
	return lines.any(func(l): return l.open_near(c, r)) or halls.any(func(h): return h.breached and Vector2(c.x, c.z - h.z - 15.0).length() < r + 40.0)

func blast(c: Vector3, r: float) -> Array[RigidBody3D]:
	var out: Array[RigidBody3D] = []
	for l in lines:
		out.append_array(l.blast(c, r))
	for h in halls:
		if absf(c.z - h.z - 15.0) > 48.0 + r or absf(c.x) > 27.0 + r:
			continue
		for g in h.groups:
			var reach: float = absf(c.z - g.pos.z) if g.bay < 100 else Vector2(absf(c.x) - 17.0, c.z - g.pos.z).length() - 6.0
			if reach > r + 5.0 or (g.bay < 100 and absf(c.x) > r + HALF + 1.0) or (g.bay >= 100 and signf(c.x) != signf(g.parts[0].at.x) and absf(c.x) > 4.0):
				continue
			_split(g)
			for p in g.parts:
				if p.gone:
					continue
				var d := INF
				for q in p.boxes:      # to the nearest point of it, seen in the shape of the hole
					var half: Vector3 = q[0] * 0.5
					var off: Vector3 = c - g.pos - q[1]
					var n := off.clamp(-half, half)
					var v := off - n
					v.y /= DigTerrain.DEPTH
					d = minf(d, v.length())
				if d < r * (0.86 if p.level == 0 or p.level == 3 else 0.95) - (0.0 if p.level != 3 else 0.6):
					_shatter(g, p, c, r, out)
		_settle(h, c)
	refresh()
	return out

## A bay becomes separate pieces.
func _split(g: Group) -> void:
	if g.split:
		return
	g.split = true
	for p in g.parts:
		p.body = RigidBody3D.new()
		p.body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		p.body.freeze = true
		p.body.mass = p.mass
		var mi := MeshInstance3D.new()
		mi.mesh = MeshUtil.cached(p.key, p.draw)
		mi.material_override = _mat()
		mi.position = -p.at
		p.body.add_child(mi)
		_shapes(p.body, p, p.at)
		add_child(p.body)
		p.body.position = g.pos + p.at
		p.body.visible = p.level == 3 or _seen(g.st, p.level)
		p.body.reset_physics_interpolation()
	g.node.queue_free()
	g.node.process_mode = Node.PROCESS_MODE_DISABLED
	g.pics.clear()

func _open(g: Group, p: Part) -> void:
	p.gone = true
	var h := g.st
	if p.level < 3 and not h.breached:
		h.breached = true
		for s in stops:
			if s.hall == h:
				s.train = null
	if g.bay >= 100:
		h.breached = true
	for l in h.labels:           # a sign goes with the wall it was on
		if absf(l[0].position.z - g.pos.z) < 2.6 and l[1] == p.level and Vector2(l[0].position.x - p.at.x, (l[0].position.y - p.at.y)).length() < 2.6:
			l[0].set_meta("gone", true)
			l[0].visible = false
	if p.name.begins_with("roof") or p.name.begins_with("floor"):
		for o in h.lights:
			if o.get_meta("level") == (1 if p.level == 0 else 2) and absf(o.position.z - g.pos.z) < 3.0:
				o.set_meta("gone", true)

func _shatter(g: Group, p: Part, c: Vector3, r: float, out: Array[RigidBody3D]) -> void:
	_open(g, p)
	var n := 0
	for q in p.boxes:
		var size: Vector3 = q[0]
		var long := size.max_axis_index()
		var cut := clampi(roundi(size[long] / 1.9), 1, 3 if size.length() > 4.0 else 2)
		if n + cut > 5 and n > 0:
			break
		n += cut
		var s := size
		s[long] = size[long] / cut - 0.05
		s = s.max(Vector3.ONE * 0.12)
		var col := CONC if p.name.begins_with("roof") or p.name in ["base", "cover", "passage", "flight"] else (FLOOR if p.name.begins_with("floor") or p.name == "deck" else (GLASS if p.name in ["screen", "canopy"] else TILE))
		for k in cut:
			var b := RigidBody3D.new()
			b.mass = clampf(s.x * s.y * s.z * 2.0, 0.5, 9.0)
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = s
			cs.shape = bs
			b.add_child(cs)
			var mi := MeshInstance3D.new()
			mi.mesh = MeshUtil.cached("metro_bit_%s_%s" % [s.snappedf(0.05), col.to_html()], func(st: SurfaceTool):
				MeshUtil.add_box(st, Vector3.ZERO, s, col)
				if s.x * s.y * s.z > 0.5:
					for e in 3:      # steel bars stick out of the broken edges
						var along := Vector3.ZERO
						along[long] = s[long] + 0.6
						along[(long + 1) % 3] = 0.05
						along[(long + 2) % 3] = 0.05
						var o := Vector3.ZERO
						o[(long + 1) % 3] = (e - 1) * s[(long + 1) % 3] * 0.3
						MeshUtil.add_box(st, o, along, Color(0.42, 0.26, 0.18)))
			b.add_child(mi)
			add_child(b)
			var off := Vector3.ZERO
			off[long] = ((k + 0.5) / cut - 0.5) * size[long]
			var turn: Basis = q[2] if q.size() > 2 else Basis.IDENTITY
			b.global_transform = Transform3D(turn, g.pos + q[1] + turn * off)
			var dir := b.global_position - c
			var f := clampf(1.3 - dir.length() / r, 0.15, 1.0)
			b.linear_velocity = (dir.normalized() + Vector3(0, 0.3, 0)) * f * (3.0 + r * 0.5)
			b.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3)) * f
			out.append(b)
	p.body.queue_free()
	p.body = null

## [station, bay, what is missing in it]
func resume(list: Array) -> void:
	for q: Array in list:
		var g := halls[q[0]].groups[q[1]]
		_split(g)
		for i in q[2]:
			_open(g, g.parts[i])
			g.parts[i].body.queue_free()
			g.parts[i].body = null
	refresh()

## Whatever has lost what it rested on comes down, and then what rested on that.
func _settle(h: Hall, c: Vector3) -> void:
	var again := true
	var fell := 0
	while again:
		again = false
		for g in h.groups:
			if not g.split:
				continue
			for p in g.parts:
				if p.gone or p.on.is_empty():
					continue
				var held := 0
				for n: String in p.on:
					var q := g.find(n)
					if q == null or not q.gone:
						held += 1
				if held >= mini(p.need, p.on.size()):
					continue
				_open(g, p)
				p.body.freeze = false
				p.body.visible = true
				p.body.angular_velocity = Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4))
				fell += 1
				again = true
	if fell > 0:
		collapsed.emit(Vector3(clampf(c.x, -8, 8), HALL, c.z))
		for l in lines:
			for t in l.trains:
				if t.running and t.standing and not _track_ok(t.cars[1].global_position):
					l.derail(t)

## Is there still a floor under somebody at `p` in a station?
func holds(p: Vector3) -> bool:
	for h in halls:
		if not h.breached or p.z < h.z - 31.0 or p.z > h.z + 61.0 or absf(p.x) > 26.0:
			continue
		for g in h.groups:
			if not g.split:
				continue
			if g.bay >= 100:
				if signf(p.x) == signf(g.parts[0].at.x) and absf(p.x) > 9.0 and absf(p.z - g.pos.z) < 2.0:
					for q in g.parts:
						if q.gone and q.name in ["flight", "passage"] and absf(q.boxes[0][1].x - p.x) < q.boxes[0][0].x * 0.5:
							return false
			elif absf(p.z - g.pos.z) <= BAY * 0.5 and absf(p.x) < HALF + 0.5:
				var third := clampi(floori((p.x + HALF) / (HALF * 2.0 / 3.0)), 0, 2)
				var need: Array = ["floor%d" % third] if p.y > HALL - 0.3 else (["deck"] if p.y < PLATFORM + 0.3 else ["stairs"])
				for q in g.parts:
					if q.gone and q.name in need:
						return false
	return true
