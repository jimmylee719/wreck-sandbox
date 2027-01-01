class_name Railway
extends Node3D
## The elevated railway (C14): a loop on concrete pillars, north over one street, along the beach, south over
## another street and back along the other beach. Six stations, four trains that keep to a timetable.
## A beam between two pillars lies loose on both: lose a pillar, or a piece of the beam, and it comes down with
## everything on it. Drivers only see a gap when they are close; after a while word gets round and they stop.

signal opened(train: Train, st: Station)       # doors open at a platform
signal derailed(train: Train)
signal fell(pos: Vector3, size: float)         # part of the line came down
signal passing(train: Train)                   # about to go by where the player looks
signal chime(pos: Vector3)

const X := City.BLOCK            # the streets it runs over: -X and X
const TOP := 8.0                 # top of the deck
const CURVE := 28.0
const SIDE := City.EDGE * 2.0
const CAP := (X - CURVE) * 2.0 + PI * CURVE
const LOOP := (SIDE + CAP) * 2.0
const CARS := 3
const CAR_L := 11.0
const GAP := 0.4
const LEN := CAR_L * CARS + GAP * (CARS - 1)
const TRAINS := 4
const VMAX := 16.0
const VCURVE := 9.0
const ACC := 1.3
const BRAKE := 1.5
const DWELL := 10.0
const SEATS := 24
const SIGHT := 45.0              # how far ahead a driver sees that the line is broken
const NEWS := 10.0               # seconds until everybody knows
const NAMES := ["EAST PARK", "DOWNTOWN", "NORTH BEACH", "MARKET", "WEST SIDE", "SOUTH BEACH"]

const CONC := Color(0.85, 0.83, 0.79)
const CONC_DARK := Color(0.66, 0.65, 0.63)
const TEAL := Color(0.10, 0.55, 0.60)
const YELLOW := Color(0.98, 0.78, 0.20)
const CORAL := Color(0.92, 0.44, 0.32)
const STEEL := Color(0.45, 0.47, 0.50)
const GLASS := Color(0.64, 0.82, 0.87)

class Pillar:
	var s := 0.0
	var pos := Vector3.ZERO      # its foot
	var body: RigidBody3D        # null once it is down
	var hp := 260.0
class Seg:                       # a stretch of deck (with platform and roof at a station)
	var s0 := 0.0
	var s1 := 0.0
	var span := 0
	var x := Transform3D.IDENTITY
	var parts: Array = []
	var body: RigidBody3D
	var hp := 180.0
	var st: Station
class Station:
	var name := ""
	var index := 0
	var s := 0.0                 # its middle
	var x := Transform3D.IDENTITY
	var segs: Array[Seg] = []
	var stair: RigidBody3D
	var street := true
	var on := true               # has electricity
	var train: Train             # standing here with its doors open
	var waiting := 0
	var boards: Array[Label3D] = []
	var signs: Array[Label3D] = []
	var light: OmniLight3D
	var leaves: Array = []       # doors in the screen: [node, way it slides]
	var line: Node3D             # the network it belongs to: this one or the metro
	func whole() -> bool:
		return segs.all(func(g): return g.body != null)
	func usable() -> bool:
		return stair != null and whole()
	func spot(v: Vector3) -> Vector3:      # x to the right of the track, y above the ground, z backwards
		return x * (v - Vector3(0, TOP, 0))
	func gate() -> Vector3:      # where one turns off the pavement
		return spot(Vector3(7.3, 0, 19.0)) if street else spot(Vector3(-20.7, 0, 7.3))
	func way_up() -> Array[Vector3]:
		var out: Array[Vector3] = []
		if not street:
			out.append(spot(Vector3(-4.0, 0, 10.0)))
			out.append(spot(Vector3(5.0, 0, 19.0)))
		out.append_array(_steps(6.75))
		return out
	func _steps(x0: float) -> Array[Vector3]:
		return [spot(Vector3(7.15, 0, 18.7)), spot(Vector3(7.15, 0, 17.0)), spot(Vector3(x0, 0, 16.4)), spot(Vector3(x0, TOP + 1.0, 2.0)),
			spot(Vector3(x0, TOP + 1.0, 1.1)), spot(Vector3(5.4, TOP + 1.0, 1.1))] as Array[Vector3]
	func way_out() -> Array[Vector3]:      # up on the escalator, down the stairs
		var out := _steps(7.55)
		out.reverse()
		if not street:
			out.append(spot(Vector3(5.0, 0, 19.0)))
			out.append(spot(Vector3(-4.0, 0, 10.0)))
		return out
	## The way out for somebody who is already on the way, at `p`.
	func escape(p: Vector3) -> Array[Vector3]:
		var way := way_out()
		var best := 0
		for i in way.size() - 1:
			if way[i].distance_to(p) + way[i + 1].distance_to(p) - way[i].distance_to(way[i + 1]) < way[best].distance_to(p) + way[best + 1].distance_to(p) - way[best].distance_to(way[best + 1]):
				best = i
		return way.slice(best + 1)
	func place() -> Vector3:     # somewhere to wait
		return spot(Vector3(randf_range(3.2, 5.2), TOP + 1.0, randf_range(-15.0, 15.0)))
	func door_near(p: Vector3) -> Array[Vector3]:      # the last steps into the train
		var z := (x.affine_inverse() * p).z
		var door := INF
		for i in CARS:
			for k: float in [-3.0, 3.0]:
				var a := (i - 1) * (CAR_L + GAP) + k
				if absf(a - z) < absf(door - z):
					door = a
		return [spot(Vector3(2.9, TOP + 1.0, door + randf_range(-0.4, 0.4))), spot(Vector3(1.0, TOP + 1.0, door))] as Array[Vector3]
	func from_train() -> Array[Vector3]:      # the first steps out of it
		var door := (randi_range(0, 2) - 1) * (CAR_L + GAP) + (3.0 if randf() < 0.5 else -3.0)
		return [spot(Vector3(1.1, TOP + 1.0, door)), spot(Vector3(randf_range(3.4, 5.0), TOP + 1.0, door))] as Array[Vector3]
	func to_train() -> Vector3:
		return -x.basis.x
	func at_street(y: float) -> bool:
		return y < 0.4
	func fallen(p: Vector3) -> bool:      # has the floor gone from under somebody there?
		return (stair == null) if p.y < TOP + 0.9 else not whole()
	func far(p: Vector3) -> float:
		return x.origin.distance_to(p)
	func room() -> int:          # so many may turn up out of nowhere
		return 12
class Train:
	var index := 0
	var cars: Array[RigidBody3D] = []
	var doors: Array = []        # [node, z closed, way it slides]
	var s := 0.0                 # its front
	var v := 0.0
	var next := 0                # the station it is going to or standing at
	var standing := false
	var time := 0.0              # standing for so long
	var due := 0.0               # departs then
	var open := 0.0
	var boarding := 0            # people on their way to a door
	var running := true
	var on := true
	var beam: SpotLight3D
	func late(clock: float) -> float:
		return maxf(clock - due, 0.0) if standing else 0.0

