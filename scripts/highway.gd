class_name Highway
extends Node3D
## The coast motorway (C36): out of a tunnel in the north, on pillars along the east side of the city, over the sea and into
## a tunnel again. Two lanes each way. Cars keep their distance, overtake, merge from the ramps and leave by them. A piece
## that is shot away stops the traffic; later it is put back span by span.

const X := 312.0
const TOP := 7.6
const INNER := 2.45
const OUTER := 5.85
const HALF := 8.7
const SPAN := 14.0
const BIT := 7.0                 # a piece of a ramp
const HANDOVER := 20.0           # metres from the crossing where a car leaves the ramp
const WAY := [[312, -486, 0.7], [312, -440, 0.9], [312, -330, 7.6], [312, 0, 7.6], [312, 290, 7.6], [328, 350, 7.6], [385, 389, 7.6], [470, 394, 5.0], [530, 394, 1.6], [590, 394, 1.2]]
const SOUTH_GATE := 548.0

class Span:
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	var wide := 0.0
	var foot := Vector3.ZERO     # of its pillar; y: the ground. zero: it has none
	var node: MeshInstance3D
	var solid: StaticBody3D
	var broken := 0.0            # seconds since
	var rising := -1.0

class Ramp:
	var on := true               # onto the motorway, or off it
	var way := 1.0
	var join := 0.0              # where it meets the motorway
	var pts := PackedVector3Array()
	var len := 0.0
	var gate := {}
	var spans: Array[Span] = []

class Rider:
	var body: RigidBody3D
	var kind := ""
	var way := 1.0
	var s := 0.0
	var lat := OUTER
	var want := OUTER
	var v := 18.0
	var vmax := 20.0
	var half := 2.4
	var ramp: Ramp               # on it now
	var off: Ramp                # wants to leave there
	var town := -1
	var gap := INF
	var pos := Vector3.ZERO
	var dir := Vector3.FORWARD
	var pause := 0.0

static var line := PackedVector3Array()      # every 2 m
static var ramps: Array[Ramp] = []

var scene: Node
var traffic: Traffic
var riders: Array[Rider] = []
var spans: Array[Span] = []
var through := 0
var merged := 0
var left := 0
var mended := 0
var _tick := 0
var _gantry: MeshInstance3D
var _busy: Span
var hold := false                # nothing is put back by itself: somebody has to bring the pieces (missions.gd)

# ---------------------------------------------------------------- where it runs (before the city is built)

static func _even(p: PackedVector3Array, step: float) -> PackedVector3Array:
	var out := PackedVector3Array([p[0]])
	var rest := step
	for i in p.size() - 1:
		var a := p[i]
		var l := a.distance_to(p[i + 1])
		var at := 0.0
		while l - at >= rest:
			at += rest
			out.append(a.lerp(p[i + 1], at / l))
			rest = step
		rest -= l - at
	return out

static func at_line(s: float) -> Vector3:
	var u := clampf(s / 2.0, 0.0, line.size() - 1.001)
	return line[int(u)].lerp(line[int(u) + 1], u - int(u))

static func length() -> float:
	return (line.size() - 1) * 2.0

static func _s_of(z: float) -> float:
	for i in line.size():
		if line[i].z >= z:
			return (i - 1 + (z - line[i - 1].z) / maxf(line[i].z - line[i - 1].z, 0.01)) * 2.0 if i > 0 else 0.0
	return 0.0

static func plan() -> void:
	var c := Curve3D.new()
	for i in WAY.size():
		var m := Vector3(WAY[i][0], WAY[i][2], WAY[i][1])
		var p: Array = WAY[maxi(i - 1, 0)]
		var q: Array = WAY[mini(i + 1, WAY.size() - 1)]
		var d := Vector3(q[0] - p[0], 0, q[1] - p[1]).normalized()
		var l := minf(Vector2(m.x - p[0], m.z - p[1]).length(), Vector2(m.x - q[0], m.z - q[1]).length()) * 0.36 if i > 0 and i < WAY.size() - 1 else 0.0
		c.add_point(m, -d * l, d * l)
	line = _even(c.tessellate_even_length(7, 1.0), 2.0)
	ramps = []
	_ramp(true, 1.0, 136.0, [[286, 138.7], [292, 138.7], [297, 140.8], [299, 145.7], [299, 152], [299, 250], [306.15, 288]], 152.0, 250.0, 288.0)
	_ramp(false, 1.0, -136.0, [[306.15, -290], [299, -252], [299, -155], [299, -145.7], [297, -140.8], [292, -138.7]], -155.0, -252.0, -290.0)
	_ramp(false, -1.0, 68.0, [[317.85, 232], [325, 194], [325, 92], [325, 74.3], [322.4, 67.9], [316, 65.3], [292, 65.3]], 92.0, 194.0, 232.0)
	_ramp(true, -1.0, -68.0, [[286, -65.3], [316, -65.3], [322.4, -67.9], [325, -74.3], [325, -86], [325, -188], [317.85, -224]], -86.0, -188.0, -224.0)
	var clear := func(p: Vector3) -> bool: return not near(p, 3.0)
	City.palms = City.palms.filter(clear)
	City.street_trees = City.street_trees.filter(clear)
	City.lamps = City.lamps.filter(func(l): return clear.call(l[0]))
	Land.woods = Land.woods.filter(func(w): return clear.call(w[0]) and not (absf(w[0].x - X) < 30.0 and w[0].z < -440.0 and w[0].z > -520.0))

