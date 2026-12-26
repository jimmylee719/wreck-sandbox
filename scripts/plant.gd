class_name Plant
extends Node3D
## The machines of a building site (C35), every one with its moving parts: tracks whose links run round, drums that roll,
## rams that really push, a mast that goes up in stages. Front towards -Z. Squad drives them there, Roadworks and
## Assembly make them work.

const YELLOW := Color(0.98, 0.74, 0.12)
const ORANGE := Color(0.96, 0.52, 0.12)
const IRON := Color(0.24, 0.25, 0.27)
const STEEL := Color(0.66, 0.68, 0.71)
const CHROME := Color(0.86, 0.88, 0.90)
const TYRE := Color(0.09, 0.09, 0.10)
const GLASS := Color(0.16, 0.24, 0.31)
const TAR := Color(0.10, 0.10, 0.11)
const WHITE := Color(0.94, 0.95, 0.95)
const BRICKS := Color(0.72, 0.33, 0.22)
const KINDS := ["digger", "dozer", "roller", "paver", "forklift", "marker", "mixer", "pump"]

class Ram:                       # a cylinder and its rod, held at both ends
	var a: Node3D
	var b: Node3D
	var pa := Vector3.ZERO
	var pb := Vector3.ZERO
	var barrel: MeshInstance3D
	var rod: MeshInstance3D
	var long := 1.0
	func tick() -> void:
		var to := a.global_transform.affine_inverse() * (b.global_transform * pb)
		var d := to - pa
		var y := d.normalized()
		var x := y.cross(Vector3.RIGHT if absf(y.x) < 0.8 else Vector3.UP).normalized()
		var t := Basis(x, y, x.cross(y))
		barrel.transform = Transform3D(t, pa)
		rod.transform = Transform3D(t, to)

class Track:                     # links on an oval
	var mm: MultiMesh
	var half := 1.4              # half the straight part
	var r := 0.42
	var wide := 0.95
	var mid := 0.0
	var run := [0.0, 0.0]        # metres each side has gone
	const N := 24
	func round_() -> float:
		return 4.0 * half + TAU * r
	func at(s: float) -> Transform3D:
		var L := half * 2.0
		s = fposmod(s, round_())
		if s < L:                # along the ground, towards the back
			return Transform3D(Basis.IDENTITY, Vector3(0, 0.03, -half + s))
		s -= L
		if s < PI * r:
			var a := s / r
			return Transform3D(Basis(Vector3.RIGHT, -a), Vector3(0, r + 0.03 - cos(a) * r, half + sin(a) * r))
		s -= PI * r
		if s < L:
			return Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0, 2.0 * r + 0.03, half - s))
		var a := (s - L) / r
		return Transform3D(Basis(Vector3.RIGHT, PI - a), Vector3(0, r + 0.03 + cos(a) * r, -half - sin(a) * r))
	func show() -> void:
		for q in 2:
			for i in N:
				var t := at(run[q] + i * round_() / N)
				t.origin += Vector3(wide if q else -wide, 0, mid)
				mm.set_instance_transform(q * N + i, t)

var kind := ""
var turret: Node3D               # what turns, tips or rises first
var parts := {}                  # name -> Node3D
var rams: Array[Ram] = []
var track: Track
var drums: Array = []            # [node, radius]: they roll
var steam: CPUParticles3D

# ---------------------------------------------------------------- small pieces

static func _b(st: SurfaceTool, c: Vector3, s: Vector3, col: Color, b := Basis.IDENTITY) -> void:
	MeshUtil.add_box(st, c, s, col, b)

## A round bar along x (turned by `b`).
static func tube(st: SurfaceTool, c: Vector3, r: float, long: float, col: Color, b := Basis.IDENTITY, n := 14, r2 := -1.0) -> void:
	if r2 < 0.0:
		r2 = r
	for i in n:
		var u := i * TAU / n
		var v := (i + 1) * TAU / n
		var p := [Vector3(-long * 0.5, cos(u) * r, sin(u) * r), Vector3(-long * 0.5, cos(v) * r, sin(v) * r), Vector3(long * 0.5, cos(v) * r2, sin(v) * r2), Vector3(long * 0.5, cos(u) * r2, sin(u) * r2)]
		for k in 4:
			p[k] = c + b * p[k]
		var out: Vector3 = b * Vector3(0, cos((u + v) * 0.5), sin((u + v) * 0.5))
		BlastFx._face(st, [p[0], p[1], p[2]], out, col)
		BlastFx._face(st, [p[0], p[2], p[3]], out, col)
		BlastFx._face(st, [c + b * Vector3(-long * 0.5, 0, 0), p[0], p[1]], b * Vector3.LEFT, col.darkened(0.12))
		BlastFx._face(st, [c + b * Vector3(long * 0.5, 0, 0), p[2], p[3]], b * Vector3.RIGHT, col.darkened(0.12))

static func wheel(st: SurfaceTool, c: Vector3, r: float, wide: float) -> void:
	tube(st, c, r, wide, TYRE)
	tube(st, c, r * 0.56, wide + 0.05, Color(0.90, 0.88, 0.82))
	tube(st, c, r * 0.20, wide + 0.11, IRON)
	for k in 5:
		var a := k * TAU / 5.0
		_b(st, c + Vector3(0, cos(a), sin(a)) * r * 0.38, Vector3(wide + 0.08, 0.05, 0.05), IRON)

## Somebody at the levers.
static func driver(st: SurfaceTool, c: Vector3) -> void:
	_b(st, c + Vector3(0, 0.05, 0.05), Vector3(0.5, 0.12, 0.5), IRON)
	_b(st, c + Vector3(0, 0.35, 0.28), Vector3(0.5, 0.6, 0.1), IRON)
	_b(st, c + Vector3(0, 0.38, 0.08), Vector3(0.40, 0.52, 0.24), Color(0.98, 0.46, 0.10))
	_b(st, c + Vector3(0, 0.38, 0.07), Vector3(0.42, 0.07, 0.26), Color(0.92, 0.94, 0.70))
	for s: float in [-1.0, 1.0]:
		_b(st, c + Vector3(s * 0.12, 0.16, -0.16), Vector3(0.16, 0.16, 0.44), Color(0.20, 0.27, 0.42))
		_b(st, c + Vector3(s * 0.25, 0.42, -0.10), Vector3(0.11, 0.12, 0.40), Color(0.98, 0.46, 0.10))
	_b(st, c + Vector3(0, 0.77, 0.06), Vector3(0.26, 0.26, 0.26), Color(0.86, 0.66, 0.50))
	_b(st, c + Vector3(0, 0.93, 0.05), Vector3(0.32, 0.13, 0.32), YELLOW)
	_b(st, c + Vector3(0, 0.88, -0.14), Vector3(0.30, 0.03, 0.12), YELLOW)

