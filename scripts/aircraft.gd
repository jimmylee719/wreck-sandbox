class_name Aircraft
## What flies from the airport, and the vehicles that serve it (C15). Only meshes: tapered bodies of twelve sides,
## swept wings, engines, wheels that fold away. An aircraft looks towards -Z and stands on y = 0; its main wheels are
## at z = 0, so that turning it about X is what a pilot does at take-off.

## len: length, nose: where its nose is, r: radius of the body, axis: its height, half: half the span, chord: of the
## wing at the body and at the tip, sweep: how far back the tip is, le: front edge of the wing at the body,
## engine: x, z, radius, length, tail: half span, fin: height, gear: x of the main wheels, front: z of the nose wheel
const KINDS := {
	"jet": {len = 36.0, nose = -18.8, r = 1.95, axis = 3.5, half = 17.0, chord = [7.0, 1.7], sweep = 7.6, le = -5.0, engine = [5.7, -4.2, 1.12, 4.4], tail = 6.4, fin = 6.0, gear = 3.4, front = -13.2, wheel = 0.55, seats = 1.0},
	"wide": {len = 54.0, nose = -28.0, r = 2.95, axis = 5.2, half = 25.5, chord = [11.0, 2.4], sweep = 12.0, le = -7.6, engine = [8.8, -7.4, 1.75, 6.4], tail = 9.6, fin = 8.6, gear = 5.0, front = -20.6, wheel = 0.68, seats = 1.0},
	"commuter": {len = 27.0, nose = -14.6, r = 1.42, axis = 2.35, half = 11.8, chord = [4.6, 1.4], sweep = 3.8, le = -3.0, engine = [2.45, 5.2, 0.78, 3.6], tail = 4.4, fin = 4.3, gear = 2.1, front = -10.6, wheel = 0.42, seats = 1.0}}
## body, belly, tail, second colour, name; how: which way it is painted
const LIVERIES := [
	{name = "LAGOON", body = Color(0.95, 0.96, 0.96), belly = Color(0.10, 0.56, 0.62), tail = Color(0.08, 0.48, 0.56), extra = Color(0.52, 0.86, 0.82), how = 0},
	{name = "CORALIS", body = Color(0.97, 0.95, 0.91), belly = Color(0.80, 0.80, 0.80), tail = Color(0.94, 0.42, 0.32), extra = Color(0.99, 0.74, 0.36), how = 1},
	{name = "PALISTAR", body = Color(0.94, 0.95, 0.97), belly = Color(0.13, 0.20, 0.42), tail = Color(0.13, 0.20, 0.42), extra = Color(0.96, 0.76, 0.24), how = 2},
	{name = "ISLE CARGO", body = Color(0.80, 0.82, 0.84), belly = Color(0.60, 0.63, 0.67), tail = Color(0.95, 0.72, 0.14), extra = Color(0.16, 0.18, 0.22), how = 3}]
enum { NOSE, MIDDLE, TAIL, LEFT, RIGHT }      # the parts it breaks into
const METAL := Color(0.74, 0.77, 0.80)
const WING := Color(0.80, 0.82, 0.85)
const TYRE := Color(0.10, 0.10, 0.11)
const DARK := Color(0.10, 0.13, 0.18)
const PANE := Color(0.16, 0.24, 0.34, 0.0)

## [how far from the nose, size, how much higher] of the rings of the body
const RINGS := [[0.0, 0.06, -0.28], [0.012, 0.34, -0.22], [0.034, 0.60, -0.14], [0.066, 0.83, -0.05], [0.12, 1.0, 0.0], [0.30, 1.0, 0.0], [0.68, 1.0, 0.0], [0.78, 0.86, 0.13], [0.88, 0.58, 0.38], [0.96, 0.28, 0.62], [1.0, 0.10, 0.70]]
const CUT := [[0, 5], [5, 6], [6, 10]]        # which rings belong to nose, middle, tail
const SIDES := 12

static var _lights: ShaderMaterial

static func lamp_material() -> ShaderMaterial:
	if _lights == null:
		_lights = ShaderMaterial.new()
		_lights.shader = load("res://scripts/point_light.gdshader")
	return _lights

## One lamp for point_light.gdshader.
static func lamp(st: SurfaceTool, at: Vector3, col: Color, size: float, mode := 0.0) -> void:
	for q: Vector2 in [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		st.set_color(col)
		st.set_uv(q)
		st.set_uv2(Vector2(size, mode))
		st.set_normal(Vector3.UP)
		st.add_vertex(at)

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, col: Color) -> void:
	if a.distance_squared_to(b) > 1e-5:
		BlastFx._face(st, [a, b, c], out, col)
	if c.distance_squared_to(d) > 1e-5:
		BlastFx._face(st, [a, c, d], out, col)

## A solid between two four-cornered ends.
static func _bar(st: SurfaceTool, a: Array, b: Array, col: Color, end := Color(-1, 0, 0)) -> void:
	var ma: Vector3 = (a[0] + a[1] + a[2] + a[3]) * 0.25
	var mb: Vector3 = (b[0] + b[1] + b[2] + b[3]) * 0.25
	var mid := (ma + mb) * 0.5
	for i in 4:
		var j := (i + 1) % 4
		_quad(st, a[i], a[j], b[j], b[i], (a[i] + a[j] + b[i] + b[j]) * 0.25 - mid, col)
	var e := col if end.r < 0.0 else end
	_quad(st, a[0], a[1], a[2], a[3], ma - mb, e)
	_quad(st, b[0], b[1], b[2], b[3], mb - ma, e)