var pillars: Array[Pillar] = []
var segs: Array[Seg] = []        # in order along the line
var stations: Array[Station] = []
var trains: Array[Train] = []
var loose: Array[RigidBody3D] = []
var focus := Vector3.ZERO
var clock := 0.0
var service := true              # false after the last train: they stand in the stations until morning
var broken := false
var buildings: Buildings
var traffic: Traffic
var power := [true, true]        # east half, west half
var _news := 0.0
var _beams: Array = []           # falling beams: [body, [seg...], velocity a tick ago, age]
var _dep: Array[float] = []      # timetable: departure from each station within a cycle
var _cycle := 1.0
var _bins := PackedInt32Array()
var _tick := 0

# ---------------------------------------------------------------- the line

## Place and direction (-Z) of the middle of the deck `s` metres along the line. +X is the outside of the loop.
static func at(s: float) -> Transform3D:
	s = fposmod(s, LOOP)
	var half := s >= SIDE + CAP
	if half:
		s -= SIDE + CAP
	var p := Vector3(X, 0, City.EDGE - s)
	var h := 0.0
	var u := s - SIDE
	const Q := PI * 0.5 * CURVE
	if u > 0.0:
		if u < Q:
			h = u / CURVE
			p = Vector3(X - CURVE + cos(h) * CURVE, 0, -City.EDGE - sin(h) * CURVE)
		elif u < CAP - Q:
			h = PI * 0.5
			p = Vector3(X - CURVE - (u - Q), 0, -City.EDGE - CURVE)
		else:
			h = PI * 0.5 + (u - CAP + Q) / CURVE
			p = Vector3(-(X - CURVE) + cos(h) * CURVE, 0, -City.EDGE - sin(h) * CURVE)
	if half:
		p = Vector3(-p.x, 0, -p.z)
		h += PI
	p.y = TOP
	return Transform3D(Basis(Vector3.UP, h), p)

static func curved(s: float) -> bool:
	s = fposmod(s, SIDE + CAP) - SIDE
	const Q := PI * 0.5 * CURVE
	return s > 0.0 and (s < Q or s > CAP - Q)

static func _to_curve(s: float) -> float:
	s = fposmod(s, SIDE + CAP)
	return SIDE - s if s < SIDE else maxf(SIDE + CAP - PI * 0.5 * CURVE - s, 0.0)

static func plan_pillars() -> Array[float]:
	var out: Array[float] = []
	for half in 2:
		var o := half * (SIDE + CAP)
		for k in City.R * 2:
			for u: float in [17.0, 34.0, 51.0]:
				out.append(o + k * City.BLOCK + u)
		for u: float in [-71.0, -52.5, -34.0, -17.0, 0.0, 17.0, 34.0, 52.5, 71.0]:
			out.append(o + SIDE + CAP * 0.5 + u)
	return out

static func plan_stops() -> Array[float]:
	var out: Array[float] = []
	for half in 2:
		var o := half * (SIDE + CAP)
		out.append_array([o + 170.0, o + 374.0, o + SIDE + CAP * 0.5])
	return out

## Does something of the line stand on the ground here? (pillars and stairs)
static var _solid: Array = []    # [inverse transform, half size]
static func blocked(x: float, z: float, margin := 0.0) -> bool:
	if _solid.is_empty():
		for s in plan_pillars():
			_solid.append([at(s).affine_inverse(), Vector2(0.8, 0.8)])
		for s in plan_stops():
			_solid.append([(at(s) * Transform3D(Basis.IDENTITY, Vector3(7.15, 0, 8.6))).affine_inverse(), Vector2(0.95, 10.1)])
	if absf(absf(x) - X) > 12.0 and absf(z) < City.EDGE:
		return false
	for a in _solid:
		var p: Vector3 = a[0] * Vector3(x, TOP, z)
		if absf(p.x) < a[1].x + margin and absf(p.z) < a[1].y + margin:
			return true
	return false

## Walkers keep to the wall side of the stairs that come down on their pavement.
static func sidestep(p: Vector3, own: float) -> Vector3:
	var side := signf(p.x)
	var off := absf(p.x) - X
	if off < 5.0 or off > 9.2:
		return p
	for zc: float in [102.0, -102.0]:      # the stairs come down against the direction of travel
		var z := (p.z - zc) * side
		var w := smoothstep(-6.0, -2.0, z) * (1.0 - smoothstep(18.8, 22.5, z))
		if w > 0.0:
			p.x = side * (X + maxf(off, lerpf(5.5, 8.3 + own, w)))
	return p

func setup() -> void:
	var ps := plan_pillars()
	var stops := plan_stops()
	for k in stops.size():
		var st := Station.new()
		st.line = self
		st.name = NAMES[k]
		st.index = k
		st.s = stops[k]
		st.x = at(st.s)
		st.street = k % 3 != 2
		stations.append(st)
	for i in ps.size():
		var p := Pillar.new()
		p.s = ps[i]
		var x := at(p.s)
		p.pos = Vector3(x.origin.x, 0, x.origin.z)
		p.body = _assemble([[_pillar_part(), Transform3D.IDENTITY]], x, true)
		p.body.set_meta("rail", p)
		pillars.append(p)
	for i in ps.size():
		var from := ps[i]
		var to := ps[(i + 1) % ps.size()] + (LOOP if i == ps.size() - 1 else 0.0)
		var n := ceili((to - from) / 5.7)
		for k in n:
			var g := Seg.new()
			g.s0 = lerpf(from, to, float(k) / n)
			g.s1 = lerpf(from, to, float(k + 1) / n)
			g.span = i
			var a := at(g.s0).origin
			var b := at(g.s1).origin
			var mid := (g.s0 + g.s1) * 0.5
			g.x = Transform3D(Basis.looking_at(b - a), (a + b) * 0.5)
			var long := snappedf(a.distance_to(b) + (0.12 if curved(mid) else 0.0), 0.01)
			for st in stations:
				if absf(mid - st.s) < 17.0:
					g.st = st
					st.segs.append(g)
			g.parts = [_deck_part(long, g.st != null)]
			if g.st:
				var z := g.st.s - mid
				g.parts.append(_platform_part(long, z > 0.0 and z < 5.0, snappedf(z, 0.01)))
				g.parts.append(_roof_part(long))
			g.body = _assemble(g.parts.map(func(q): return [q, Transform3D.IDENTITY]), g.x, true)
			g.body.set_meta("rail", g)
			segs.append(g)
	_bins.resize(ceili(LOOP / 2.0) + 1)
	for i in segs.size():
		for b in range(floori(segs[i].s0 / 2.0), ceili(segs[i].s1 / 2.0)):
			_bins[posmod(b, ceili(LOOP / 2.0))] = i
	for st in stations:
		_furnish(st)
	_timetable()

# ---------------------------------------------------------------- shapes
# a part: [mesh, [[size, middle]...], mass]

func _assemble(parts: Array, x: Transform3D, fixed: bool) -> RigidBody3D:
	var b := RigidBody3D.new()
	b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	b.freeze = fixed
	b.mass = 0.0001
	for q in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = q[0][0]
		mi.transform = q[1]
		b.add_child(mi)
		b.mass += q[0][2]
		for s in q[0][1]:
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = s[0]
			cs.shape = bs
			cs.transform = q[1] * (s[1] if s[1] is Transform3D else Transform3D(Basis.IDENTITY, s[1]))
			b.add_child(cs)
	add_child(b)
	b.global_transform = x
	b.reset_physics_interpolation()
	return b