## Four posts, glass, a roof with work lamps and a beacon.
static func cab(st: SurfaceTool, c: Vector3, s: Vector3, col: Color, open := false) -> void:
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			_b(st, c + Vector3(x * (s.x - 0.1), s.y * 0.5, z * (s.z - 0.1)), Vector3(0.1, s.y, 0.1), IRON if open else col)
	_b(st, c + Vector3(0, s.y + 0.06, 0), Vector3(s.x + 0.16, 0.12, s.z + 0.22), col)
	if not open:
		_b(st, c + Vector3(0, 0.18, 0), Vector3(s.x, 0.36, s.z), col)
		_b(st, c + Vector3(0, s.y * 0.5 + 0.18, s.z * 0.5 - 0.04), Vector3(s.x - 0.18, s.y - 0.5, 0.03), GLASS)
		for x: float in [-1.0, 1.0]:      # the lower half: one sees who drives
			_b(st, c + Vector3(x * (s.x * 0.5 - 0.04), 0.48, 0), Vector3(0.03, 0.24, s.z - 0.2), GLASS)
	for x: float in [-1.0, 1.0]:
		_b(st, c + Vector3(x * s.x * 0.36, s.y + 0.03, -s.z * 0.5 - 0.14), Vector3(0.2, 0.14, 0.08), Color(1.0, 0.97, 0.85, 0.0))
	_b(st, c + Vector3(s.x * 0.3, s.y + 0.2, s.z * 0.25), Vector3(0.18, 0.18, 0.18), ORANGE)

static func _undercarriage(st: SurfaceTool, half: float, r: float, wide: float, mid: float, col: Color) -> void:
	for s: float in [-wide, wide]:
		_b(st, Vector3(s, r, mid), Vector3(0.22, r * 0.9, half * 2.0 + r), col.darkened(0.45))
		for e: float in [-half, half]:
			tube(st, Vector3(s, r + 0.03, mid + e), r * 0.86, 0.30, IRON, Basis.IDENTITY, 10)
			tube(st, Vector3(s, r + 0.03, mid + e), r * 0.40, 0.42, col, Basis.IDENTITY, 8)
		for i in 4:              # rollers
			tube(st, Vector3(s, 0.17, mid + lerpf(-half * 0.65, half * 0.65, i / 3.0)), 0.13, 0.36, STEEL, Basis.IDENTITY, 8)
	_b(st, Vector3(0, r * 1.25, mid), Vector3(wide * 2.0, r * 0.7, half * 1.3), IRON)

static func _stairs(st: SurfaceTool, c: Vector3, n := 3) -> void:
	for i in n:
		_b(st, c + Vector3(0, i * 0.3, 0), Vector3(0.12, 0.05, 0.42), IRON)

static func _stripes(st: SurfaceTool, c: Vector3, s: Vector3, n := 6) -> void:      # black and yellow warning
	for i in n:
		_b(st, c + Vector3((i + 0.5) / n * s.x - s.x * 0.5, 0, 0), Vector3(s.x / n, s.y, s.z), YELLOW if i % 2 else TYRE)

# ---------------------------------------------------------------- putting one together

func _part(name: String, on: Node3D, at: Vector3, build: Callable) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = MeshUtil.cached("plant_%s_%s" % [kind, name], build)
	m.position = at
	on.add_child(m)
	parts[name] = m
	return m

func _ram(a: Node3D, pa: Vector3, b: Node3D, pb: Vector3, long: float, r := 0.09) -> void:
	var q := Ram.new()
	q.a = a
	q.b = b
	q.pa = pa
	q.pb = pb
	q.long = long
	var t := Basis(Vector3.BACK, PI * 0.5)
	q.barrel = MeshInstance3D.new()
	q.barrel.mesh = MeshUtil.cached("ram_barrel_%.2f_%.2f" % [long, r], func(st: SurfaceTool):
		tube(st, Vector3(0, long * 0.5, 0), r, long, IRON, t, 8)
		tube(st, Vector3(0, long, 0), r * 1.25, 0.1, STEEL, t, 8))
	q.rod = MeshInstance3D.new()
	q.rod.mesh = MeshUtil.cached("ram_rod_%.2f_%.2f" % [long, r], func(st: SurfaceTool):
		tube(st, Vector3(0, -long * 0.5, 0), r * 0.55, long, CHROME, t, 8)
		tube(st, Vector3.ZERO, r * 1.1, r * 2.4, IRON, Basis.IDENTITY, 8))
	a.add_child(q.barrel)
	a.add_child(q.rod)
	rams.append(q)

func _tracks(half: float, r: float, wide: float, mid: float, broad := 0.5) -> void:
	track = Track.new()
	track.half = half
	track.r = r
	track.wide = wide
	track.mid = mid
	track.mm = MultiMesh.new()
	track.mm.transform_format = MultiMesh.TRANSFORM_3D
	track.mm.mesh = MeshUtil.cached("track_link_%.2f_%.2f" % [broad, half], func(st: SurfaceTool):
		var step := (4.0 * half + TAU * r) / Track.N
		_b(st, Vector3.ZERO, Vector3(broad, 0.06, step * 0.86), TYRE.lightened(0.10))
		_b(st, Vector3(0, -0.04, 0), Vector3(broad, 0.05, step * 0.25), IRON))
	track.mm.instance_count = Track.N * 2
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = track.mm
	mi.material_override = MeshUtil.material()
	add_child(mi)
	track.show()

static func make(what: String) -> Plant:
	var p := Plant.new()
	p.kind = what
	p.call("_make_" + what)
	return p