## The end of a wing: front edge, back edge, thickest in front.
static func _foil(x: float, y: float, z0: float, z1: float, thick: float, side := Vector3.UP) -> Array:
	var c := z1 - z0
	return [Vector3(x, y, z0), Vector3(x, y, z0 + c * 0.3) + side * thick * 0.6, Vector3(x, y, z1) + side * 0.03, Vector3(x, y, z0 + c * 0.35) - side * thick * 0.4]

static func _tube(st: SurfaceTool, at: Vector3, rings: Array, sides: int, col: Callable) -> void:
	for i in rings.size() - 1:
		for k in sides:
			var a := (k + 0.5) / sides * TAU
			var b := (k + 1.5) / sides * TAU
			var da := Vector3(cos(a), sin(a), 0)
			var db := Vector3(cos(b), sin(b), 0)
			var p: Array = rings[i]
			var q: Array = rings[i + 1]
			var ca := at + Vector3(0, p[2] if p.size() > 2 else 0.0, p[0])
			var cb := at + Vector3(0, q[2] if q.size() > 2 else 0.0, q[0])
			var out := da + db
			if q[1] - p[1] > absf(q[0] - p[0]):      # a disc that looks forward
				out = Vector3.FORWARD
			elif p[1] - q[1] > absf(q[0] - p[0]) * 3.0:
				out = Vector3.BACK
			_quad(st, ca + da * p[1], ca + db * p[1], cb + db * q[1], cb + da * q[1], out, col.call(i, (k + 1.0) / sides * TAU))

static func _wheel(st: SurfaceTool, at: Vector3, r: float, w: float) -> void:
	for s: float in [-1.0, 1.0]:
		for k in 8:
			var a := k / 8.0 * TAU
			var b := (k + 1) / 8.0 * TAU
			var p := Vector3(0, cos(a), sin(a)) * r
			var q := Vector3(0, cos(b), sin(b)) * r
			BlastFx._face(st, [at + Vector3(s * w * 0.5, 0, 0), at + p + Vector3(s * w * 0.5, 0, 0), at + q + Vector3(s * w * 0.5, 0, 0)], Vector3(s, 0, 0), TYRE)
			if s > 0.0:
				_quad(st, at + p - Vector3(w * 0.5, 0, 0), at + q - Vector3(w * 0.5, 0, 0), at + q + Vector3(w * 0.5, 0, 0), at + p + Vector3(w * 0.5, 0, 0), p + q, TYRE)
		MeshUtil.add_box(st, at + Vector3(s * w * 0.5, 0, 0), Vector3(0.04, r * 0.8, r * 0.8), METAL)

# ---------------------------------------------------------------- an airliner

static func whole(kind: String, livery: int) -> ArrayMesh:
	return MeshUtil.cached("plane_%s_%d" % [kind, livery], func(st: SurfaceTool):
		for part in 5:
			_part(st, KINDS[kind], LIVERIES[livery], part, false))

static func part(kind: String, livery: int, which: int) -> ArrayMesh:
	return MeshUtil.cached("plane_%s_%d_%d" % [kind, livery, which], func(st: SurfaceTool): _part(st, KINDS[kind], LIVERIES[livery], which, true))

static func _part(st: SurfaceTool, k: Dictionary, l: Dictionary, which: int, open: bool) -> void:
	if which <= TAIL:
		_body(st, k, l, which, open)
	else:
		_wing(st, k, l, -1.0 if which == LEFT else 1.0)
	if which == TAIL:
		_fin(st, k, l)

