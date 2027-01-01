class_name Squad
extends Node3D
## Fire engines, ambulances, police cars, army lorries... (C24). They come out of their garage, drive the shortest way
## that is still whole, everybody else moves over for them, and they stop at the kerb close to where they are needed.
## A unit that is hit by a blast is a wreck like any other car.

const WIDE := 1.1                # half the width of a unit
const KERB := 5.0                # a parked unit's middle, from the middle of the street: two wheels on the pavement, so that cars get past
const SIDE := 1.35               # a moving one's: between the middle of the road and the cars that have moved over
const SIDE_LINE := 2.05          # ... where the pillars of the railway stand in the middle
const LONG := {"fire": 8.0, "ladder": 9.0, "ambulance": 5.8, "police": 4.5, "truck": 7.0, "flak": 6.6, "press": 5.6, "dumper": 7.4, "flatbed": 7.9, "digger": 6.0, "van": 5.6, "dozer": 6.2, "roller": 4.8, "paver": 6.4, "marker": 4.0, "forklift": 3.6, "mixer": 8.6, "pump": 9.6}
const SPEED := {"fire": 17.0, "ladder": 16.0, "ambulance": 18.0, "police": 19.0, "truck": 15.0, "flak": 13.0, "press": 14.0, "dumper": 13.0, "digger": 12.0, "van": 12.0, "dozer": 11.0, "roller": 10.0, "paver": 10.0, "marker": 11.0, "forklift": 10.0, "mixer": 13.0, "pump": 13.0}
const SIREN := {"fire": "siren_fire", "ladder": "siren_fire", "ambulance": "siren_ambulance", "police": "siren_police"}
enum { GO, STAND, HOME, WRECK }

class Unit:
	var kind := ""
	var body: RigidBody3D
	var state := GO
	var path := PackedVector3Array()
	var way := PackedFloat32Array()      # metres to every point of the path
	var top := PackedFloat32Array()      # and how fast it may go there
	var i := 0
	var s := 0.0
	var v := 0.0
	var vmax := 16.0
	var pos := Vector3.ZERO
	var dir := Vector3.FORWARD
	var half := 4.0
	var siren := false:                  # lights and siren
		set(on):
			siren = on
			if horn:
				horn.playing = on and state != STAND
	var horn: AudioStreamPlayer3D
	var lights: Array[MeshInstance3D] = []
	var slot: Dictionary = {}
	var base: Dictionary = {}            # the station it belongs to
	var job = null                       # the incident it works at (Response.Incident)
	var crew: Array = []                 # People.Person
	var stuck := 0.0
	var stood := 0.0             # seconds since it last rolled
	var asked := 0               # how often it has asked a car to make room
	var cut_off := false                 # no way home, last time it looked
	var trail: Array[Vector3] = []       # where a digger has crawled from its place at the kerb
	var over := 0.0                      # metres it drives to the right of its way, to get round something
	var round_ := 0.0                    # ... and where it wants to be
	var back := 0.0                      # metres it still reverses
	var off := [Vector3.ZERO, Vector3.ZERO]      # how far its axles are still from the way it has just been given
	var seen := false
	var held := 0.0                      # seconds it has waited for its turn to drive home
	var gate := 0.0                      # ... and in the street, for another one to come out
	var give := 0.0                      # seconds it makes room for somebody who asked, and who that is
	var give_to := Vector3.ZERO
	var bend := Vector3.ZERO             # goes round somebody this way for a while
	var bend_for := 0.0
	var goal := Vector3.INF      # roadworks.gd: where it is driving to, by which corners it has been, and which is next
	var corner := Vector3.INF
	var been: Array[Vector3] = []
	var detour: Array[Vector3] = []      # round somebody who stands in the way: these points first
	var goal_was := Vector3.INF
	var look_at := 0.0                   # seconds until it looks for such a way again
	var s0 := 0.0
	var swing := 0.0                     # its front axle is this much further over than the back one
	var load := 0
	var age := 0.0
	var who = null               # the car or the cyclist that stands in its way
	var why := ""                       # what it waits for
	var id := 0
	var plant: Plant                     # a machine of the building site
	var turret: Node3D                   # ladder, arm of the digger, guns, body of the lorry
	func place(o: Vector3) -> Vector3:   # a place beside it: x to the right, z backwards
		return pos + dir.cross(Vector3.UP) * o.x - dir * o.z

signal arrived(u: Unit)
signal back(u: Unit)
signal lost(u: Unit)
signal blocked(u: Unit)          # the road is gone in front of it

var traffic: Traffic
var people: People
var terrain: DigTerrain
var sfx: Sfx
var fires: Fires
var units: Array[Unit] = []
var doors := {}                  # station -> the leaf of its garage door
var _edges := {}                 # street -> whole or not, until the next blast
var _tick := 0
var _ids := 0
var _box := BoxShape3D.new()
var _on: Array[StandardMaterial3D] = []

static func right(d: Vector3) -> Vector3:
	return d.cross(Vector3.UP)

func _ready() -> void:
	for c in [Color(1.0, 0.16, 0.12), Color(0.2, 0.45, 1.0)]:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 2.5
		_on.append(m)
	for st in City.stations:
		_front(st)

const SIGN := {"fire": "FIRE STATION", "police": "POLICE", "hospital": "HOSPITAL", "works": "PUBLIC WORKS", "press": "NEWS"}

