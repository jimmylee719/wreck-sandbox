class_name Airport
extends Node3D
## The airport on its own island in the sea south of the city (C15), reached over a causeway. The buildings are real
## ones like all others (works_air.gd, plan() puts them there); here is everything else: paint and lamps of the runway,
## jet bridges, vehicles, and the aircraft with their day: approach, landing, taxiing, an hour at the terminal, push-back,
## take-off. They land and take off towards the west and go round clockwise on the ground, so nobody ever meets head-on;
## one at a time has the runway. No aircraft has a body until something breaks it.

signal splash(at: Vector3, power: float)

const RWY_Z := 690.0
const EAST := 985.0              # where the runway begins for those who land
const WEST := 145.0
const WIDE := 20.0               # half width
const TAXI_Z := 620.0
const EXIT_X := 280.0            # off the runway there, round to the taxiway
const ENTRY_X := 940.0
const TURN := 35.0
const TOUCH := 800.0             # touchdown
const FLARE := 240.0
const GLIDE := 0.0524            # three degrees
const TERMINAL_Z := 513.0        # its side towards the apron
const ROAD_Z := 460.0
const HOLD_X := 925.0
## [x, z of the nose, kind, livery, jet bridge]: every aircraft has a stand of its own
const STANDS := [[440.0, 525.0, "commuter", 1, false], [484.0, 523.0, "jet", 0, true], [526.0, 523.0, "jet", 2, true], [568.0, 523.0, "jet", 1, true],
	[620.0, 523.0, "wide", 0, true], [676.0, 523.0, "wide", 2, true], [762.0, 532.0, "jet", 3, false], [816.0, 532.0, "commuter", 0, false]]
enum { GATE, PUSH, TAXI, ROLL, CLIMB, AWAY, FINAL, LANDED, AROUND, ORBIT, FALLING, GONE }
const AIRBORNE := [CLIMB, FINAL, AROUND, ORBIT, FALLING]
const VR := 57.0

static var tower: City.Building
static var halls: Array[City.Building] = []

## A line to follow, on the ground plan.
class Track:
	var pts := PackedVector2Array()
	var cum := PackedFloat32Array()
	var len := 0.0
	func _init(p: PackedVector2Array) -> void:
		pts = p
		cum.append(0.0)
		for i in range(1, p.size()):
			len += p[i].distance_to(p[i - 1])
			cum.append(len)
	func at(s: float) -> Vector2:
		var i := clampi(cum.bsearch(s) - 1, 0, pts.size() - 2)
		return pts[i].lerp(pts[i + 1], clampf((s - cum[i]) / maxf(cum[i + 1] - cum[i], 0.001), 0.0, 1.0))
	func dir(s: float) -> Vector2:
		var d := at(minf(s + 2.0, len)) - at(maxf(s - 2.0, 0.0))
		return d.normalized() if d.length_squared() > 0.0001 else Vector2.LEFT

class Flight:
	var kind := ""
	var livery := 0
	var stand := 0
	var node: Node3D
	var gear: Array[Node3D] = []
	var flaps: Node3D
	var brakes: Node3D
	var beam: Node3D
	var lamps: Node3D
	var state := GATE
	var t := 0.0                 # seconds in this state
	var stay := 90.0
	var track: Track
	var s := 0.0
	var down := 0.0              # touchdown, in metres of the track
	var pos := Vector3.ZERO
	var head := 0.0              # 0 north, clockwise
	var v := 0.0
	var vs := 0.0
	var pitch := 0.0
	var roll := 0.0
	var wheels := 1.0            # 1: down
	var flap := 0.0
	var brake := 0.0
	var turn := 1.0
	var spin := 0.0
	var waiting := 0.0
	var fuse := -1.0             # it burns: seconds until the tanks go
	func half() -> float: return Aircraft.KINDS[kind].len * 0.5
	func flying() -> bool: return state in [CLIMB, FINAL, AROUND, ORBIT, FALLING]
	func dir() -> Vector3: return Vector3(sin(head), 0, -cos(head))

class Cart:
	var node: Node3D
	var track: Track
	var s := 0.0
	var goal := 0.0
	var v := 0.0
	var back := 0.0              # so far behind the one that pulls it
	var top := 4.0
	var stand := 0
	var what := ""
	var gone := false

class Bridge:
	var root: Node3D
	var outer: Node3D
	var inner: Node3D
	var cab: Node3D
	var legs: Node3D
	var from := Vector3.ZERO
	var rest := Vector3.ZERO
	var dock := Vector3.ZERO
	var u := 0.0
	var gone := false

var life: CityLife
var terrain: DigTerrain
var buildings: Buildings
var fires: Fires
var fx: Fx
var sfx: Sfx
var props: Array = []            # everybody's list of things a blast throws about
var crash := Callable()          # (position, radius): something explodes there
var jump := Callable()           # (position, how many, velocity): those on board jump out
var out := Callable()            # (where, away from, how many): they get out on the ground
var focus := Vector3.ZERO
var closed := false              # nobody lands or takes off
var fleet: Array[Flight] = []
var loose: Array[RigidBody3D] = []
var landings := 0
var takeoffs := 0
var carts: Array[Cart] = []
var bridges := {}                # stand -> Bridge
var high: Array = []             # [node, velocity, falls?]
var cub: Flight
var _cub_way: Track
var _cub_screw: Node3D
var _runway: Flight               # who has it
var _lent := 0.0                 # so long the runway belongs to the army
var _alarm := 0.0                # seconds since the last bomb that must still pass
var _tick := 0
var _scan := false
var _hole := false
var _marks := {}                 # part of the island -> [MeshInstance3D, flat pieces]
var _lamps: Array = []           # [place, colour, size, how it burns]
var _lamp_mesh: MeshInstance3D
var _fixed: Array = []           # masts, windsocks, fences: [node, place, reach]
var _dish: Node3D
var _socks: Array[Node3D] = []
var _spots: Array[SpotLight3D] = []
var _night := -1.0
var _time := 0.0
var _high_next := 6.0
var _bangs: Array = []           # [seconds, place, radius]

# ---------------------------------------------------------------- numbers: ground and buildings

static func plan() -> void:
	halls = []
	var n := Vector3.FORWARD
	var white := Color(0.95, 0.96, 0.96)
	var teal := Color(0.10, 0.50, 0.60)
	var hall := Outskirts._put(Works.TERMINAL, Vector3(580, 0, TERMINAL_Z - 18.0), Vector2i(7, 3), 2, 12.0, 6.5, n, white, teal)
	halls.append(hall)
	for x: float in [500.8, 659.2]:
		halls.append(Outskirts._put(Works.TERMINAL, Vector3(x, 0, TERMINAL_Z - 12.0), Vector2i(6, 2), 2, 12.0, 5.5, n, white, teal))
	for b in halls:
		b.out = n
		b.door = b.pos + Vector3(0, 0, -b.size().z * 0.5 - 0.62)
		for i in 20 if b == hall else 17:
			Outskirts.slots.append([b.seed - 1, Vector3(b.pos.x + (i - (9.5 if b == hall else 8.0)) * 3.0, 0, 470.6), n])
	for i in 46:                 # the car park across the road
		Outskirts.slots.append([halls[i % 3].seed - 1, Vector3(512.0 + i * 3.0, 0, 449.4), Vector3.BACK])
	tower = Outskirts._put(Works.ATC, Vector3(442, 0, 499), Vector2i(2, 2), 9, 3.5, 4.0, n, Color(0.93, 0.93, 0.90), teal)
	tower.out = n
	tower.door = tower.pos + Vector3(0, 0, -3.8)
	for i in 5:
		Outskirts.slots.append([tower.seed - 1, Vector3(436.0 + i * 3.0, 0, 470.6), n])
	var i := 0
	for x: float in [762.0, 816.0]:
		var b := Outskirts._put(Works.HANGAR, Vector3(x, 0, 497), Vector2i(5, 5), 1, 10.0, 13.0, Vector3.BACK, Color(0.88, 0.90, 0.92), [Color(0.90, 0.46, 0.24), teal][i])
		for k in 6:
			Outskirts.slots.append([b.seed - 1, Vector3(x + (k - 2.5) * 3.0, 0, 449.4), Vector3.BACK])
		i += 1
	Outskirts._put(Works.DEPOT, Vector3(388, 0, 500), Vector2i(5, 4), 1, 5.0, 5.6, Vector3.BACK, Color(0.82, 0.24, 0.18), Color(0.95, 0.94, 0.90))      # the fire engines
	for q: Vector2 in [Vector2(893, 470), Vector2(915, 470), Vector2(893, 492), Vector2(915, 492)]:
		Outskirts._put(Works.TANK, Vector3(q.x, 0, q.y), Vector2i(5, 5), 3, 3.0, 2.8, n, Color(0.92, 0.92, 0.90), teal)
	# the ground: a concrete rim along the wall of rocks, grass, asphalt
	var a := Land.AIRPORT
	_fill(a.grow(6.0), Land.YARD)
	_fill(Land.CAUSEWAY.grow(6.0), Land.YARD)
	_fill(a.grow(-14.0), Land.LAWN)
	_fill(Rect2(360, 440, 580, TERMINAL_Z - 440.0), Land.YARD)
	_fill(Rect2(410, TERMINAL_Z - 1.0, 446, TAXI_Z - TERMINAL_Z), Land.YARD)
	_fill(Rect2(372, TERMINAL_Z - 5.0, 40, 24), Land.YARD)
	_fill(Rect2(384, 520, 28, 90), Land.YARD)
	_fill(Rect2(WEST - 7.0, RWY_Z - WIDE, EAST - WEST + 14.0, WIDE * 2.0), Land.RUNWAY)
	for way in [_around(EXIT_X, true), _around(ENTRY_X, false)]:
		_pave(way, 13.0)         # soil.gdshader draws the exact edge
	_pave(PackedVector2Array([Vector2(EXIT_X, TAXI_Z), Vector2(ENTRY_X, TAXI_Z)]), 10.0)
	for x in range(232, 860, 34):
		Outskirts.lamps.append([Vector3(x, 0, ROAD_Z - 5.2), -PI * 0.5])
	for z in range(344, 440, 24):
		Outskirts.lamps.append([Vector3(198.8, 0, z), 0.0])
	for x in range(226, 372, 13):
		for z: float in [449.0, 471.0]:
			Outskirts.trees.append(Vector3(x + (z - 449.0) * 0.2, 0, z))
	for k in 5:                  # air freight
		for h in 1 + (k * 7) % 3:
			Outskirts.boxes.append([Vector3(716, 1.28 + h * 2.56, 486.0 + k * 2.64), 0.0, (k + h * 2) % 6])