func _make_digger() -> void:
	_tracks(1.45, 0.42, 0.98, 0.3)
	_part("chassis", self, Vector3.ZERO, func(st: SurfaceTool):
		_undercarriage(st, 1.45, 0.42, 0.98, 0.3, YELLOW)
		tube(st, Vector3(0, 0.90, 0.4), 0.72, 0.18, IRON, Basis(Vector3.BACK, PI * 0.5), 16))
	turret = _part("top", self, Vector3(0, 0.95, 0.4), func(st: SurfaceTool):
		_b(st, Vector3(0, 0.15, 0.55), Vector3(2.2, 0.22, 3.3), IRON)
		_b(st, Vector3(0.42, 0.62, 1.15), Vector3(1.30, 0.75, 1.75), YELLOW)
		_b(st, Vector3(-0.68, 0.55, 1.15), Vector3(0.86, 0.60, 1.75), YELLOW)
		tube(st, Vector3(0, 0.55, 2.10), 0.58, 2.16, YELLOW.darkened(0.12), Basis.IDENTITY, 12)      # the counterweight
		_stripes(st, Vector3(0, 0.55, 2.66), Vector3(1.9, 0.18, 0.06), 9)
		for k in 5:              # louvres
			_b(st, Vector3(1.08, 0.42 + k * 0.1, 1.2), Vector3(0.05, 0.04, 1.2), IRON)
		tube(st, Vector3(0.75, 1.30, 1.5), 0.08, 0.65, IRON, Basis(Vector3.BACK, PI * 0.5), 8)      # exhaust
		_b(st, Vector3(0.45, 0.60, -0.55), Vector3(0.75, 0.85, 0.75), YELLOW.darkened(0.06))
		for y: float in [0.35, 0.9]:      # handrail
			_b(st, Vector3(0.95, 1.05 + y * 0.3, 0.45), Vector3(0.04, 0.04, 1.3), IRON)
		_b(st, Vector3(0.95, 1.1, -0.15), Vector3(0.04, 0.5, 0.04), IRON)
		_b(st, Vector3(0.95, 1.1, 1.05), Vector3(0.04, 0.5, 0.04), IRON)
		cab(st, Vector3(-0.60, 0.26, -0.40), Vector3(0.95, 1.55, 1.45), YELLOW)
		driver(st, Vector3(-0.60, 0.62, -0.25)))
	var boom := _part("boom", turret, Vector3(0.35, 0.7, -0.5), func(st: SurfaceTool):
		var up := 0.34           # it is bent in the middle
		_b(st, Vector3(0, up * 0.5, -0.92), Vector3(0.36, 0.52, 1.95), YELLOW, Basis(Vector3.RIGHT, atan2(up, 1.85)))
		_b(st, Vector3(0, up * 0.5, -2.70), Vector3(0.32, 0.44, 1.95), YELLOW, Basis(Vector3.RIGHT, -atan2(up, 1.85)))
		_b(st, Vector3(0, up + 0.02, -1.82), Vector3(0.38, 0.52, 0.5), YELLOW)
		for z: float in [0.0, -3.6]:
			tube(st, Vector3(0, 0, z), 0.20, 0.52, IRON, Basis.IDENTITY, 10)
		for x: float in [-0.12, 0.12]:      # hoses
			_b(st, Vector3(x, up + 0.31, -1.82), Vector3(0.05, 0.05, 1.0), TYRE)
		_b(st, Vector3(0.22, 0.10, -1.3), Vector3(0.1, 0.18, 0.2), Color(1.0, 0.97, 0.85, 0.0)))
	var stick := _part("stick", boom, Vector3(0, 0, -3.6), func(st: SurfaceTool):
		_b(st, Vector3(0, 0.06, -1.15), Vector3(0.26, 0.36, 3.2), YELLOW)
		_b(st, Vector3(0, 0.12, 0.35), Vector3(0.28, 0.44, 0.4), YELLOW)
		tube(st, Vector3(0, 0, -2.8), 0.13, 0.46, IRON, Basis.IDENTITY, 8))
	var bucket := _part("bucket", stick, Vector3(0, 0, -2.8), func(st: SurfaceTool):
		for x: float in [-0.52, 0.52]:
			_b(st, Vector3(x, -0.18, -0.24), Vector3(0.07, 0.62, 0.86), IRON)
		for k in 5:              # the curved back
			var a := lerpf(-0.2, 1.75, k / 4.0)
			_b(st, Vector3(0, -0.16 - sin(a) * 0.40, -0.10 + cos(a) * 0.36), Vector3(1.08, 0.08, 0.30), IRON.lightened(0.05), Basis(Vector3.RIGHT, PI * 0.5 - a))
		_b(st, Vector3(0, -0.52, -0.42), Vector3(1.08, 0.07, 0.42), IRON)
		for k in 5:              # teeth
			_b(st, Vector3((k - 2) * 0.24, -0.53, -0.72), Vector3(0.12, 0.09, 0.26), STEEL)
		_b(st, Vector3(0, 0.16, 0.02), Vector3(0.36, 0.26, 0.26), IRON))
	_ram(turret, Vector3(0.12, 0.45, -0.95), boom, Vector3(-0.23, 0.12, -1.9), 1.35)
	_ram(turret, Vector3(0.58, 0.45, -0.95), boom, Vector3(0.23, 0.12, -1.9), 1.35)
	_ram(boom, Vector3(0, 0.74, -1.75), stick, Vector3(0, 0.30, 0.48), 1.25)
	_ram(stick, Vector3(0, 0.36, 0.05), bucket, Vector3(0, 0.26, 0.05), 1.55, 0.075)