## The height goes from the ground at z = `low` up to the motorway at z = `high`.
static func _ramp(on: bool, way: float, z: float, p: Array, low: float, high: float, meet: float) -> void:
	var r := Ramp.new()
	r.on = on
	r.way = way
	var c := Curve3D.new()
	for i in p.size():
		var m := Vector3(p[i][0], 0, p[i][1])
		var a := Vector3(p[maxi(i - 1, 0)][0], 0, p[maxi(i - 1, 0)][1])
		var b := Vector3(p[mini(i + 1, p.size() - 1)][0], 0, p[mini(i + 1, p.size() - 1)][1])
		var l := minf(m.distance_to(a), m.distance_to(b)) * 0.36 if i > 0 and i < p.size() - 1 else 0.0
		var d := (b - a).normalized()
		c.add_point(m, -d * l, d * l)
	r.pts = _even(c.tessellate_even_length(7, 0.5), 1.0)
	for i in r.pts.size():
		var q := r.pts[i]
		var u := smoothstep(0.0, 1.0, (q.z - low) / (high - low))
		if absf(q.x - 299.0) > 1.0 and absf(q.x - 325.0) > 1.0 and u < 0.5:
			u = 0.0
		r.pts[i].y = lerpf(maxf(City.height(q.x, q.z), 0.0) + 0.03, TOP, u)
	r.len = r.pts.size() - 1.0
	r.join = _s_of(r.pts[-1 if on else 0].z)
	var at := Vector3(City.EDGE, 0, z)
	r.gate = {"at": at, "d": Vector3.RIGHT, "road": null, "node": "", "hw": r}
	ramps.append(r)

## Under, on or beside it?
static func near(p: Vector3, room: float) -> bool:
	if p.x < 280.0:
		return false
	for i in range(0, line.size(), 4):
		if Vector2(line[i].x - p.x, line[i].z - p.z).length_squared() < pow(HALF + room + 1.0, 2.0):
			return true
	for r in ramps:
		for i in range(0, r.pts.size(), 3):
			if Vector2(r.pts[i].x - p.x, r.pts[i].z - p.z).length_squared() < pow(2.8 + room, 2.0):
				return true
	return false

# ---------------------------------------------------------------- concrete

func setup() -> void:
	var n := floori(length() / SPAN)
	for i in n:
		var s := Span.new()
		s.a = at_line(i * SPAN)
		s.b = at_line((i + 1) * SPAN)
		s.wide = HALF * 2.0
		for off: float in [0.0, 5.0, -5.0]:
			var q := at_line(i * SPAN + SPAN * 0.5 + off)
			var ground := City.height(q.x, q.z)
			var hit := absf(q.z) < 6.0 or absf(absf(q.z) - 65.3) < 4.5
			if not hit and q.y - ground > 1.6:
				s.foot = Vector3(q.x, ground, q.z)
				break
		_make(s, i % 3 == 0 and s.a.z > -440.0 and s.b.x < SOUTH_GATE - 10.0)
		spans.append(s)
	for r in ramps:
		for i in floori(r.len / BIT) + 1:
			var s := Span.new()
			s.a = r.pts[int(i * BIT)]
			s.b = r.pts[mini(int((i + 1) * BIT), r.pts.size() - 1)]
			if s.a.distance_to(s.b) < 0.5:
				continue
			s.wide = 5.2
			if (s.a.y + s.b.y) * 0.5 > TOP - 0.4:      # a hand lower than the deck it lies on
				s.a.y -= 0.03
				s.b.y -= 0.03
			var m := (s.a + s.b) * 0.5
			if m.y - City.height(m.x, m.z) > 0.6:
				s.foot = Vector3(m.x, City.height(m.x, m.z), m.z)
			_make(s, false)
			r.spans.append(s)
		var stub := MeshInstance3D.new()      # the way over the pavement
		var z: float = r.gate.at.z + (2.7 if r.on else -2.7)
		stub.mesh = MeshUtil.cached("hw_stub", func(st: SurfaceTool):
			MeshUtil.add_box(st, Vector3.ZERO, Vector3(15.6, 0.04, 4.7), Color(0.30, 0.32, 0.36))
			for e: float in [-2.2, 2.2]:
				MeshUtil.add_box(st, Vector3(2.0, 0.012, e), Vector3(11.4, 0.04, 0.12), Color(0.93, 0.93, 0.91)))
		stub.position = Vector3(285.0, 0.02, z)
		add_child(stub)
	_portal(Vector3(X, 0, -448), Vector3.FORWARD, true)
	_portal(Vector3(SOUTH_GATE, 0, 394), Vector3.RIGHT, false)
	_sign(_s_of(-345.0), 1.0, "Downtown", true)
	_sign(_s_of(-60.0), 1.0, "Airport tunnel", false)
	_sign(_s_of(275.0), -1.0, "Market and sea park", true)
	_sign(_s_of(20.0), -1.0, "North tunnel", false)
	_gantry = MeshInstance3D.new()
	_gantry.mesh = MeshUtil.cached("hw_gantry", func(st: SurfaceTool):
		var y := Color(0.96, 0.74, 0.14)
		for x: float in [-7.6, 7.6]:
			for z: float in [-17.0, 17.0]:
				MeshUtil.add_box(st, Vector3(x, 2.6, z), Vector3(0.5, 5.2, 0.5), y)
			MeshUtil.add_box(st, Vector3(x, 5.4, 0), Vector3(0.5, 0.5, 36.0), y)
			MeshUtil.add_box(st, Vector3(x, 6.8, 0), Vector3(0.35, 0.35, 34.0), y)
			for k in 12:
				MeshUtil.add_box(st, Vector3(x, 6.1, (k - 5.5) * 2.9), Vector3(0.22, 1.9, 0.22), y.darkened(0.12), Basis(Vector3.RIGHT, 0.75 * (1.0 if k % 2 == 0 else -1.0)))
		for z: float in [-17.0, -4.0, 4.0, 17.0]:
			MeshUtil.add_box(st, Vector3(0, 6.8, z), Vector3(15.6, 0.4, 0.4), y)
		for x: float in [-6.0, 6.0]:
			for z: float in [-4.0, 4.0]:
				MeshUtil.add_box(st, Vector3(x, 3.2, z), Vector3(0.07, 7.0, 0.07), Color(0.2, 0.2, 0.22)))
	_gantry.visible = false
	add_child(_gantry)
	for i in 12:
		_spawn(randf_range(60.0, length() - 60.0))