static func _fill(r: Rect2, what: int) -> void:
	Outskirts._paint(Vector3(r.position.x, 0, r.position.y), Vector3(r.end.x, 0, r.end.y), what)

static func _pave(way: PackedVector2Array, half: float) -> void:
	for i in way.size() - 1:
		var a := way[i]
		var b := way[i + 1]
		for u in range(int((minf(a.x, b.x) - half + Land.HALF) * 0.5), int((maxf(a.x, b.x) + half + Land.HALF) * 0.5) + 1):
			for v in range(int((minf(a.y, b.y) - half + Land.HALF) * 0.5), int((maxf(a.y, b.y) + half + Land.HALF) * 0.5) + 1):
				var p := Vector2(u * 2.0 + 1.0 - Land.HALF, v * 2.0 + 1.0 - Land.HALF)
				if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < half:
					Land.cover_map.set_pixel(u, v, Color8(Land.RUNWAY, 0, 0))

## The half circle between runway and taxiway. `off`: from the runway at the west end, otherwise onto it in the east.
static func _around(x: float, off: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 25:
		var a := i / 24.0 * PI
		var side := -1.0 if off else 1.0
		var p := Vector2(x + side * sin(a) * TURN, TAXI_Z + TURN - cos(a) * TURN)
		out.append(p)
	if off:
		out.reverse()
	return out

static func _gear_z(i: int) -> float:
	return STANDS[i][1] - Aircraft.KINDS[STANDS[i][2]].nose

## From the taxiway to stand `i`: a quarter circle to the left, then straight on.
static func _into(i: int) -> PackedVector2Array:
	var x: float = STANDS[i][0]
	var out := PackedVector2Array()
	for k in 13:
		var a := k / 12.0 * PI * 0.5
		out.append(Vector2(x - TURN + sin(a) * TURN, TAXI_Z - TURN + cos(a) * TURN))
	out.append(Vector2(x, _gear_z(i)))
	return out

## From out at sea to the stand. `side`: -1 it comes from the north, 1 from the south.
static func _arrival(i: int, side: float) -> Array:
	var p := PackedVector2Array()
	const R := 1400.0
	const LONG := 1500.0         # of straight flight before touchdown
	var c := Vector2(TOUCH + LONG, RWY_Z + side * R)
	p.append(c + Vector2(R, side * 600.0))
	for k in 41:
		var a := k / 40.0 * PI * 0.5
		p.append(c + Vector2(cos(a) * R, -side * sin(a) * R))
	p.append(Vector2(TOUCH, RWY_Z))
	var down := Track.new(p).len
	p.append_array(_around(EXIT_X, true))
	p.append_array(_into(i))
	return [Track.new(p), down]

static func _departure(i: int) -> Track:
	var p := PackedVector2Array([Vector2(STANDS[i][0] - TURN, TAXI_Z)])
	p.append_array(_around(ENTRY_X, false))
	p.append(Vector2(ENTRY_X - 14.0, RWY_Z))
	p.append(Vector2(WEST - 3000.0, RWY_Z))
	return Track.new(p)

## Height above the runway so many metres before touchdown: three degrees, rounded off at the end.
static func glide(d: float) -> float:
	if d <= 0.0:
		return 0.0
	return GLIDE * d * d / (2.0 * FLARE) if d < FLARE else GLIDE * (d - FLARE * 0.5)

# ---------------------------------------------------------------- what others ask

## Everything that is in the air now.
func planes() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for p in fleet:
		if p.flying():
			out.append(p.node)
	if cub and cub.node.visible:
		out.append(cub.node)
	for h in high:
		out.append(h[0])
	return out

## The army's jets may start there, heading west (-X).
func scramble_from() -> Vector3:
	return Vector3(EAST - 40.0, 0, RWY_Z)

## The army wants the runway for a moment. False: somebody is on it or about to land, or it is broken.
func lend_runway(sec: float) -> bool:
	if closed or _runway != null or fleet.any(func(p): return p.state in [FINAL, ROLL]):
		return false
	_lent = sec
	return true

# ---------------------------------------------------------------- building it

func setup() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 15
	_paint_marks()
	_put_lamps()
	_put_things()
	for i in STANDS.size():
		var p := _new_plane(i)
		p.stay = rng.randf_range(20.0, 120.0)
		_park(p)
		_serve(i)
	# it is an ordinary day: some are on their way already
	if _busy():
		_begin_final(fleet[2], 1.0)
		_seek(fleet[2], fleet[2].down - 1500.0)
		fleet[4].state = AWAY
		fleet[4].node.visible = false
		fleet[1].state = TAXI
		fleet[1].track = _departure(1)
		fleet[1].s = 40.0
		_follow(fleet[1], 0.016)
		for p in [fleet[1], fleet[2]]:
			_show(p)
			p.node.reset_physics_interpolation()
	_build_cub()
	_time_of_day()

func _new_plane(i: int) -> Flight:
	var p := Flight.new()
	p.stand = i
	p.kind = STANDS[i][2]
	p.livery = STANDS[i][3]
	var n := Node3D.new()
	add_child(n)
	p.node = n
	var body := _mesh(Aircraft.whole(p.kind, p.livery), n)
	body.extra_cull_margin = 2.0
	p.flaps = _mesh(Aircraft.flaps(p.kind), n, 700.0)
	p.brakes = _mesh(Aircraft.brakes(p.kind), n, 700.0)
	p.brakes.position.y = Aircraft._wing_y(Aircraft.KINDS[p.kind])
	for k in 3:
		var g := _mesh(Aircraft.gear(p.kind, k), n, 1100.0)
		g.position = Aircraft.gear_at(p.kind, k)
		p.gear.append(g)
	p.lamps = _mesh(Aircraft.lights(p.kind, false), n)
	p.beam = Node3D.new()
	n.add_child(p.beam)
	_mesh(Aircraft.lights(p.kind, true), p.beam)
	var spot := SpotLight3D.new()
	spot.spot_range = 110.0
	spot.spot_angle = 15.0
	spot.light_energy = 22.0
	spot.light_color = Color(1.0, 0.96, 0.86)
	spot.distance_fade_enabled = true
	spot.distance_fade_begin = 500.0
	spot.position = Vector3(0, 2.0, Aircraft.KINDS[p.kind].front - 1.0)
	spot.rotation.x = -0.05
	p.beam.add_child(spot)
	fleet.append(p)
	return p

func _mesh(m: Mesh, parent: Node3D, far := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	if far > 0.0:
		mi.visibility_range_end = far
	parent.add_child(mi)
	return mi

func _park(p: Flight) -> void:
	p.state = GATE
	p.t = 0.0
	p.pos = Vector3(STANDS[p.stand][0], 0, _gear_z(p.stand))
	p.head = 0.0
	p.v = 0.0
	p.pitch = 0.0
	p.roll = 0.0
	p.flap = 0.0
	p.brake = 0.0
	p.wheels = 1.0
	_show(p)

# ---------------------------------------------------------------- paint

func _flat(x: float, z: float, sx: float, sz: float, col: Color, yaw := 0.0, y := 0.035) -> void:
	var k := Vector2i(floori(x / 90.0), floori(z / 90.0))
	if not _marks.has(k):
		_marks[k] = [null, []]
	_marks[k][1].append([Vector3(x, y, z), Vector2(sx, sz), col, yaw])

func _line(way: PackedVector2Array, col: Color, w := 0.3) -> void:
	for i in way.size() - 1:
		var d := way[i + 1] - way[i]
		var n := maxi(ceili(d.length() / 8.0), 1)
		for k in n:
			var m := way[i] + d * (k + 0.5) / n
			_flat(m.x, m.y, d.length() / n + 0.1, w, col, -d.angle())

func _digits(text: String, at: Vector2, up: Vector2, cell: float, col: Color) -> void:
	var right := Vector2(-up.y, up.x)
	for q in WorksAir.strokes(text):
		var p: Vector2 = at + right * (q[0].x - text.length() * 2.0 + 0.5) * cell + up * (q[0].y - 2.5) * cell
		var s: Vector2 = Vector2(q[1].x, q[1].y) * cell
		_flat(p.x, p.y, s.y if absf(up.x) > 0.5 else s.x, s.x if absf(up.x) > 0.5 else s.y, col)

func _paint_marks() -> void:
	var white := Color(0.93, 0.93, 0.91)
	var yellow := Color(0.96, 0.76, 0.14)
	var rubber := Color(0.24, 0.25, 0.27)
	for e: float in [-1.0, 1.0]:
		var end := EAST if e > 0.0 else WEST
		for k in 12:
			_flat(end - e * 17.0, RWY_Z + (k - 5.5) * 2.9 + signf(k - 5.5) * 0.9, 22.0, 1.6, white)
		_digits("27" if e > 0.0 else "09", Vector2(end - e * 40.0, RWY_Z), Vector2(-e, 0), 2.4, white)
		for s: float in [-1.0, 1.0]:
			_flat(end - e * 150.0, RWY_Z + s * 8.5, 34.0, 5.0, white)      # here one aims at
			for d: float in [90.0, 210.0, 260.0]:
				for q in (3 if d < 100.0 else (2 if d < 220.0 else 1)):
					_flat(end - e * d, RWY_Z + s * (6.5 + q * 3.0), 18.0, 1.6, white)
	var x := WEST + 62.0
	while x < EAST - 70.0:
		_flat(x + 8.0, RWY_Z, 16.0, 0.6, white, 0.0, 0.03)
		x += 28.0
	x = WEST
	while x < EAST:
		for s: float in [-1.0, 1.0]:
			_flat(x + 6.0, RWY_Z + s * (WIDE - 1.4), 12.0, 0.7, white)
		x += 12.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	for i in 60:
		_flat(TOUCH + rng.randfn(-20.0, 34.0), RWY_Z + (3.4 if i % 2 == 0 else -3.4) + rng.randfn(0.0, 1.1), rng.randf_range(12.0, 38.0), rng.randf_range(0.35, 0.7), rubber.lightened(rng.randf() * 0.05), 0.0, 0.022)
	_line(PackedVector2Array([Vector2(EXIT_X, TAXI_Z), Vector2(ENTRY_X, TAXI_Z)]), yellow)
	_line(_around(EXIT_X, true), yellow)
	_line(_around(ENTRY_X, false), yellow)
	for x0: float in [EXIT_X - TURN, ENTRY_X + TURN]:      # stop here before the runway
		for q in 2:
			_flat(x0, TAXI_Z + TURN + 6.0 + q * 0.9, 19.0, 0.35, yellow)
		for q in 9:
			_flat(x0 + (q - 4) * 2.1, TAXI_Z + TURN + 8.0, 1.2, 0.35, yellow)
	for i in STANDS.size():
		_line(_into(i), yellow)
		var sx: float = STANDS[i][0]
		var gz := _gear_z(i)
		var front: float = gz + Aircraft.KINDS[STANDS[i][2]].front
		_flat(sx, front, 5.0, 0.5, yellow)
		_digits(str(i + 1), Vector2(sx + 5.0, gz + 34.0), Vector2(0, -1), 0.7, yellow)
		var w: float = Aircraft.KINDS[STANDS[i][2]].half + 1.3
		for s: float in [-1.0, 1.0]:      # nothing may stand between these lines
			_line(PackedVector2Array([Vector2(sx + s * w, STANDS[i][1] + 6.0), Vector2(sx + s * w, gz + 14.0)]), Color(0.86, 0.26, 0.20), 0.22)
	x = 414.0
	while x < 852.0:             # the road for the vehicles
		_flat(x + 2.0, 597.0, 4.0, 0.25, white)
		_flat(x + 2.0, 604.0, 4.0, 0.25, white)
		x += 8.0
	for l: Array in Outskirts.slots:      # bays of the car park
		var at: Vector3 = l[1]
		if at.z > 440.0 and at.x > 400.0 and at.z < 480.0:
			_flat(at.x - 1.5, at.z, 0.14, 5.0, white)
			_flat(at.x + 1.5, at.z, 0.14, 5.0, white)
	for k in _marks:
		_marks[k][0] = _mesh(null, self, 1500.0)
		_marks[k][0].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_draw_marks(k)

func _draw_marks(k: Vector2i) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for m: Array in _marks[k][1]:
		if m.size() > 4:
			continue
		var c: Vector3 = m[0]
		var a := Vector3(m[1].x * 0.5, 0, 0).rotated(Vector3.UP, m[3])
		var b := Vector3(0, 0, m[1].y * 0.5).rotated(Vector3.UP, m[3])
		st.set_color(m[2])
		st.set_normal(Vector3.UP)
		for v in [c - a - b, c + a - b, c + a + b, c - a - b, c + a + b, c - a + b]:
			st.add_vertex(v)
	st.set_material(MeshUtil.material())
	_marks[k][0].mesh = st.commit()

# ---------------------------------------------------------------- lamps

func _put_lamps() -> void:
	var white := Color(1.0, 0.95, 0.82, 0.0)
	var blue := Color(0.15, 0.35, 1.0, 0.0)
	var red := Color(1.0, 0.12, 0.08, 0.0)
	var green := Color(0.1, 1.0, 0.4, 0.0)
	var x := WEST
	while x <= EAST:
		for s: float in [-1.0, 1.0]:
			_lamps.append([Vector3(x, 0.35, RWY_Z + s * (WIDE + 1.2)), Color(1.0, 0.75, 0.25, 0.0) if x < WEST + 170.0 else white, 0.85, 0.0])
		_lamps.append([Vector3(x, 0.12, RWY_Z), white, 0.5, 0.0])
		x += 28.0
	for k in 14:
		var z := RWY_Z + (k - 6.5) * 3.0
		_lamps.append([Vector3(EAST + 3.0, 0.35, z), green, 0.9, 0.0])
		_lamps.append([Vector3(WEST - 3.0, 0.35, z), red, 0.9, 0.0])
	x = EXIT_X
	while x <= ENTRY_X:
		_lamps.append([Vector3(x, 0.35, TAXI_Z + 10.6), blue, 0.8, 0.0])
		if x < 400.0 or x > 860.0:
			_lamps.append([Vector3(x, 0.35, TAXI_Z - 10.6), blue, 0.8, 0.0])
		x += 22.0
	for c: Array in [[EXIT_X, -1.0], [ENTRY_X, 1.0]]:
		for k in range(1, 9):
			var a := k / 9.0 * PI
			for r: float in [TURN - 10.6, TURN + 10.6]:
				if absf(TAXI_Z + TURN - cos(a) * r - RWY_Z) > WIDE + 1.0:
					_lamps.append([Vector3(c[0] + c[1] * sin(a) * r, 0.35, TAXI_Z + TURN - cos(a) * r), blue, 0.8, 0.0])
	for k in 11:                 # the way in from the sea
		var ax := EAST + 20.0 + k * 20.0
		for q in 5:
			_lamps.append([Vector3(ax, 1.7, RWY_Z + (q - 2) * 1.1), white, 0.5, 0.0])
		_lamps.append([Vector3(ax, 1.9, RWY_Z), Color(0.9, 0.95, 1.0, 0.25), 1.1, 3.0 + (10 - k) * 0.075])
		if k == 5:
			for q in 14:
				_lamps.append([Vector3(ax, 1.7, RWY_Z + (q - 6.5) * 2.2), white, 0.5, 0.0])
	for k in 4:                  # two white, two red: just right
		_lamps.append([Vector3(TOUCH + 40.0, 0.6, RWY_Z - 32.0 - k * 4.0), Color(1.0, 0.1, 0.05, 0.6) if k < 2 else Color(1.0, 1.0, 0.95, 0.6), 0.7, 0.0])
	_lamp_mesh = _mesh(null, self)
	_lamp_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_draw_lamps()

func _draw_lamps() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for l in _lamps:
		if l.size() == 4:
			Aircraft.lamp(st, l[0], l[1], l[2], l[3])
	st.set_material(Aircraft.lamp_material())
	_lamp_mesh.mesh = st.commit()

# ---------------------------------------------------------------- masts, radar, windsocks, fence, jet bridges

func _thing(m: Mesh, at: Vector3, reach := 1.5, far := 0.0) -> MeshInstance3D:
	var mi := _mesh(m, self, far)
	mi.position = at
	_fixed.append([mi, at, reach])
	return mi

func _put_things() -> void:
	var steel := Color(0.62, 0.66, 0.70)
	for x: float in [462.0, 547.0, 594.0, 648.0, 714.0, 790.0]:
		var m := _thing(MeshUtil.cached("apron_mast", func(st: SurfaceTool):
			MeshUtil.add_box(st, Vector3(0, 0.3, 0), Vector3(1.4, 0.6, 1.4), Works.CONCRETE)
			MeshUtil.add_box(st, Vector3(0, 12.0, 0), Vector3(0.4, 24.0, 0.4), steel)
			MeshUtil.add_box(st, Vector3(0, 24.2, 0), Vector3(4.4, 0.4, 0.8), steel)
			for q in 6:
				MeshUtil.add_box(st, Vector3((q - 2.5) * 0.72, 23.9, 0.5), Vector3(0.6, 0.55, 0.3), Color(1.0, 0.97, 0.88, 0.0), Basis(Vector3.RIGHT, 0.6))), Vector3(x, 0, TERMINAL_Z + 2.6))
		if x in [462.0, 594.0, 714.0]:
			var l := SpotLight3D.new()
			l.position = Vector3(0, 23.5, 1.0)
			l.rotation = Vector3(-0.85, PI, 0)
			l.spot_range = 105.0
			l.spot_angle = 58.0
			l.spot_attenuation = 0.7
			l.light_energy = 30.0
			l.light_color = Color(1.0, 0.92, 0.78)
			l.distance_fade_enabled = true
			l.distance_fade_begin = 700.0
			l.visible = false
			m.add_child(l)
			_spots.append(l)
	_thing(MeshUtil.cached("radar_mast", func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 0.3, 0), Vector3(7, 0.6, 7), Works.CONCRETE)
		MeshUtil.add_box(st, Vector3(4.6, 1.5, 0), Vector3(3.4, 3.0, 4.0), Color(0.93, 0.93, 0.90))
		for q in 4:
			MeshUtil.add_box(st, Vector3((q % 2 - 0.5) * 4.0, 8.0, (q / 2 - 0.5) * 4.0), Vector3(0.35, 16.0, 0.35), Color(0.90, 0.36, 0.22))
		for k in 4:
			for q in 4:
				var b := Basis(Vector3.UP, q * PI * 0.5)
				MeshUtil.add_box(st, b * Vector3(0, 2.0 + k * 4.0, 2.0), Vector3(5.4, 0.16, 0.16), Color(0.94, 0.93, 0.90), b * Basis(Vector3.BACK, PI * 0.25 * (1.0 if k % 2 == 0 else -1.0)))
				MeshUtil.add_box(st, b * Vector3(0, 4.0 + k * 4.0, 2.0), Vector3(4.0, 0.2, 0.2), Color(0.94, 0.93, 0.90), b)
		MeshUtil.add_box(st, Vector3(0, 16.2, 0), Vector3(5, 0.4, 5), steel)), Vector3(330, 0, 560), 3.0)
	_dish = _thing(MeshUtil.cached("radar_dish", func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3(0, 0.6, 0), Vector3(1.0, 1.4, 1.0), Color(0.93, 0.93, 0.90))
		for i in 9:
			for k in 3:
				var a := (i - 4) * 0.13
				MeshUtil.add_box(st, Vector3(sin(a) * 8.0, 2.4 + (k - 1) * 0.9, -cos(a) * 8.0 + 7.4 - 0.25 * absf(k - 1.0)), Vector3(1.06, 0.88, 0.14), Color(0.90, 0.36, 0.22) if i % 2 == 0 else Color(0.95, 0.94, 0.91), Basis(Vector3.UP, -a))
		MeshUtil.add_box(st, Vector3(0, 1.6, -1.6), Vector3(0.14, 0.14, 3.4), steel, Basis(Vector3.RIGHT, 0.2))
		MeshUtil.add_box(st, Vector3(0, 2.0, -3.2), Vector3(0.7, 0.5, 0.4), steel)), Vector3(330, 16.4, 560), 3.0)
	for x: float in [360.0, 870.0]:
		_thing(MeshUtil.cached("sock_mast", func(st: SurfaceTool): MeshUtil.add_box(st, Vector3(0, 4, 0), Vector3(0.18, 8, 0.18), Color(0.95, 0.95, 0.95))), Vector3(x, 0, 652))
		_socks.append(_thing(MeshUtil.cached("sock", func(st: SurfaceTool):
			for q in 5:
				Aircraft._tube(st, Vector3.ZERO, [[-q * 0.9 - 0.9, 0.52 - q * 0.07], [-q * 0.9, 0.6 - q * 0.07]], 8, func(_i: int, _a: float) -> Color: return Color(0.96, 0.42, 0.14) if q % 2 == 0 else Color(0.96, 0.95, 0.92))), Vector3(x, 7.8, 652)))
	# lamps out in the sea stand on piles, with a walkway along them
	_thing(MeshUtil.cached("approach_pier", func(st: SurfaceTool):
		for k in 11:
			for s: float in [-1.0, 1.0]:
				MeshUtil.add_box(st, Vector3(20.0 + k * 20.0, -3.0, s * 1.3), Vector3(0.4, 8.0, 0.4), Color(0.70, 0.70, 0.68))
			MeshUtil.add_box(st, Vector3(20.0 + k * 20.0, 1.2, 0), Vector3(0.4, 0.3, 30.0 if k == 5 else 5.6), Color(0.92, 0.55, 0.16))
			if k > 0:
				MeshUtil.add_box(st, Vector3(13.0 + k * 20.0, 0.75, 0), Vector3(20.0, 0.2, 1.2), Color(0.62, 0.64, 0.65))
			if k == 5:
				for s: float in [-1.0, 1.0]:
					MeshUtil.add_box(st, Vector3(120.0, -3.0, s * 13.0), Vector3(0.4, 8.0, 0.4), Color(0.70, 0.70, 0.68))), Vector3(EAST, 0, RWY_Z), 110.0)
	_fence(Vector2(224, 441), Vector2(1006, 441), 80.0)
	_fence(Vector2(1006, 441), Vector2(1006, 664), 80.0)
	_fence(Vector2(1006, 716), Vector2(1006, 734), 80.0)
	_fence(Vector2(134, 734), Vector2(1006, 734), 80.0)
	_fence(Vector2(134, 716), Vector2(134, 734), 80.0)
	_fence(Vector2(134, 480), Vector2(134, 664), 80.0)
	_fence(Vector2(134, 480), Vector2(364, 480), 80.0)
	_fence(Vector2(364, 480), Vector2(364, TERMINAL_Z), 80.0)
	_fence(Vector2(401, TERMINAL_Z - 1.0), Vector2(464, TERMINAL_Z - 1.0), 80.0)
	_fence(Vector2(696, TERMINAL_Z - 1.0), Vector2(736, TERMINAL_Z - 1.0), 80.0)
	_fence(Vector2(842, TERMINAL_Z - 1.0), Vector2(880, TERMINAL_Z - 1.0), 80.0)
	_fence(Vector2(880, 455), Vector2(880, TERMINAL_Z - 1.0), 80.0)
	for i in STANDS.size():
		if STANDS[i][4]:
			_build_bridge(i)