func _make_dozer() -> void:
	_tracks(1.35, 0.46, 1.0, 0.35, 0.56)
	_part("chassis", self, Vector3.ZERO, func(st: SurfaceTool):
		_undercarriage(st, 1.35, 0.46, 1.0, 0.35, YELLOW)
		_b(st, Vector3(0, 1.20, -0.55), Vector3(1.15, 0.85, 1.7), YELLOW)
		_b(st, Vector3(0, 1.22, -1.42), Vector3(0.95, 0.66, 0.06), IRON)
		for k in 5:
			_b(st, Vector3(0, 0.98 + k * 0.12, -1.47), Vector3(0.9, 0.035, 0.05), STEEL)
		tube(st, Vector3(0.32, 1.95, -0.6), 0.08, 0.75, IRON, Basis(Vector3.BACK, PI * 0.5), 8)
		tube(st, Vector3(-0.32, 1.78, -0.35), 0.13, 0.36, IRON, Basis(Vector3.BACK, PI * 0.5), 8)
		_b(st, Vector3(0, 1.0, 1.0), Vector3(1.5, 0.5, 1.9), YELLOW)
		_b(st, Vector3(0, 1.45, 1.75), Vector3(1.5, 0.55, 0.5), YELLOW)
		cab(st, Vector3(0, 1.22, 0.75), Vector3(1.35, 1.5, 1.35), YELLOW)
		driver(st, Vector3(0, 1.55, 0.85))
		_stairs(st, Vector3(-0.85, 0.95, 0.4), 2))
	var arms := _part("arms", self, Vector3(0, 0.45, 0.35), func(st: SurfaceTool):
		for x: float in [-1.36, 1.36]:
			_b(st, Vector3(x, 0, -1.15), Vector3(0.16, 0.26, 2.5), YELLOW)
			tube(st, Vector3(x * 0.96, 0, 0), 0.16, 0.24, IRON, Basis.IDENTITY, 8))
	turret = arms
	var blade := _part("blade", arms, Vector3(0, 0.05, -2.5), func(st: SurfaceTool):
		for k in 5:              # curved
			var a := (k - 2) * 0.20
			_b(st, Vector3(0, 0.12 + (k - 2) * 0.23, -0.10 - 0.16 * cos(a * 2.6) + 0.10), Vector3(3.3, 0.26, 0.10), YELLOW, Basis(Vector3.RIGHT, -a * 1.5))
		_b(st, Vector3(0, -0.46, -0.12), Vector3(3.36, 0.14, 0.09), STEEL)
		for x: float in [-1.68, 1.68]:
			_b(st, Vector3(x, 0.10, -0.12), Vector3(0.08, 1.15, 0.5), YELLOW)
		for x: float in [-0.7, 0.7]:
			_b(st, Vector3(x, 0.1, 0.14), Vector3(0.16, 0.95, 0.22), YELLOW.darkened(0.15)))
	_part("heap", blade, Vector3(0, -0.45, -0.75), func(st: SurfaceTool):
		for k in 9:
			_b(st, Vector3((k - 4) * 0.34, 0.22 + 0.10 * cos(k * 1.9), 0.12 * sin(k * 2.7)), Vector3(0.62, 0.52, 0.75), Color(0.46, 0.31, 0.20).lightened(0.05 * (k % 3)), Basis.from_euler(Vector3(k, k * 1.7, k * 0.6))))
	parts.heap.visible = false
	for x: float in [-0.45, 0.45]:
		_ram(self, Vector3(x, 1.25, -1.2), blade, Vector3(x, 0.38, 0.2), 0.75)
	var ripper := _part("ripper", self, Vector3(0, 0.75, 2.05), func(st: SurfaceTool):
		_b(st, Vector3(0, 0, 0.55), Vector3(1.5, 0.2, 0.2), YELLOW)
		for x: float in [-0.5, 0.5]:
			_b(st, Vector3(x, 0, 0.25), Vector3(0.12, 0.14, 0.7), YELLOW)
		for x: float in [-0.6, 0.0, 0.6]:
			_b(st, Vector3(x, -0.28, 0.6), Vector3(0.09, 0.62, 0.16), IRON)
			_b(st, Vector3(x, -0.58, 0.52), Vector3(0.09, 0.09, 0.26), STEEL))
	ripper.rotation.x = -0.25

func _drum(name: String, on: Node3D, at: Vector3, r: float, wide: float) -> void:
	var d := _part(name, on, at, func(st: SurfaceTool):
		tube(st, Vector3.ZERO, r, wide, STEEL, Basis.IDENTITY, 24)
		for s: float in [-1.0, 1.0]:
			tube(st, Vector3(s * (wide * 0.5 + 0.01), 0, 0), r * 0.72, 0.03, IRON, Basis.IDENTITY, 24)
			for k in 6:          # so that one sees it turn
				var a := k * TAU / 6.0
				tube(st, Vector3(s * (wide * 0.5 + 0.03), cos(a) * r * 0.48, sin(a) * r * 0.48), r * 0.13, 0.03, YELLOW, Basis.IDENTITY, 8)
		for k in 8:
			var a := k * TAU / 8.0
			_b(st, Vector3(((k * 3) % 5 - 2) * wide * 0.17, cos(a) * r, sin(a) * r), Vector3(0.16, 0.012, 0.05), STEEL.darkened(0.25), Basis(Vector3.RIGHT, a)))
	drums.append([d, r])