## Garage door, drive and the sign over it.
func _front(st: Dictionary) -> void:
	var n := Node3D.new()
	add_child(n)
	n.global_transform = Transform3D(Basis.looking_at(-st.out), st.at)      # +Z points to the street
	var b: City.Building = st.b
	var mi := MeshInstance3D.new()
	mi.mesh = MeshUtil.cached("garage_%s" % st.kind, func(m: SurfaceTool):
		var c: Color = b.stripe
		MeshUtil.add_box(m, Vector3(0, 1.75, 0.04), Vector3(3.5, 3.5, 0.10), Color(0.07, 0.08, 0.10))
		for x: float in [-1.0, 1.0]:
			MeshUtil.add_box(m, Vector3(x * 1.9, 1.85, 0.12), Vector3(0.32, 3.7, 0.3), c)
		MeshUtil.add_box(m, Vector3(0, 3.75, 0.12), Vector3(4.12, 0.4, 0.3), c)
		MeshUtil.add_box(m, Vector3(0, 4.55, 0.22), Vector3(4.4, 1.05, 0.2), b.wall.darkened(0.35) if st.kind != "hospital" else Color(0.16, 0.48, 0.42))
		MeshUtil.add_box(m, Vector3(0, 0.02, 2.7), Vector3(3.6, 0.05, 5.0), Color(0.55, 0.55, 0.54))
		if st.kind == "hospital":
			for q in [Vector3(1.6, 0.5, 0.2), Vector3(0.5, 1.6, 0.2)]:
				MeshUtil.add_box(m, Vector3(0, 6.2, 0.2), q, Color(0.16, 0.48, 0.42)))
	n.add_child(mi)
	var leaf := MeshInstance3D.new()
	leaf.mesh = MeshUtil.cached("garage_leaf_%s" % st.kind, func(m: SurfaceTool):
		for k in 7:
			MeshUtil.add_box(m, Vector3(0, 0.25 + k * 0.5, 0), Vector3(3.46, 0.46, 0.08), Color(0.90, 0.90, 0.88) if st.kind != "fire" else Color(0.72, 0.16, 0.12))
			MeshUtil.add_box(m, Vector3(0, 0.0 + k * 0.5, 0), Vector3(3.46, 0.05, 0.06), Color(0.4, 0.4, 0.4)))
	n.add_child(leaf)
	leaf.position.z = 0.14
	var l := Label3D.new()
	l.text = Lang.t(SIGN[st.kind])
	l.font_size = 80
	l.pixel_size = 0.0072 if not Lang.zh else 0.009
	l.outline_size = 0
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	n.add_child(l)
	l.position = Vector3(0, 4.55, 0.34)
	doors[st.b] = leaf
	st.node = n
	st.open = 0.0

## Is anybody left there who could come?
func alive(st: Dictionary, buildings: Buildings) -> bool:
	if st.is_empty():
		return true
	return not buildings.site.has(st.b) and (not buildings.real.has(st.b) or (buildings.real[st.b] as Structure).broken_count < 25)

# ---------------------------------------------------------------- the way there

func forget_roads() -> void:
	_edges.clear()

static func offset(at: Vector3, d: Vector3) -> float:
	return SIDE_LINE if absf(d.z) > 0.5 and absf(absf(at.x) - Railway.X) < 1.0 else SIDE

## Can one drive from `at` along `d`, between these two distances from the middle of the crossing?
func passable(at: Vector3, d: Vector3, from := 0.0, to := City.BLOCK) -> bool:
	if not traffic.mess.has(Traffic._square(at + d * (from + 4.0))) and not traffic.mess.has(Traffic._square(at + d * (from + to) * 0.5)) and not traffic.mess.has(Traffic._square(at + d * (to - 4.0))):
		return true
	var u := from
	while u <= to:
		for w: float in [-2.2, 0.0, 2.2]:
			if not terrain.solid_at(at + d * u + right(d) * w + Vector3(0, -1.0, 0)):
				return false
		u += 3.0
	_box.size = Vector3(5.0, 1.2, maxf(to - from, 1.0))
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _box
	q.transform = Transform3D(Basis.looking_at(d), at + d * (from + to) * 0.5 + Vector3(0, 1.1, 0))
	var heavy := 0.0
	for h in get_world_3d().direct_space_state.intersect_shape(q, 24):
		var b := h.collider as RigidBody3D
		if b and not b.has_meta("driven") and not b.has_meta("person") and not b.has_meta("rail"):
			heavy += b.mass
	return heavy < 12.0

func _edge(at: Vector3, d: Vector3) -> bool:
	if not City.is_crossing(at + d * City.BLOCK):
		return false
	var k := City.street(at, d)
	if not _edges.has(k):
		_edges[k] = passable(at, d)
	return _edges[k]

const WAYS := [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]

## Crossings from one of `starts` ([crossing, direction one comes from], ...) until `goal` accepts one.
## Returns [number of the start, [[crossing, direction out of it]...]] or nothing.
func _search(starts: Array, goal: Callable) -> Array:
	var came := {}
	var line := []
	for i in starts.size():
		var k := [starts[i][0], starts[i][1]]
		if not came.has(k):
			came[k] = [null, i]
			line.append(k)
	while not line.is_empty():
		var k: Array = line.pop_front()
		if goal.call(k[0], k[1]):
			var out := []
			var n = k
			var first := 0
			while n != null:
				out.push_front(n)
				first = came[n][1]
				n = came[n][0]
			return [first, out]
		for d: Vector3 in WAYS:
			if d.dot(k[1]) < -0.5 or not _edge(k[0], d):
				continue
			var to := [(k[0] + d * City.BLOCK).round(), d]
			if not came.has(to):
				came[to] = [k, came[k][1]]
				line.append(to)
	return []

## Where a unit can go from where it is now: [crossing, direction, the first points of the way]
func _starts(u: Unit) -> Array:
	var out := []
	if u.path.is_empty() and not u.base.is_empty() and u.base.has("out"):
		var o: Vector3 = u.base.out
		var g: Vector3 = u.base.at
		var road := roundf((g + o * 10.0).dot(o.abs()) / City.BLOCK) * City.BLOCK
		var gap := absf(road - g.dot(o.abs()))
		for turn: float in [1.0, -1.0]:
			var d := right(o) * turn
			var near := City.crossing_at(g + d * 20.0)
			var next := (near if (near - g).dot(d) > 0.0 else near + d * City.BLOCK).round()
			var u0 := (g - next).dot(d) + City.BLOCK
			if not passable(next - d * City.BLOCK, d, clampf(u0 - 3.0, 0.0, City.BLOCK), City.BLOCK):
				continue
			var c := g + o * (gap - offset(next, d) * turn)
			var pts := [g - o * 5.0, g + o * 0.5]
			pts.append_array(_bow(c, o, d, 4.8))
			out.append([next, d, pts])
		return out
	var d := u.dir.round()
	if d.length() > 1.1 or d.length() < 0.9:
		d = Vector3(signf(u.dir.x), 0, 0) if absf(u.dir.x) > absf(u.dir.z) else Vector3(0, 0, signf(u.dir.z))
	var at := City.crossing_at(u.pos)
	var ahead := (at if (at - u.pos).dot(d) > 6.0 else at + d * City.BLOCK).round()
	var gone := City.BLOCK - (ahead - u.pos).dot(d)
	if City.is_crossing(ahead) and passable(ahead - d * City.BLOCK, d, clampf(gone + 3.0, 0.0, City.BLOCK - 1.0), City.BLOCK):
		out.append([ahead, d, [u.pos, u.pos + d * 2.0]])
	var behind := (ahead - d * City.BLOCK).round()
	if City.is_crossing(behind) and passable(behind, d, 0.0, clampf(gone, 1.0, City.BLOCK)):
		var across := (u.pos - behind).dot(right(d))
		var r := (across + offset(behind, d)) * 0.5
		var pts := [u.pos]
		for k in range(1, 9):
			var a := k / 8.0 * PI
			pts.append(u.pos - right(d) * r * (1.0 - cos(a)) + d * sin(a) * absf(r) * 1.15)
		out.append([behind, -d, pts])
	return out