func _fence(a: Vector2, b: Vector2, piece: float) -> void:
	var l := a.distance_to(b)
	var n := maxi(roundi(l / piece), 1)
	for k in n:
		var m := a.lerp(b, (k + 0.5) / n)
		var one := l / n
		var mi := _thing(MeshUtil.cached("airport_fence_%.1f" % one, func(st: SurfaceTool):
			var c := Color(0.66, 0.70, 0.72)
			for q in ceili(one / 4.0) + 1:
				MeshUtil.add_box(st, Vector3(minf(q * 4.0, one) - one * 0.5, 1.25, 0), Vector3(0.1, 2.5, 0.1), c)
			for y: float in [0.15, 0.6, 1.05, 1.5, 1.95, 2.35]:
				MeshUtil.add_box(st, Vector3(0, y, 0), Vector3(one, 0.05, 0.04), c)), Vector3(m.x, 0, m.y), one * 0.5, 420.0)
		mi.rotation.y = -(b - a).angle()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _build_bridge(i: int) -> void:
	var b := Bridge.new()
	var x: float = STANDS[i][0]
	var kind: String = STANDS[i][2]
	var d: Vector3 = Aircraft.door(kind)
	var side: float = Aircraft.KINDS[kind].r + 9.0
	b.root = Node3D.new()
	add_child(b.root)
	b.from = Vector3(x - side, 6.0, TERMINAL_Z + 4.0)
	b.dock = Vector3(x + d.x - 2.1, d.y + 0.35, _gear_z(i) + d.z)
	b.rest = Vector3(x - side + 1.0, 5.2, b.dock.z + 1.0)
	_mesh(Aircraft.bridge("house"), b.root, 1400.0).position = b.from
	b.outer = _mesh(Aircraft.bridge("outer"), b.root, 1400.0)
	b.inner = _mesh(Aircraft.bridge("inner"), b.root, 1400.0)
	b.cab = _mesh(Aircraft.bridge("cab"), b.root, 1400.0)
	b.legs = _mesh(Aircraft.bridge("legs"), b.root, 700.0)
	bridges[i] = b
	_swing(b)