static func _pillar_part() -> Array:
	return [MeshUtil.cached("rail_pillar", func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, -TOP + 2.6, 0), Vector3(1.1, 5.6, 1.1), CONC)
		MeshUtil.add_box(st, Vector3(0, -TOP + 0.35, 0), Vector3(1.4, 0.7, 1.4), CONC_DARK)
		MeshUtil.add_box(st, Vector3(0, -TOP + 5.75, 0), Vector3(2.4, 0.7, 1.3), CONC)
		MeshUtil.add_box(st, Vector3(0, -TOP + 6.42, 0), Vector3(3.7, 0.7, 1.5), CONC)
		MeshUtil.add_box(st, Vector3(0, -TOP - 1.4, 0), Vector3(1.9, 2.8, 1.9), CONC_DARK)),      # its foot in the ground
		[[Vector3(1.1, 6.0, 1.1), Vector3(0, -TOP + 3.0, 0)], [Vector3(3.7, 0.7, 1.5), Vector3(0, -TOP + 6.42, 0)]], 40.0]

static func _deck_part(long: float, station: bool) -> Array:
	var boxes := [[Vector3(4.4, 0.35, long), Vector3(0, -0.175, 0)], [Vector3(2.2, 0.8, long), Vector3(0, -0.75, 0)],
		[Vector3(0.16, 0.75, long), Vector3(-2.12, 0.375, 0)]]
	if not station:
		boxes.append([Vector3(0.16, 0.75, long), Vector3(2.12, 0.375, 0)])
	return [MeshUtil.cached("rail_deck_%.2f_%s" % [long, station], func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, -0.175, 0), Vector3(4.4, 0.35, long), CONC)
		MeshUtil.add_box(st, Vector3(0, -0.75, 0), Vector3(2.2, 0.8, long), CONC_DARK)
		for x: float in ([-2.12] if station else [-2.12, 2.12]):
			MeshUtil.add_box(st, Vector3(x, 0.3, 0), Vector3(0.16, 0.6, long), CONC)
			MeshUtil.add_box(st, Vector3(x, 0.67, 0), Vector3(0.2, 0.14, long), TEAL)
		for x: float in [-0.72, 0.72]:
			MeshUtil.add_box(st, Vector3(x, 0.2, 0), Vector3(0.12, 0.16, long), STEEL)
		for k in 5:
			MeshUtil.add_box(st, Vector3(0, 0.05, (k - 2) * long / 5.0), Vector3(2.2, 0.12, 0.35), Color(0.36, 0.33, 0.31))), boxes, 30.0]

## `at`: how far behind the middle of the station this piece is.
static func _platform_part(long: float, gate: bool, at: float) -> Array:
	var boxes := [[Vector3(4.4, 0.35, long), Vector3(4.2, 0.825, 0)]]
	var glass := []              # the screen along the edge, with a gap at every door of the train
	var from := -long * 0.5
	for i in CARS:
		for k: float in [-3.0, 3.0]:
			var door := (i - 1) * (CAR_L + GAP) + k - at
			if door > -long * 0.5 - 0.9 and door < long * 0.5 + 0.9:
				if door - 0.9 - from > 0.05:
					glass.append([Vector3(0.1, 1.35, door - 0.9 - from), Vector3(2.1, 1.675, (door - 0.9 + from) * 0.5)])
				from = door + 0.9
	if long * 0.5 - from > 0.05:
		glass.append([Vector3(0.1, 1.35, long * 0.5 - from), Vector3(2.1, 1.675, (long * 0.5 + from) * 0.5)])
	boxes.append_array(glass)
	if not gate:
		boxes.append([Vector3(0.12, 1.1, long), Vector3(6.34, 1.55, 0)])
	return [MeshUtil.cached("rail_platform_%.2f_%s_%.1f" % [long, gate, at], func(st: SurfaceTool):
		for q in glass:
			MeshUtil.add_box(st, q[1], Vector3(0.05, 1.2, q[0].z), GLASS)
			MeshUtil.add_box(st, q[1] + Vector3(0, -0.52, 0), Vector3(0.1, 0.3, q[0].z), TEAL)
			MeshUtil.add_box(st, q[1] + Vector3(0, 0.64, 0), Vector3(0.12, 0.08, q[0].z), STEEL.lightened(0.4))
			for w: float in [-0.5, 0.5]:
				MeshUtil.add_box(st, q[1] + Vector3(0, 0, w * (q[0].z - 0.08)), Vector3(0.14, 1.35, 0.08), STEEL.lightened(0.4))
		for k in roundi(long / 0.36):      # paving one can feel
			for d: float in [-0.1, 0.1]:
				MeshUtil.add_box(st, Vector3(2.62 + d, 1.04, (k + 0.5) * 0.36 - long * 0.5), Vector3(0.08, 0.03, 0.08), YELLOW.darkened(0.2))
		MeshUtil.add_box(st, Vector3(4.2, 0.825, 0), Vector3(4.4, 0.35, long), CONC)
		MeshUtil.add_box(st, Vector3(2.62, 1.01, 0), Vector3(0.42, 0.04, long), YELLOW)
		MeshUtil.add_box(st, Vector3(4.0, 0.2, 0), Vector3(3.6, 0.9, 0.5), CONC_DARK)      # bracket
		if not gate:
			for y: float in [1.35, 1.75, 2.1]:
				MeshUtil.add_box(st, Vector3(6.34, y, 0), Vector3(0.07, 0.07, long), TEAL)
			for k in 3:
				MeshUtil.add_box(st, Vector3(6.34, 1.55, (k - 1) * long / 3.0), Vector3(0.09, 1.1, 0.09), TEAL)
			if absf(at) > 9.0:       # map of the line
				MeshUtil.add_box(st, Vector3(6.2, 2.3, 1.95), Vector3(0.12, 1.5, 1.4), Color(0.95, 0.95, 0.92))
				MeshUtil.add_box(st, Vector3(6.13, 2.35, 1.95), Vector3(0.02, 0.8, 1.0), TEAL)
				MeshUtil.add_box(st, Vector3(6.12, 2.35, 1.95), Vector3(0.02, 0.66, 0.86), Color(0.95, 0.95, 0.92))
				for q in [[0.38, 0.0], [-0.38, 0.0], [0.0, 0.48], [0.0, -0.48], [0.38, 0.4], [-0.38, -0.4]]:
					MeshUtil.add_box(st, Vector3(6.1, 2.35 + q[0], 1.95 + q[1]), Vector3(0.02, 0.13, 0.13), CORAL)
			MeshUtil.add_box(st, Vector3(5.9, 1.45, 0), Vector3(0.5, 0.1, 2.2), Color(0.72, 0.50, 0.30))
			MeshUtil.add_box(st, Vector3(5.9, 1.2, 0), Vector3(0.3, 0.4, 1.8), STEEL)), boxes, 14.0]