func _make_roller() -> void:
	turret = Node3D.new()        # the front half: it bends in the middle
	add_child(turret)
	turret.position = Vector3(0, 0, -0.1)
	_part("rear", self, Vector3.ZERO, func(st: SurfaceTool):
		_b(st, Vector3(0, 1.05, 1.35), Vector3(1.55, 0.62, 1.7), YELLOW)
		_b(st, Vector3(0, 1.42, 1.45), Vector3(1.35, 0.16, 1.4), YELLOW.darkened(0.1))
		for x: float in [-0.98, 0.98]:
			_b(st, Vector3(x, 0.92, 1.35), Vector3(0.12, 0.26, 1.7), YELLOW)
			_b(st, Vector3(x, 0.72, 1.35), Vector3(0.10, 0.5, 0.30), YELLOW)
		_b(st, Vector3(0, 0.98, 0.35), Vector3(1.7, 0.16, 0.95), IRON)
		_stairs(st, Vector3(-0.9, 0.42, 0.35), 2)
		cab(st, Vector3(0, 1.06, 0.30), Vector3(1.45, 1.75, 1.05), YELLOW, true)
		driver(st, Vector3(0, 1.42, 0.45))
		_b(st, Vector3(0, 1.75, -0.02), Vector3(0.42, 0.04, 0.42), IRON, Basis(Vector3.RIGHT, 0.6))
		_b(st, Vector3(0, 1.45, -0.08), Vector3(0.10, 0.75, 0.10), IRON)
		_b(st, Vector3(0, 0.95, 2.24), Vector3(1.6, 0.22, 0.06), YELLOW)
		_stripes(st, Vector3(0, 0.95, 2.28), Vector3(1.6, 0.18, 0.05), 8)
		_b(st, Vector3(0, 0.36, 2.10), Vector3(1.75, 0.05, 0.10), IRON))      # the scraper
	_part("front", turret, Vector3.ZERO, func(st: SurfaceTool):
		_b(st, Vector3(0, 1.02, -1.25), Vector3(1.5, 0.55, 1.6), YELLOW)
		_b(st, Vector3(0, 1.32, -1.25), Vector3(1.3, 0.12, 1.3), YELLOW.darkened(0.1))
		tube(st, Vector3(0, 1.42, -0.9), 0.14, 0.14, IRON, Basis(Vector3.BACK, PI * 0.5), 10)      # water for the drum
		for x: float in [-0.98, 0.98]:
			_b(st, Vector3(x, 0.92, -1.25), Vector3(0.12, 0.26, 1.7), YELLOW)
			_b(st, Vector3(x, 0.72, -1.25), Vector3(0.10, 0.5, 0.30), YELLOW)
		for x: float in [-0.5, 0.5]:
			_b(st, Vector3(x, 1.05, -2.08), Vector3(0.26, 0.18, 0.06), Color(1.0, 0.97, 0.85, 0.0))
		tube(st, Vector3(0, 0.85, -0.15), 0.20, 0.5, IRON, Basis(Vector3.BACK, PI * 0.5), 10))
	_drum("drum_front", turret, Vector3(0, 0.64, -1.25), 0.62, 1.78)
	_drum("drum_rear", self, Vector3(0, 0.64, 1.35), 0.62, 1.78)

func _make_paver() -> void:
	_tracks(1.25, 0.36, 0.95, 0.5, 0.42)
	_part("chassis", self, Vector3.ZERO, func(st: SurfaceTool):
		_undercarriage(st, 1.25, 0.36, 0.95, 0.5, ORANGE)
		_b(st, Vector3(0, 1.18, 0.75), Vector3(2.1, 0.75, 2.3), ORANGE)
		_b(st, Vector3(0, 1.58, 0.75), Vector3(2.3, 0.08, 2.4), IRON)
		for x: float in [-1.08, 1.08]:
			for k in 4:
				_b(st, Vector3(x, 0.95 + k * 0.13, 0.75), Vector3(0.05, 0.05, 1.7), IRON)
		_b(st, Vector3(0, 0.62, -1.75), Vector3(2.0, 0.30, 2.1), IRON)      # the belt that carries it to the back
		for k in 7:
			_b(st, Vector3(0, 0.79, -2.6 + k * 0.32), Vector3(1.0, 0.05, 0.08), STEEL)
		for x: float in [-0.6, 0.6]:      # push rollers for the lorry
			tube(st, Vector3(x, 0.55, -2.90), 0.15, 0.7, STEEL, Basis.IDENTITY, 10)
		for x: float in [-0.75, 0.75]:
			driver(st, Vector3(x, 1.68, 0.95))
			_b(st, Vector3(x, 2.15, 0.42), Vector3(0.5, 0.32, 0.12), IRON, Basis(Vector3.RIGHT, 0.5))
			_b(st, Vector3(x, 1.85, 0.40), Vector3(0.10, 0.5, 0.10), IRON)
		for x: float in [-1.05, 1.05]:
			for z: float in [0.05, 1.7]:
				_b(st, Vector3(x, 2.50, z), Vector3(0.07, 1.85, 0.07), IRON)
		_b(st, Vector3(0, 3.45, 0.85), Vector3(2.5, 0.10, 2.2), ORANGE)
		_b(st, Vector3(0.8, 3.58, 1.5), Vector3(0.18, 0.18, 0.18), ORANGE)
		tube(st, Vector3(0.0, 2.6, 0.15), 0.07, 1.7, IRON, Basis(Vector3.BACK, PI * 0.5), 8))
	for s: float in [-1.0, 1.0]:      # the sides of the hopper fold in
		var w := _part("wing%d" % int(s), self, Vector3(s * 0.55, 0.80, -1.75), func(st: SurfaceTool):
			_b(st, Vector3(s * 0.42, 0.16, 0), Vector3(0.95, 0.07, 2.1), ORANGE, Basis(Vector3.BACK, s * 0.35))
			_b(st, Vector3(s * 0.90, 0.58, 0), Vector3(0.07, 0.62, 2.1), ORANGE)
			_b(st, Vector3(s * 0.45, 0.45, 1.02), Vector3(0.95, 0.75, 0.07), ORANGE))
		w.rotation.z = 0.0
	var load := _part("load", self, Vector3(0, 0.85, -1.75), func(st: SurfaceTool):
		for k in 12:
			_b(st, Vector3(((k * 5) % 7 - 3) * 0.24, 0.16 + 0.12 * cos(k * 2.1), (k % 4 - 1.5) * 0.46), Vector3(0.62, 0.42, 0.62), TAR.lightened(0.03 * (k % 3)), Basis.from_euler(Vector3(k, k * 1.3, k * 0.7))))
	load.scale.y = 0.6
	turret = _part("screed", self, Vector3(0, 0.45, 1.9), func(st: SurfaceTool):
		for x: float in [-1.22, 1.22]:      # long arms on both sides
			_b(st, Vector3(x, 0.28, -0.75), Vector3(0.12, 0.20, 2.7), ORANGE)
		_b(st, Vector3(0, -0.12, 0.85), Vector3(3.1, 0.42, 0.62), ORANGE)
		_b(st, Vector3(0, -0.38, 0.85), Vector3(3.1, 0.08, 0.72), STEEL)
		_stripes(st, Vector3(0, -0.10, 1.18), Vector3(3.1, 0.20, 0.05), 12)
		_b(st, Vector3(0, 0.14, 1.12), Vector3(3.1, 0.05, 0.42), IRON)
		for x: float in [-1.5, 0.0, 1.5]:
			_b(st, Vector3(x, 0.5, 1.30), Vector3(0.05, 0.75, 0.05), IRON)
		_b(st, Vector3(0, 0.86, 1.30), Vector3(3.05, 0.05, 0.05), IRON))
	steam = CPUParticles3D.new()
	steam.mesh = MeshUtil.cached("steam", func(st: SurfaceTool): Beast.boulder(st, Transform3D(), Vector3(0.5, 0.4, 0.5), Color(0.95, 0.96, 0.98), 4, 6))
	steam.position = Vector3(0, 0.25, 3.2)
	steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	steam.emission_box_extents = Vector3(1.4, 0.05, 0.5)
	steam.amount = 14
	steam.lifetime = 1.6
	steam.local_coords = false
	steam.direction = Vector3.UP
	steam.spread = 20.0
	steam.gravity = Vector3(0.3, 0.6, 0)
	steam.initial_velocity_min = 0.4
	steam.initial_velocity_max = 0.9
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 0.3))
	shrink.add_point(Vector2(0.4, 1.0))
	shrink.add_point(Vector2(1, 0.0))
	steam.scale_amount_curve = shrink
	steam.emitting = false
	add_child(steam)
	_part("auger", self, Vector3(0, 0.38, 2.28), func(st: SurfaceTool):      # spreads it sideways
		tube(st, Vector3.ZERO, 0.06, 2.9, IRON, Basis.IDENTITY, 6)
		for k in 22:
			var a := k * 0.75
			_b(st, Vector3((k - 10.5) * 0.13, cos(a) * 0.12, sin(a) * 0.12), Vector3(0.05, 0.16, 0.22), STEEL, Basis(Vector3.RIGHT, a)))
	for x: float in [-1.0, 1.0]:
		_ram(self, Vector3(x, 1.45, 1.6), turret, Vector3(x, 0.1, 0.72), 0.7, 0.07)