func _swing(b: Bridge) -> void:
	var tip := b.rest.lerp(b.dock, smoothstep(0.0, 1.0, b.u))
	var l := tip.distance_to(b.from)
	var to := (tip - b.from) / l
	b.outer.transform = Transform3D(Basis.looking_at(to) * Basis.from_scale(Vector3(1, 1, l * 0.6)), b.from)
	b.inner.transform = Transform3D(Basis.looking_at(-to) * Basis.from_scale(Vector3(1, 1, l * 0.62)), tip)
	b.cab.position = tip
	var m := b.from.lerp(tip, 0.8)
	b.legs.transform = Transform3D(Basis(Vector3.UP, atan2(-to.x, -to.z)) * Basis.from_scale(Vector3(1, m.y - 0.6, 1)), Vector3(m.x, m.y - 0.6, m.z))

# ---------------------------------------------------------------- vehicles

func _cart(what: String, i: int, way: Array, s0: float, back := 0.0, top := 4.0) -> void:
	var c := Cart.new()
	c.what = what
	c.stand = i
	c.track = Track.new(_soft(way))
	c.s = s0
	c.goal = s0
	c.back = back
	c.top = top
	c.node = _mesh(Aircraft.vehicle("cart" if back > 0.0 else what), self, 520.0)
	carts.append(c)
	_set_cart(c)

## Rounds the corners off.
static func _soft(way: Array) -> PackedVector2Array:
	var out := PackedVector2Array([way[0]])
	for i in range(1, way.size() - 1):
		var a: Vector2 = way[i - 1]
		var m: Vector2 = way[i]
		var b: Vector2 = way[i + 1]
		var r := minf(minf(a.distance_to(m), m.distance_to(b)) * 0.48, 5.0)
		var p := m + (a - m).normalized() * r
		var q := m + (b - m).normalized() * r
		for k in 7:
			var u := k / 6.0
			out.append(p.lerp(m, u).lerp(m.lerp(q, u), u))
	out.append(way[-1])
	return out

func _set_cart(c: Cart) -> void:
	var s := maxf(c.s - c.back, 0.0)
	var p := c.track.at(s)
	var d := c.track.dir(s)
	c.node.transform = Transform3D(Basis.looking_at(Vector3(d.x, 0, d.y)), Vector3(p.x, 0.04, p.y))

## The vehicles of stand `i`: fuel under the right wing, suitcases behind it, the tug in front.
func _serve(i: int) -> void:
	var x: float = STANDS[i][0]
	var k: Dictionary = Aircraft.KINDS[STANDS[i][2]]
	var gz := _gear_z(i)
	var z0: float = TERMINAL_Z + 3.6 if STANDS[i][4] else STANDS[i][1] - 8.0
	var lane: float = x + k.half + 2.6
	var r: float = k.r
	_cart("fuel", i, [Vector2(x + k.half * 0.70, z0 + 3.0), Vector2(x + k.half * 0.70, gz + k.le + k.sweep * 0.7 - 6.0)], 0.0)
	_cart("belt", i, [Vector2(lane, z0 + 5.0), Vector2(lane, gz + 7.0), Vector2(x + r + 4.3, gz + 7.0)], 0.0)
	var loop := [Vector2(x - 8.0, z0), Vector2(lane + 0.4, z0), Vector2(lane + 0.4, gz + 13.0), Vector2(x + r + 6.0, gz + 13.0), Vector2(x + r + 6.0, gz + 19.0), Vector2(lane + 0.4, gz + 19.0), Vector2(lane + 0.4, z0 + 1.0), Vector2(x - 8.0, z0 + 1.0), Vector2(x - 12.0, z0 + 0.5), Vector2(x - 8.0, z0), Vector2(x + 4.0, z0)]
	for q in 3:
		_cart("tractor", i, loop, 11.0, [0.0, 3.0, 6.2][q])
	_cart("tug", i, [Vector2(x - 5.0, z0 + 2.0), Vector2(x - 4.4, z0 + 4.0), Vector2(x, gz + k.front - 5.0), Vector2(x, gz + k.front - 3.6)], 0.0, 0.0, 2.0)
	_cart("crew", i, [Vector2(x + 1.5, STANDS[i][1] - 2.5), Vector2(x + 1.5, STANDS[i][1])], 0.0)