## A bend from direction `a` to `b` round the corner `c`.
static func _bow(c: Vector3, a: Vector3, b: Vector3, r: float) -> Array:
	var out := []
	for k in 9:
		var t := k / 8.0
		out.append((c - a * r).lerp(c, t).lerp(c.lerp(c + b * r, t), t))
	return out

## The way across all these crossings, on the right-hand side of the road.
func _lay(pts: Array, ways: Array, last: Vector3) -> void:
	for i in ways.size():
		var n: Vector3 = ways[i][0]
		var d: Vector3 = ways[i][1]
		var e: Vector3 = ways[i + 1][1] if i + 1 < ways.size() else last
		if e == Vector3.ZERO:
			return
		if d.dot(e) > 0.5:
			pts.append(n - d * 9.0 + right(d) * offset(n, d))
			pts.append(n + d * 9.0 + right(d) * offset(n, d))
		else:
			pts.append_array(_bow(n + right(d) * offset(n, d) + right(e) * offset(n, e), d, e, 5.5 if right(d).dot(e) > 0.5 else 6.5))

## Sends a unit to a place at the kerb: {at (crossing), d, u (metres from there), pos}. False: no way there.
func send(u: Unit, slot: Dictionary) -> bool:
	var starts := _starts(u)
	var pts := []
	if slot.has("road"):
		return _send_out(u, slot, starts)
	var w := _search(starts, func(n: Vector3, d: Vector3) -> bool: return n == slot.at and d.dot(slot.d) > -0.5)
	if w.is_empty():
		return false
	pts = starts[w[0]][2].duplicate()
	_lay(pts, w[1], slot.d)
	var o := offset(slot.at, slot.d)
	var from := maxf(slot.u - 16.0, 9.0)
	for k in 7:
		var t := k / 6.0
		pts.append(slot.at + slot.d * lerpf(from, slot.u - 1.5, t) + right(slot.d) * lerpf(o, slot.get("off", KERB), smoothstep(0.0, 1.0, t)))
	pts.append(slot.pos)
	_take(u, pts)
	u.slot = slot
	u.state = GO
	return true

## Out into the country: to the end of the street, then along the roads.
func _send_out(u: Unit, slot: Dictionary, starts: Array) -> bool:
	var g: Dictionary = slot.gate
	var pts := []
	if u.path.is_empty() or City.in_streets(u.pos.x, u.pos.z):
		var w := _search(starts, func(n: Vector3, d: Vector3) -> bool: return n == g.at and d.dot(g.d) > -0.5)
		if w.is_empty():
			return false
		pts = starts[w[0]][2].duplicate()
		_lay(pts, w[1], g.d)
		pts.append_array(_country(slot.legs, true))
	else:
		return false
	_take(u, pts)
	u.slot = slot
	u.state = GO
	return true

static func _country(legs: Array, park: bool) -> Array:
	var pts := []
	for k in legs.size():
		var l: Array = legs[k]      # [road, from metre, to metre]
		var way := signf(l[2] - l[1])
		var s: float = l[1]
		while (l[2] - s) * way > 0.0:
			var q := Country.lane(l[0], s, way)
			var end := absf(l[2] - s)
			pts.append(q[0] + Country.side(q[1]) * (lerpf(1.6, 0.0, clampf(end / 9.0, 0.0, 1.0)) if park and k == legs.size() - 1 else -0.9))
			s += way * 3.0
	return pts

## Home again, into the garage (or out of the city, for those from outside).
func go_home(u: Unit) -> void:
	u.slot = {}
	u.siren = false
	var starts := _starts(u)
	var pts := []
	if u.base.has("out"):
		var o: Vector3 = u.base.out
		var g: Vector3 = u.base.at
		var d := right(o)
		var near := City.crossing_at(g - d * 20.0)
		var from := (near if (near - g).dot(d) < 0.0 else near - d * City.BLOCK).round()
		var w := _search(starts, func(n: Vector3, e: Vector3) -> bool: return n == from and e.dot(d) > -0.5)
		if not w.is_empty():
			pts = starts[w[0]][2].duplicate()
			_lay(pts, w[1], d)
			var road := roundf((g + o * 10.0).dot(o.abs()) / City.BLOCK) * City.BLOCK
			pts.append_array(_bow(g + o * (absf(road - g.dot(o.abs())) - offset(from, d)), d, -o, 4.8))
			pts.append(g + o * 0.5)
			pts.append(g - o * 5.0)
	elif u.base.has("gate"):
		var g: Dictionary = u.base.gate
		var w := _search(starts, func(n: Vector3, e: Vector3) -> bool: return n == g.at and e.dot(g.d) > -0.5)
		if not w.is_empty():
			pts = starts[w[0]][2].duplicate()
			_lay(pts, w[1], g.d)
			var r: Land.Road = g.road
			pts.append_array(_country([[r, 12.0, 150.0] if g.way > 0.0 else [r, r.len - 12.0, r.len - 150.0]], false))
	u.state = HOME
	u.held = 0.0
	u.gate = 0.0
	u.cut_off = pts.is_empty()
	if pts.is_empty():           # cut off: it stays until somebody has mended the road
		u.state = STAND
		u.age = 0.0
		u.job = null
		return
	_take(u, pts)