func _make_forklift() -> void:
	_part("chassis", self, Vector3.ZERO, func(st: SurfaceTool):
		_b(st, Vector3(0, 0.62, 0.35), Vector3(1.10, 0.55, 1.9), YELLOW)
		tube(st, Vector3(0, 0.72, 1.28), 0.42, 1.10, YELLOW.darkened(0.15), Basis.IDENTITY, 12)
		_stripes(st, Vector3(0, 0.55, 1.70), Vector3(1.0, 0.16, 0.05), 6)
		_b(st, Vector3(0, 0.95, 0.75), Vector3(0.9, 0.22, 0.95), IRON)
		_b(st, Vector3(0, 1.0, -0.50), Vector3(0.95, 0.35, 0.16), IRON)
		for z: float in [-0.72, 0.98]:
			for x: float in [-0.52, 0.52]:
				wheel(st, Vector3(x, 0.33, z), 0.33, 0.26)
		driver(st, Vector3(0, 1.02, 0.42))
		tube(st, Vector3(0, 1.48, -0.18), 0.17, 0.04, TYRE, Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.UP, 0.5), 10)
		for x: float in [-0.48, 0.48]:
			_b(st, Vector3(x, 1.60, -0.42), Vector3(0.07, 1.35, 0.07), IRON, Basis(Vector3.RIGHT, 0.12))
			_b(st, Vector3(x, 1.60, 0.95), Vector3(0.07, 1.35, 0.07), IRON)
		_b(st, Vector3(0, 2.28, 0.28), Vector3(1.05, 0.07, 1.45), YELLOW)
		for k in 4:
			_b(st, Vector3(0, 2.22, -0.25 + k * 0.32), Vector3(0.95, 0.05, 0.05), IRON)
		_b(st, Vector3(0.3, 2.40, 0.8), Vector3(0.16, 0.16, 0.16), ORANGE))
	turret = _part("mast", self, Vector3(0, 0.30, -1.12), func(st: SurfaceTool):
		for x: float in [-0.42, 0.42]:
			_b(st, Vector3(x, 1.15, 0), Vector3(0.10, 2.3, 0.16), IRON)
		for y: float in [0.05, 1.2, 2.28]:
			_b(st, Vector3(0, y, 0.05), Vector3(0.9, 0.08, 0.08), IRON))
	var inner := _part("inner", turret, Vector3(0, 0, -0.04), func(st: SurfaceTool):
		for x: float in [-0.32, 0.32]:
			_b(st, Vector3(x, 1.12, 0), Vector3(0.08, 2.2, 0.12), STEEL)
			tube(st, Vector3(x, 2.18, -0.02), 0.09, 0.08, CHROME, Basis.IDENTITY, 8)
		_b(st, Vector3(0, 2.2, 0), Vector3(0.7, 0.07, 0.07), STEEL)
		for x: float in [-0.12, 0.12]:      # chains
			_b(st, Vector3(x, 1.12, -0.05), Vector3(0.035, 2.1, 0.03), TYRE))
	_part("fork", inner, Vector3(0, 0, -0.12), func(st: SurfaceTool):
		for y: float in [0.10, 0.52]:
			_b(st, Vector3(0, y, 0), Vector3(0.95, 0.10, 0.08), IRON)
		for k in 5:
			_b(st, Vector3((k - 2) * 0.21, 0.75, 0), Vector3(0.05, 0.55, 0.05), IRON)
		_b(st, Vector3(0, 1.02, 0), Vector3(0.95, 0.06, 0.06), IRON)
		for x: float in [-0.28, 0.28]:
			_b(st, Vector3(x, 0.28, -0.06), Vector3(0.12, 0.55, 0.06), STEEL)
			_b(st, Vector3(x, 0.03, -0.62), Vector3(0.12, 0.05, 1.15), STEEL))
	var pal := _part("pallet", parts.fork, Vector3(0, 0.06, -0.68), pallet_boxes)
	pal.visible = false
	_ram(self, Vector3(0, 0.72, -0.35), turret, Vector3(0, 1.1, 0.1), 0.4, 0.05)

## A pallet with bricks on it, strapped.
static func pallet_boxes(st: SurfaceTool) -> void:
	var wood := Color(0.72, 0.54, 0.32)
	for x: float in [-0.42, 0.0, 0.42]:
		_b(st, Vector3(x, 0.07, 0), Vector3(0.10, 0.10, 1.0), wood.darkened(0.15))
	for k in 5:
		_b(st, Vector3(0, 0.14, (k - 2) * 0.22), Vector3(1.0, 0.035, 0.15), wood)
	for y in 5:
		for x in 4:
			for z in 2:
				_b(st, Vector3((x - 1.5) * 0.235 + (0.02 if y % 2 else -0.02), 0.22 + y * 0.125, (z - 0.5) * 0.46), Vector3(0.22, 0.115, 0.44), BRICKS.lightened(0.05 * ((x + y + z) % 3)))
	for z: float in [-0.25, 0.25]:
		_b(st, Vector3(0, 0.49, z), Vector3(0.98, 0.67, 0.04), Color(0.2, 0.35, 0.6))