func _drive_carts(dt: float) -> void:
	for c in carts:
		if c.gone:
			continue
		var p := fleet[c.stand]
		var here := p.state == GATE and p.fuse < 0.0
		var left := p.stay - p.t
		match c.what:
			"fuel":
				c.goal = c.track.len if here and p.t > 10.0 and left > 18.0 else 0.0
			"belt":
				c.goal = c.track.len if here and p.t > 8.0 and left > 24.0 else 0.0
			"tractor":           # to the hold, wait there, and home by the other half of the loop
				if here and p.t > 17.0 and left > 32.0 and c.goal < 12.0:
					c.goal = _cart_stop(c)
				elif c.goal > 12.0 and c.goal < c.track.len and (not here or left < 32.0 or c.s >= c.goal - 0.1 and p.t > 55.0):
					c.goal = c.track.len
				elif c.s >= c.track.len - 0.05:
					c.s = 11.0
					c.goal = 11.0 if here and p.t > 17.0 or not here else c.goal
					if here:
						c.goal = 11.5      # done for this time
			"tug":
				if p.state == PUSH:
					var k: Dictionary = Aircraft.KINDS[p.kind]
					var at: Vector3 = p.pos + p.dir() * (-k.front + 3.6)
					c.node.transform = Transform3D(Basis.looking_at(-p.dir()), at + Vector3(0, 0.04, 0))
					c.s = c.track.len
					continue
				if p.state == TAXI and c.goal >= c.track.len - 0.1 and c.back == 0.0:      # home again, between the stands
					var a := Vector2(c.node.position.x, c.node.position.z)
					var x: float = STANDS[c.stand][0]
					var lane: float = x - Aircraft.KINDS[p.kind].half - 2.4
					var home: Vector2 = c.track.pts[0]
					c.set_meta("in", c.track)
					c.track = Track.new(_soft([a, a + Vector2(-4, -7), Vector2(lane, 600), Vector2(lane, home.y + 1.0), home]))
					c.s = 0.0
					c.goal = c.track.len
					c.back = -0.001      # on its way back
					c.top = 5.0
				elif c.back < 0.0:
					if c.s >= c.track.len - 0.1:
						c.track = c.get_meta("in")
						c.s = 0.0
						c.goal = 0.0
						c.back = 0.0
						c.top = 2.0
				else:
					c.goal = c.track.len if here and left < 14.0 else (0.0 if p.state != PUSH else c.goal)
			"crew":
				c.node.visible = p.state == PUSH and p.t < 14.0 or p.state == LANDED and p.track.len - p.s < 130.0 or p.state == GATE and (p.t < 8.0 or left < 12.0)
				c.node.rotation.y = PI
				continue
		if absf(c.goal - c.s) < 0.02 and c.v == 0.0:
			continue
		var want := minf(c.top, sqrt(maxf(absf(c.goal - c.s) - 0.02, 0.0) * 1.6))
		c.v = move_toward(c.v, want, 1.4 * dt)
		if want < c.v:
			c.v = want
		c.s = move_toward(c.s, c.goal, c.v * dt)
		if absf(c.goal - c.s) < 0.02:
			c.v = 0.0
		_set_cart(c)

func _cart_stop(c: Cart) -> float:
	# where the loop is nearest to the hold
	var best := 0.0
	var d := INF
	for i in c.track.pts.size():
		var q := c.track.pts[i].distance_to(Vector2(STANDS[c.stand][0], _gear_z(c.stand) + 13.0))
		if q < d:
			d = q
			best = c.track.cum[i]
	return best

# ---------------------------------------------------------------- the day

## Do flights go at this hour? At night only the freight.
func _busy(cargo := false) -> bool:
	return life.hour >= 5.2 and life.hour < 23.2 or cargo

func _physics_process(dt: float) -> void:
	_tick += 1
	_time += dt
	_alarm = maxf(_alarm - dt, 0.0)
	_lent = maxf(_lent - dt, 0.0)
	for i in range(_bangs.size() - 1, -1, -1):
		_bangs[i][0] -= dt
		if _bangs[i][0] <= 0.0:
			var b: Array = _bangs.pop_at(i)
			_bang(b[1], b[2])
	if _tick % 120 == 0:
		_look_at_runway()
	for p in fleet:
		p.t += dt
		if p.fuse >= 0.0:
			_burning(p, dt)
		match p.state:
			GATE: _gate(p)
			PUSH: _push(p, dt)
			TAXI, LANDED, ROLL, FINAL: _on_track(p, dt)
			CLIMB, AROUND, ORBIT: _free(p, dt)
			AWAY: _away(p)
			FALLING: _fall(p, dt)
			GONE: _replace(p)
	_drive_carts(dt)
	for i: int in bridges:
		var b: Bridge = bridges[i]
		if b.gone:
			continue
		var p := fleet[i]
		var to := 1.0 if p.state == GATE and p.t > 5.0 and p.stay - p.t > 16.0 else 0.0
		if b.u != to:
			b.u = move_toward(b.u, to, dt / 11.0)
			_swing(b)
	if is_instance_valid(_dish) and not _dish.has_meta("down"):
		_dish.rotation.y = fposmod(_dish.rotation.y - dt * 1.1, TAU)
	for s in _socks:
		if is_instance_valid(s) and not s.has_meta("down"):      # the wind comes from the west: into it they start and land
			s.rotation = Vector3(-0.22 + 0.07 * sin(_time * 1.7), -PI * 0.5 + 0.16 * sin(_time * 0.6), 0)
	_sightseeing(dt)
	_overhead(dt)
	if _tick % 30 == 0:
		_time_of_day()

func _time_of_day() -> void:
	var n := life.night()
	if n == _night:
		return
	_night = n
	for l in _spots:
		if is_instance_valid(l):
			l.visible = n > 0.4

func _gate(p: Flight) -> void:
	if p.t < p.stay or p.fuse >= 0.0:
		return
	if closed or _alarm > 0.0 or not _busy(p.livery == 3):
		p.stay = p.t + 26.0      # the vehicles come back for a while
		return
	var x: float = STANDS[p.stand][0]
	var out := 0
	for o in fleet:
		if o == p or o.state in [GATE, AWAY, GONE] or o.flying():
			continue
		if o.state in [PUSH, TAXI]:
			out += 1
		if o.pos.z > 575.0 and o.pos.z < 660.0 and o.pos.x > x - 130.0 and o.pos.x < x + 60.0 or o.state == LANDED and o.pos.z <= 660.0 and o.pos.x < x + 40.0:
			p.stay = p.t + 0.5
			return
	if out >= 2:
		p.stay = p.t + 1.0
		return
	p.track = Track.new(_into(p.stand))
	p.s = p.track.len
	p.v = 0.0
	_go(p, PUSH)

func _go(p: Flight, state: int) -> void:
	p.state = state
	p.t = 0.0
	p.waiting = 0.0

func _push(p: Flight, dt: float) -> void:
	p.v = minf(move_toward(p.v, 2.6, 0.5 * dt), sqrt(p.s * 0.7) + 0.05) if p.s > 0.0 else 0.0
	p.s = maxf(p.s - p.v * dt, 0.0)
	var q := p.track.at(p.s)
	var d := p.track.dir(p.s) if p.s > 0.0 else Vector2.RIGHT
	p.pos = Vector3(q.x, 0, q.y)
	p.head = lerp_angle(p.head, atan2(d.x, -d.y), 1.0 - exp(-4.0 * dt))
	_show(p)
	if p.v > 0.0:
		p.waiting = 0.0
	else:
		p.waiting += dt
		if p.waiting > 7.0:          # the tug lets go, the engines are running
			p.track = _departure(p.stand)
			p.s = 0.0
			_go(p, TAXI)

## How far along the way out one stops until the runway is free.
static func _hold_at(p: Flight) -> float:
	return HOLD_X - p.track.pts[0].x

static func _line_up(p: Flight) -> float:
	return ENTRY_X - p.track.pts[0].x + PI * TURN + 6.0

## May somebody have the runway now?
func _clear(p: Flight, spare: float) -> bool:
	if closed or _lent > 0.0 or _runway != null and _runway != p:
		return false
	for o in fleet:
		if o != p and o.state == FINAL and o.down - o.s < spare:
			return false
	return true