static func _body(st: SurfaceTool, k: Dictionary, l: Dictionary, which: int, open: bool) -> void:
	var rings := []
	for i in range(CUT[which][0], CUT[which][1] + 1):
		var r: Array = RINGS[i]
		rings.append([k.nose + r[0] * k.len, r[1] * k.r, r[2] * k.r])
	var at := Vector3(0, k.axis, 0)
	_tube(st, at, rings, SIDES, func(i: int, a: float) -> Color:
		var ring: int = i + CUT[which][0]
		var up := sin(a)
		if ring == 2 and up > 0.4 and up < 0.95:
			return DARK          # the windscreen
		match l.how:
			0:                   # the belly's colour climbs up towards the tail
				if up < [-0.6, -0.6, -0.6, -0.6, -0.6, -0.6, -0.2, 0.3, 0.9, 2.0][ring]: return l.belly
			1:
				if ring >= 7: return l.tail if ring > 7 or up < 0.6 else l.extra
				if up < -0.6: return l.belly
			2:
				if up < -0.2 or ring >= 8: return l.belly
				if up < 0.2 and ring > 2: return l.body
			3:
				if up < -0.6: return l.belly
				if ring == 6: return l.tail
		return l.body)
	if open:                     # one looks into the torn body
		for q in [0, rings.size() - 1]:
			if (q == 0 and which == NOSE) or (q != 0 and which == TAIL):
				continue
			var z: float = rings[q][0]
			var out := Vector3.FORWARD if q == 0 else Vector3.BACK
			MeshUtil.add_box(st, Vector3(0, k.axis - k.r * 0.35, z - out.z * 0.2), Vector3(k.r * 1.7, 0.14, 0.5), METAL)
			for s in SIDES:
				var a := (s + 0.5) / SIDES * TAU
				var b := (s + 1.5) / SIDES * TAU
				BlastFx._face(st, [at + Vector3(0, 0, z), at + Vector3(cos(a) * k.r, sin(a) * k.r, z), at + Vector3(cos(b) * k.r, sin(b) * k.r, z)], out, Color(0.17, 0.17, 0.19))
	var from: float = maxf(k.nose + RINGS[CUT[which][0]][0] * k.len, k.nose + k.len * 0.135)
	var to: float = minf(k.nose + RINGS[CUT[which][1]][0] * k.len, k.nose + k.len * 0.735)
	var x: float = k.r * cos(PI / SIDES)
	var cargo: bool = l.how == 3
	for s: float in [-1.0, 1.0]:
		var z: float = k.nose + k.len * 0.135
		while z < to:
			z += 0.98
			if z < from or z > to - 0.4 or cargo:
				continue
			MeshUtil.add_box(st, Vector3(s * x, k.axis + k.r * 0.10, z), Vector3(0.05, 0.44, 0.34), PANE)
		var doors := [0.108, 0.40, 0.725]
		for d: float in doors:
			var dz: float = k.nose + d * k.len
			if dz > k.nose + RINGS[CUT[which][0]][0] * k.len and dz < k.nose + RINGS[CUT[which][1]][0] * k.len and not (cargo and d > 0.2):
				MeshUtil.add_box(st, Vector3(s * x * (0.985 if d < 0.2 else 1.0), k.axis - 0.04, dz), Vector3(0.07, 1.5, 0.85), l.extra if l.how != 1 else l.tail)
		if which == NOSE or (which == MIDDLE and cargo):      # the name, on the face that looks up a little
			var cell: float = k.r * 0.088 * (1.0 if which == NOSE else 1.05)
			var n := Vector3(s * cos(PI / 6.0), sin(PI / 6.0), 0)
			var up := Vector3(-s * sin(PI / 6.0), cos(PI / 6.0), 0)
			var right := Vector3(0, 0, -s)
			var text: String = l.name
			var wide: float = text.length() * 4.0 * cell
			var zm: float = k.nose + k.len * 0.215
			var start: Vector3 = at + n * (x + 0.02) + Vector3(0, 0, zm) - right * wide * 0.5 - up * cell * 2.5
			if which == NOSE:
				for q in WorksAir.strokes(text):
					MeshUtil.add_box(st, start + right * q[0].x * cell + up * q[0].y * cell, Vector3(q[1].x * cell, q[1].y * cell, 0.05), l.extra if cargo else l.tail, Basis(right, up, right.cross(up)))
	if which == MIDDLE:          # where the wings go through
		_bar(st, [Vector3(-k.r * 0.86, k.axis - k.r * 0.95, k.le - 1.6), Vector3(k.r * 0.86, k.axis - k.r * 0.95, k.le - 1.6), Vector3(k.r * 0.7, k.axis - k.r * 0.3, k.le - 1.6), Vector3(-k.r * 0.7, k.axis - k.r * 0.3, k.le - 1.6)],
			[Vector3(-k.r * 0.86, k.axis - k.r * 1.12, k.le + k.chord[0] + 1.2), Vector3(k.r * 0.86, k.axis - k.r * 1.12, k.le + k.chord[0] + 1.2), Vector3(k.r * 0.7, k.axis - k.r * 0.3, k.le + k.chord[0] + 1.2), Vector3(-k.r * 0.7, k.axis - k.r * 0.3, k.le + k.chord[0] + 1.2)], l.belly if l.how != 0 else METAL)
	if which == TAIL and k.engine[1] > 0.0:
		for s: float in [-1.0, 1.0]:
			_engine(st, k, l, s)

static func _wing_y(k: Dictionary) -> float:
	return k.axis - k.r * 0.55

## Front edge, back edge and height of the wing `u` of the way out.
static func _at_wing(k: Dictionary, u: float) -> Vector3:
	var c := lerpf(k.chord[0], k.chord[1], u)
	var z: float = k.le + k.sweep * u
	return Vector3(z, z + c, _wing_y(k) + k.half * 0.085 * u)