## Does this side of it have a wall? Not where a ramp joins.
static func _edge(s: Span, x: Transform3D, e: float) -> bool:
	for k: float in [-0.5, 0.0, 0.5]:
		var p := x * Vector3(e * (s.wide * 0.5 - 0.15), 0, k * s.a.distance_to(s.b))
		if s.wide > 8.0:
			for r in ramps:
				for q in r.pts:
					if q.y > TOP - 0.7 and Vector2(q.x - p.x, q.z - p.z).length() < 2.9:
						return false
		elif absf(p.x - X) < HALF + 0.2 and p.y > TOP - 0.9:
			return false
	return true

static func _frame(s: Span) -> Transform3D:
	return Transform3D(Basis.looking_at((s.b - s.a).normalized()), (s.a + s.b) * 0.5)

func _make(s: Span, lamp: bool) -> void:
	var l := s.a.distance_to(s.b)
	var x := _frame(s)
	s.node = MeshInstance3D.new()
	s.node.transform = x
	var big := s.wide > 8.0
	var h := x.origin.y - s.foot.y if s.foot != Vector3.ZERO else 0.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var conc := Color(0.80, 0.79, 0.75)
	var tar := Color(0.30, 0.32, 0.36, 0.97)      # the lamps shine on it
	var white := Color(0.93, 0.93, 0.91, 0.97)
	var lift := 0.45 if big else 0.30      # so much longer that bends have no gaps
	var flat := s.foot == Vector3.ZERO and not big
	MeshUtil.add_box(st, Vector3(0, -0.02, 0), Vector3(s.wide - 0.7, 0.05, l + lift), tar)
	if flat:
		for e: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(e * (s.wide * 0.5 - 0.5), -0.01, 0), Vector3(0.12, 0.05, l + 0.1), white)
	else:
		var thick := 0.95 if big else 0.5
		MeshUtil.add_box(st, Vector3(0, -thick * 0.5 - 0.03, 0), Vector3(s.wide, thick, l + lift * 0.8), conc)
		if big:
			MeshUtil.add_box(st, Vector3(0, -1.25, 0), Vector3(s.wide * 0.55, 0.7, l + 0.2), conc.darkened(0.1))
		for e: float in [-1.0, 1.0]:
			if not _edge(s, x, e):
				continue
			MeshUtil.add_box(st, Vector3(e * (s.wide * 0.5 - 0.15), 0.36, 0), Vector3(0.28, 0.80, l + lift), conc.lightened(0.25))
			MeshUtil.add_box(st, Vector3(e * (s.wide * 0.5 - 0.15), 0.90, 0), Vector3(0.10, 0.08, l + lift), Color(0.56, 0.60, 0.64))
			MeshUtil.add_box(st, Vector3(e * (s.wide * 0.5 - 0.62), 0.012, 0), Vector3(0.14, 0.02, l + 0.1), white)
	if big:
		MeshUtil.add_box(st, Vector3(0, 0.36, 0), Vector3(0.42, 0.80, l + lift), conc.lightened(0.18))
		for e: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(e * 0.72, 0.012, 0), Vector3(0.14, 0.02, l + 0.1), Color(0.96, 0.78, 0.2))
			for k in 2:
				MeshUtil.add_box(st, Vector3(e * 4.15, 0.012, (k - 0.5) * 7.0), Vector3(0.14, 0.02, 3.0), white)
	if s.foot != Vector3.ZERO:
		var down := x.basis.inverse()
		var f := down * (s.foot - x.origin)
		if big:
			var top := -1.5
			var cap := Vector3(f.x, top - 0.45, f.z)
			MeshUtil.add_box(st, cap, Vector3(12.5, 0.9, 1.9), conc.darkened(0.06))
			for e: float in [-1.0, 1.0]:
				var tall := h + top - 0.8 + 1.2
				MeshUtil.add_box(st, Vector3(f.x + e * 3.6, top - 0.8 - tall * 0.5, f.z), Vector3(1.5, tall, 1.5), conc.darkened(0.03))
			MeshUtil.add_box(st, Vector3(f.x, -h + 0.25, f.z), Vector3(10.4, 0.6, 2.8), conc.darkened(0.16))
		elif h > 2.6:
			if int(absf(s.a.z)) % 2 == 0:
				MeshUtil.add_box(st, Vector3(0, -0.9, 0), Vector3(4.0, 0.6, 1.3), conc.darkened(0.06))
				MeshUtil.add_box(st, Vector3(0, -h * 0.5 - 0.6, 0), Vector3(1.2, h - 0.2, 1.1), conc.darkened(0.03))
		else:                    # low down it stands on a wall
			MeshUtil.add_box(st, Vector3(0, -h * 0.5 - 0.4, 0), Vector3(s.wide - 0.3, h, l + 0.3), conc.darkened(0.08))
	if lamp:
		MeshUtil.add_box(st, Vector3(0, 4.4, 0), Vector3(0.16, 7.4, 0.16), Color(0.42, 0.46, 0.50))
		for e: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(e * 1.3, 8.05, 0), Vector3(2.6, 0.10, 0.12), Color(0.42, 0.46, 0.50))
			MeshUtil.add_box(st, Vector3(e * 2.6, 7.98, 0), Vector3(0.95, 0.10, 0.34), Color(1.0, 0.90, 0.66, 0.0))
	st.set_material(MeshUtil.material())
	s.node.mesh = st.commit()
	s.node.visibility_range_end = 1100.0
	add_child(s.node)
	_harden(s)