## Along a line: the way in from the sea to the stand, or from the stand to the runway and off.
func _on_track(p: Flight, dt: float) -> void:
	match p.state:
		FINAL:
			var d := p.down - p.s
			var want := 54.0 + 4.0 * smoothstep(0.0, 500.0, d) + 20.0 * smoothstep(700.0, 3000.0, d)
			p.v = move_toward(p.v, want, 1.6 * dt)
			p.flap = move_toward(p.flap, 1.0 if d < 2400.0 else 0.0, dt / 8.0)
			p.wheels = move_toward(p.wheels, 1.0 if d < 1900.0 else 0.0, dt / 6.0)
			if d < 1500.0 and _runway == null and _clear(p, d - 1.0):
				_runway = p
			if _runway != p and d < 420.0 or closed and d < 1300.0 and d > 60.0:
				_go_round(p)
				return
			if d <= p.v * dt:
				_touch_down(p)
		LANDED:
			var off := p.down + TOUCH - EXIT_X
			var left := p.track.len - p.s
			var want := 0.0
			if p.s < off:
				want = maxf(p.v - (p.v * p.v - 121.0) / (2.0 * maxf(off - p.s, 4.0)) * dt if p.t > 1.2 else p.v, 11.0)
				p.v = want
			else:
				var arc := off + PI * TURN
				want = 8.0 if p.s < arc else 11.0
				if left < 170.0:
					want = lerpf(4.0, 11.0, clampf((left - 100.0) / 70.0, 0.0, 1.0))
				want = minf(want, sqrt(maxf(left, 0.0) * 1.0) + 0.04)
				_ease(p, minf(want, _room(p)), dt)
			p.brake = move_toward(p.brake, 1.0 if p.v > 16.0 else 0.0, dt / 0.7)
			p.flap = move_toward(p.flap, 0.0 if p.v < 14.0 else 1.0, dt / 8.0)
			p.pitch = move_toward(p.pitch, 0.0, dt * 0.045)
			if _runway == p and p.pos.z < TAXI_Z + 34.0:
				_runway = null
			if left < 0.06:
				_park(p)
				p.stay = randf_range(75.0, 125.0)
				return
		TAXI:
			var hold := _hold_at(p)
			var line := _line_up(p)
			var want := 11.0
			if _runway == p:
				want = 8.0 if p.s > hold - 20.0 else 11.0
			else:
				if hold - p.s < 45.0 and _runway == null and _clear(p, 2700.0) and _alarm <= 0.0 and _room(p) > 3.0:
					_runway = p
				if _runway != p:
					want = minf(want, sqrt(maxf(hold - p.s, 0.0) * 1.1))
					if hold - p.s < 1.0:
						p.waiting += dt
			_ease(p, minf(want, _room(p) if _runway != p else INF), dt)
			p.flap = move_toward(p.flap, 0.6, dt / 10.0)
			if p.s >= line:
				_go(p, ROLL)
				if p.pos.distance_to(focus) < 1100.0:
					sfx.play("jet_pass", p.pos, 6.0, 0.62, 3.0, 0.04)
		ROLL:
			p.v += 3.1 * smoothstep(0.0, 3.0, p.t) * dt
			if p.v > VR:
				p.pitch = move_toward(p.pitch, 0.20, dt * 0.055)
			if p.pitch > 0.13:
				p.vs = 0.4
				_go(p, CLIMB)
				p.turn = -1.0 if takeoffs % 3 != 2 else 1.0
				takeoffs += 1
	if p.state == GATE:
		return
	p.s += p.v * dt
	_follow(p, dt)
	if p.state != FINAL and p.pos.y < 0.5 and (_tick + p.stand * 3) % 12 == 0 and not terrain.solid_at(Vector3(p.pos.x, -0.8, p.pos.z)):      # into a crater
		break_up(p, p.pos + p.dir() * 4.0 + Vector3(0, -2, 0), 6.0)
		return
	_show(p)

func _ease(p: Flight, want: float, dt: float) -> void:
	p.v = move_toward(p.v, maxf(want, 0.0), (0.9 if want > p.v else 2.2) * dt)

func _follow(p: Flight, dt: float) -> void:
	var q := p.track.at(p.s)
	var d := p.track.dir(p.s)
	var y := 0.0
	if p.state == FINAL:
		var left := p.down - p.s
		y = glide(left)
		p.pitch = lerpf(p.pitch, lerpf(0.105, 0.045, smoothstep(0.0, FLARE, left)), 1.0 - exp(-2.0 * dt))
	p.pos = Vector3(q.x, y, q.y)
	p.head = atan2(d.x, -d.y)
	var bank := 0.0
	if p.state == FINAL:
		var ahead := p.track.dir(p.s + 60.0)
		bank = atan(p.v * p.v / 9.8 * d.angle_to(ahead) / 60.0)
	p.roll = lerpf(p.roll, bank, 1.0 - exp(-1.2 * dt))

## Metres a second one may go because of those ahead and of holes in the way.
func _room(p: Flight) -> float:
	var best := INF
	var d := p.dir()
	for o in fleet:
		if o == p or o.flying() or o.state in [GATE, AWAY, GONE, ROLL]:
			continue
		var rel := o.pos - p.pos
		var a := rel.dot(d)
		if a > 0.0 and a < 160.0 and absf(rel.dot(Country.side(d))) < 26.0 and absf(rel.z) < 45.0:
			best = minf(best, sqrt(maxf(a - p.half() - o.half() - 16.0, 0.0) * 1.2))
	if _hole and (_tick + p.stand) % 5 == 0:
		p.spin = INF
		for k in 8:
			var s := p.s + 12.0 + k * 6.0
			var q := p.track.at(s)
			if s < p.track.len and not terrain.solid_at(Vector3(q.x, -0.8, q.y)):
				p.spin = sqrt(maxf(k * 6.0 - 14.0, 0.0))
				break
	return minf(best, p.spin) if _hole else best

func _touch_down(p: Flight) -> void:
	_go(p, LANDED)
	landings += 1
	for s: float in [-1.0, 1.0]:
		var at: Vector3 = p.pos + Country.side(p.dir()) * s * Aircraft.KINDS[p.kind].gear
		for k in 3:
			fx.puff(Vector3(at.x, 0.5, at.z) + p.dir() * k * 3.0, 1.5, 7)
	if p.pos.distance_to(focus) < 700.0:
		sfx.play("tyre_screech", p.pos, 0.0, 0.8, 0.3, 0.1)
		sfx.play("jet_pass", p.pos, 1.0, 0.75, 3.0, 0.05)

func _begin_final(p: Flight, side: float) -> void:
	var a := _arrival(p.stand, side)
	p.track = a[0]
	p.down = a[1]
	p.s = 0.0
	p.v = 78.0
	p.wheels = 0.0
	p.flap = 0.0
	p.brake = 0.0
	p.roll = 0.0
	p.pitch = 0.04
	p.spin = INF
	_go(p, FINAL)
	_follow(p, 1.0)
	p.node.visible = true
	_show(p)
	p.node.reset_physics_interpolation()

func _seek(p: Flight, s: float) -> void:
	p.s = s
	var d := p.down - s
	p.v = 54.0 + 4.0 * smoothstep(0.0, 500.0, d) + 20.0 * smoothstep(700.0, 3000.0, d)
	p.flap = 1.0 if d < 2000.0 else 0.0
	p.wheels = 1.0 if d < 1700.0 else 0.0
	_follow(p, 1.0)

func _go_round(p: Flight) -> void:
	if _runway == p:
		_runway = null
	p.vs = -p.v * GLIDE * 0.7
	p.turn = -1.0
	_go(p, AROUND)
	if p.pos.distance_to(focus) < 900.0:
		sfx.play("jet_pass", p.pos, 4.0, 0.7, 3.0, 0.05)

# ---------------------------------------------------------------- flying freely

static func _toward(x: float, z: float) -> float:
	return atan2(x, -z)

## Steers to a heading and a height, as a pilot would: bank first, then it turns.
func _steer(p: Flight, head: float, high_: float, fast: float, dt: float) -> void:
	var off := wrapf(head - p.head, -PI, PI)
	p.roll = move_toward(p.roll, clampf(off * 1.3, -0.44, 0.44) if p.pos.y > 30.0 else 0.0, 0.16 * dt)
	p.head = wrapf(p.head + 9.8 * tan(p.roll) / maxf(p.v, 30.0) * dt, -PI, PI)
	p.v = move_toward(p.v, fast, 1.5 * dt)
	p.vs = move_toward(p.vs, clampf((high_ - p.pos.y) * 0.22, -7.0, 12.0), 3.0 * dt)
	p.pitch = lerpf(p.pitch, atan(p.vs / p.v) * 0.9 + 0.045, 1.0 - exp(-0.9 * dt))
	p.pos += p.dir() * p.v * dt + Vector3(0, p.vs * dt, 0)

func _free(p: Flight, dt: float) -> void:
	match p.state:
		CLIMB:
			var west := -PI * 0.5
			var to := west
			if p.pos.x < -150.0:
				to = _toward(-0.35, 1.0) if p.turn < 0.0 else _toward(-0.2, -1.0)
			_steer(p, to, 900.0, 92.0, dt)
			p.wheels = move_toward(p.wheels, 0.0 if p.pos.y > 14.0 else 1.0, dt / 5.0)
			p.flap = move_toward(p.flap, 0.0 if p.pos.y > 90.0 else 0.6, dt / 8.0)
			if _runway == p and (p.pos.y > 20.0 or p.pos.x < WEST):
				_runway = null
			if absf(p.pos.x) > 4600.0 or absf(p.pos.z) > 4600.0:
				_leave(p, randf_range(35.0, 80.0))
				return
		AROUND:
			_steer(p, -PI * 0.5 if p.t < 24.0 else _toward(0.0, 1.0), 240.0, 72.0, dt)
			p.wheels = move_toward(p.wheels, 0.0 if p.t > 4.0 else 1.0, dt / 5.0)
			p.flap = move_toward(p.flap, 0.0 if p.t > 12.0 else 1.0, dt / 8.0)
			if p.t > 36.0:
				_go(p, ORBIT)
		ORBIT:                   # in circles out over the sea until they know what to do
			var c := Vector2(250.0 - p.stand * 90.0, 2000.0)
			var a := (Vector2(p.pos.x, p.pos.z) - c).angle() - 0.55
			var goal := c + Vector2(cos(a), sin(a)) * 800.0
			_steer(p, _toward(goal.x - p.pos.x, goal.y - p.pos.z), 240.0 + p.stand * 25.0, 72.0, dt)
			if p.t > 80.0:
				_go(p, CLIMB)    # elsewhere, then
				p.turn = -1.0
	_show(p)

func _leave(p: Flight, wait: float) -> void:
	_go(p, AWAY)
	p.stay = wait
	p.node.visible = false
	p.v = 0.0

func _away(p: Flight) -> void:
	if p.t < p.stay or _tick % 30 != 0 or closed or _alarm > 0.0 or not _busy(p.livery == 3):
		return
	for o in fleet:
		if o.state == FINAL and o.down - o.s > 1700.0 or o.waiting > 30.0 or o.state in [AROUND, ORBIT]:
			return
	_begin_final(p, 1.0 if landings % 3 == 0 else -1.0)