func _make_marker() -> void:
	_part("chassis", self, Vector3.ZERO, func(st: SurfaceTool):
		_b(st, Vector3(0, 0.62, 0.1), Vector3(1.05, 0.32, 2.5), WHITE)
		_b(st, Vector3(0, 0.80, -0.95), Vector3(0.95, 0.35, 0.55), ORANGE)
		for z: float in [-0.95, 1.0]:
			for x: float in [-0.48, 0.48]:
				wheel(st, Vector3(x, 0.30, z), 0.30, 0.22)
		for x: float in [-0.26, 0.26]:      # two tanks of paint
			tube(st, Vector3(x, 1.20, 0.95), 0.24, 0.75, WHITE if x < 0.0 else YELLOW, Basis(Vector3.BACK, PI * 0.5), 12)
			tube(st, Vector3(x, 1.60, 0.95), 0.12, 0.08, IRON, Basis(Vector3.BACK, PI * 0.5), 8)
		driver(st, Vector3(0, 0.82, 0.05))
		tube(st, Vector3(0, 1.30, -0.55), 0.17, 0.04, TYRE, Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.UP, 0.5), 10)
		_b(st, Vector3(0, 1.10, -0.62), Vector3(0.06, 0.45, 0.06), IRON, Basis(Vector3.RIGHT, 0.25))
		_b(st, Vector3(0.40, 2.05, 0.55), Vector3(0.05, 1.9, 0.05), IRON)
		_b(st, Vector3(0.40, 3.02, 0.55), Vector3(0.18, 0.16, 0.18), ORANGE)
		_b(st, Vector3(0, 0.62, -1.62), Vector3(0.05, 0.05, 1.0), IRON)      # the pointer it is steered by
		_b(st, Vector3(0, 0.36, -2.10), Vector3(0.05, 0.55, 0.05), ORANGE))
	turret = _part("gun", self, Vector3(0.70, 0.30, 0.25), func(st: SurfaceTool):
		_b(st, Vector3(-0.12, 0.28, 0), Vector3(0.42, 0.06, 0.06), IRON)
		_b(st, Vector3(0, 0.10, 0), Vector3(0.22, 0.34, 0.24), IRON)
		_b(st, Vector3(0, -0.12, 0), Vector3(0.10, 0.14, 0.10), STEEL))

func _lorry(st: SurfaceTool, half: float, col: Color) -> void:
	Fleet._cab(st, -half, -half + 1.9, 2.6, col)
	_b(st, Vector3(0, 0.80, 0.9), Vector3(1.2, 0.28, half * 2.0 - 2.0), IRON)
	for z: float in [-half + 1.05, half - 2.5, half - 1.35]:
		for x: float in [-0.95, 0.95]:
			wheel(st, Vector3(x, 0.52, z), 0.52, 0.34)
	Fleet._lamps(st, -half - 0.05, half)
	for x: float in [-1.02, 1.02]:
		_b(st, Vector3(x, 0.55, 0.1), Vector3(0.05, 0.35, half * 0.8), Color(0.80, 0.82, 0.84))      # side guard
		_b(st, Vector3(x * 1.13, 2.0, -half + 0.05), Vector3(0.16, 0.4, 0.08), IRON)

func _make_mixer() -> void:
	_part("chassis", self, Vector3.ZERO, func(st: SurfaceTool):
		_lorry(st, 4.1, WHITE)
		_b(st, Vector3(0, 1.55, -1.70), Vector3(1.5, 1.3, 0.35), ORANGE)
		for x: float in [-0.75, 0.75]:
			_b(st, Vector3(x, 1.55, 2.75), Vector3(0.14, 1.5, 0.30), ORANGE)
		_b(st, Vector3(0, 2.95, 3.65), Vector3(1.1, 0.10, 0.9), ORANGE, Basis(Vector3.RIGHT, 0.7))      # filling funnel
		for x: float in [-0.5, 0.5]:
			_b(st, Vector3(x, 2.95, 3.65), Vector3(0.08, 0.5, 0.9), ORANGE)
		tube(st, Vector3(0.95, 1.35, -1.35), 0.28, 0.65, Color(0.35, 0.60, 0.85), Basis(Vector3.UP, PI * 0.5), 10)      # water
		for k in 5:
			_b(st, Vector3(-0.98, 1.1 + k * 0.38, 3.7), Vector3(0.38, 0.05, 0.05), IRON)
		for s: float in [-0.18, 0.18]:
			_b(st, Vector3(-0.98 + s, 1.9, 3.7), Vector3(0.05, 1.9, 0.05), IRON))
	var axis := Node3D.new()
	axis.position = Vector3(0, 2.05, 0.75)
	axis.rotation.x = 0.24
	add_child(axis)
	turret = _part("barrel", axis, Vector3.ZERO, func(st: SurfaceTool):
		var t := Basis(Vector3.UP, -PI * 0.5)      # along z
		tube(st, Vector3(0, 0, -1.75), 0.70, 0.9, WHITE, t, 14, 1.12)
		tube(st, Vector3(0, 0, -0.55), 1.12, 1.5, WHITE, t, 14)
		tube(st, Vector3(0, 0, 1.35), 1.12, 2.3, WHITE, t, 14, 0.52)
		tube(st, Vector3(0, 0, 2.55), 0.52, 0.16, IRON, t, 14)
		for k in 40:             # the spiral, painted on
			var z := -2.0 + k * 0.11
			var r := 1.13 if z > -1.3 and z < 0.2 else (lerpf(0.70, 1.13, (z + 2.2) / 0.9) if z <= -1.3 else lerpf(1.13, 0.54, (z - 0.2) / 2.3))
			var a := k * 0.42
			_b(st, Vector3(cos(a) * r, sin(a) * r, z), Vector3(0.05, r * 0.46, 0.20), ORANGE if k % 20 < 10 else Color(0.20, 0.45, 0.75), Basis(Vector3.BACK, a)))
	var chute := _part("chute", self, Vector3(0, 1.75, 3.75), func(st: SurfaceTool):
		_b(st, Vector3(0, -0.10, 0.75), Vector3(0.42, 0.05, 1.7), STEEL)
		for x: float in [-0.21, 0.21]:
			_b(st, Vector3(x, 0.02, 0.75), Vector3(0.05, 0.24, 1.7), STEEL))
	chute.rotation.x = 0.55