func _take(u: Unit, pts: Array) -> void:
	var p := PackedVector3Array()
	for q: Vector3 in pts:
		if p.is_empty():
			p.append(q)
			continue
		var a := p[-1]
		var d := a.distance_to(q)
		if d < 0.05:
			continue
		var n := ceili(d / 1.2)
		for k in n:
			p.append(a.lerp(q, (k + 1.0) / n))
	for turn in 2:               # rounds off what is left of the corners
		for i in range(1, p.size() - 1):
			p[i] = (p[i - 1] + p[i] * 2.0 + p[i + 1]) * 0.25
	var way := PackedFloat32Array([0.0])
	for i in range(1, p.size()):
		way.append(way[-1] + p[i].distance_to(p[i - 1]))
	var top := PackedFloat32Array()
	top.resize(p.size())
	top.fill(u.vmax)
	for i in range(2, p.size() - 2):
		var a := (p[i] - p[i - 2]).normalized()
		var b := (p[i + 2] - p[i]).normalized()
		var bend := a.angle_to(b) / maxf(p[i + 2].distance_to(p[i - 2]) * 0.5, 0.1)
		top[i] = minf(u.vmax, sqrt(6.5 / maxf(bend, 0.001)))
	top[-1] = 0.0
	for i in range(p.size() - 2, -1, -1):
		top[i] = minf(top[i], sqrt(top[i + 1] * top[i + 1] + 2.0 * 4.5 * p[i].distance_to(p[i + 1])))
	u.path = p
	u.way = way
	u.top = top
	u.i = 0
	u.s = 0.0
	u.stuck = 0.0
	if u.horn and u.siren:
		u.horn.playing = true
	_join(u)

## It starts from where it stands, not from where its way was drawn.
func _join(u: Unit) -> void:
	u.off = [Vector3.ZERO, Vector3.ZERO]
	u.s0 = u.s
	u.over = 0.0
	u.swing = 0.0
	u.round_ = 0.0
	u.back = 0.0
	if u.seen:
		var q := _axles(u, u.s)
		var o := [u.pos + u.dir * u.half * 0.5 - q[0], u.pos - u.dir * u.half * 0.5 - q[1]]
		if o[0].length() < 9.0 and o[1].length() < 9.0:
			for k in 2: o[k].y = 0.0
			u.off = o
	u.seen = true

func _point(u: Unit, s: float) -> Vector3:
	if s <= 0.0:
		return u.path[0] + (u.path[0] - u.path[1]).normalized() * -s
	if s > u.way[-1]:
		return u.path[-1] + (u.path[-1] - u.path[-2]).normalized() * (s - u.way[-1])
	var i := u.i
	while i > 0 and u.way[i] > s:
		i -= 1
	while i < u.path.size() - 2 and u.way[i + 1] < s:
		i += 1
	return u.path[i].lerp(u.path[i + 1], clampf((s - u.way[i]) / maxf(u.way[i + 1] - u.way[i], 0.001), 0.0, 1.0))

# ---------------------------------------------------------------- new units

## A unit in its garage, ready to be sent.
func make(kind: String, base: Dictionary) -> Unit:
	var u := Unit.new()
	_ids += 1
	u.id = _ids
	u.kind = kind
	u.base = base
	u.half = LONG[kind] * 0.5
	u.vmax = SPEED[kind]
	u.body = RigidBody3D.new()
	u.body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	u.body.freeze = true
	u.body.set_meta("driven", true)
	u.body.set_meta("unit", u)
	var size: Vector3 = Vector3(1.85, 1.2, 4.4) if kind == "police" else Vector3(2.2, 2.2, LONG[kind] - 0.2)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position.y = 0.3 + size.y * 0.5
	u.body.add_child(cs)
	Matter.make(u.body, "car" if kind == "police" else ("armour" if kind == "tank" else "lorry"), Matter.LOAD.get(kind, 0.0))
	var mi := MeshInstance3D.new()
	u.body.add_child(mi)
	if kind in Plant.KINDS:
		u.plant = Plant.make(kind)
		u.body.add_child(u.plant)
		u.turret = u.plant.turret
	else:
		mi.mesh = Fleet.mesh(kind)
		Fleet.fit(u)
	for k in 2:
		var bar := Fleet.beacon(kind, k) if u.plant == null else null
		if bar:
			var l := MeshInstance3D.new()
			l.mesh = bar
			l.material_override = _on[k]
			l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			l.visible = false
			u.body.add_child(l)
			u.lights.append(l)
	var beam := SpotLight3D.new()
	beam.name = "Beam"
	beam.position = Vector3(0, 0.9, -u.half - 0.1)
	beam.rotation.x = -0.14
	beam.light_color = Color(1.0, 0.93, 0.78)
	beam.light_energy = 6.0
	beam.spot_range = 20.0
	beam.spot_angle = 28.0
	beam.visible = traffic.headlights
	u.body.add_child(beam)
	add_child(u.body)
	if SIREN.has(kind) and sfx.has(SIREN[kind]):
		u.horn = sfx.make_loop(SIREN[kind], u.body, -10.0) as AudioStreamPlayer3D
		u.horn.playing = false
	if base.has("out"):
		u.dir = base.out
		u.pos = base.at - base.out * 5.0
	units.append(u)
	traffic.units = units
	_move(u)
	u.body.reset_physics_interpolation()
	return u

## Puts a unit on a road outside the city, on its way in.
func from_outside(kind: String, gate: Dictionary, back_m: float, slot: Dictionary) -> Unit:
	var r: Land.Road = gate.road
	var w := _search([[gate.at, -gate.d]], func(n: Vector3, d: Vector3) -> bool: return n == slot.at and d.dot(slot.d) > -0.5)
	if w.is_empty():
		return null
	var u := make(kind, {"gate": gate})
	var pts := _country([[r, back_m, 12.0] if gate.way > 0.0 else [r, r.len - back_m, r.len - 12.0]], false)
	_lay(pts, w[1], slot.d)
	var o := offset(slot.at, slot.d)
	for k in 7:
		var t := k / 6.0
		pts.append(slot.at + slot.d * lerpf(maxf(slot.u - 16.0, 9.0), slot.u - 1.5, t) + right(slot.d) * lerpf(o, slot.get("off", KERB), smoothstep(0.0, 1.0, t)))
	pts.append(slot.pos)
	_take(u, pts)
	u.slot = slot
	u.pos = u.path[0]
	u.dir = (u.path[1] - u.path[0]).normalized()
	_move(u)
	u.body.reset_physics_interpolation()
	return u

func dismiss(u: Unit) -> void:
	units.erase(u)
	if is_instance_valid(u.body):
		u.body.queue_free()

# ---------------------------------------------------------------- driving