func _show(p: Flight) -> void:
	p.node.transform = Transform3D(Basis(Vector3.UP, -p.head) * Basis(Vector3.RIGHT, p.pitch) * Basis(Vector3.FORWARD, p.roll), p.pos)
	var up := 1.0 - p.wheels
	for k in 3:
		var g := p.gear[k]
		g.visible = up < 0.98
		if up > 0.0 or g.rotation != Vector3.ZERO:
			var a := smoothstep(0.0, 1.0, up) * PI * 0.5
			g.rotation = Vector3(a, 0, 0) if k == 0 else Vector3(0, 0, a if k == 1 else -a)
	p.flaps.visible = p.flap > 0.01
	p.flaps.position = Vector3(0, 0.25, -1.3) * (1.0 - p.flap) * (Aircraft.KINDS[p.kind].len / 36.0)
	p.brakes.visible = p.brake > 0.02
	p.brakes.scale.y = maxf(p.brake, 0.02)
	p.beam.visible = p.state in [ROLL, FINAL, AROUND] and p.wheels > 0.5 or p.state == LANDED and p.v > 9.0 or p.state == CLIMB and p.pos.y < 120.0
	p.lamps.visible = p.state != GATE or p.stay - p.t < 8.0

# ---------------------------------------------------------------- the little one, and those that only pass

const ROUND := [[330, 150], [400, -120], [330, -330], [120, -420], [-140, -520], [-330, -900], [-760, -1080], [-1130, -700], [-1120, -220], [-900, 150], [-560, 330], [-180, 380], [130, 360]]

func _build_cub() -> void:
	var pts := []
	for i in ROUND.size() * 8:
		var k := i / 8
		var n := ROUND.size()
		var q := []
		for d: int in [-1, 0, 1, 2]:
			q.append(Vector2(ROUND[(k + d + n) % n][0], ROUND[(k + d + n) % n][1]))
		pts.append(q[1].cubic_interpolate(q[2], q[0], q[3], i % 8 / 8.0))
	pts.append(pts[0])
	_cub_way = Track.new(PackedVector2Array(pts))
	cub = Flight.new()
	cub.kind = "cub"
	cub.node = Node3D.new()
	add_child(cub.node)
	_mesh(Aircraft.cub(), cub.node)
	_cub_screw = _mesh(Aircraft.propeller(), cub.node)
	_cub_screw.position = Vector3(0, 1.35, -2.75)
	cub.s = _cub_way.len * 0.08
	cub.v = 34.0
	cub.state = CLIMB
	if life.night() > 0.3:
		cub.state = AWAY
		cub.node.visible = false

func _sightseeing(dt: float) -> void:
	if cub == null:
		return
	if cub.state == FALLING:
		cub.t += dt
		_fall(cub, dt)
		return
	if cub.state == GONE or cub.state == AWAY:
		cub.t += dt
		if cub.t > 60.0 and life.hour > 7.0 and life.hour < 17.0 and _alarm <= 0.0:
			_go(cub, CLIMB)
			cub.s = _cub_way.len * 0.55      # behind the mountain
			cub.node.visible = true
			_show_cub(1.0)
			cub.node.reset_physics_interpolation()
		return
	if life.night() > 0.4 and absf(cub.s - _cub_way.len * 0.55) < 40.0:
		_go(cub, AWAY)
		cub.node.visible = false
		return
	cub.s = fposmod(cub.s + cub.v * dt, _cub_way.len)
	_show_cub(1.0 - exp(-1.5 * dt))

func _show_cub(k: float) -> void:
	var q := _cub_way.at(cub.s)
	var d := _cub_way.dir(cub.s)
	var on := _cub_way.dir(fposmod(cub.s + 40.0, _cub_way.len))
	var y := 128.0 + 26.0 * sin(cub.s / _cub_way.len * TAU * 2.0) + (Land.height(q.x, q.y) * 0.5 if Land.shore(q.x, q.y) < 0.0 else 0.0)
	cub.vs = lerpf(cub.vs, y - cub.pos.y, 0.5)
	cub.pos = Vector3(q.x, lerpf(cub.pos.y, y, minf(k * 0.5, 1.0)), q.y)
	cub.head = atan2(d.x, -d.y)
	cub.roll = lerpf(cub.roll, clampf(atan(cub.v * cub.v / 9.8 * d.angle_to(on) / 40.0), -0.6, 0.6), k)
	cub.pitch = 0.03
	cub.node.transform = Transform3D(Basis(Vector3.UP, -cub.head) * Basis(Vector3.RIGHT, cub.pitch) * Basis(Vector3.FORWARD, cub.roll), cub.pos)
	_cub_screw.rotation.z = fposmod(_cub_screw.rotation.z + 1.9, TAU)

## Up where the air is cold: they cross the whole sky and draw a white line.
func _overhead(dt: float) -> void:
	_high_next -= dt
	if _high_next <= 0.0 and high.size() < 2:
		_high_next = randf_range(45.0, 90.0)
		var n := Node3D.new()
		add_child(n)
		_mesh(Aircraft.whole("wide", randi() % 3), n)
		var tail := _mesh(MeshUtil._cache.get("contrail") if MeshUtil._cache.has("contrail") else _keep("contrail", Aircraft.contrail(2600.0)), n)
		tail.position.y = 4.0
		tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mesh(Aircraft.lights("wide", false), n)
		var a := randf() * TAU
		var d := Vector3(sin(a), 0, -cos(a))
		var side := Country.side(d) * randf_range(-1600.0, 1600.0)
		n.transform = Transform3D(Basis(Vector3.UP, -a), Vector3(0, randf_range(950.0, 1250.0), 0) + side - d * 5200.0)
		n.reset_physics_interpolation()
		high.append([n, d * 150.0])
	for i in range(high.size() - 1, -1, -1):
		var h: Array = high[i]
		h[0].position += h[1] * dt
		if Vector2(h[0].position.x, h[0].position.z).length() > 8000.0:
			h[0].queue_free()
			high.remove_at(i)

static func _keep(key: String, m: ArrayMesh) -> ArrayMesh:
	MeshUtil._cache[key] = m
	return m

# ---------------------------------------------------------------- when it goes wrong

## A bomb of size `r` went off at `c`.
func blast(c: Vector3, r: float) -> void:
	for p in fleet + [cub]:
		if p == null or p.state in [AWAY, GONE, FALLING]:
			continue
		var d := _gap(p, c)
		if p.flying():
			if d < r * 2.0 + 4.0:
				shoot_down(p)
		elif d < r * 1.15:
			break_up(p, c, r)
		elif d < r * 1.9 and p.fuse < 0.0:      # splinters in the tank
			p.fuse = randf_range(7.0, 14.0)
			fires.light(p.node.global_transform * Vector3(Aircraft.KINDS[p.kind].half * 0.4, 2.6, 1.0), 1.5, 60.0, p.node)
	for i in range(high.size() - 1, -1, -1):
		if high[i][0].position.distance_to(c) < r * 2.0 + 25.0:
			var n: Node3D = high[i][0]
			var p := Flight.new()         # goes on as one of ours, without a stand
			p.kind = "wide"
			p.livery = 0
			p.stand = -1
			p.node = n
			p.pos = n.position
			p.head = atan2(high[i][1].x, -high[i][1].z)
			p.v = 150.0
			high.remove_at(i)
			_shot.append(p)
			shoot_down(p)
	if Vector2(maxf(maxf(Land.AIRPORT.position.x - c.x, c.x - Land.AIRPORT.end.x), 0.0), maxf(maxf(Land.AIRPORT.position.y - c.z, c.z - Land.AIRPORT.end.y), 0.0)).length() > r + 12.0:
		return
	_alarm = maxf(_alarm, 90.0)
	_scan = true
	if c.y > r:
		return
	for k: Vector2i in _marks:   # the paint goes with the ground it is on
		if Vector2((k.x + 0.5) * 90.0, (k.y + 0.5) * 90.0).distance_to(Vector2(c.x, c.z)) > r + 90.0:
			continue
		var n := 0
		for m: Array in _marks[k][1]:
			var off := Vector3(c.x - m[0].x, 0, c.z - m[0].z).rotated(Vector3.UP, -m[3])
			if m.size() == 4 and Vector2(maxf(absf(off.x) - m[1].x * 0.5, 0.0), maxf(absf(off.z) - m[1].y * 0.5, 0.0)).length() < r * 1.02:
				m.append(true)
				n += 1
		if n > 0:
			_draw_marks(k)
	var out := 0
	for l in _lamps:
		if l.size() == 4 and l[0].distance_to(c) < r * 1.15:
			l.append(true)
			out += 1
	if out > 0:
		_draw_lamps()
	for f in _fixed:
		if is_instance_valid(f[0]) and not f[0].has_meta("down") and _near_thing(f, c) < r * 1.2:
			_topple(f[0], c, r, 3.0)
	for v in carts:
		if not v.gone and v.node.position.distance_to(c) < r * 1.6:
			v.gone = true
			_topple(v.node, c, r, 4.0 if v.what != "crew" else 0.6)
	for i: int in bridges:
		var b: Bridge = bridges[i]
		if not b.gone and minf(b.cab.position.distance_to(c), b.from.distance_to(c)) < r * 1.3 + 4.0:
			b.gone = true
			for n in b.root.get_children():
				_topple(n, c, r, 5.0)

static func _near_thing(f: Array, c: Vector3) -> float:
	var q: Vector3 = Vector3(c.x - f[1].x, 0, c.z - f[1].z).rotated(Vector3.UP, -(f[0] as Node3D).rotation.y)
	return Vector2(maxf(absf(q.x) - f[2], 0.0), q.z).length()

func _gap(p: Flight, c: Vector3) -> float:
	var q := p.node.global_transform.affine_inverse() * c
	if p.kind == "cub":
		return q.length() - 3.0
	var k: Dictionary = Aircraft.KINDS[p.kind]
	var body := Vector3(maxf(absf(q.x) - k.r, 0.0), maxf(absf(q.y - k.axis) - k.r, 0.0), maxf(maxf(k.nose - q.z, q.z - k.nose - k.len), 0.0)).length()
	var wing := Vector3(maxf(absf(q.x) - k.half, 0.0), q.y - k.axis, maxf(maxf(k.le + 2.0 - q.z, q.z - k.le - k.sweep - 2.0), 0.0)).length()
	return minf(body, wing)

## A drawn thing becomes a body and falls over.
func _topple(n: Node3D, c: Vector3, r: float, mass: float) -> void:
	n.set_meta("down", true)
	var mi := n as MeshInstance3D
	var b := _wreck(mi.mesh, n.global_transform, mass)
	for l in mi.get_children():
		if l is Light3D:
			_spots.erase(l)
	n.queue_free()
	_kick(b, c, r)