func _harden(s: Span) -> void:
	if s.foot == Vector3.ZERO and s.wide < 8.0:
		return
	s.solid = StaticBody3D.new()
	s.solid.transform = s.node.transform
	var l := s.a.distance_to(s.b)
	for b: Array in [[Vector3(s.wide, 0.9, l), Vector3(0, -0.46, 0)], [Vector3(0.3, 1.0, l), Vector3(s.wide * 0.5 - 0.15, 0.4, 0)], [Vector3(0.3, 1.0, l), Vector3(-s.wide * 0.5 + 0.15, 0.4, 0)]]:
		scene._solid(s.solid, b[0], b[1])
	if s.foot != Vector3.ZERO:
		var h := s.node.position.y - s.foot.y - 1.0
		if h > 0.4 and (s.wide > 8.0 or h > 1.6 and int(absf(s.a.z)) % 2 == 0):
			var f := s.node.basis.inverse() * (s.foot - s.node.position)
			scene._solid(s.solid, Vector3(8.6 if s.wide > 8.0 else 1.2, h, 1.5), Vector3(f.x, -1.0 - h * 0.5, f.z))
	add_child(s.solid)

## The mouth of a tunnel, in a hill or on an island of rocks.
func _portal(at: Vector3, d: Vector3, green: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.transform = Transform3D(Basis.looking_at(d), at)
	mi.mesh = MeshUtil.cached("portal%s" % green, func(st: SurfaceTool):
		var conc := Color(0.78, 0.77, 0.73)
		var low := -8.0 if not green else -1.0
		var hill := Color(0.42, 0.68, 0.30) if green else Color(0.52, 0.50, 0.48)
		MeshUtil.add_box(st, Vector3(0, 7.6, 0), Vector3(22.0, 2.2, 1.4), conc)
		for e: float in [-1.0, 1.0]:
			MeshUtil.add_box(st, Vector3(e * 10.0, 3.2 + low * 0.5, 0), Vector3(2.4, 6.8 - low, 1.4), conc)
			MeshUtil.add_box(st, Vector3(e * 9.3, 3.2, -20.0), Vector3(0.6, 6.8, 40.0), Color(0.86, 0.84, 0.74))
			for k in 5:
				MeshUtil.add_box(st, Vector3(e * 6.0, 6.3, -3.0 - k * 7.0), Vector3(0.4, 0.12, 3.6), Color(1.0, 0.86, 0.50, 0.0))
			for k in 4:          # the slopes beside it
				MeshUtil.add_box(st, Vector3(e * (12.4 + k * 3.4), (6.6 - k * 2.0 + low) * 0.5, -21.0), Vector3(3.6, 6.6 - k * 2.0 - low, 42.0 + (k % 2) * 3.0), hill.darkened(0.05 * k))
		MeshUtil.add_box(st, Vector3(0, 3.2, -41.0), Vector3(20.0, 7.2, 1.0), Color(0.04, 0.04, 0.05))
		MeshUtil.add_box(st, Vector3(0, 7.6, -21.0), Vector3(23.0, 2.0, 41.0), hill)
		MeshUtil.add_box(st, Vector3(1.5, 9.1, -24.0), Vector3(15.0, 1.4, 28.0), hill.lightened(0.06))
		MeshUtil.add_box(st, Vector3(-1.5, 10.2, -26.0), Vector3(8.0, 1.2, 16.0), hill.darkened(0.04))
		if not green:
			MeshUtil.add_box(st, Vector3(0, low * 0.5 - 0.3, -21.0), Vector3(20.0, -low, 42.0), hill.darkened(0.2))
			for k in 22:
				var a := k * 0.7
				MeshUtil.add_box(st, Vector3(sin(a) * 25.0, -0.6, -21.0 + cos(a) * 24.0) if absf(sin(a) * 25.0) > 12.0 else Vector3(sin(a) * 25.0, -0.6, -46.0), Vector3(4.6, 3.6, 4.2), hill.darkened(0.05 * (k % 4)), Basis.from_euler(Vector3(a, a * 2.0, a * 0.5))))
	add_child(mi)

## A steel frame over one side of the road with a green board.
func _sign(s: float, way: float, text: String, exit: bool) -> void:
	var p := at_line(s)
	var d := (at_line(s + 2.0) - at_line(s - 2.0)).normalized() * way
	var node := MeshInstance3D.new()
	node.transform = Transform3D(Basis.looking_at(Vector3(d.x, 0, d.z).normalized()), p)
	node.mesh = MeshUtil.cached("hw_sign", func(st: SurfaceTool):
		var steel := Color(0.50, 0.54, 0.58)
		MeshUtil.add_box(st, Vector3(8.55, 3.2, 0), Vector3(0.30, 6.8, 0.30), steel)
		MeshUtil.add_box(st, Vector3(0.0, 3.4, 0), Vector3(0.26, 6.4, 0.26), steel)
		for y: float in [5.4, 6.5]:
			MeshUtil.add_box(st, Vector3(4.3, y, 0), Vector3(8.6, 0.18, 0.18), steel)
		MeshUtil.add_box(st, Vector3(4.3, 6.0, 0.20), Vector3(7.0, 1.9, 0.10), Color(0.94, 0.95, 0.94))
		MeshUtil.add_box(st, Vector3(4.3, 6.0, 0.24), Vector3(6.8, 1.7, 0.10), Color(0.06, 0.42, 0.26)))
	node.visibility_range_end = 500.0
	add_child(node)
	var l := Label3D.new()
	l.text = Lang.t(text) + ("  ↗" if exit else "  ↑")
	l.font_size = 96
	l.pixel_size = 0.0078 if not exit else 0.0070
	l.outline_size = 0
	l.width = 1000.0
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.visibility_range_end = 260.0
	l.position = Vector3(4.3, 6.0, 0.31)
	node.add_child(l)

# ---------------------------------------------------------------- the traffic

func wanted() -> int:
	return roundi(lerpf(8.0, 46.0, sqrt(traffic.life.cars())))

func _new(way: float, s: float) -> Rider:
	var r := Rider.new()
	Fleet.force = "semi" if randf() < 0.16 else ""
	while true:
		r.body = scene._car(Vector3(0, -60, 0), 0.0, Traffic.COLS.pick_random())
		r.kind = r.body.get_meta("kind")
		if r.kind not in ["scooter", "garbage", "armored"]:
			break
		scene.props.erase(r.body)
		r.body.queue_free()
	Fleet.force = ""
	_ready_up(r)
	r.way = way
	r.s = s
	return r

func _ready_up(r: Rider) -> void:
	scene.props.erase(r.body)    # up here it is looked after by this script
	r.body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	r.body.freeze = true
	r.kind = r.body.get_meta("kind", "")
	r.half = 6.4 if r.kind == "semi" else 2.4
	r.vmax = randf_range(14.5, 17.0) if r.kind in ["semi", "van", "parcel", "post"] else randf_range(18.0, 24.0)

func _spawn(s := -1.0) -> void:
	var way: float = [1.0, -1.0].pick_random()
	var lane: float = [INNER, OUTER].pick_random()
	if s < 0.0:
		s = 4.0 if way > 0.0 else length() - 4.0
	for o in riders:
		if o.ramp == null and o.way == way and absf(o.s - s) < 22.0 + o.half:
			return
	if not free_road(s, way, 60.0):
		return
	var r := _new(way, s)
	r.lat = lane
	r.want = lane
	r.v = r.vmax * 0.9
	if r.kind != "semi" and randf() < 0.3:
		r.off = _exit_for(way, s)
	riders.append(r)
	_move(r)
	r.body.reset_physics_interpolation()

func _exit_for(way: float, s: float) -> Ramp:
	for q in ramps:
		if not q.on and q.way == way and (q.join - s) * way > 80.0 and open(q):
			return q
	return null

static func open(q: Ramp) -> bool:
	return not q.spans.any(func(k): return k.broken > 0.0)

func free_road(s: float, way: float, far: float) -> bool:
	return _hole(s, way) > far

## Metres to the first missing piece ahead.
func _hole(s: float, way: float) -> float:
	var i := int(s / SPAN)
	for k in 6:
		var n := i + k * int(way)
		if n < 0 or n >= spans.size():
			break
		if spans[n].broken > 0.0:
			return maxf(((n * SPAN - s) if way > 0.0 else (s - (n + 1) * SPAN)), 0.0)
	return INF

## Somebody from the city wants to go somewhere far away: the ramp to take.
func way_out() -> Country.Slot:
	var got := ramps.filter(func(q): return q.on and open(q) and riders.filter(func(r): return r.ramp == q).size() < 4)
	if got.is_empty():
		return null
	var q: Ramp = got.pick_random()
	if not free_road(q.join, q.way, 100.0):
		return null
	var s := Country.Slot.new()
	s.gate = q.gate
	return s

## A car comes from the city.
func take(body: RigidBody3D, v: float, g: Dictionary) -> void:
	var r := Rider.new()
	r.body = body
	_ready_up(r)
	r.ramp = g.hw
	r.way = r.ramp.way
	r.v = v
	riders.append(r)
	_move(r)

func _physics_process(dt: float) -> void:
	_tick += 1
	if _tick % 45 == 0 and riders.size() < wanted():
		_spawn()
	for i in range(riders.size() - 1, -1, -1):
		var r := riders[i]
		if not r.body.freeze:
			_wreck(r)
			continue
		if (_tick + i) % 4 == 0:
			_look(r)
		_drive(r, dt)
	if _tick % 30 == 0:
		_mend(0.5)
	if _busy:
		_lift(dt)

func _look(r: Rider) -> void:
	r.gap = INF
	var ahead := [INF, INF]      # inner lane, outer lane
	var behind := [INF, INF]
	var slow := [99.0, 99.0]
	var s := r.s
	if r.ramp:
		for o in riders:
			if o != r and o.ramp == r.ramp and o.s > r.s:
				r.gap = minf(r.gap, o.s - r.s - o.half - r.half)
		var bits := r.ramp.spans
		for k in 5:
			var n := int(r.s / BIT) + k
			if n < bits.size() and bits[n].broken > 0.0:
				r.gap = minf(r.gap, maxf(n * BIT - r.s - r.half - 1.0, 0.0))
		if r.ramp.on and r.ramp.len - r.s < 45.0:      # merging: whoever is behind lets the other go first
			s = r.ramp.join - (r.ramp.len - r.s) * r.way
			for o in riders:
				if o.ramp == null and o.way == r.way and maxf(o.lat, o.want) > 4.2:
					var a := (o.s - s) * r.way
					if a > 0.0 and a < 60.0:
						r.gap = minf(r.gap, a - o.half - r.half - 1.0)
			var h := _hole(s, r.way)
			r.gap = minf(r.gap, maxf(h - r.half - 3.0, 0.0))
		elif r.pos.y < 1.0:      # people walk along the pavement there
			for p in traffic.people.list:
				if p.on_ground() and p.floor_y < 1.0:
					var rel: Vector3 = p.pos - r.pos
					var a := rel.dot(r.dir)
					if a > 0.5 and a < 11.0 and absf(rel.dot(Traffic.right(r.dir))) < 1.5:
						r.gap = minf(r.gap, a - r.half - 0.9)
		r.gap = maxf(r.gap, 0.0)
		return
	for o in riders:
		if o == r or o.way != r.way:
			continue
		var at := o.s
		if o.ramp:
			if o.ramp.on and o.ramp.len - o.s < 45.0:
				at = o.ramp.join - (o.ramp.len - o.s) * o.way
			elif not o.ramp.on and o.s < 26.0:
				at = o.ramp.join + o.s * o.way
			else:
				continue
		var a := (at - s) * r.way
		var g := absf(a) - o.half - r.half
		for lane in 2:
			var l: float = [INNER, OUTER][lane]
			if absf(o.lat - l) < 2.0 or absf(o.want - l) < 0.1 or o.ramp and lane == 1:
				if a >= 0.0:
					if g < ahead[lane]:
						ahead[lane] = g
						slow[lane] = o.v
				else:
					behind[lane] = minf(behind[lane], g - maxf(o.v - r.v, 0.0) * 2.5)
	var mine := 0 if r.want < 4.0 else 1
	r.gap = ahead[mine]
	if absf(r.lat - r.want) > 1.4:
		r.gap = minf(r.gap, ahead[1 - mine])
	if absf(r.lat - r.want) < 0.1:
		var other := 1 - mine
		var room: bool = ahead[other] > 10.0 and behind[other] > 7.0
		var out := (r.off.join - r.s) * r.way if r.off else INF
		if r.off and out < 260.0:
			if mine == 0 and room:
				r.want = OUTER
		elif mine == 1 and ahead[1] < 32.0 and slow[1] < r.vmax - 1.5 and ahead[0] > ahead[1] + 14.0 and behind[0] > 9.0 and ahead[0] > 14.0:
			r.want = INNER       # overtake
		elif mine == 0 and room and ahead[1] > 45.0 and randf() < 0.05:
			r.want = OUTER       # and back to the right
	r.gap = maxf(minf(r.gap, _hole(r.s, r.way) - r.half - 4.0), 0.0)

func _drive(r: Rider, dt: float) -> void:
	var want := minf(r.vmax, sqrt(2.0 * 4.5 * maxf(r.gap - 2.0 - r.v * 0.35, 0.0)))
	if r.ramp:
		want = minf(want, 11.0 if r.pos.y > 1.0 else 6.0)
		if r.ramp.on and r.ramp.len - r.s < 60.0:
			want = minf(maxf(want, 0.0), 18.0) if r.gap < INF else 18.0
		if not r.ramp.on:
			want = minf(want, sqrt(9.0 + 2.0 * 3.0 * maxf(r.ramp.len - r.s, 0.0)))
	elif r.off and r.want > 4.0:
		want = minf(want, sqrt(144.0 + 2.0 * 3.0 * maxf((r.off.join - r.s) * r.way, 0.0)))
	if r.pause > 0.0:
		r.pause -= dt
		want = 0.0
	r.v = move_toward(r.v, want, (3.2 if want > r.v else 12.0) * dt)
	r.gap = maxf(r.gap - r.v * dt, 0.0) if r.gap < INF else INF
	if r.ramp:
		r.s += r.v * dt
		if r.s >= r.ramp.len:
			if r.ramp.on:
				r.s = r.ramp.join + (r.s - r.ramp.len) * r.way
				r.lat = OUTER
				r.want = OUTER
				r.ramp = null
				merged += 1
			elif traffic.adopt(r.body, r.ramp.gate, HANDOVER, minf(r.v, 6.0), -1):
				scene.props.append(r.body)
				riders.erase(r)
				left += 1
				return
			else:
				r.s = r.ramp.len
				r.v = 0.0
	else:
		var from := r.s
		r.s += r.v * dt * r.way
		r.lat = move_toward(r.lat, r.want, minf(1.5, r.v * 0.2) * dt)
		if r.off and (r.off.join - from) * r.way >= 0.0 and (r.off.join - r.s) * r.way < 0.0:
			if absf(r.lat - OUTER) < 0.4 and open(r.off):
				r.ramp = r.off
				r.s = absf(r.s - r.off.join)
			r.off = null
		if r.ramp == null and (r.s > length() - 3.0 or r.s < 3.0):
			through += 1
			r.body.queue_free()
			riders.erase(r)
			return
	_move(r)

func _move(r: Rider) -> void:
	if r.ramp:
		var u := clampf(r.s, 0.0, r.ramp.pts.size() - 1.001)
		var i := int(u)
		r.pos = r.ramp.pts[i].lerp(r.ramp.pts[i + 1], u - i)
		var a := r.ramp.pts[maxi(i - 1, 0)]
		var b := r.ramp.pts[mini(i + 2, r.ramp.pts.size() - 1)]
		r.dir = (b - a).normalized()
	else:
		var d := (at_line(r.s + 2.5) - at_line(r.s - 2.5)).normalized() * r.way
		r.pos = at_line(r.s) + Traffic.right(d).normalized() * r.lat
		r.dir = (d + Traffic.right(d) * clampf((r.want - r.lat) * 0.06, -0.06, 0.06)).normalized()
	r.body.global_transform = Transform3D(Basis.looking_at(r.dir), r.pos + Vector3(0, 0.03, 0))
	if _tick % 16 == 0:
		r.body.get_node("Beam").visible = traffic.headlights
		var look: MeshInstance3D = r.body.get_node("Look")
		look.set_instance_shader_parameter("lamps", Vector2(1.0 if r.gap < r.v * 1.1 else 0.0, 0.0 if absf(r.want - r.lat) < 0.3 else signf(r.want - r.lat)))

# ---------------------------------------------------------------- when it is hit

func _wreck(r: Rider) -> void:
	scene.props.append(r.body)
	riders.erase(r)
	r.body.remove_meta("driven")
	r.body.get_node("Beam").visible = false
	r.body.freeze = false
	r.body.sleeping = false
	r.body.linear_velocity += r.dir * r.v
	Fleet.rider_off(r.body)
	traffic.wrecks.append(r.body)
	if traffic.wrecked.is_valid():
		traffic.wrecked.call(r.pos)

func blast(at: Vector3, r: float) -> void:
	if at.x < 270.0 - r * 2.0:
		return
	var all := spans.duplicate()
	for q in ramps:
		all.append_array(q.spans)
	for s: Span in all:
		if s.broken > 0.0:
			s.broken = 0.1
			continue
		var d := Geometry3D.get_closest_point_to_segment(at, s.a, s.b).distance_to(at) - s.wide * 0.35
		if s.foot != Vector3.ZERO:
			d = minf(d, Geometry3D.get_closest_point_to_segment(at, s.foot, Vector3(s.foot.x, s.a.y, s.foot.z)).distance_to(at) - 1.0)
		if d < r * 0.8:
			_break(s, at)
	for i in range(riders.size() - 1, -1, -1):
		var v := riders[i]
		var d := v.pos.distance_to(at)
		if d < r * 1.5 or _on_hole(v):
			_wreck(v)
		elif d < 90.0:
			v.pause = randf_range(0.5, 1.6)

func every_span() -> Array:
	var all: Array = spans.duplicate()
	for q in ramps:
		all.append_array(q.spans)
	return all

func resume(gone: PackedInt32Array) -> void:
	var all := every_span()
	for i in gone:
		all[i].broken = 0.1
		all[i].node.visible = false
		if all[i].solid:
			all[i].solid.queue_free()
			all[i].solid = null

## Something huge rolls along x at `p`: whatever stands within `far` before or behind it goes. True: something went.
func mow(by: RigidBody3D, far: float, half: float) -> bool:
	var p := by.position
	var any := false
	for s in spans:
		if s.broken == 0.0 and minf(absf(s.a.x - p.x), absf(s.b.x - p.x)) < far + s.wide * 0.5 and minf(s.a.z, s.b.z) < p.z + half and maxf(s.a.z, s.b.z) > p.z - half:
			_break(s, Vector3(p.x, s.a.y, p.z), by)
			any = true
	if any:
		for i in range(riders.size() - 1, -1, -1):
			if _on_hole(riders[i]):
				_wreck(riders[i])
	return any

func _on_hole(v: Rider) -> bool:
	if v.ramp:
		var n := int(v.s / BIT)
		return n < v.ramp.spans.size() and v.ramp.spans[n].broken > 0.0 and v.pos.y > 0.6
	var n := int(v.s / SPAN)
	return n < spans.size() and spans[n].broken > 0.0

func _break(s: Span, at: Vector3, by: RigidBody3D = null) -> void:
	if s == _busy:
		_busy = null
		_gantry.visible = false
	s.broken = 0.1
	s.rising = -1.0
	s.node.visible = false
	if s.solid:
		s.solid.queue_free()
		s.solid = null
	var l := s.a.distance_to(s.b)
	var x := _frame(s)
	var conc := Color(0.80, 0.79, 0.75)
	if s.foot == Vector3.ZERO and s.wide < 8.0:
		return
	var parts := [[Vector3(-s.wide * 0.25, -0.5, -l * 0.25), Vector3(s.wide * 0.48, 0.8, l * 0.47), 14.0], [Vector3(s.wide * 0.25, -0.5, -l * 0.25), Vector3(s.wide * 0.48, 0.8, l * 0.47), 14.0],
		[Vector3(-s.wide * 0.25, -0.5, l * 0.25), Vector3(s.wide * 0.48, 0.8, l * 0.47), 14.0], [Vector3(s.wide * 0.25, -0.5, l * 0.25), Vector3(s.wide * 0.48, 0.8, l * 0.47), 14.0]]
	var h := x.origin.y - s.foot.y - 2.0
	if s.foot != Vector3.ZERO and h > 2.0:
		for e: float in ([-1.0, 1.0] if s.wide > 8.0 else [0.0]):
			parts.append([Vector3(e * 3.6, -1.6 - h * 0.5, 0), Vector3(1.4, h * 0.9, 1.4), 8.0])
	for p in parts:
		var b: RigidBody3D = scene._body(p[2], false)
		scene._solid(b, p[1], Vector3.ZERO)
		var mi := MeshInstance3D.new()
		mi.mesh = MeshUtil.cached("hw_bit_%s" % p[1].snapped(Vector3.ONE * 0.2), func(st: SurfaceTool):
			MeshUtil.add_box(st, Vector3.ZERO, p[1], conc)
			if p[1].y < 1.0:
				MeshUtil.add_box(st, Vector3(0, p[1].y * 0.5, 0), Vector3(p[1].x - 0.2, 0.05, p[1].z), Color(0.30, 0.32, 0.36)))
		b.add_child(mi)
		if by:                   # or it would ride up on what it has just knocked down
			b.add_collision_exception_with(by)
		b.global_transform = x * Transform3D(Basis(), p[0])
		var away: Vector3 = b.global_position - at
		b.linear_velocity = away.normalized() * clampf(60.0 / maxf(away.length(), 3.0), 0.5, 9.0)
		b.angular_velocity = Vector3(randf_range(-0.6, 0.6), randf_range(-0.3, 0.3), randf_range(-0.6, 0.6))

## The gap is closed the way such bridges are built: a yellow frame stands on both sides of it and pulls the new piece up.
func _mend(dt: float) -> void:
	var all := spans.duplicate()
	for q in ramps:
		all.append_array(q.spans)
	for s: Span in all:
		if s.broken > 0.0:
			s.broken += dt
	if _busy or hold:
		return
	for s: Span in all:
		if s.broken > 75.0:
			var foot := s.foot if s.foot != Vector3.ZERO else (s.a + s.b) * 0.5
			if s.broken < 240.0 and foot.y > -0.5 and not scene.terrain.solid_at(Vector3(foot.x, City.height(foot.x, foot.z) - 0.8, foot.z)):
				continue
			_raise(s)
			return

func _raise(s: Span) -> void:
	_busy = s
	s.rising = 0.0
	s.node.visible = true
	_gantry.visible = s.wide > 8.0
	_gantry.transform = _frame(s)

## A girder has come: the next gap is closed with it.
func raise_next() -> void:
	for s: Span in every_span():
		if s.broken > 0.0 and s != _busy:
			if _busy:            # the frame is still busy with the last one: that one is done now
				_busy.rising = 7.5
				_lift(0.01)
			_raise(s)
			return

func _lift(dt: float) -> void:
	var s := _busy
	s.rising += dt
	var x := _frame(s)
	var u := smoothstep(0.0, 7.0, s.rising)
	var low := x.origin.y - (s.foot.y if s.foot != Vector3.ZERO else x.origin.y - 0.3)
	s.node.transform = x.translated(Vector3(0, -low * (1.0 - u), 0))
	if s.rising > 7.5:
		s.node.transform = x
		_harden(s)
		s.broken = 0.0
		s.rising = -1.0
		_busy = null
		_gantry.visible = false
		mended += 1
