class_name FarmMachine
extends Plant
## A tractor with what it pulls, and a combine harvester (C37). Front towards -Z, wheels on the ground at y = 0.

const GREEN := Color(0.20, 0.50, 0.24)
const RED := Color(0.80, 0.18, 0.14)

var tool: Node3D                 # comes down to work
var reel: Node3D

static func build(what: String, col: Color) -> FarmMachine:
	var m := FarmMachine.new()
	m.kind = what + col.to_html(false)
	if what == "combine":
		m._combine(col)
	else:
		m._tractor(col)
	return m

func _wheel_at(name: String, at: Vector3, r: float, wide: float) -> void:
	var w := _part(name, self, at, func(st: SurfaceTool):
		tube(st, Vector3.ZERO, r, wide, TYRE)
		tube(st, Vector3.ZERO, r * 0.55, wide + 0.06, Color(0.96, 0.80, 0.22))
		tube(st, Vector3.ZERO, r * 0.18, wide + 0.12, IRON)
		for k in 10:             # lugs
			var a := k * TAU / 10.0
			_b(st, Vector3(0, cos(a), sin(a)) * r, Vector3(wide, 0.09, 0.12), TYRE.lightened(0.08), Basis(Vector3.RIGHT, -a)))
	drums.append([w, r])

static func farmer(st: SurfaceTool, c: Vector3) -> void:
	driver(st, c)
	_b(st, c + Vector3(0, 0.95, 0.05), Vector3(0.50, 0.05, 0.50), Color(0.93, 0.80, 0.46))      # a straw hat over it all
	_b(st, c + Vector3(0, 1.02, 0.05), Vector3(0.33, 0.12, 0.33), Color(0.93, 0.80, 0.46))

func _tractor(col: Color) -> void:
	_part("body", self, Vector3.ZERO, func(st: SurfaceTool):
		_b(st, Vector3(0, 1.10, -1.15), Vector3(0.82, 0.72, 1.75), col)
		_b(st, Vector3(0, 1.10, -2.04), Vector3(0.70, 0.60, 0.05), IRON)
		_b(st, Vector3(0, 0.72, -0.6), Vector3(0.52, 0.34, 2.9), IRON)
		for x: float in [-0.24, 0.24]:
			_b(st, Vector3(x, 1.28, -2.07), Vector3(0.18, 0.16, 0.05), Color(1.0, 0.97, 0.85, 0.0))
		tube(st, Vector3(0.28, 1.85, -1.1), 0.05, 0.9, IRON, Basis(Vector3.BACK, PI * 0.5), 8)
		_b(st, Vector3(0, 1.0, 0.45), Vector3(1.05, 0.30, 1.35), col)
		for x: float in [-0.88, 0.88]:      # mudguards
			_b(st, Vector3(x, 1.66, 0.62), Vector3(0.52, 0.07, 1.15), col)
			_b(st, Vector3(x, 1.50, 0.02), Vector3(0.52, 0.36, 0.07), col, Basis(Vector3.RIGHT, 0.5))
		cab(st, Vector3(0, 1.10, 0.42), Vector3(1.15, 1.45, 1.25), col)
		farmer(st, Vector3(0, 1.22, 0.50)))
	for s: float in [-1.0, 1.0]:
		_wheel_at("back%d" % int(s), Vector3(s * 0.88, 0.80, 0.62), 0.80, 0.42)
		_wheel_at("front%d" % int(s), Vector3(s * 0.70, 0.48, -1.55), 0.48, 0.30)
	tool = Node3D.new()
	tool.position = Vector3(0, 0, 1.6)
	add_child(tool)
	_part("plough", tool, Vector3.ZERO, func(st: SurfaceTool):
		_b(st, Vector3(0, 0.62, 0.2), Vector3(0.14, 0.14, 1.0), IRON)
		_b(st, Vector3(0, 0.62, 0.9), Vector3(3.5, 0.16, 0.16), RED)
		_b(st, Vector3(0, 0.62, 1.6), Vector3(3.2, 0.14, 0.14), RED)
		for k in 7:
			var z := 0.9 if k % 2 == 0 else 1.6
			_b(st, Vector3((k - 3) * 0.52, 0.34, z), Vector3(0.08, 0.56, 0.10), RED)
			_b(st, Vector3((k - 3) * 0.52 + 0.08, 0.10, z - 0.05), Vector3(0.34, 0.26, 0.05), STEEL, Basis(Vector3.UP, 0.6)))
	_part("drill", tool, Vector3.ZERO, func(st: SurfaceTool):
		_b(st, Vector3(0, 0.62, 0.3), Vector3(0.14, 0.14, 1.2), IRON)
		_b(st, Vector3(0, 1.02, 1.15), Vector3(3.5, 0.55, 0.62), Color(0.22, 0.44, 0.72))
		_b(st, Vector3(0, 1.32, 1.15), Vector3(3.56, 0.08, 0.68), Color(0.90, 0.90, 0.86))
		for k in 9:
			_b(st, Vector3((k - 4) * 0.40, 0.42, 1.35), Vector3(0.05, 0.75, 0.05), IRON, Basis(Vector3.RIGHT, 0.25))
			tube(st, Vector3((k - 4) * 0.40, 0.17, 1.52), 0.17, 0.05, STEEL, Basis.IDENTITY, 10))