static func _wing(st: SurfaceTool, k: Dictionary, l: Dictionary, s: float) -> void:
	var kink := 0.36
	var root := _at_wing(k, 0.0)
	var mid := _at_wing(k, kink)
	var tip := _at_wing(k, 1.0)
	var x0: float = k.r * 0.5
	var xm := lerpf(x0, k.half, kink)
	_bar(st, _foil(s * x0, root.z, root.x, root.y, k.chord[0] * 0.13), _foil(s * xm, mid.z, mid.x, mid.y, k.chord[0] * 0.085), WING)
	_bar(st, _foil(s * xm, mid.z, mid.x, mid.y, k.chord[0] * 0.085), _foil(s * k.half, tip.z, tip.x, tip.y, k.chord[1] * 0.10), WING)
	_bar(st, [Vector3(s * x0, root.z + 0.02, root.x - 0.06), Vector3(s * x0, root.z + 0.22, root.x + 0.4), Vector3(s * x0, root.z - 0.16, root.x + 0.4), Vector3(s * x0, root.z - 0.02, root.x - 0.06)],      # bright front edge
		[Vector3(s * k.half, tip.z + 0.02, tip.x - 0.05), Vector3(s * k.half, tip.z + 0.09, tip.x + 0.2), Vector3(s * k.half, tip.z - 0.07, tip.x + 0.2), Vector3(s * k.half, tip.z - 0.02, tip.x - 0.05)], Color(0.92, 0.93, 0.94))
	var h: float = k.half * 0.13
	_bar(st, _foil(s * k.half, tip.z, tip.x + 0.1, tip.y, 0.16, Vector3(s, 0, 0)), _foil(s * (k.half + h * 0.35), tip.z + h, tip.x + k.chord[1] * 0.85, tip.y + k.chord[1] * 0.45, 0.08, Vector3(s, 0, 0)), l.tail)      # turned-up tip
	for u: float in [0.24, 0.42, 0.60]:
		var w := _at_wing(k, u)
		MeshUtil.add_box(st, Vector3(s * lerpf(x0, k.half, u), w.z - 0.18, w.y - 0.1), Vector3(0.22, 0.32, k.chord[0] * 0.26), WING.darkened(0.08))
	if k.engine[1] < 0.0:
		_engine(st, k, l, s)

static func _engine(st: SurfaceTool, k: Dictionary, l: Dictionary, s: float) -> void:
	var e: Array = k.engine
	var r: float = e[2]
	var n: float = e[3]
	var low: bool = e[1] < 0.0
	var u: float = (e[0] - k.r * 0.5) / (k.half - k.r * 0.5)
	var w := _at_wing(k, u)
	var y: float = w.z - r * 1.22 if low else k.axis + k.r * 0.35
	var at := Vector3(s * e[0], y, 0)
	var z: float = w.x - n * 0.62 if low else e[1]
	_tube(st, at, [[z + n * 0.14, r * 0.10], [z + n * 0.15, r * 0.80], [z, r * 0.88], [z + 0.12, r * 1.0], [z + n * 0.35, r * 1.06], [z + n * 0.72, r * 0.92], [z + n * 0.74, r * 0.62], [z + n * 0.98, r * 0.42], [z + n * 1.0, r * 0.05]], 12, func(i: int, a: float) -> Color:
		if i == 0: return Color(0.24, 0.26, 0.30) if roundi(a / TAU * 12.0) % 2 == 0 else Color(0.15, 0.16, 0.19)
		if i == 1: return Color(0.30, 0.32, 0.35)
		if i == 2: return Color(0.90, 0.91, 0.92)
		if i >= 6: return Color(0.42, 0.40, 0.38)
		return l.tail if l.how != 2 else l.belly)
	if low:
		_bar(st, [Vector3(at.x - 0.14, y + r * 0.8, z + n * 0.3), Vector3(at.x + 0.14, y + r * 0.8, z + n * 0.3), Vector3(at.x + 0.14, y + r * 0.7, z + n * 0.95), Vector3(at.x - 0.14, y + r * 0.7, z + n * 0.95)],
			[Vector3(at.x - 0.12, w.z + 0.05, w.x + 0.2), Vector3(at.x + 0.12, w.z + 0.05, w.x + 0.2), Vector3(at.x + 0.12, w.z, w.x + n * 0.6), Vector3(at.x - 0.12, w.z, w.x + n * 0.6)], METAL)
	else:
		MeshUtil.add_box(st, Vector3(s * (k.r + e[0]) * 0.46, y, z + n * 0.5), Vector3(e[0] - k.r * 0.5, 0.26, n * 0.4), METAL)

static func _fin(st: SurfaceTool, k: Dictionary, l: Dictionary) -> void:
	var end: float = k.nose + k.len
	var y0: float = k.axis + k.r * 0.75
	var c: float = k.len * 0.165
	var z0: float = end - c - k.len * 0.055
	var t: float = k.fin
	var lean := t * 0.78
	var cut := 0.55
	var a := _foil_up(0, y0, z0, z0 + c, 0.34)
	var m := _foil_up(0, y0 + t * cut, z0 + lean * cut, z0 + lean * cut + c * 0.74, 0.26)
	var b := _foil_up(0, y0 + t, z0 + lean, z0 + lean + c * 0.52, 0.18)
	_bar(st, a, m, l.tail)
	_bar(st, m, b, l.tail if l.how != 0 else l.extra)
	_bar(st, _foil_up(0, y0 - k.r * 0.1, z0 - c * 0.7, z0 + 0.3, 0.12), _foil_up(0, y0 + t * 0.22, z0 + lean * 0.2, z0 + lean * 0.22 + 0.4, 0.10), l.tail)
	if l.how == 2 or l.how == 1:     # a star, or a sun
		for s: float in [-1.0, 1.0]:
			for q in (2 if l.how == 2 else 3):
				var w: float = t * (0.24 if l.how == 2 else 0.27)
				MeshUtil.add_box(st, Vector3(s * 0.21, y0 + t * 0.5, z0 + lean * 0.5 + c * 0.42), Vector3(0.05, w, w), l.extra, Basis(Vector3.RIGHT, q * PI / (4.0 if l.how == 2 else 6.0)))
	var high: bool = k.engine[1] > 0.0      # a T-tail, above the engines
	var ty: float = y0 + t * 0.97 if high else k.axis + k.r * 0.55
	var tz: float = z0 + lean * 0.95 if high else end - k.len * 0.155
	var tc: float = c * (0.62 if high else 0.74)
	for s: float in [-1.0, 1.0]:
		_bar(st, _foil(s * (0.05 if high else k.r * 0.2), ty, tz, tz + tc, 0.26), _foil(s * k.tail, ty + (0.0 if high else k.tail * 0.09), tz + k.tail * 0.62, tz + k.tail * 0.62 + tc * 0.42, 0.12), WING)