func _physics_process(dt: float) -> void:
	_tick += 1
	traffic.priority.clear()
	for st in City.stations:
		var want := 0.0
		for u in units:
			if u.base == st and u.state != STAND and u.pos.distance_to(st.at) < 13.0:
				want = 1.0
		st.open = move_toward(st.open, want, dt * 1.1)
		doors[st.b].scale.y = maxf(1.0 - st.open * 0.94, 0.04)
		doors[st.b].position.y = 3.3 * st.open
	for i in range(units.size() - 1, -1, -1):
		var u := units[i]
		u.age += dt
		var blink := int(u.age * 5.0 + u.id) % 2
		for k in u.lights.size():
			u.lights[k].visible = u.siren and blink == k
		if not u.body.freeze:
			wreck(u, Vector3.ZERO)
			continue
		if not terrain.solid_at(Vector3(u.pos.x, City.height(u.pos.x, u.pos.z) - 1.0, u.pos.z)) and not Park.within(u.pos.x, u.pos.z):
			wreck(u, u.dir * u.v)
			continue
		if u.state in [GO, HOME]:
			_drive(u, dt)

func _drive(u: Unit, dt: float) -> void:
	# their lights turn red for everybody else a few seconds before; the others are waved through when they get there
	if u.siren or u.v > 0.5 or City.crossing_at(u.pos).distance_to(u.pos) < 9.0:      # also while it waits in the middle of one
		var at := City.crossing_at(u.pos + u.dir * (24.0 if u.siren else 14.0))
		if (u.siren or at.distance_to(u.pos) < 24.0) and (at - u.pos).dot(u.dir) > -9.0 and at.distance_to(u.pos) < 52.0 and City.in_streets(u.pos.x, u.pos.z) and \
			(u.siren or not _behind_cars(u, at) and _keep_out(u) == INF):
			traffic.priority[at.round()] = u.id
	if u.state == HOME and u.s - u.s0 < 0.4 and u.held < 25.0 and _not_yet(u):      # one after the other, not all at once into the same crossing
		u.held += dt
		u.v = 0.0
		return
	var want := minf(u.vmax, u.top[u.i])
	if u.back > 0.0:
		_reverse(u, dt)
		return
	u.stood = 0.0 if u.v > 1.0 else u.stood + dt
	var gap := _ahead(u)
	if u.round_ != 0.0 and u.asked == 0 and (_tick + u.id) % 20 == 0:      # past it: back to its own side when that is free
		var was := u.over
		u.over = 0.0
		if _ahead(u) > u.half + 9.0:
			u.round_ = 0.0
		u.over = was
	var yard := _yard(u) if u.state == HOME and u.gate < 40.0 else INF
	if yard < gap:
		gap = yard
		u.why = "gate"
		u.who = null
		u.stuck = 0.0
		if u.v < 0.5:
			u.gate += dt
	var full := INF if u.siren or u.stood > 40.0 else _keep_out(u)
	if full < gap:
		gap = full
		u.why = "full"
		u.who = null
		u.stuck = 0.0
	want = minf(want, sqrt(2.0 * 6.0 * maxf(gap - 0.6, 0.0)))
	u.v = move_toward(u.v, want, (4.0 if want > u.v else 12.0) * dt)
	if u.v < 0.1 and u.s < u.way[-1] - 0.5:
		u.v = 0.0 if gap < 1.0 else 0.6
		u.stuck += dt
		if u.stuck > 6.0:
			u.stuck = 3.0
			if u.state == HOME and u.gate < 40.0 and u.way[-1] - u.s < 27.0 and _yard_busy(u):      # nose to nose in the drive: back into the street
				u.round_ = 0.0
				u.back = 29.0 - (u.way[-1] - u.s)
			elif not _shove(u):
				u.asked += 1
				if u.state == GO and u.way[-1] - u.s < 12.0 and not u.why.begins_with("car"):
					halt(u)      # another one stands there: near enough
					return
				elif u.state == HOME and u.asked % 7 == 6:      # wedged in between others who go home too: they all give it room
					for o in units:
						if o != u and o.state == HOME and o.pos.distance_to(u.pos) < u.half + o.half + 3.0:
							o.back = 8.0
				elif not _queueing(u) or u.asked > 25:
					_get_round(u)
	elif u.v > 1.0:
		u.stuck = 0.0
		u.asked = 0
	var side := Vector2(u.over, u.swing)
	_shift(u, u.v * dt)
	if u.v > 0.0 and _hits(u, u.s + u.v * dt):      # whatever happens, two of them never stand in one another
		u.over = side.x
		u.swing = side.y
		if _hits(u, u.s + u.v * dt):      # not even straight on, without swinging out
			u.stuck += dt
			u.v = 0.0
			_move(u)
			return
	u.s += u.v * dt
	while u.i < u.path.size() - 2 and u.way[u.i + 1] < u.s:
		u.i += 1
	_seat(u)
	if u.s >= u.way[-1] - 0.35 or u.s > u.way[-1] - 1.5 and u.v < 0.7:
		u.v = 0.0
		if u.state == HOME:
			back.emit(u)
			dismiss(u)
		else:
			u.state = STAND
			u.age = 0.0
			if u.horn:
				u.horn.playing = false
			arrived.emit(u)

## The drive of a station is one lorry wide: whoever comes home lets the others out first, before he turns in.
func _yard(u: Unit) -> float:
	var left := u.way[-1] - u.s
	if left < 27.0 or left > 60.0 or not u.base.has("out"):
		return INF
	return left - 27.0 if _yard_busy(u) else INF

func _yard_busy(u: Unit) -> bool:
	return u.base.has("out") and units.any(func(o): return o != u and o.state == GO and o.base.get("at", Vector3.INF) == u.base.at and o.pos.distance_to(u.base.at) < 14.0)

## Nobody in the garage or in the drive, nor just turning into it.
func gate_free(st: Dictionary) -> bool:
	return units.all(func(o): return o.pos.distance_to(st.at) > 12.0 and not (o.state == HOME and o.base.get("at", Vector3.INF) == st.at and o.way[-1] - o.s < 27.0 and o.stood < 40.0))

## Metres from its nose to the stop line of the crossing `at`.
func _to_line(u: Unit, at: Vector3) -> float:
	return (at - u.pos).dot(u.dir) - (Traffic.STOP_AT - 2.2) - u.half