func _combine(col: Color) -> void:
	_part("body", self, Vector3.ZERO, func(st: SurfaceTool):
		_b(st, Vector3(0, 1.90, 0.6), Vector3(2.3, 1.75, 4.2), col)
		_b(st, Vector3(0, 2.92, 0.9), Vector3(2.0, 0.42, 2.6), col.darkened(0.12))
		_b(st, Vector3(0, 1.45, 2.95), Vector3(2.0, 0.9, 0.7), col.darkened(0.15), Basis(Vector3.RIGHT, 0.35))
		_b(st, Vector3(0, 1.0, -0.6), Vector3(1.5, 0.5, 3.0), IRON)
		_b(st, Vector3(0, 0.98, -2.3), Vector3(1.0, 0.60, 1.7), col.darkened(0.1), Basis(Vector3.RIGHT, -0.38))      # the feeder
		_b(st, Vector3(1.17, 2.0, 0.6), Vector3(0.03, 0.22, 3.6), Color(0.96, 0.80, 0.22))
		_b(st, Vector3(-1.17, 2.0, 0.6), Vector3(0.03, 0.22, 3.6), Color(0.96, 0.80, 0.22))
		tube(st, Vector3(1.0, 3.05, 1.4), 0.15, 3.0, col, Basis(Vector3.UP, PI * 0.5), 8)      # unloading pipe, folded back
		cab(st, Vector3(0, 1.95, -1.95), Vector3(1.7, 1.55, 1.25), col)
		farmer(st, Vector3(0, 2.15, -1.80)))
	for s: float in [-1.0, 1.0]:
		_wheel_at("front%d" % int(s), Vector3(s * 1.28, 0.88, -0.95), 0.88, 0.60)
		_wheel_at("back%d" % int(s), Vector3(s * 1.05, 0.55, 2.2), 0.55, 0.36)
	tool = Node3D.new()
	tool.position = Vector3(0, 0, -3.3)
	add_child(tool)
	_part("header", tool, Vector3.ZERO, func(st: SurfaceTool):
		_b(st, Vector3(0, 0.55, 0.35), Vector3(3.9, 0.85, 0.12), col)
		_b(st, Vector3(0, 0.18, -0.10), Vector3(3.9, 0.10, 1.0), IRON)
		for x: float in [-1.98, 1.98]:
			_b(st, Vector3(x, 0.55, -0.15), Vector3(0.10, 0.85, 1.2), col)
			_b(st, Vector3(x, 0.35, -0.95), Vector3(0.08, 0.20, 0.6), col, Basis(Vector3.RIGHT, 0.4))
		for k in 13:
			_b(st, Vector3((k - 6) * 0.31, 0.16, -0.68), Vector3(0.05, 0.05, 0.24), STEEL)
		tube(st, Vector3(0, 0.38, 0.05), 0.20, 3.8, STEEL, Basis.IDENTITY, 10))
	reel = _part("reel", tool, Vector3(0, 0.92, -0.42), func(st: SurfaceTool):
		tube(st, Vector3.ZERO, 0.07, 3.85, IRON, Basis.IDENTITY, 8)
		for k in 6:
			var a := k * TAU / 6.0
			_b(st, Vector3(0, cos(a), sin(a)) * 0.56, Vector3(3.8, 0.06, 0.10), Color(0.96, 0.80, 0.22), Basis(Vector3.RIGHT, -a))
			for x: float in [-1.8, 0.0, 1.8]:
				_b(st, Vector3(x, cos(a) * 0.28, sin(a) * 0.28), Vector3(0.05, 0.56, 0.05), IRON, Basis(Vector3.RIGHT, -a)))

## `low`: 1 at work, 0 lifted for the road.
func work(what: String, low: float, dt: float) -> void:
	tool.position.y = lerpf(0.55, 0.0, low)
	if reel:
		reel.rotate_x(-dt * 3.4 * low)
	else:
		parts.plough.visible = what == "plough"
		parts.drill.visible = what == "drill"