static func _roof_part(long: float) -> Array:
	return [MeshUtil.cached("rail_roof_%.2f" % long, func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(4.2, 4.55, 0), Vector3(5.0, 0.22, long), CORAL)
		MeshUtil.add_box(st, Vector3(4.2, 4.72, 0), Vector3(3.4, 0.16, long), CORAL.lightened(0.15))
		for x: float in [1.72, 6.68]:
			MeshUtil.add_box(st, Vector3(x, 4.5, 0), Vector3(0.1, 0.62, long), Color(0.95, 0.94, 0.90))
		MeshUtil.add_box(st, Vector3(4.2, 4.4, 0), Vector3(0.35, 0.08, long * 0.6), Color(1.0, 0.96, 0.85, 0.0))
		MeshUtil.add_box(st, Vector3(6.1, 2.75, -long * 0.42), Vector3(0.18, 3.5, 0.18), STEEL)), [[Vector3(5.0, 0.4, long), Vector3(4.2, 4.6, 0)]], 6.0]

## Down from the platform to the ground, towards the back of the train.
static func _stair_part() -> Array:
	var h := TOP + 1.0
	var long := 14.4
	var tilt := Basis(Vector3.RIGHT, atan2(h, long))
	var mid := Vector3(7.15, 1.0 - h * 0.5, 2.0 + long * 0.5)
	var slope := Vector2(h, long).length()
	return [MeshUtil.cached("rail_stair", func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(7.15, 0.85, 1.15), Vector3(1.6, 0.3, 1.9), CONC)
		MeshUtil.add_box(st, mid + tilt * Vector3(0, -0.32, 0), Vector3(1.3, 0.3, slope), CONC_DARK, tilt)
		for k in 40:             # an escalator up and stairs down
			var at := Vector3(7.55, 1.0 - (k + 0.5) * h / 40.0 - 0.1, 2.0 + (k + 0.5) * long / 40.0)
			MeshUtil.add_box(st, at, Vector3(0.8, 0.2, long / 40.0 + 0.06), CONC)
			MeshUtil.add_box(st, at + Vector3(-0.8, 0, 0), Vector3(0.8, 0.2, long / 40.0 + 0.06), Color(0.27, 0.29, 0.32))
			MeshUtil.add_box(st, at + Vector3(-0.8, 0.09, long / 80.0), Vector3(0.7, 0.04, 0.04), YELLOW)
		for x: float in [6.42, 7.12]:
			MeshUtil.add_box(st, Vector3(x, mid.y, mid.z) + tilt * Vector3(0, 0.36, 0), Vector3(0.05, 0.8, slope), GLASS, tilt)
			MeshUtil.add_box(st, Vector3(x, mid.y, mid.z) + tilt * Vector3(0, 0.8, 0), Vector3(0.12, 0.1, slope), Color(0.14, 0.15, 0.17), tilt)
		# ticket gates at the foot, under a small roof
		for x: float in [6.32, 7.15, 7.98]:
			MeshUtil.add_box(st, Vector3(x, -7.5, 17.75), Vector3(0.2, 1.0, 1.3), STEEL.lightened(0.45))
			MeshUtil.add_box(st, Vector3(x, -6.97, 17.75), Vector3(0.22, 0.06, 1.34), Color(0.14, 0.15, 0.17))
			MeshUtil.add_box(st, Vector3(x, -6.92, 18.1), Vector3(0.14, 0.04, 0.3), Color(0.25, 0.70, 0.95, 0.0))
		for x: float in [6.52, 6.95, 7.35, 7.78]:
			MeshUtil.add_box(st, Vector3(x, -7.35, 17.7), Vector3(0.18, 0.5, 0.05), CORAL)
		for x: float in [6.32, 7.98]:
			MeshUtil.add_box(st, Vector3(x, -6.7, 17.1), Vector3(0.12, 2.6, 0.12), STEEL)
		MeshUtil.add_box(st, Vector3(7.15, -5.35, 17.6), Vector3(2.0, 0.14, 2.4), CORAL)
		MeshUtil.add_box(st, Vector3(7.15, -5.62, 18.7), Vector3(1.9, 0.42, 0.14), TEAL)
		# the lift, a glass shaft next to the platform
		for x: float in [6.44, 7.86]:
			for z: float in [-1.5, -0.08]:
				MeshUtil.add_box(st, Vector3(x, -2.0, z), Vector3(0.14, 12.0, 0.14), STEEL)
		for y: float in [-5.0, -2.0, 1.0, 3.9]:
			MeshUtil.add_box(st, Vector3(7.15, y, -0.79), Vector3(1.6, 0.14, 1.6), STEEL)
		for x: float in [6.44, 7.86]:
			MeshUtil.add_box(st, Vector3(x, -1.9, -0.79), Vector3(0.05, 11.6, 1.3), GLASS)
		MeshUtil.add_box(st, Vector3(7.15, -1.9, -1.5), Vector3(1.3, 11.6, 0.05), GLASS)
		MeshUtil.add_box(st, Vector3(7.15, -6.75, -0.79), Vector3(1.2, 2.3, 1.2), Color(0.98, 0.92, 0.74, 0.25))      # the cabin
		MeshUtil.add_box(st, Vector3(7.15, 4.15, -0.79), Vector3(1.9, 0.3, 1.9), CORAL)
		for x: float in [7.94]:
			MeshUtil.add_box(st, Vector3(x, mid.y, mid.z) + tilt * Vector3(0, 0.85, 0), Vector3(0.08, 0.09, slope), TEAL, tilt)
			for k in 7:
				MeshUtil.add_box(st, Vector3(x, 1.5 - (k + 0.4) * h / 7.0, 2.0 + (k + 0.4) * long / 7.0), Vector3(0.07, 1.0, 0.07), TEAL)
		MeshUtil.add_box(st, Vector3(7.94, 1.95, 1.15), Vector3(0.08, 0.09, 1.9), TEAL)
		MeshUtil.add_box(st, Vector3(7.15, 1.95, 0.24), Vector3(1.6, 0.09, 0.08), TEAL)
		MeshUtil.add_box(st, Vector3(7.15, -3.6, 1.1), Vector3(0.4, 8.7, 0.4), CONC_DARK)),
		[[Vector3(1.6, 0.35, slope), Transform3D(tilt, mid + tilt * Vector3(0, -0.2, 0))], [Vector3(1.6, 0.3, 1.9), Vector3(7.15, 0.85, 1.15)], [Vector3(1.6, 12.0, 1.6), Vector3(7.15, -2.0, -0.79)], [Vector3(2.0, 0.4, 2.4), Vector3(7.15, -5.4, 17.6)]], 18.0]