## Metres to the stop line of a crossing it cannot leave on the other side, or INF: it does not stop in the middle of one.
func _keep_out(u: Unit) -> float:
	if maxf(absf(u.dir.x), absf(u.dir.z)) < 0.92 or not City.in_streets(u.pos.x, u.pos.z):
		return INF
	var at := City.crossing_at(u.pos + u.dir * 20.0).round()
	var l := _to_line(u, at)
	if l < 0.3 or l > 16.0 or u.v * u.v / 12.0 > l or not City.is_crossing(at) or absf((at - u.pos).dot(right(u.dir))) > 9.0:
		return INF
	return INF if _way_out(u, at) else l

## Is there room for it on the other side of the crossing? It does not stop in the middle of one.
func _way_out(u: Unit, at: Vector3) -> bool:
	var s := u.s + (at - u.pos).dot(u.dir)
	while s < u.way[-1] and _point(u, s).distance_to(at) < Traffic.STOP_AT + 1.0:
		s += 1.0
	if s >= u.way[-1]:
		return true
	var d := (_point(u, s + 1.0) - _point(u, s)).normalized()
	var p := _point(u, s) + d * u.half
	for c in traffic.cars:
		if not c.waiting and c.v < 1.0 and c.dir.dot(d) > 0.5:
			var rel: Vector3 = Traffic.seat(c) - p
			if absf(rel.dot(d)) < u.half + 2.8 and absf(rel.dot(right(d))) < 2.0:
				return false
	for o in units:
		if o != u and o.state != STAND and o.v < 1.0 and o.dir.dot(d) > 0.5:
			var rel := o.pos - p
			if absf(rel.dot(d)) < u.half + o.half + 0.6 and absf(rel.dot(right(d))) < 2.0:
				return false
	return true

## Cars wait at the line in front of it: red for everybody would hold them there, and itself behind them.
func _behind_cars(u: Unit, at: Vector3) -> bool:
	var r := right(u.dir)
	var line := (at - u.pos).dot(u.dir)
	for c in traffic.cars:
		if c.waiting or c.dir.dot(u.dir) < 0.7 or c.at != at.round():
			continue
		var rel := c.pos - u.pos
		var a := rel.dot(u.dir)
		if a > 0.0 and a < line - 10.0 and absf(rel.dot(r)) < 3.2:
			return true
	return false

## Somebody near here is just driving off, or is to go first.
func _not_yet(u: Unit) -> bool:
	for o in units:
		if o == u or o.state != HOME or o.pos.distance_squared_to(u.pos) > 18.0 * 18.0:
			continue
		if o.s - o.s0 >= 0.4:
			if o.stuck < 2.5: return true
		elif o.id < u.id:
			return true
	return false

## Its axles are on its way; the front one is already further over when it swings out.
func _axles(u: Unit, s: float) -> Array:
	var a := _point(u, s + u.half * 0.5)
	var b := _point(u, s - u.half * 0.5)
	var r := right((a - b).normalized()) if a.distance_to(b) > 0.1 else right(u.dir)
	var swing := u.swing
	var left := clampf(1.0 - (s - u.s0) * 0.09, 0.0, 1.0)      # and gets onto it bit by bit as it rolls
	left = left * left * (3.0 - 2.0 * left)
	return [a + r * (u.over + swing) + u.off[0] * left, b + r * (u.over - swing) + u.off[1] * left]

## Over by as much as `roll` metres of driving allow: first the nose comes round, then the rest follows.
func _shift(u: Unit, roll: float) -> void:
	var to := u.round_ if u.way[-1] - u.s > 9.0 else 0.0
	u.swing = move_toward(u.swing, clampf(to - u.over, -1.0, 1.0) * 0.19 * u.half, roll * 0.25)
	u.over = move_toward(u.over, to, roll * absf(u.swing) * 2.0 / maxf(u.half, 1.0))

func _seat(u: Unit) -> void:
	var q := _axles(u, u.s)
	u.pos = (q[0] + q[1]) * 0.5
	if q[0].distance_to(q[1]) > 0.1:
		u.dir = (q[0] - q[1]).normalized()
	_move(u)

## Would it stand in another one, or in the player's lorry, when it is at `s` (and does not come out of it by that)?
func _hits(u: Unit, s: float) -> bool:
	var q := _axles(u, s)
	var at: Vector3 = (q[0] + q[1]) * 0.5
	var d: Vector3 = (q[0] - q[1]).normalized()
	var me := Vector2(WIDE - 0.05, u.half)
	for o in units:
		if o != u and o.pos.distance_squared_to(at) < 400.0 and _into(u, at, d, me, o.pos, o.dir, Vector2(WIDE - 0.05, o.half)):
			return true
	for o in traffic.loose:
		if o.pos.distance_squared_to(at) < 400.0 and _into(u, at, d, me, o.pos, o.dir, Vector2(o.wide, o.half)):
			return true
	return false

## Standing at `at` it would touch the other one; whoever touches already may only get away from it.
static func _into(u: Unit, at: Vector3, d: Vector3, me: Vector2, p: Vector3, e: Vector3, it: Vector2) -> bool:
	return Traffic._boxes(at, d, me, p, e, it) and (at.distance_to(p) < u.pos.distance_to(p) or not Traffic._boxes(u.pos, u.dir, me, p, e, it))

## Something does not move out of its way: on the other side of it, or back a little and once more.
func _get_round(u: Unit) -> void:
	var was := u.round_
	var best := 0.0
	var far := 2.5
	var sides := [-2.7, 2.2, -4.6]      # to the left first, over the middle of the road
	if was != 0.0 and units.any(func(o): return o != u and o.state != STAND and o.dir.dot(u.dir) < -0.7 and o.pos.distance_to(u.pos) < u.half + o.half + 9.0):
		sides.push_front(0.0)    # somebody comes the other way, round something as well: each to its own side of the road
	for side: float in sides:
		if side == was:
			continue
		var q := u.pos + right(u.dir) * (side - u.over) + u.dir * (u.half + 2.0)
		if City.building_at(q.x, q.z, 1.2) or Railway.blocked(q.x, q.z, 1.2) or Metro.blocked(q.x, q.z, 1.2) or not terrain.solid_at(Vector3(q.x, City.height(q.x, q.z) - 1.0, q.z)):
			continue
		var keep := u.over
		u.over = side
		var g := _ahead(u)
		u.over = keep
		if g > far:
			far = g
			best = side
			if side == 0.0:
				u.round_ = 0.0
				u.back = 5.0
				return
	u.round_ = best
	u.back = 5.0 if u.asked % 2 == 0 or best != 0.0 else 0.0