static func _foil_up(x: float, y: float, z0: float, z1: float, thick: float) -> Array:
	return [Vector3(x, y, z0), Vector3(x + thick * 0.5, y, lerpf(z0, z1, 0.3)), Vector3(x, y, z1), Vector3(x - thick * 0.5, y, lerpf(z0, z1, 0.3))]

## Let down behind the wings for take-off and landing; otherwise pushed in (airport.gd moves them).
static func flaps(kind: String) -> ArrayMesh:
	return MeshUtil.cached("flaps_" + kind, func(st: SurfaceTool):
		var k: Dictionary = KINDS[kind]
		for s: float in [-1.0, 1.0]:
			for part: Array in [[0.10, 0.35], [0.38, 0.70]]:
				var ends := []
				for u: float in part:
					var w := _at_wing(k, u)
					var c := (w.y - w.x) * 0.24
					var x := s * lerpf(k.r * 0.5, k.half, u)
					var a := Vector3(x, w.z + 0.02, w.y - c * 0.25)
					var b := a + Vector3(0, -c * 0.55, c)
					ends.append([a, a + Vector3(0, 0.16, 0.1), b + Vector3(0, 0.05, 0), b])
				_bar(st, ends[0], ends[1], WING.darkened(0.05)))

## Plates that stand up on the wings after touchdown. Built round the height of the wing.
static func brakes(kind: String) -> ArrayMesh:
	return MeshUtil.cached("brakes_" + kind, func(st: SurfaceTool):
		var k: Dictionary = KINDS[kind]
		for s: float in [-1.0, 1.0]:
			for u: float in [0.20, 0.30, 0.42, 0.52]:
				var w := _at_wing(k, u)
				var wide: float = k.half * 0.085
				MeshUtil.add_box(st, Vector3(s * lerpf(k.r * 0.5, k.half, u), w.z - _wing_y(k) + 0.45, lerpf(w.x, w.y, 0.66) + 0.3), Vector3(wide, 0.07, 1.15), Color(0.95, 0.95, 0.95), Basis(Vector3.RIGHT, -0.9)))

## which: 0 nose wheel, 1 left, 2 right; hangs from the point it folds about.
static func gear(kind: String, which: int) -> ArrayMesh:
	return MeshUtil.cached("gear_%s_%d" % [kind, which], func(st: SurfaceTool):
		var k: Dictionary = KINDS[kind]
		var r: float = k.wheel * (0.8 if which == 0 else 1.0)
		var h: float = gear_at(kind, which).y
		MeshUtil.add_box(st, Vector3(0, -(h - r) * 0.5, 0), Vector3(0.22, h - r, 0.22), METAL)
		MeshUtil.add_box(st, Vector3(0, -h * 0.4, 0.35), Vector3(0.12, h * 0.75, 0.12), METAL, Basis(Vector3.RIGHT, 0.42))
		if which == 0:
			MeshUtil.add_box(st, Vector3(0.36, -0.35, 0), Vector3(0.05, 0.7, 1.5), Color(0.9, 0.9, 0.9))
			MeshUtil.add_box(st, Vector3(-0.36, -0.35, 0), Vector3(0.05, 0.7, 1.5), Color(0.9, 0.9, 0.9))
			for s: float in [-1.0, 1.0]:
				_wheel(st, Vector3(s * 0.26, r - h, 0), r, 0.24)
			return
		MeshUtil.add_box(st, Vector3((-0.2 if which == 1 else 0.2), -h * 0.42, 0), Vector3(0.06, h * 0.62, 1.1), Color(0.9, 0.9, 0.9))
		var axles: Array = [-0.95, 0.95] if kind == "wide" else [0.0]
		if kind == "wide":
			MeshUtil.add_box(st, Vector3(0, r - h, 0), Vector3(0.24, 0.24, 2.0), METAL)
		for z: float in axles:
			for s: float in [-1.0, 1.0]:
				_wheel(st, Vector3(s * r * 0.72, r - h, z), r, r * 0.62))

static func gear_at(kind: String, which: int) -> Vector3:
	var k: Dictionary = KINDS[kind]
	return Vector3(0, k.axis - k.r * 0.72, k.front) if which == 0 else Vector3(k.gear * (-1.0 if which == 1 else 1.0), _wing_y(k) - 0.05, 0)

static func door(kind: String) -> Vector3:
	var k: Dictionary = KINDS[kind]
	return Vector3(-k.r * 0.96, k.axis - k.r * 0.42, k.nose + 0.108 * k.len)