func _wreck(m: Mesh, at: Transform3D, mass: float) -> RigidBody3D:
	var b := RigidBody3D.new()
	b.mass = mass
	b.angular_damp = 0.4
	var size := at.basis.get_scale()
	var cs := CollisionShape3D.new()
	var shape := m.create_convex_shape(true, true)
	if size.distance_to(Vector3.ONE) > 0.01:
		var pts := shape.points
		for i in pts.size():
			pts[i] *= size
		shape.points = pts
	cs.shape = shape
	b.add_child(cs)
	var mi := _mesh(m, b)
	mi.scale = size
	b.transform = Transform3D(at.basis.orthonormalized(), at.origin)
	b.set_meta("wreck", _time)
	add_child(b)
	b.reset_physics_interpolation()
	loose.append(b)
	props.append(b)
	return b

func _kick(b: RigidBody3D, c: Vector3, r: float) -> void:
	var mid := b.global_transform * b.center_of_mass
	var off := mid - c
	var f := clampf(1.5 - off.length() / (r * 2.6), 0.15, 1.2)
	b.linear_velocity += (Vector3(off.x, 0, off.z).normalized() * 0.6 + Vector3.UP * 0.9) * f * (5.0 + r * 0.7)
	b.angular_velocity += Vector3(randf_range(-1, 1), randf_range(-0.8, 0.8), randf_range(-1, 1)) * f * 1.6

## An airliner comes apart into nose, middle, tail and wings, and burns.
func break_up(p: Flight, c: Vector3, r: float) -> void:
	if p.state == GONE:
		return
	if _runway == p:
		_runway = null
	var from := p.node.global_transform
	var v := p.dir() * p.v + Vector3(0, p.vs if p.flying() else 0.0, 0)
	if p.state == PUSH:
		v = -v
	var mid := from * Vector3(0, 3.0, 0)
	if p.kind == "cub":
		var b := _wreck(Aircraft.cub(), from, 3.0)
		b.linear_velocity = v * 0.4
		fires.light(from.origin, 1.0, 40.0, b)
	else:
		for w in 5:
			var b := _wreck(Aircraft.part(p.kind, p.livery, w), from, [10.0, 14.0, 9.0, 7.0, 7.0][w])
			b.linear_velocity = v * randf_range(0.55, 0.8)
			_kick(b, c, r)
			if w == Aircraft.MIDDLE or w == Aircraft.LEFT or w == Aircraft.RIGHT:
				var k: Dictionary = Aircraft.KINDS[p.kind]
				var at := Vector3(0, k.axis, -2.0) if w == Aircraft.MIDDLE else Vector3(k.half * (-0.35 if w == Aircraft.LEFT else 0.35), k.axis - 0.6, 0.5)
				fires.light(from * at, 1.9 if p.kind == "wide" else 1.5, randf_range(70.0, 110.0), b)
	fx.explosion(mid, 8.0 if p.kind == "wide" else 6.0, life.night(), false)
	fx.puff(mid, 3.0, 16, true)
	sfx.play("explosion", mid, 4.0, 0.8, 0.05)
	sfx.play("collapse_rumble", mid, 1.0, 1.2, 0.3)
	var ground := not p.flying()
	if ground and p.state != FALLING and out.is_valid():      # down the slides
		for s: float in [-1.0, 1.0]:
			out.call(from * Vector3(s * 9.0, 0, 0), mid, 3)
	_go(p, GONE)
	p.node.visible = false
	p.fuse = -1.0
	_alarm = maxf(_alarm, 90.0) if ground else _alarm
	_scan = true
	if ground and absf(p.pos.z - RWY_Z) < WIDE + 12.0:
		closed = true
	if ground and p.kind != "cub":      # what is left in the tanks
		_bangs.append([randf_range(0.5, 1.4), Vector3(mid.x, 0.4, mid.z), 4.0])

func _burning(p: Flight, dt: float) -> void:
	p.fuse -= dt
	if p.fuse > 0.0:
		return
	p.fuse = -1.0
	if p.state in [AWAY, GONE] or p.flying():
		return
	if fires.near(p.pos, Aircraft.KINDS[p.kind].half).is_empty():      # they put it out in time
		return
	break_up(p, p.pos + Vector3(3, 0, 0), 5.0)

var _shot: Array[Flight] = []     # others that fall: those from high above

## Hit in the air: it burns, rolls over and goes down in a spiral.
func shoot_down(p: Flight) -> void:
	if p.state == FALLING or p.state == GONE:
		return
	if _runway == p:
		_runway = null
	_go(p, FALLING)
	p.spin = (1.0 if randf() < 0.5 else -1.0) * randf_range(0.10, 0.16)
	if p.kind == "cub":
		p.vs = 0.0
	var k: Dictionary = Aircraft.KINDS.get(p.kind, {half = 4.0, axis = 1.5})
	fires.light(p.node.global_transform * Vector3(k.half * 0.35 * signf(p.spin), k.axis, 0), 1.9, 90.0, p.node)
	if jump.is_valid():          # everybody has a parachute
		jump.call(p.pos, {"wide": 22, "cub": 1}.get(p.kind, 14), p.dir() * p.v)
	fx.explosion(p.pos, 5.0, life.night(), false)
	sfx.play("explosion", p.pos, 2.0, 1.2, 0.05)

func _fall(p: Flight, dt: float) -> void:
	var u := clampf(p.t / 5.0, 0.0, 1.0)
	p.roll += p.spin * (1.0 + 4.0 * u) * dt * (3.0 if absf(p.roll) < 1.0 else 1.6)
	p.head += p.spin * (1.0 + 2.2 * u) * dt * 2.0
	p.vs = maxf(p.vs - 7.0 * u * dt - 1.5 * dt, -62.0)
	p.v = move_toward(p.v, 48.0, 4.0 * dt)
	p.pitch = lerpf(p.pitch, clampf(atan(p.vs / maxf(p.v, 10.0)), -1.0, 0.1), 1.0 - exp(-0.9 * dt))
	p.pos += p.dir() * p.v * dt + Vector3(0, p.vs * dt, 0)
	if p.gear.is_empty():
		p.node.transform = Transform3D(Basis(Vector3.UP, -p.head) * Basis(Vector3.RIGHT, p.pitch) * Basis(Vector3.FORWARD, p.roll), p.pos)
	else:
		_show(p)
	if (_tick + p.stand) % 4 == 0 and p.pos.distance_to(focus) < 1500.0:
		fx.puff(p.pos - p.dir() * 8.0, 2.4, 3)
	var low := maxf(City.height(p.pos.x, p.pos.z), City.SEA_Y)
	var hit := p.pos.y <= low + 1.0
	if not hit and p.pos.y < 110.0:
		var b := City.building_at(p.pos.x, p.pos.z, 1.0)
		hit = b != null and p.pos.y < b.pos.y + b.size().y and not buildings.site.has(b)
	if not hit:
		return
	var at := Vector3(p.pos.x, maxf(p.pos.y, low), p.pos.z)
	p.pos = at + Vector3(0, 1.5, 0)
	p.vs = -4.0
	p.v *= 0.5
	p.node.position = p.pos
	p.node.rotation = Vector3(p.node.rotation.x * 0.4, p.node.rotation.y, p.node.rotation.z * 0.3)
	break_up(p, at + p.dir() * 6.0, 7.0)
	if Land.shore(at.x, at.z) > 2.0:
		splash.emit(at, 3.0)
	_bang(at, 4.0 if p.kind == "cub" else 7.0)

func _bang(at: Vector3, r: float) -> void:
	if crash.is_valid():
		crash.call(at, r)

## A new aircraft for one that is lost, once everything is in order again.
func _replace(p: Flight) -> void:
	if p.t < 200.0 or closed or _alarm > 0.0 or p.stand < 0:
		return
	_leave(p, 20.0)
	for c in carts:              # and new vehicles
		if c.gone and c.stand == p.stand:
			c.gone = false
			c.node = _mesh(Aircraft.vehicle("cart" if c.what == "tractor" and c.back > 0.0 else c.what), self, 520.0)
			_set_cart(c)

## Is there a hole in the runway, or a wreck on it?
func _look_at_runway() -> void:
	for i in range(loose.size() - 1, -1, -1):
		var b := loose[i]
		if not is_instance_valid(b):
			loose.remove_at(i)
		elif b.global_position.y < -30.0 or _time - float(b.get_meta("wreck")) > 200.0 and (_time - float(b.get_meta("wreck")) > 420.0 or b.global_position.distance_to(focus) > 260.0):
			props.erase(b)       # it has been taken away
			b.queue_free()
			loose.remove_at(i)
	for i in range(_shot.size() - 1, -1, -1):
		if _shot[i].state == GONE:
			_shot[i].node.queue_free()
			_shot.remove_at(i)
	if not _scan:
		return
	_hole = false
	var bad := false
	var x := WEST
	while x < EAST:
		for z: float in [-12.0, 0.0, 12.0]:
			if not terrain.solid_at(Vector3(x, -0.8, RWY_Z + z)):
				bad = true
		if x > EXIT_X - 40.0 and not terrain.solid_at(Vector3(x, -0.8, TAXI_Z)):
			_hole = true
		x += 6.0
	_hole = _hole or bad
	for b in loose:
		var m := b.global_transform * b.center_of_mass
		if absf(m.z - RWY_Z) < WIDE + 6.0 and m.x > WEST and m.x < EAST and b.mass > 2.0:
			bad = true
	if buildings.real.has(tower) and buildings.real[tower].dynamic.size() + buildings.real[tower].broken_count > 12:
		bad = true               # nobody left to guide them
	if closed and not bad:       # mended: new paint, new lamps
		for k in _marks:
			for m: Array in _marks[k][1]:
				m.resize(4)
			_draw_marks(k)
		for l in _lamps:
			l.resize(4)
		_draw_lamps()
	closed = bad
	_scan = closed or _hole or not loose.is_empty()