func _reverse(u: Unit, dt: float) -> void:
	var step := 1.6 * dt
	u.back -= step
	u.v = 0.0
	var side := Vector2(u.over, u.swing)
	u.over = move_toward(u.over, u.round_, step * 0.2)
	u.swing = move_toward(u.swing, 0.0, step * 0.2)
	var behind := u.pos - u.dir * (u.half + 1.0)
	if _hits(u, u.s - step):     # its nose would sweep into somebody: straight back first
		u.over = side.x
		u.swing = side.y
	if u.s < -9.0 or City.building_at(behind.x, behind.z, 1.2) or _hits(u, u.s - step) or not terrain.solid_at(Vector3(behind.x, City.height(behind.x, behind.z) - 1.0, behind.z)) or \
		traffic.cars.any(func(c): return not c.waiting and Traffic.seat(c).distance_to(behind) < 3.2) or people.list.any(func(p): return p.on_ground() and p.pos.distance_to(behind) < 1.6) or \
		(traffic.cycles and traffic.cycles.rides.any(func(b): return b.out and b.pos.distance_to(behind) < 2.2)):
		u.back = 0.0
		u.over = side.x
		u.swing = side.y
		for o in units:          # the one right behind it gives it room, or neither ever gets away
			if o != u and o.state != STAND and o.v < 0.7 and o.back <= 0.0 and o.dir.dot(u.dir) > 0.5 and (o.pos - u.pos).dot(u.dir) < 0.0 and o.pos.distance_to(u.pos) < u.half + o.half + 2.5:
				o.back = 6.0
		return
	u.s -= step
	while u.i > 0 and u.way[u.i] > u.s:
		u.i -= 1
	_seat(u)

func _move(u: Unit) -> void:
	var was := u.body.global_transform
	Matter.move(u.body, Transform3D(Basis.looking_at(u.dir), u.pos + Vector3(0, 0.02, 0)))
	if u.plant:
		var d := u.pos - was.origin
		if d.length_squared() < 4.0:
			u.plant.roll(d.dot(u.dir), (-was.basis.z).signed_angle_to(u.dir, Vector3.UP))

## Metres until the way of `u` touches a box on the road, or INF. `rel` is where the box is from here.
func _touch(u: Unit, line: Array, p: Vector3, d: Vector3, half: float, wide: float) -> float:
	var r := right(d)
	for q: Array in line:
		var o: Vector3 = q[0] - p
		if absf(o.dot(d)) < half + WIDE and absf(o.dot(r)) < wide + WIDE + 0.12:
			return q[1] - u.half
	return INF

## Free metres in front, along the way it is going to take.
func _ahead(u: Unit) -> float:
	var sight := u.half + 5.0 + u.v * 1.5
	var out := INF
	u.why = ""
	u.who = null
	var line := []
	var k := u.half * 0.6
	while k < sight:
		var q := _point(u, u.s + k)
		if u.over != 0.0:
			q += right((_point(u, u.s + k + 0.5) - q).normalized()) * u.over
		line.append([q, k])
		k += 1.1
	var reach := (sight + 8.0) * (sight + 8.0)
	for o in units:
		if o == u or o.state == HOME and u.state == GO and u.id < o.id or o.pos.distance_squared_to(u.pos) > reach:
			continue
		if absf(u.dir.dot(o.dir)) < 0.7 and u.id < o.id and o.v > 0.5:      # two at a crossing: the older one goes first
			if (o.pos - u.pos).dot(u.dir) < 0.5 or _touch(u, line, o.pos, o.dir, o.half, WIDE) > 3.5:      # but not into it when it is there already
				continue
		if (o.pos - u.pos).dot(u.dir) > 0.5:
			var g := _touch(u, line, o.pos, o.dir, o.half, WIDE) - 0.5
			if g < out:
				out = g
				u.why = "%s %d" % [o.kind, o.state]
				u.who = null
	for o in _lying(u, reach):
		if (o.pos - u.pos as Vector3).dot(u.dir) > 0.5:
			var g := _touch(u, line, o.pos, o.dir, o.half, o.wide) - 0.5
			if g < out:
				out = g
				u.why = "wreck"
				u.who = o.body if o is Dictionary and o.get("body") in traffic.wrecks else null
	for c in traffic.cars:
		if c.waiting or c.pos.distance_squared_to(u.pos) > reach:
			continue
		var at := Traffic.seat(c)
		if (at - u.pos).dot(u.dir) > 0.5:
			var g := _touch(u, line, at, c.dir, 2.2, 0.9) - 0.6
			if g < out:
				out = g
				u.why = "car " + c.why
				u.who = c
		var stops := INF             # how far it will come: up to its red light
		if c.along() < -13.0 and traffic.light(c.dir, c.at) == 2:
			stops = -13.0 - c.along()
		if u.v < 3.5 and u.stuck < 3.0 and c.v > 2.0 and c.dir.dot(u.dir) < 0.5:      # pulling out into the road: is somebody coming who will be there in a moment?
			for soon: float in [0.6, 1.2]:
				var then := at + c.dir * minf(c.v * soon, stops)
				if (then - u.pos).dot(u.dir) > 0.5 and _touch(u, line, then, c.dir, 2.2, 0.9) < u.half + 5.0:
					out = minf(out, 0.0)
					u.why = "car coming"
					u.who = null
		elif u.v >= 3.5 and c.v > 3.0 and absf(c.dir.dot(u.dir)) < 0.5 and c.along() > -13.0:      # it is crossing already: where will both of them be?
			for soon: float in [0.4, 0.8, 1.2, 1.6]:
				var then := at + c.dir * c.v * soon
				if (then - u.pos).dot(u.dir) < 0.5:
					continue
				var g := _touch(u, line, then, c.dir, 2.2, 0.9) - 0.6
				if g < out and g < u.v * soon + 3.0 and g > u.v * soon - u.half * 2.0 - 4.0:
					out = g
					u.why = "car crossing"
					u.who = null
	for b in traffic.cycles.rides if traffic.cycles else []:
		if b.out and b.side < 1.2 and b.pos.distance_squared_to(u.pos) < reach and (b.pos - u.pos).dot(u.dir) > 0.5:
			var g := _touch(u, line, b.pos, b.dir, 0.9, 0.3) - 0.5
			if g < out:
				out = g
				u.why = "bicycle"
				u.who = b
	if traffic.country and not City.in_streets(u.pos.x, u.pos.z):
		for c in traffic.country.cars:
			if c.state != Country.PARKED and c.pos.distance_squared_to(u.pos) < reach and (c.pos - u.pos).dot(u.dir) > 0.5:
				out = minf(out, _touch(u, line, c.pos, c.dir, 2.2, 0.8) - 0.6)
	for p in people.list:
		if p.duty or not p.on_ground() or p.pos.distance_squared_to(u.pos) > reach:
			continue
		var side := (p.pos - u.pos).dot(right(u.dir))
		var off := (p.pos - u.pos).dot(u.dir)
		if absf(side) < WIDE + 0.45:
			if u.v > 0.2 and absf(off) < u.half + 0.6:      # jumps aside
				p.pos += right(u.dir) * (0.07 if side > 0.0 else -0.07)
			elif u.stuck > 2.0 and off > 0.0 and off < u.half + 3.0:      # it has been waiting for them: they make room
				p.pos += right(u.dir) * (0.03 if side > 0.0 else -0.03)
		if (p.pos - u.pos).dot(u.dir) > 0.0:
			var g := _touch(u, line, Vector3(p.pos.x, u.pos.y, p.pos.z), u.dir, 0.3, 0.3) - 0.5
			if g < out:
				out = g
				u.why = "somebody"
				u.who = null
	if _tick % 3 == u.id % 3 and u.i < u.path.size() - 2:      # is there still a road?
		for e: float in [u.half + 1.0, u.half + 3.5]:
			var q := _point(u, u.s + e)
			if traffic.mess.has(Traffic._square(q)) and not terrain.solid_at(Vector3(q.x, City.height(q.x, q.z) - 1.0, q.z)):
				u.v = minf(u.v, 2.0)
				blocked.emit(u)
				return 0.0
	return out