## Red left, green right, white behind, flashes at the tips; `far` true: the big ones for landing.
static func lights(kind: String, front: bool) -> ArrayMesh:
	var key := "plane_lights_%s_%s" % [kind, front]
	if not MeshUtil._cache.has(key):
		var k: Dictionary = KINDS[kind]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		if front:
			for s: float in [-1.0, 1.0]:
				lamp(st, Vector3(s * (k.r + 0.4), _wing_y(k) - 0.1, k.le - 0.2), Color(1.0, 0.97, 0.88, 0.75), 1.5, 4.0)
			lamp(st, Vector3(0, k.axis - k.r * 1.1, k.front - 0.3), Color(1.0, 0.97, 0.88, 0.6), 0.9, 4.0)
		else:
			var tip := _at_wing(k, 1.0)
			var y: float = tip.z + 0.1
			lamp(st, Vector3(-k.half - 0.15, y, tip.x + 0.2), Color(1.0, 0.12, 0.08, 0.35), 0.55)
			lamp(st, Vector3(k.half + 0.15, y, tip.x + 0.2), Color(0.1, 1.0, 0.35, 0.35), 0.55)
			lamp(st, Vector3(0, k.axis + k.r * 0.7, k.nose + k.len + 0.2), Color(1.0, 1.0, 1.0, 0.3), 0.45)
			lamp(st, Vector3(-k.half - 0.2, y, tip.y), Color(1.0, 1.0, 1.0, 0.75), 1.0, 1.0)
			lamp(st, Vector3(k.half + 0.2, y, tip.y), Color(1.0, 1.0, 1.0, 0.75), 1.0, 1.0)
			lamp(st, Vector3(0, k.axis + k.r + 0.25, 0), Color(1.0, 0.1, 0.05, 0.6), 0.7, 2.0)
			lamp(st, Vector3(0, k.axis - k.r - 0.3, -1.0), Color(1.0, 0.1, 0.05, 0.6), 0.7, 2.5)
		st.set_material(lamp_material())
		MeshUtil._cache[key] = st.commit()
	return MeshUtil._cache[key]

# ---------------------------------------------------------------- the little one that shows people the island

static func cub() -> ArrayMesh:
	return MeshUtil.cached("cub", func(st: SurfaceTool):
		var red := Color(0.88, 0.24, 0.20)
		var white := Color(0.96, 0.95, 0.92)
		_tube(st, Vector3(0, 1.35, 0), [[-2.6, 0.12], [-2.5, 0.42], [-1.4, 0.58, 0.02], [0.6, 0.66, 0.08], [2.4, 0.42, 0.12], [5.0, 0.14, 0.2]], 8, func(i: int, a: float) -> Color: return red if sin(a) < 0.1 or i == 0 else white)
		MeshUtil.add_box(st, Vector3(0, 1.98, -0.4), Vector3(1.0, 0.62, 1.9), Color(0.22, 0.34, 0.44))
		_bar(st, _foil(0, 2.36, -1.2, 0.4, 0.2), _foil(5.6, 2.55, -1.0, 0.3, 0.14), red)
		_bar(st, _foil(0, 2.36, -1.2, 0.4, 0.2), _foil(-5.6, 2.55, -1.0, 0.3, 0.14), red)
		for s: float in [-1.0, 1.0]:
			_bar(st, _foil(s * 3.4, 2.47, -1.12, 0.36, 0.22), _foil(s * 4.4, 2.51, -1.07, 0.34, 0.2), white)
			MeshUtil.add_box(st, Vector3(s * 1.45, 1.72, -0.4), Vector3(0.07, 2.1, 0.12), white, Basis(Vector3.BACK, -s * 1.02))
			_bar(st, _foil(0, 1.6, 4.1, 5.0, 0.1), _foil(s * 1.7, 1.6, 4.4, 5.0, 0.06), red)
			MeshUtil.add_box(st, Vector3(s * 0.75, 0.75, -0.5), Vector3(0.09, 1.1, 0.12), white, Basis(Vector3.BACK, s * 0.75))
			_wheel(st, Vector3(s * 1.1, 0.32, -0.5), 0.32, 0.16)
		_bar(st, _foil_up(0, 1.6, 3.9, 5.2, 0.1), _foil_up(0, 3.0, 4.7, 5.3, 0.06), red)
		_wheel(st, Vector3(0, 0.24, -2.1), 0.24, 0.12)
		MeshUtil.add_box(st, Vector3(0, 0.7, -2.1), Vector3(0.08, 0.8, 0.08), white))

static func propeller() -> ArrayMesh:
	return MeshUtil.cached("propeller", func(st: SurfaceTool):
		MeshUtil.add_box(st, Vector3.ZERO, Vector3(2.0, 0.16, 0.06), DARK)
		MeshUtil.add_box(st, Vector3(0, 0, -0.1), Vector3(0.24, 0.24, 0.3), Color(0.95, 0.95, 0.95)))