func _make_pump() -> void:       # a lorry with an arm of four pieces: it carries concrete up to the floors
	_part("chassis", self, Vector3.ZERO, func(st: SurfaceTool):
		_lorry(st, 4.6, ORANGE)
		_b(st, Vector3(0, 1.15, 1.2), Vector3(1.9, 0.45, 5.6), Color(0.30, 0.32, 0.36))
		_b(st, Vector3(0, 1.35, 4.25), Vector3(1.6, 0.85, 0.9), ORANGE)      # the hopper
		_b(st, Vector3(0, 1.72, 4.25), Vector3(1.3, 0.16, 0.65), Color(0.62, 0.62, 0.60))
		tube(st, Vector3(0, 1.75, -2.0), 0.55, 0.8, IRON, Basis(Vector3.BACK, PI * 0.5), 12))
	for s: float in [-1.0, 1.0]:      # legs
		for z: float in [-1.9, 3.3]:
			var leg := _part("leg%d%d" % [int(s), int(z)], self, Vector3(s * 0.8, 1.0, z), func(st: SurfaceTool):
				_b(st, Vector3(s * 0.75, 0, 0), Vector3(1.5, 0.24, 0.26), ORANGE)
				_b(st, Vector3(s * 1.45, -0.42, 0), Vector3(0.16, 0.85, 0.16), CHROME)
				_b(st, Vector3(s * 1.45, -0.94, 0), Vector3(0.6, 0.08, 0.6), IRON))
			leg.scale.x = 0.2
	turret = Node3D.new()
	turret.position = Vector3(0, 2.15, -2.0)
	add_child(turret)
	var on: Node3D = turret
	for k in 4:
		var w := 0.36 - k * 0.055
		var s := _part("arm%d" % k, on, Vector3(0, 0.25, 0) if k == 0 else Vector3(0, 0, -ARM), func(st: SurfaceTool):
			_b(st, Vector3(0, 0, -ARM * 0.5), Vector3(w, w * 1.15, ARM), ORANGE)
			tube(st, Vector3.ZERO, w * 0.75, w * 1.7, IRON, Basis.IDENTITY, 10)
			_b(st, Vector3(w * 0.5 + 0.09, 0.03, -ARM * 0.5), Vector3(0.13, 0.13, ARM), Color(0.70, 0.72, 0.74)))
		on = s
	_part("hose", on, Vector3(0, 0, -ARM), func(st: SurfaceTool): tube(st, Vector3(0, -1.3, 0), 0.10, 2.6, TYRE, Basis(Vector3.BACK, PI * 0.5), 8))
	fold(0.0)

# ---------------------------------------------------------------- at work

const ARM := 6.4                 # metres of each piece of the pump's arm

## `d` metres forward, turning by `turn`: links, drums and wheels go round with it.
func roll(d: float, turn := 0.0) -> void:
	if track and (absf(d) > 0.0002 or absf(turn) > 0.0002):
		track.run[0] = fposmod(track.run[0] + d + turn * track.wide, 1000.0)
		track.run[1] = fposmod(track.run[1] + d - turn * track.wide, 1000.0)
		track.show()
	for q in drums:
		q[0].rotate_x(-d / q[1])

func rams_() -> void:
	for r in rams:
		r.tick()

## The blade of the dozer: 0 on the ground, 1 up.
func blade(up: float) -> void:
	turret.rotation.x = up * 0.32
	parts.blade.rotation.x = -up * 0.32
	rams_()

## The fork: `h` metres up. Half of it does the inner mast.
func lift(h: float) -> void:
	h = clampf(h, 0.0, 3.6)
	parts.inner.position.y = h * 0.5
	parts.fork.position.y = h * 0.5
	turret.rotation.x = 0.05
	rams_()

func paddle(dt: float) -> void:  # what turns by itself
	match kind:
		"paver":
			parts.auger.rotate_x(dt * 5.0)
		"mixer":
			turret.rotate_z(dt * 1.4)

## The pump's arm: 0 folded on the lorry, 1 ready to reach.
func fold(f: float) -> void:
	var a := [lerpf(0.04, 1.35, f), lerpf(-PI + 0.06, -1.0, f), lerpf(PI - 0.06, -0.7, f), lerpf(-PI + 0.06, -0.5, f)]
	for k in 4:
		parts["arm%d" % k].rotation.x = a[k]
	parts.hose.rotation.x = -(a[0] + a[1] + a[2] + a[3])
	parts.hose.visible = f > 0.5
	for q: String in parts:
		if q.begins_with("leg"):
			parts[q].scale.x = lerpf(0.2, 1.0, minf(f * 2.0, 1.0))

## Its hose hangs over `p` (as seen from the lorry). Two straight halves, each a little bent.
func reach(p: Vector3) -> void:
	var o := p + Vector3(0, 2.6, 0) - turret.position - Vector3(0, 0.25, 0)
	turret.rotation.y = atan2(-o.x, -o.z)
	var x := Vector2(o.x, o.z).length()
	var half := 2.0 * ARM * cos(0.16)
	var d := clampf(Vector2(x, o.y).length(), 1.5, half * 2.0 - 0.05)
	var e := acos(clampf(d / (2.0 * half), -1.0, 1.0))
	var first := atan2(o.y, x) + e
	var second := atan2(o.y, x) - e
	var a := [first + 0.16, -0.32, 0.0, -0.32]
	a[2] = second + 0.16 - (a[0] + a[1])
	for k in 4:
		parts["arm%d" % k].rotation.x = a[k]
	parts.hose.rotation.x = -(a[0] + a[1] + a[2] + a[3])
	parts.hose.visible = true