func _furnish(st: Station) -> void:
	st.stair = _assemble([[_stair_part(), Transform3D.IDENTITY]], st.x, true)
	st.stair.set_meta("rail", st)
	var label := func(pos: Vector3, turn: float, size: float, col: Color) -> Label3D:
		var l := Label3D.new()
		l.font_size = 96
		l.pixel_size = size / 96.0
		l.outline_size = 0
		l.modulate = col
		l.double_sided = false
		l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		add_child(l)
		l.transform = st.x * Transform3D(Basis(Vector3.UP, turn), pos)
		return l
	for side in 2:
		var l: Label3D = label.call(Vector3(1.66 if side == 0 else 6.74, 4.5, 0), -PI * 0.5 if side == 0 else PI * 0.5, 0.52, TEAL.darkened(0.25))
		l.text = st.name
		st.signs.append(l)
		var panel := MeshInstance3D.new()
		var z := 7.5 if side == 0 else -7.5
		panel.mesh = MeshUtil.box_mesh(Vector3(2.8, 1.0, 0.14), Color(0.08, 0.10, 0.13))
		st.segs[4 if side == 0 else 1].body.add_child(panel)
		panel.global_transform = st.x * Transform3D(Basis.IDENTITY, Vector3(4.2, 3.75, z))
		for f in 2:
			l = label.call(Vector3(4.2, 3.75, z + (0.08 if f == 0 else -0.08)), 0.0 if f == 0 else PI, 0.34, Color(1.0, 0.74, 0.25))
			l.line_spacing = -14.0
			st.boards.append(l)
	for w: float in [-1.0, 1.0]:
		var leaf := MeshInstance3D.new()
		leaf.mesh = MeshUtil.cached("rail_leaf_%d" % w, func(t: SurfaceTool):
			for i in CARS:
				for k: float in [-3.0, 3.0]:
					MeshUtil.add_box(t, Vector3(2.16, 1.65, (i - 1) * (CAR_L + GAP) + k + w * 0.45), Vector3(0.05, 1.2, 0.88), GLASS.lightened(0.3)))
		add_child(leaf)
		leaf.transform = st.x
		st.leaves.append([leaf, w])
	st.light = OmniLight3D.new()
	st.light.light_color = Color(1.0, 0.86, 0.62)
	st.light.light_energy = 3.0
	st.light.omni_range = 15.0
	st.light.distance_fade_enabled = true
	st.light.distance_fade_begin = 150.0
	st.light.distance_fade_length = 40.0
	st.light.visible = false
	add_child(st.light)
	st.light.global_position = st.x * Vector3(3.6, 3.4, 0)

static func _car_mesh(i: int) -> ArrayMesh:
	return MeshUtil.cached("rail_car_%d" % i, func(st: SurfaceTool):
		var white := Color(0.95, 0.95, 0.93)
		var glass := Color(0.10, 0.16, 0.22, 0.35)
		MeshUtil.add_box(st, Vector3(-0.03, 2.15, 0), Vector3(2.64, 2.6, CAR_L), white)
		MeshUtil.add_box(st, Vector3(0, 0.72, 0), Vector3(2.5, 0.36, CAR_L - 0.3), Color(0.20, 0.22, 0.25))
		MeshUtil.add_box(st, Vector3(0, 3.52, 0), Vector3(2.3, 0.2, CAR_L - 0.3), white.darkened(0.12))
		for k in 2:
			MeshUtil.add_box(st, Vector3(0, 3.7, (k - 0.5) * 5.0), Vector3(1.5, 0.25, 2.4), white.darkened(0.3))
		for x: float in [-1.36, 1.3]:
			MeshUtil.add_box(st, Vector3(x, 1.2, 0), Vector3(0.05, 0.5, CAR_L), TEAL)
			MeshUtil.add_box(st, Vector3(x, 1.5, 0), Vector3(0.05, 0.12, CAR_L), YELLOW)
			for z: float in [-4.7, -1.0, 1.0, 4.7]:
				MeshUtil.add_box(st, Vector3(x, 2.4, z), Vector3(0.06, 0.95, 1.3 if absf(z) < 2.0 else 1.0), glass)
		for z: float in [-3.0, 3.0]:      # what one sees through the open doors
			MeshUtil.add_box(st, Vector3(1.3, 2.05, z), Vector3(0.05, 2.1, 1.7), Color(0.98, 0.90, 0.66, 0.2))
			MeshUtil.add_box(st, Vector3(-1.37, 2.05, z), Vector3(0.05, 2.1, 1.7), white.darkened(0.14))
		for z: float in [-3.6, 3.6]:
			MeshUtil.add_box(st, Vector3(0, 0.5, z), Vector3(1.9, 0.44, 2.2), Color(0.13, 0.13, 0.15))
		if i != 1:
			var f := -1.0 if i == 0 else 1.0
			MeshUtil.add_box(st, Vector3(0, 2.4, f * CAR_L * 0.5), Vector3(2.3, 1.15, 0.1), Color(0.08, 0.12, 0.17))
			MeshUtil.add_box(st, Vector3(0, 1.3, f * CAR_L * 0.5), Vector3(2.64, 0.7, 0.12), TEAL)
			for x: float in [-0.95, 0.95]:
				MeshUtil.add_box(st, Vector3(x, 1.35, f * (CAR_L * 0.5 + 0.06)), Vector3(0.4, 0.22, 0.06), Color(1.0, 0.95, 0.75, 0.0) if i == 0 else Color(0.85, 0.12, 0.10)))

func _train(k: int) -> Train:
	var t := Train.new()
	t.index = k
	for i in CARS:
		var b := RigidBody3D.new()
		b.mass = 45.0
		b.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		b.freeze = true
		b.angular_damp = 0.4
		b.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
		b.center_of_mass = Vector3(0, 1.5, 0)
		b.set_meta("rail", t)
		var pm := PhysicsMaterial.new()
		pm.friction = 0.3
		b.physics_material_override = pm
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(2.66, 3.2, CAR_L)
		cs.shape = bs
		cs.position.y = 1.95
		b.add_child(cs)
		var mi := MeshInstance3D.new()
		mi.mesh = _car_mesh(i)
		b.add_child(mi)
		for z: float in [-3.0, 3.0]:
			for w: float in [-1.0, 1.0]:
				var leaf := MeshInstance3D.new()
				leaf.mesh = MeshUtil.cached("rail_door", func(st: SurfaceTool):
					MeshUtil.add_box(st, Vector3.ZERO, Vector3(0.06, 2.1, 0.86), Color(0.10, 0.55, 0.60))
					MeshUtil.add_box(st, Vector3(0.01, 0.35, 0), Vector3(0.06, 0.95, 0.5), Color(0.10, 0.16, 0.22, 0.35)))
				leaf.position = Vector3(1.36, 2.05, z + w * 0.43)
				b.add_child(leaf)
				t.doors.append([leaf, leaf.position.z, w])
		b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
		add_child(b)
		t.cars.append(b)
	t.beam = SpotLight3D.new()
	t.beam.position = Vector3(0, 1.4, -CAR_L * 0.5 - 0.2)
	t.beam.light_color = Color(1.0, 0.94, 0.78)
	t.beam.light_energy = 8.0
	t.beam.spot_range = 26.0
	t.beam.spot_angle = 28.0
	t.beam.visible = false
	t.beam.distance_fade_enabled = true
	t.beam.distance_fade_begin = 150.0
	t.beam.distance_fade_length = 40.0
	t.cars[0].add_child(t.beam)
	return t

# ---------------------------------------------------------------- timetable

static func stop_at(st: Station) -> float:
	return st.s + LEN * 0.5

## The speed that lets it stop in `free` metres and take the next curve.
static func _pace(s: float, free: float) -> float:
	var v := VMAX
	if curved(s) or curved(s - LEN):
		v = VCURVE
	else:
		v = minf(v, sqrt(VCURVE * VCURVE + 2.0 * BRAKE * _to_curve(s)))
	return minf(v, sqrt(2.0 * BRAKE * maxf(free, 0.0)))