## The white line behind one that flies very high: two crossed ribbons that widen and fade.
static func contrail(l: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 14
	for lane: float in [-1.0, 1.0]:
		for turn in 2:
			for i in N:
				var q := []
				for e: Vector2 in [Vector2(0, -1), Vector2(1, 1), Vector2(0, 1), Vector2(0, -1), Vector2(1, -1), Vector2(1, 1)]:
					var u := (i + e.x) / N
					var w := lerpf(0.8, 15.0, sqrt(u))
					var side := Vector3.RIGHT if turn == 0 else Vector3.UP
					st.set_color(Color(1, 1, 1, 0.75 * smoothstep(0.0, 0.03, u) * pow(1.0 - u, 1.2)))
					st.add_vertex(Vector3(lane * lerpf(6.0, 11.0, u), 0, 14.0 + u * l) + side * e.y * w)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	st.set_material(m)
	return st.commit()

# ---------------------------------------------------------------- on the apron

static func _wheels(st: SurfaceTool, x: float, zs: Array, r: float) -> void:
	for z: float in zs:
		for s: float in [-1.0, 1.0]:
			_wheel(st, Vector3(s * x, r, z), r, 0.3)

static func vehicle(kind: String) -> ArrayMesh:
	return MeshUtil.cached("apron_" + kind, func(st: SurfaceTool): _vehicle(st, kind))

static func _vehicle(st: SurfaceTool, kind: String) -> void:
	var yellow := Color(0.96, 0.76, 0.16)
	var white := Color(0.94, 0.95, 0.95)
	var glass := Color(0.20, 0.30, 0.38)
	match kind:
		"tug":               # low and heavy: it goes under the nose
			MeshUtil.add_box(st, Vector3(0, 0.75, 0), Vector3(2.7, 0.7, 6.2), yellow)
			MeshUtil.add_box(st, Vector3(0, 1.13, 1.4), Vector3(2.5, 0.12, 3.0), Color(0.25, 0.26, 0.28))
			MeshUtil.add_box(st, Vector3(-0.6, 1.5, -1.9), Vector3(1.2, 0.8, 1.5), glass)
			MeshUtil.add_box(st, Vector3(-0.6, 1.95, -1.9), Vector3(1.35, 0.1, 1.7), white)
			MeshUtil.add_box(st, Vector3(0, 0.55, 3.15), Vector3(2.72, 0.3, 0.1), Color(0.85, 0.2, 0.15))
			MeshUtil.add_box(st, Vector3(-0.6, 2.08, -1.9), Vector3(0.3, 0.16, 0.3), Color(1.0, 0.6, 0.1, 0.0))
			_wheels(st, 1.25, [-2.0, 1.9], 0.55)
		"tractor":
			MeshUtil.add_box(st, Vector3(0, 0.75, -0.6), Vector3(1.4, 0.7, 1.4), white)
			MeshUtil.add_box(st, Vector3(0, 0.6, 0.6), Vector3(1.5, 0.35, 1.3), white)
			MeshUtil.add_box(st, Vector3(0, 1.0, 0.7), Vector3(0.6, 0.6, 0.3), DARK)
			MeshUtil.add_box(st, Vector3(0, 1.35, 0.35), Vector3(0.42, 0.75, 0.3), Color(0.96, 0.55, 0.12))      # the driver
			MeshUtil.add_box(st, Vector3(0, 1.88, 0.35), Vector3(0.26, 0.28, 0.26), Color(0.85, 0.65, 0.50))
			MeshUtil.add_box(st, Vector3(0, 2.2, 0.3), Vector3(1.4, 0.07, 1.5), yellow)
			for x: float in [-0.62, 0.62]:
				MeshUtil.add_box(st, Vector3(x, 1.6, 0.95), Vector3(0.06, 1.2, 0.06), DARK)
				MeshUtil.add_box(st, Vector3(x, 1.6, -0.35), Vector3(0.06, 1.2, 0.06), DARK)
			_wheels(st, 0.65, [-0.8, 0.8], 0.32)
		"cart":
			MeshUtil.add_box(st, Vector3(0, 0.55, 0), Vector3(1.5, 0.14, 2.6), Color(0.35, 0.40, 0.46))
			MeshUtil.add_box(st, Vector3(0, 0.45, -1.7), Vector3(0.08, 0.08, 1.0), DARK)
			MeshUtil.add_box(st, Vector3(0, 1.85, 0), Vector3(1.6, 0.08, 2.7), Color(0.16, 0.46, 0.62))
			for q in 4:
				MeshUtil.add_box(st, Vector3((q % 2 - 0.5) * 1.4, 1.2, (q / 2 - 0.5) * 2.4), Vector3(0.06, 1.3, 0.06), DARK)
			for q in 7:
				MeshUtil.add_box(st, Vector3((q % 2 - 0.5) * 0.7, 0.85 + 0.4 * (q / 5), (q / 2 % 3 - 1) * 0.75), Vector3(0.55, 0.42, 0.65), [Color(0.80, 0.25, 0.22), Color(0.20, 0.32, 0.52), Color(0.18, 0.18, 0.2), Color(0.42, 0.62, 0.40)][q % 4], Basis(Vector3.UP, q * 0.3))
			_wheels(st, 0.65, [-0.85, 0.85], 0.26)
		"fuel":
			MeshUtil.add_box(st, Vector3(0, 0.7, 0), Vector3(2.3, 0.35, 9.0), Color(0.24, 0.26, 0.30))
			MeshUtil.add_box(st, Vector3(0, 1.6, -3.5), Vector3(2.4, 1.7, 1.9), white)
			MeshUtil.add_box(st, Vector3(0, 1.95, -4.42), Vector3(2.1, 0.8, 0.12), glass)
			for q in 4:
				MeshUtil.add_box(st, Vector3(0, 1.85, 1.0), Vector3(2.35, 0.95, 6.2), white if q % 2 == 0 else white.darkened(0.03), Basis(Vector3.BACK, q * PI * 0.25))
			MeshUtil.add_box(st, Vector3(0, 1.85, 1.0), Vector3(2.44, 0.35, 6.24), Color(0.86, 0.28, 0.20))
			_wheels(st, 1.0, [-3.3, 1.9, 3.3], 0.5)
		"belt":              # runs the suitcases up into the hold
			MeshUtil.add_box(st, Vector3(0, 0.7, 0), Vector3(1.8, 0.5, 4.4), yellow)
			MeshUtil.add_box(st, Vector3(-0.6, 1.3, 1.0), Vector3(0.6, 0.8, 1.0), glass)
			MeshUtil.add_box(st, Vector3(0.35, 1.75, -0.4), Vector3(0.9, 0.14, 7.4), DARK, Basis(Vector3.RIGHT, 0.24))
			for q in 4:
				MeshUtil.add_box(st, Vector3(0.35, 2.05 + (q - 1.5) * -0.44, -0.4 + (q - 1.5) * 1.8), Vector3(0.6, 0.4, 0.7), [Color(0.75, 0.3, 0.25), Color(0.2, 0.3, 0.5), Color(0.3, 0.3, 0.32), Color(0.8, 0.6, 0.3)][q], Basis(Vector3.RIGHT, 0.24))
			_wheels(st, 0.8, [-1.4, 1.4], 0.4)
		"crew":              # with bats, in front of the nose
			MeshUtil.add_box(st, Vector3(0, 0.42, 0), Vector3(0.36, 0.84, 0.26), Color(0.18, 0.22, 0.32))
			MeshUtil.add_box(st, Vector3(0, 1.14, 0), Vector3(0.48, 0.62, 0.3), Color(0.98, 0.58, 0.10))
			MeshUtil.add_box(st, Vector3(0, 1.14, 0), Vector3(0.50, 0.1, 0.32), Color(0.95, 0.95, 0.75))
			MeshUtil.add_box(st, Vector3(0, 1.62, 0), Vector3(0.27, 0.3, 0.27), Color(0.82, 0.62, 0.48))
			MeshUtil.add_box(st, Vector3(0, 1.80, 0), Vector3(0.32, 0.12, 0.32), Color(0.95, 0.95, 0.95))
			for s: float in [-1.0, 1.0]:
				MeshUtil.add_box(st, Vector3(s * 0.45, 1.55, 0), Vector3(0.12, 0.6, 0.13), Color(0.98, 0.58, 0.10), Basis(Vector3.BACK, -s * 0.6))
				MeshUtil.add_box(st, Vector3(s * 0.68, 2.0, 0), Vector3(0.07, 0.42, 0.07), Color(1.0, 0.45, 0.12, 0.3))

## Jet bridge. "house": the round end at the terminal, "outer" and "inner": the two tunnels, one slides in the other.
static func bridge(part: String) -> ArrayMesh:
	return MeshUtil.cached("jetbridge_" + part, func(st: SurfaceTool): _bridge(st, part))

static func _bridge(st: SurfaceTool, part: String) -> void:
	var white := Color(0.90, 0.91, 0.92)
	match part:
		"house":
			_drum(st, 1.9, 3.4, white)
			MeshUtil.add_box(st, Vector3(0, -2.7, 0), Vector3(0.9, 4.0, 0.9), Works.CONCRETE)
			MeshUtil.add_box(st, Vector3(0, 0, -2.0), Vector3(2.6, 2.8, 4.0), white)
		"outer", "inner":    # from the origin towards -Z, one metre long: it is stretched
			var w := 2.7 if part == "outer" else 2.3
			MeshUtil.add_box(st, Vector3(0, 0, -0.5), Vector3(w, w * 0.98, 1.0), white if part == "outer" else white.darkened(0.08))
			MeshUtil.add_box(st, Vector3(0, 0.25, -0.5), Vector3(w + 0.06, 0.9, 0.94), Color(0.24, 0.46, 0.58, 0.0))
			MeshUtil.add_box(st, Vector3(0, -w * 0.5, -0.5), Vector3(w + 0.1, 0.26, 1.0), Color(0.12, 0.48, 0.60))
		"cab":               # the end that turns to the door, on a wheeled post
			MeshUtil.add_box(st, Vector3(0, 0, 0), Vector3(3.2, 2.9, 3.0), white)
			MeshUtil.add_box(st, Vector3(1.75, 0, 0), Vector3(0.7, 2.7, 2.5), Color(0.16, 0.17, 0.19))
			MeshUtil.add_box(st, Vector3(0, 0.4, -1.52), Vector3(1.8, 0.9, 0.1), Color(0.24, 0.46, 0.58, 0.0))
		"legs":              # one metre high, stretched down to the ground
			for s: float in [-1.0, 1.0]:
				MeshUtil.add_box(st, Vector3(s * 1.2, -0.5, 0), Vector3(0.36, 1.0, 0.36), Color(0.50, 0.54, 0.58))

static func _drum(st: SurfaceTool, r: float, h: float, col: Color) -> void:
	var ring := []
	for i in 10:
		ring.append(Vector2(cos(i / 10.0 * TAU), sin(i / 10.0 * TAU)) * r)
	BlastFx._prism(st, ring, h * 0.5, -h * 0.5, col, 1.0)
	BlastFx._prism(st, ring, h * 0.5 + 0.3, h * 0.5, Color(0.12, 0.48, 0.60), 1.06, 0.5)