## The player's vehicles, and wrecks too heavy to be pushed aside.
func _lying(u: Unit, reach: float) -> Array:
	var out: Array = traffic.loose.filter(func(o): return o.pos.distance_squared_to(u.pos) < reach)
	for b in traffic.wrecks:
		if is_instance_valid(b) and b.mass > 0.9 and b.global_position.distance_squared_to(u.pos) < reach and absf(b.global_position.y - u.pos.y) < 2.5:
			var s := Matter.of(b)
			var f: Vector3 = -b.global_basis.z
			f.y = 0.0
			if f.length() > 0.2:
				out.append({"body": b, "pos": Vector3(b.global_position.x, u.pos.y, b.global_position.z), "dir": f.normalized(), "half": s.long * 0.5, "wide": minf(s.thin * 0.5 + 0.2, 1.2)})
	return out

## Behind another one that waits itself: no reason to squeeze past.
func _queueing(u: Unit) -> bool:
	for o in units:
		if o != u and o.v < 0.7 and o.state != STAND and o.dir.dot(u.dir) > 0.7:
			var rel := o.pos - u.pos
			var a := rel.dot(u.dir)
			if a > 0.5 and a < u.half + o.half + 3.0 and absf(rel.dot(right(u.dir))) < 1.5:
				return true
	return false

## Gets a car out of the way that has stood there for too long. False: it was not a car.
func _shove(u: Unit) -> bool:
	var r := right(u.dir)
	if u.who is Traffic.Car and u.who in traffic.cars:      # round the bend perhaps, not straight ahead
		if not u.siren and u.who.why in ["", "car"] and not u.who.path[0].has("turn") and u.who.dir.dot(u.dir) > 0.7 and traffic.light(u.who.dir, u.who.at) > 0:
			return true          # it waits for the light, like everybody
		u.asked += 1
		var parked: bool = u.who.parked
		traffic.shoo(u.who, not u.siren and u.asked < 12)
		return not parked or u.asked < 3      # parked, and cannot get out either with a lorry beside it: back and round it
	if u.who is RigidBody3D and u.asked >= 3:      # no way round it either: shoulders it to the kerb, bit by bit
		var b: RigidBody3D = u.who
		var off := (b.global_position - u.pos).dot(r)
		Matter.push(b, (r * (1.0 if off > -0.3 else -1.0) + u.dir * 0.4).normalized(), 4.5)
		u.asked += 1
		return true
	if u.who is Cycles.Ride:
		u.asked += 1
		u.who.give = 5.0
		return u.asked < 8      # he cannot get away either: past him, slowly
	for c in traffic.cars:
		if c.waiting:
			continue
		var rel := Traffic.seat(c) - u.pos
		var a := rel.dot(u.dir)
		if a > 0.0 and a < u.half + 7.0 and absf(rel.dot(r)) < 3.2:
			u.asked += 1
			traffic.shoo(c, not u.siren and u.asked < 12)
			return true
	for b in traffic.cycles.rides if traffic.cycles else []:
		if b.out and b.side < 1.2:
			var rel: Vector3 = b.pos + right(b.dir) * b.side - u.pos
			if rel.dot(u.dir) > 0.0 and rel.dot(u.dir) < u.half + 4.0 and absf(rel.dot(r)) < 2.6:
				b.give = 5.0
				return true
	return false

## Stops where it is: that is as near as it gets.
func halt(u: Unit) -> void:
	u.state = STAND
	u.age = 0.0
	u.v = 0.0
	if u.horn:
		u.horn.playing = false
	arrived.emit(u)

## `burns`: hit by something that sets it on fire, not just bumped.
func wreck(u: Unit, vel: Vector3, burns := true) -> void:
	units.erase(u)
	u.state = WRECK
	if u.horn:
		u.horn.playing = false
		u.horn = null
	for l in u.lights:
		l.visible = false
	u.body.get_node("Beam").visible = false
	u.body.remove_meta("driven")
	u.body.remove_meta("unit")
	u.body.freeze = false
	u.body.sleeping = false
	u.body.linear_velocity += vel
	u.body.angular_velocity += Vector3(randf_range(-1.5, 1.5), randf_range(-1, 1), randf_range(-1.5, 1.5))
	traffic.wrecks.append(u.body)
	traffic.watch_out(u.pos, 10.0)
	if fires and burns:
		fires.light(u.pos + Vector3(0, 1.6, 0), 0.9, 45.0, u.body)
	lost.emit(u)

func blast(c: Vector3, r: float) -> void:
	forget_roads()
	for u: Unit in units.duplicate():
		var off := u.pos + Vector3(0, 1, 0) - c
		var d := off.length()
		if d < r * 1.5:
			wreck(u, (off.normalized() * 0.8 + Vector3.UP) * (3.0 + r * 0.9) * (1.0 - d / (r * 1.9)))