func _timetable() -> void:
	var clock_at := DWELL
	for k in stations.size():
		_dep.append(clock_at)
		var s := stop_at(stations[k])
		var to := stop_at(stations[(k + 1) % stations.size()]) + (LOOP if k == stations.size() - 1 else 0.0)
		var v := 0.0
		var time := 0.0
		while to - s > 0.05:
			v = maxf(move_toward(v, _pace(s, to - s), ACC * 0.05), 0.3)
			s += v * 0.05
			time += 0.05
		clock_at += time * 1.04 + 1.0 + DWELL
	_cycle = clock_at - DWELL
	for j in TRAINS:
		var t := _train(j)
		trains.append(t)
		var u := j * _cycle / TRAINS + DWELL * 0.4
		var k := 0
		while k < _dep.size() and _dep[k] <= u + 1.0:
			k += 1
		var due := (_dep[k] if k < _dep.size() else _dep[0] + _cycle) - u
		t.next = k % stations.size()
		t.due = due
		t.s = stop_at(stations[t.next])
		if due > DWELL + 1.0:      # still on its way there
			var leg := fposmod(t.s - stop_at(stations[posmod(t.next - 1, stations.size())]), LOOP)
			t.s -= minf((due - DWELL) * leg / (_leg_time(t.next) - DWELL), leg)
			t.v = minf(_pace(t.s, stop_at(stations[t.next]) - t.s if t.s < stop_at(stations[t.next]) else 99.0), 10.0)
		else:
			_arrive(t)
		t.s = fposmod(t.s, LOOP)
		_place(t)
		for c in t.cars:
			c.reset_physics_interpolation()

## Seconds in the timetable from the departure before station `k` to the one there.
func _leg_time(k: int) -> float:
	return _dep[k] - _dep[k - 1] if k > 0 else _dep[0] + _cycle - _dep[-1]

## Seconds until the next trains at a station: [first, second].
func arrivals(st: Station) -> Array:
	var out := []
	for t in trains:
		if not t.running:
			continue
		var eta := t.due + maxf(clock - t.due, 0.0) - DWELL - clock
		var k := t.next
		if k == st.index and t.standing:
			eta = 0.0
		while k != st.index:
			k = (k + 1) % stations.size()
			eta += _leg_time(k)
		out.append(maxf(eta, 0.0))
	out.sort()
	return out.slice(0, 2)

func _boards(n: float) -> void:
	for st in stations:
		var ok := st.whole()
		st.light.visible = n > 0.45 and ok and st.on
		for l in st.signs:
			l.visible = ok
		var text := "NO SERVICE"
		if not broken and service:
			var a := arrivals(st)
			var say := func(v: float) -> String: return "now" if v < 4.0 else "%d:%02d" % [int(v) / 60, int(v) % 60]
			text = "%s\nnext  %s   then  %s" % [st.name, say.call(a[0]), say.call(a[1])] if a.size() > 1 else st.name
		for l in st.boards:
			l.visible = ok and st.on
			if l.text != text:
				l.text = text

# ---------------------------------------------------------------- driving

func _seg_at(s: float) -> Seg:
	s = fposmod(s - segs[0].s0, LOOP) + segs[0].s0
	var i := _bins[posmod(floori(s / 2.0), ceili(LOOP / 2.0))]
	for k in [0, 1, -1, 2, -2]:
		var g := segs[posmod(i + k, segs.size())]
		if fposmod(s - g.s0, LOOP) <= g.s1 - g.s0:
			return g
	return segs[i]

func track_ok(s: float) -> bool:
	return _seg_at(s).body != null

## Metres of whole track ahead, looking at most `far` ahead.
func _free(s: float, far: float) -> float:
	var d := 0.0
	while d < far:
		if not track_ok(s + d):
			return d
		d += 2.5
	return far

func _place(t: Train) -> void:
	for i in t.cars.size():
		var c := t.s - CAR_L * 0.5 - i * (CAR_L + GAP)
		var a := at(c + 3.6).origin
		var b := at(c - 3.6).origin
		Matter.move(t.cars[i], (t.cars[i].get_parent() as Node3D).global_transform * Transform3D(Basis.looking_at(a - b), (a + b) * 0.5))

func _arrive(t: Train) -> void:
	t.standing = true
	t.v = 0.0
	t.time = 0.0
	t.boarding = 0

func _physics_process(dt: float) -> void:
	if service:
		clock += dt
	_tick += 1
	if broken:
		_news += dt
	for t in trains:
		if t.running:
			_drive(t, dt)
		else:
			_tumble(t)
	_falling(dt)

func _drive(t: Train, dt: float) -> void:
	var on: bool = power[0 if t.cars[1].position.x >= 0.0 else 1]
	if on != t.on:
		t.on = on
		for c in t.cars:
			for m in c.get_children():
				if m is MeshInstance3D:
					m.material_override = null if on else MeshUtil.dark_material()
	var st := stations[t.next]
	if t.standing:
		t.time += dt
		var go := t.time > 6.0 and clock >= t.due and (t.boarding == 0 or t.time > 22.0) and t.on and service
		if not service and st.train == t:
			st.train = null
		if go and st.train == t:
			st.train = null
			chime.emit(st.x * Vector3(3, 2, 0))
		if go and t.open <= 0.0:
			var n := (t.next + 1) % stations.size()
			var ahead := fposmod(stop_at(stations[n]) - t.s, LOOP)
			if (_news < NEWS or _free(t.s, ahead) >= ahead) and _room(t) > 30.0:
				t.standing = false
				t.next = n
				t.due = maxf(t.due + _leg_time(n), clock + _leg_time(n) - DWELL + 6.0)
		var want := 0.0 if go or t.time < 0.4 or not service else 1.0
		if t.open != want:
			t.open = move_toward(t.open, want, dt / 0.8)
			for d in t.doors:
				d[0].position.z = d[1] + d[2] * 0.8 * t.open
			for l in stations[t.next].leaves:
				l[0].transform = stations[t.next].x * Transform3D(Basis.IDENTITY, Vector3(0, 0, l[1] * 0.85 * t.open))
			if t.open == 1.0 and st.train != t and service:
				st.train = t
				opened.emit(t, st)
		return
	var stop := fposmod(stop_at(st) - t.s, LOOP)
	if stop > LOOP - 5.0:
		stop = 0.0
	var v := _pace(t.s, minf(stop, _room(t)))
	if broken:
		var far := SIGHT if _news < NEWS else 130.0
		var free := _free(t.s, far)
		if free < far:
			v = minf(v, sqrt(2.0 * BRAKE * maxf(free - 7.0, 0.0)))
	if not t.on:
		v = 0.0                  # no electricity: it rolls to a halt
	t.v = move_toward(t.v, v, (ACC if v > t.v else (2.3 if t.on else 1.0)) * dt)
	if t.on and stop < 40.0 and stop > 0.03 and stop <= _room(t) and v > 0.05:
		t.v = maxf(t.v, 0.3)
	var was := t.s
	t.s = fposmod(t.s + minf(t.v * dt, stop), LOOP)
	if stop < 0.06:
		_arrive(t)
	if t.v > 0.0 or t.s != was:
		_place(t)
	if _tick % 6 == t.index and t.v > 5.0:
		var gap := t.cars[0].position.distance_to(focus)
		if gap < 75.0 and t.cars[0].get_meta("far", 999.0) > 75.0:
			passing.emit(t)
		t.cars[0].set_meta("far", gap)
	if broken and not (track_ok(t.s) and track_ok(t.s - LEN * 0.5) and track_ok(t.s - LEN)):
		derail(t)

## Metres to the train in front (less a safe distance).
func _room(t: Train) -> float:
	var out := 400.0
	for o in trains:
		if o != t and o.running:
			var d := fposmod(o.s - LEN - t.s, LOOP)
			if d < LOOP - LEN * 2.5:
				out = minf(out, d - 12.0)
	return out

## Off the track, with all its speed; the cars stay coupled.
func derail(t: Train) -> void:
	if not t.running:
		return
	t.running = false
	if stations[t.next].train == t:
		stations[t.next].train = null
	for c in t.cars:
		c.freeze = false
		c.contact_monitor = true
		c.max_contacts_reported = 6
		c.linear_velocity = -c.basis.z * t.v
		c.angular_velocity = Vector3(randf_range(-0.1, 0.1), randf_range(-0.15, 0.15), randf_range(-0.1, 0.1))
		c.set_meta("was", c.linear_velocity)
	for i in t.cars.size() - 1:
		var j := PinJoint3D.new()
		add_child(j)
		j.position = (t.cars[i].position + t.cars[i + 1].position) * 0.5 + Vector3(0, 1.0, 0)
		j.node_a = j.get_path_to(t.cars[i])
		j.node_b = j.get_path_to(t.cars[i + 1])
	derailed.emit(t)

## A loose train smashes what it runs into.
func _tumble(t: Train) -> void:
	for c in t.cars:
		if c.sleeping or c.freeze:
			continue
		var was: Vector3 = c.get_meta("was", Vector3.ZERO)
		var dv := (c.linear_velocity - was).length()
		c.set_meta("was", c.linear_velocity)
		if dv < 1.5:
			continue
		if dv > 4.0:
			fell.emit(c.global_position, 0.6)
		if traffic:
			traffic.watch_out(c.global_position, 14.0)
		for b in c.get_colliding_bodies():
			if b is Piece and not b.released:
				b.structure.hit(b.global_position, c.mass * dv * 6.0, 3.0, b, was)
			elif buildings and b.has_meta("building"):
				buildings._struck(b)
			elif b.has_meta("rail"):
				hit(b, c.mass * dv)

# ---------------------------------------------------------------- breaking

func _gone(b: RigidBody3D) -> void:
	b.collision_layer = 0
	b.collision_mask = 0
	b.visible = false
	b.process_mode = Node.PROCESS_MODE_DISABLED
	b.queue_free()

func _let_go(b: RigidBody3D) -> void:
	b.freeze = false
	b.sleeping = false
	b.contact_monitor = true
	b.max_contacts_reported = 4
	loose.append(b)

## Something heavy hit a part of the line with this much momentum.
func hit(b: Node, force: float) -> void:
	var o = b.get_meta("rail")
	if o is Train:
		if force > 60.0:
			derail(o)
		return
	if force < 14.0 or o is Station:
		return
	if (o is Pillar or o is Seg) and o.body != null:
		o.hp -= force
		if o.hp <= 0.0:
			_break(o, Vector3.ZERO)
			_settle()

## The big wheel comes rolling through: a disc of radius `r` around `p`, `w` thick, takes along what it reaches.
func mow(p: Vector3, axis: Vector3, r: float, w: float, v: Vector3) -> int:
	var reach := []
	var touched := false
	for o in segs + pillars:
		if o.body == null:
			continue
		var d: Vector3 = o.x.origin - p if o is Seg else o.pos + Vector3(0, 4, 0) - p
		var side := d.dot(axis)
		var far := (d - axis * side).length()
		if absf(side) < w and far < r + 2.0 and d.dot(v) > 0.0:
			reach.append(o)
			touched = touched or far < r
	if not touched:
		return 0
	for o in reach:
		_break(o, v * 0.7 + Vector3(0, 1.5, 0))
	_settle()
	return reach.size()

## The ends of a broken beam slip past each other: otherwise the pieces jam and stay up like an arch.
func _slip(b: RigidBody3D) -> void:
	var at := b.global_position
	for g in segs:
		if g.body != null and g.x.origin.distance_to(at) < 25.0:
			b.add_collision_exception_with(g.body)
	for e in _beams:
		if e[0] != b and is_instance_valid(e[0]) and e[0].global_position.distance_to(at) < 25.0:
			b.add_collision_exception_with(e[0])
	for l in loose:
		if is_instance_valid(l) and l != b and l.global_position.y > TOP - 2.0 and l.global_position.distance_to(at) < 25.0:
			b.add_collision_exception_with(l)

func _break(o, push: Vector3) -> void:
	broken = true
	if o is Pillar:
		var b: RigidBody3D = o.body
		o.body = null
		b.remove_meta("rail")
		_let_go(b)
		b.apply_impulse(push * b.mass if push != Vector3.ZERO else Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * b.mass, Vector3(0, -3.0, 0))
	else:
		_gone(o.body)
		o.body = null
		for q in o.parts:
			var p := _assemble([[q, Transform3D.IDENTITY]], o.x, false)
			_let_go(p)
			_slip(p)
			p.apply_central_impulse(push * p.mass)
			p.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * p.mass * push.length() * 0.3)

## Every beam that lost a pillar or a piece of itself comes down, in as few pieces as are left of it.
func _settle() -> void:
	var by := {}
	for g in segs:
		if not by.has(g.span):
			by[g.span] = []
		by[g.span].append(g)
	for i: int in by:
		var all: Array = by[i]
		var held: bool = pillars[i].body != null and pillars[(i + 1) % pillars.size()].body != null
		if held and all.all(func(g): return g.body != null):
			continue
		var run: Array = []
		for g in all + [null]:
			if g != null and g.body != null:
				run.append(g)
			elif not run.is_empty():
				_fall(run)
				run = []
	for st in stations:
		if st.stair and not st.whole():
			_drop_stair(st)
	for t in trains:
		if t.running and not (track_ok(t.s) and track_ok(t.s - LEN * 0.5) and track_ok(t.s - LEN) and track_ok(t.s - LEN * 0.25) and track_ok(t.s - LEN * 0.75)):
			derail(t)
	while loose.size() > 130:
		var old: RigidBody3D = loose.pop_front()
		if is_instance_valid(old):
			old.queue_free()

func _drop_stair(st: Station) -> void:
	st.stair.remove_meta("rail")
	_let_go(st.stair)
	st.stair = null

func _fall(run: Array) -> void:
	var x: Transform3D = run[run.size() / 2].x
	var parts := []
	for g in run:
		_gone(g.body)
		g.body = null
		for q in g.parts:
			parts.append([q, x.affine_inverse() * g.x])
		if traffic:
			traffic.watch_out(g.x.origin, 12.0)
	var b := _assemble(parts, x, false)
	b.contact_monitor = true
	b.max_contacts_reported = 6
	_beams.append([b, run, Vector3.ZERO, 0.0])
	_slip(b)
	broken = true

## A falling beam breaks up where it lands.
func _falling(dt: float) -> void:
	for i in range(_beams.size() - 1, -1, -1):
		var e: Array = _beams[i]
		var b: RigidBody3D = e[0]
		e[3] += dt
		var v := b.linear_velocity
		var dv: float = (v - e[2]).length()
		var speed: float = e[2].length()
		e[2] = v
		if (dv > 2.2 and speed > 3.0 and e[3] > 0.1) or b.global_position.y < -62.0:
			_beams.remove_at(i)
			for o in b.get_colliding_bodies():
				if o is Piece and not o.released:
					o.structure.hit(b.global_position, b.mass * speed * 2.0, 2.0, o)
				elif buildings and o.has_meta("building"):
					buildings._struck(o)
			var x := b.global_transform
			var mid: Transform3D = e[1][e[1].size() / 2].x
			for g: Seg in e[1]:
				var gx: Transform3D = x * (mid.affine_inverse() * g.x)
				var arm: Vector3 = gx.origin - x.origin
				for k in g.parts.size():
					var p := _assemble([[g.parts[k], Transform3D.IDENTITY]], gx, false)
					_let_go(p)
					p.linear_velocity = v * 0.8 + b.angular_velocity.cross(arm) + Vector3(randf_range(-0.8, 0.8), randf_range(0.0, 1.2), randf_range(-0.8, 0.8))
					p.angular_velocity = b.angular_velocity + Vector3(randf_range(-0.6, 0.6), randf_range(-0.6, 0.6), randf_range(-0.6, 0.6))
			fell.emit(x.origin, 1.0)
			_gone(b)
		elif e[3] > 8.0:         # hangs on something: leave it
			_beams.remove_at(i)
			loose.append(b)

func blast(c: Vector3, r: float, solid: Callable) -> void:
	var any := false
	for p in pillars:
		if p.body == null or Vector2(p.pos.x - c.x, p.pos.z - c.z).length() > r * 1.5 + 3.0:
			continue
		var near := Geometry3D.get_closest_point_to_segment(c, p.pos, p.pos + Vector3(0, TOP - 1.0, 0))
		var d := near.distance_to(c)
		if d < r * 0.85 or not solid.call(p.pos + Vector3(0, -1.6, 0)):
			var out := (near - c).normalized()
			_break(p, (out + Vector3(0, 0.4, 0)) * 7.0 * maxf(1.0 - d / (r * 1.2), 0.0))
			any = true
	for g in segs:
		if g.body == null:
			continue
		var off := g.x.origin - c
		var d := off.length()
		if d < r * 0.9:
			_break(g, (off.normalized() + Vector3(0, 0.6, 0)) * (6.0 + r * 0.8) * (1.0 - d / (r * 1.1)))
			any = true
	for st in stations:
		if st.stair:
			var foot := st.spot(Vector3(7.15, 0, 15.5))
			var mid := st.spot(Vector3(7.15, 4.0, 9.0))
			if minf(foot.distance_to(c), mid.distance_to(c)) < r * 0.9 or not solid.call(foot + Vector3(0, -1.0, 0)):
				_drop_stair(st)
	if any:
		_settle()
	for t in trains:
		var close := t.cars.any(func(k): return k.global_position.distance_to(c) < r + 3.0)
		if close:
			derail(t)
		if not t.running:
			for k in t.cars:
				_push(k, c, r + 4.0, 6.0)
	for b in loose:
		if is_instance_valid(b):
			_push(b, c, r * 1.8, 6.0)

## What was missing of the line: pillars, pieces of the track, stairs. The trains wait until it is mended.
func resume(d: Array) -> void:
	for k in 2:
		var list: Array = [pillars, segs][k]
		for i in d[k]:
			_gone(list[i].body)
			list[i].body = null
			broken = true
	for i in d[2]:
		if stations[i].stair:
			stations[i].stair.queue_free()
			stations[i].stair = null
	if broken:
		_settle()

## Is a piece of the line missing within `r` of `c`?
func hurt_near(c: Vector3, r: float) -> bool:
	for o in pillars:
		if o.body == null and Vector2(o.pos.x - c.x, o.pos.z - c.z).length() < r:
			return true
	for g in segs:
		if g.body == null and Vector2(g.x.origin.x - c.x, g.x.origin.z - c.z).length() < r:
			return true
	return false

## New pillars and beams within `r` of `c`. When the ring is closed again, the trains go back on it.
func mend(c: Vector3, r: float) -> void:
	for p in pillars:
		if p.body == null and Vector2(p.pos.x - c.x, p.pos.z - c.z).length() < r:
			p.body = _assemble([[_pillar_part(), Transform3D.IDENTITY]], at(p.s), true)
			p.body.set_meta("rail", p)
			p.hp = Pillar.new().hp
	for g in segs:
		if g.body == null and pillars[g.span].body != null and pillars[(g.span + 1) % pillars.size()].body != null and Vector2(g.x.origin.x - c.x, g.x.origin.z - c.z).length() < r + 12.0:
			g.body = _assemble(g.parts.map(func(q): return [q, Transform3D.IDENTITY]), g.x, true)
			g.body.set_meta("rail", g)
			g.hp = Seg.new().hp
	for st in stations:
		if st.stair == null and st.whole() and st.x.origin.distance_to(c) < r + 25.0:
			st.stair = _assemble([[_stair_part(), Transform3D.IDENTITY]], st.x, true)
			st.stair.set_meta("rail", st)
	if not segs.all(func(g): return g.body != null) or not pillars.all(func(p): return p.body != null):
		return
	broken = false
	_news = 0.0
	for t in trains:
		if not t.running:
			_rerail(t)

## A crane has put the train back: it starts again at a station nobody stands in.
func _rerail(t: Train) -> void:
	for k in stations.size():
		var s := fposmod(stop_at(stations[k]), LOOP)
		if trains.any(func(o): return o != t and o.running and (fposmod(o.s - s, LOOP) < LEN + 30.0 or fposmod(s - o.s, LOOP) < LEN + 30.0)):
			continue
		for n in get_children():
			if n is PinJoint3D and t.cars.any(func(c): return n.node_a == n.get_path_to(c) or n.node_b == n.get_path_to(c)):
				n.queue_free()
		t.s = s
		t.next = k
		t.v = 0.0
		t.running = true
		_arrive(t)
		t.due = clock + 12.0
		for c in t.cars:
			c.freeze = true
			c.linear_velocity = Vector3.ZERO
			c.angular_velocity = Vector3.ZERO
		_place(t)
		for c in t.cars:
			c.reset_physics_interpolation()
		return

func _push(b: RigidBody3D, c: Vector3, reach: float, f: float) -> void:
	var off := b.global_position + Vector3(0, 1, 0) - c
	var d := off.length()
	if d < reach:
		b.sleeping = false
		b.apply_impulse((off.normalized() + Vector3(0, 0.4, 0)) * b.mass * f * (1.0 - d / reach), Vector3(0, -0.4, randf_range(-1.5, 1.5)))

func set_power(half: int, on: bool) -> void:
	power[half] = on
	for st in stations:
		if (0 if st.x.origin.x > 1.0 or (absf(st.x.origin.x) < 1.0 and st.index == 2) else 1) == half and st.on != on:
			st.on = on
			for g in st.segs:
				if g.body:
					for m in g.body.get_children():
						if m is MeshInstance3D:
							m.material_override = null if on else MeshUtil.dark_material()

## Once in a while: boards and lights.
func show_night(n: float) -> void:
	if _tick % 20 == 0:
		_boards(n)
		for st in stations:
			for l in st.leaves:
				l[0].visible = st.whole()
		for t in trains:
			t.beam.visible = n > 0.4 and t.on and t.running
